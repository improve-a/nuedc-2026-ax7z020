#!/usr/bin/env python3
from __future__ import annotations

import csv
import importlib.util
import json
import math
import os
import re
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(r"D:\FPGA\AX7Z020_g_topic_completion")
G = ROOT / "work/06_g_topic_completion"
EVIDENCE = Path(__file__).resolve().parent
TOOLS = G / "tools"
sys.path.insert(0, str(TOOLS))

from g_acceptance_automation import (  # noqa: E402
    DG4162, EvidenceLog, VisaTransport, make_signal, parse_kv_line, sine_signal,
)
import pyvisa  # noqa: E402

GENERATOR_RESOURCE = "USB0::0x1AB1::0x0641::DG4E204903179::INSTR"
ELF = G / "generated/full/sdk_workspace/g_app/Debug/g_app.elf"
XSCT = Path(r"E:\vivado\SDK\2019.1\bin\xsct.bat")
HW_SERVER = Path(r"E:\vivado\SDK\2019.1\bin\unwrapped\win64.o\hw_server.exe")
LOADER = EVIDENCE / "load_elf_only.tcl"
SERIAL_HELPER = TOOLS / "run_g_board_smoke.py"
ARCHIVED = G / "evidence/physical_acceptance/g_physical_acceptance_20260729/final_setpoint_acceptance_retry2"


def load_serial():
    spec = importlib.util.spec_from_file_location("g_serial", SERIAL_HELPER)
    if spec is None or spec.loader is None:
        raise RuntimeError("cannot load WinSerial")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.WinSerial


def port_open() -> bool:
    try:
        with socket.create_connection(("127.0.0.1", 3121), timeout=0.5):
            return True
    except OSError:
        return False


def wait_port(timeout_s: float = 20.0) -> None:
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        if port_open():
            return
        time.sleep(0.2)
    raise TimeoutError("hw_server port 3121 did not open")


def result_block(text: str) -> tuple[dict[str, str], list[dict[str, str]]]:
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    result_line = next((line for line in lines if line.startswith("G_RESULT ")), None)
    if result_line is None:
        raise RuntimeError("G_RESULT missing")
    result = parse_kv_line(result_line)
    capture = result["capture_id"]
    components = [parse_kv_line(line) for line in lines
                  if line.startswith("G_COMPONENT ") and f"capture_id={capture}" in line]
    if len(components) != int(result["components"]):
        raise RuntimeError("G_COMPONENT set incomplete")
    return result, components


def main() -> int:
    evidence = EvidenceLog(EVIDENCE)
    manager = None
    generator = None
    uart = None
    thread = None
    server = None
    stop_reader = False
    chunks: list[bytes] = []
    lock = threading.Lock()
    counters = {"dma_error": 0, "timeout": 0, "fatal": 0}
    gates: dict[str, object] = {}

    def current() -> str:
        with lock:
            return b"".join(chunks).decode("utf-8", "replace")

    def reader() -> None:
        while not stop_reader:
            try:
                data = uart.read()
            except OSError:
                break
            if data:
                with lock:
                    chunks.append(data)

    def command(command_text: str, token: str, timeout_s: float = 3.0) -> tuple[str, float]:
        offset = len(current())
        started = time.monotonic()
        evidence.uart("TX", command_text)
        uart.write((command_text + "\r\n").encode("ascii"))
        deadline = started + timeout_s
        while time.monotonic() < deadline:
            tail = current()[offset:]
            if any(marker in tail for marker in ("G_CAPTURE_FAIL", "G_ALGORITHM_FAIL", "G_COMMAND_FAIL")):
                raise RuntimeError("UART measurement failure: " + tail[-500:])
            if token in tail:
                for line in tail.splitlines():
                    if line.strip():
                        evidence.uart("RX", line.strip())
                return tail, (time.monotonic() - started) * 1000.0
            time.sleep(0.01)
        counters["timeout"] += 1
        raise TimeoutError(f"UART timeout waiting for {token}")

    def verify_readback(signal) -> dict[str, float | str]:
        row = {
            "frequency_hz": float(generator._query(":SOUR1:FREQ?")),
            "amplitude_vpp": float(generator._query(":SOUR1:VOLT?")),
            "offset_v": float(generator._query(":SOUR1:VOLT:OFFS?")),
            "load_ohm": float(generator._query(":OUTP1:LOAD?")),
            "output": generator._query(":OUTP1?"),
        }
        if abs(row["frequency_hz"] - signal.f1_hz) > 1.0 or abs(row["amplitude_vpp"] - signal.upp_mv / 1000.0) > 1e-6:
            raise RuntimeError(f"DG4162 readback mismatch: {row}")
        if abs(row["offset_v"]) > 1e-6 or abs(row["load_ohm"] - 50.0) > 0.01 or row["output"].upper() not in {"0", "OFF"}:
            raise RuntimeError(f"DG4162 safety readback mismatch: {row}")
        return row

    def measure(signal) -> dict[str, object]:
        generator.configure(signal)
        readback = verify_readback(signal)
        try:
            generator.output_on()
            time.sleep(0.35)
            transcript, host_ms = command("MEASURE", "G_COMMAND_PASS command=MEASURE")
        finally:
            generator.output_off()
        result, components = result_block(transcript)
        if result.get("cal_valid") != "1" or result.get("cal_version") != "DGSET-700AE106" or result.get("cal_crc", "").upper() != "AB6EB214":
            raise RuntimeError(f"on-board calibration metadata mismatch: {result}")
        if result.get("status") != "CALIBRATED":
            raise RuntimeError(f"on-board result is not CALIBRATED: {result}")
        return {"signal": signal.case_id, "readback": readback, "result": result,
                "components": components, "host_response_ms": host_ms}

    try:
        manager = pyvisa.ResourceManager()
        resource = manager.open_resource(GENERATOR_RESOURCE)
        resource.timeout = 5000
        generator = DG4162(VisaTransport(resource), evidence)
        generator.output_off()

        WinSerial = load_serial()
        uart = WinSerial("COM4")
        thread = threading.Thread(target=reader, daemon=True)
        thread.start()

        if not port_open():
            server = subprocess.Popen([str(HW_SERVER), "-s", "tcp::3121"], cwd=ROOT,
                                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                      creationflags=0x08000000)
            wait_port()
        env = os.environ.copy()
        env["G_ELF"] = str(ELF)
        load = subprocess.run([str(XSCT), str(LOADER)], cwd=ROOT, env=env, text=True,
                              encoding="utf-8", errors="replace", stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=60)
        (EVIDENCE / "jtag_elf_only.log").write_text(load.stdout, encoding="utf-8", newline="\n")
        if load.returncode or "G_JTAG_ELF_ONLY_LOAD_PASS PL_REPROGRAMMED=NO" not in load.stdout:
            raise RuntimeError("ELF-only JTAG load failed")

        deadline = time.monotonic() + 60.0
        while time.monotonic() < deadline and "G_READY" not in current():
            time.sleep(0.02)
        if "G_READY" not in current():
            counters["timeout"] += 1
            raise TimeoutError("new ELF did not reach G_READY")
        boot_text = current()
        if not re.search(r"G_CALIBRATION cal_valid=1 cal_version=DGSET-700AE106 cal_crc=AB6EB214", boot_text):
            raise RuntimeError("startup calibration gate failed")
        status_text, _ = command("STATUS", "G_STATUS")
        if not re.search(r"cal_valid=1 cal_crc=AB6EB214", status_text):
            raise RuntimeError("STATUS calibration gate failed")
        gates["startup"] = {"pass": True, "cal_valid": 1, "cal_version": "DGSET-700AE106", "cal_crc": "AB6EB214"}

        single = measure(sine_signal("ONBOARD_GATE_50K_50MV", 50_000.0, 50.0))
        sr = single["result"]
        sc = max(single["components"], key=lambda item: float(item["peak_mv"]))
        single_errors = {
            "f1_hz": abs(float(sr["f1_hz"]) - 50_000.0),
            "upp_mv": abs(float(sr["upp_mv"]) - 50.0),
            "urms_mv": abs(float(sr["urms_mv"]) - 50.0 / (2.0 * math.sqrt(2.0))),
            "peak_mv": abs(float(sc["peak_mv"]) - 25.0),
        }
        single_pass = (single_errors["f1_hz"] <= 1000.0 and
                       max(single_errors["upp_mv"], single_errors["urms_mv"], single_errors["peak_mv"]) <= 5.0 and
                       max(float(sr["elapsed_ms"]), single["host_response_ms"]) < 2000.0)
        if not single_pass:
            raise RuntimeError(f"single representative gate failed: {single_errors}")
        gates["single"] = {**single, "errors": single_errors, "pass": True}

        composite_signal = make_signal("R2_001", 10_000.0, 50.0, (1, 3, 4))
        composite = measure(composite_signal)
        cr = composite["result"]
        with (ARCHIVED / "case_results.csv").open(newline="", encoding="utf-8-sig") as stream:
            archived = next(row for row in csv.DictReader(stream) if row["case_id"] == "R2_001")
        archived_components = {int(item["harmonic"]): item for item in json.loads(archived["component_results_json"])}
        component_deltas = {}
        for item in composite["components"]:
            harmonic = int(item["h"])
            component_deltas[str(harmonic)] = abs(float(item["peak_mv"]) -
                                                  float(archived_components[harmonic]["peak_measured_mv"]))
        composite_errors = {
            "f1_hz": abs(float(cr["f1_hz"]) - float(archived["f1_measured_hz"])),
            "upp_mv": abs(float(cr["upp_mv"]) - float(archived["upp_measured_mv"])),
            "urms_mv": abs(float(cr["urms_mv"]) - float(archived["urms_measured_mv"])),
            "max_component_peak_mv": max(component_deltas.values()),
        }
        corrections = [float(item["correction"]) for item in composite["components"]]
        composite_pass = (composite_errors["f1_hz"] <= 1000.0 and
                          max(composite_errors["upp_mv"], composite_errors["urms_mv"],
                              composite_errors["max_component_peak_mv"]) <= 5.0 and
                          len({round(value, 8) for value in corrections}) == 3 and
                          max(float(cr["elapsed_ms"]), composite["host_response_ms"]) < 2000.0)
        if not composite_pass:
            raise RuntimeError(f"composite representative gate failed: {composite_errors}")
        gates["composite"] = {**composite, "archived_case": archived,
                              "errors_vs_archived": composite_errors,
                              "component_deltas_mv": component_deltas, "pass": True}

        command("PAGE SPECTRUM", "G_COMMAND_PASS command=PAGE_SPECTRUM")
        output_state = generator._query(":OUTP1?").strip().upper()
        if output_state not in {"0", "OFF"}:
            raise RuntimeError("DG4162 did not finish OUTPUT OFF")
        gates["safety"] = {"dg4162_output": "OFF", **counters}
        gates["automatic_pass"] = True
        return 0
    except Exception as exc:
        gates["automatic_pass"] = False
        gates["failure"] = str(exc)
        return 1
    finally:
        if generator is not None:
            try:
                generator.output_off()
            except Exception:
                pass
        if uart is not None:
            time.sleep(0.2)
            stop_reader = True
            uart.close()
            if thread is not None:
                thread.join(timeout=2.0)
        transcript = current()
        (EVIDENCE / "uart_onboard.log").write_text(transcript, encoding="utf-8", newline="\n")
        (EVIDENCE / "representative_gate.json").write_text(
            json.dumps(gates, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
        if generator is not None:
            try:
                generator.transport.close()
            except Exception:
                pass
        if manager is not None:
            manager.close()
        if server is not None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()
        evidence.close()
        print(json.dumps(gates, sort_keys=True), flush=True)


if __name__ == "__main__":
    raise SystemExit(main())
