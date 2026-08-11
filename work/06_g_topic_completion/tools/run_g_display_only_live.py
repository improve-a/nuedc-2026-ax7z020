#!/usr/bin/env python3
"""Watchdog-controlled DG4162-to-DUT display smoke without an oscilloscope."""
from __future__ import annotations

import argparse
import datetime as dt
import importlib.util
import json
import time
from dataclasses import asdict
from pathlib import Path

import pyvisa

from g_acceptance_automation import (
    DG4162,
    EvidenceLog,
    VisaTransport,
    make_signal,
    numeric_result,
    parse_harmonics,
    parse_kv_line,
    sine_signal,
)


def load_serial(path: Path):
    spec = importlib.util.spec_from_file_location("g_serial", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot import serial helper: {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.WinSerial


def write_json(path: Path, value: object) -> None:
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--generator", required=True)
    parser.add_argument("--serial-helper", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--port", default="COM4")
    parser.add_argument("--watchdog", type=float, default=600.0)
    parser.add_argument("--page", choices=("TIME", "SPECTRUM"), default="TIME")
    parser.add_argument("--case-id", default="DISPLAY_ONLY_50K_50MVPP")
    parser.add_argument("--f1-hz", type=float, default=50_000.0)
    parser.add_argument("--upp-mv", type=float, default=50.0)
    parser.add_argument("--harmonics", default="H1")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    stop_file = args.output / "stop.request"

    manager = None
    generator = None
    serial = None
    evidence = None
    failure = ""
    stop_reason = ""
    output_was_on = False
    result = None
    components: list[dict[str, object]] = []
    uart_lines: list[str] = []
    started = dt.datetime.now(dt.timezone.utc)

    def command(text: str, expected: str, timeout: float = 3.0) -> list[str]:
        evidence.uart("TX", text)
        serial.write((text + "\r\n").encode("ascii"))
        deadline = time.monotonic() + timeout
        pending = ""
        lines: list[str] = []
        while time.monotonic() < deadline:
            data = serial.read()
            if data:
                pending += data.decode("ascii", "replace")
                while "\n" in pending:
                    line, pending = pending.split("\n", 1)
                    line = line.strip()
                    if not line:
                        continue
                    lines.append(line)
                    uart_lines.append(line)
                    evidence.uart("RX", line)
                    if line.startswith(("G_CAPTURE_FAIL", "G_ALGORITHM_FAIL", "G_COMMAND_FAIL")):
                        raise RuntimeError(f"UART failure: {line}")
                    if expected in line:
                        return lines
            time.sleep(0.01)
        raise TimeoutError(f"UART timeout waiting for {expected}")

    try:
        manager = pyvisa.ResourceManager()
        evidence = EvidenceLog(args.output)
        dg_resource = manager.open_resource(args.generator)
        dg_resource.timeout = 5000
        generator = DG4162(VisaTransport(dg_resource), evidence)
        WinSerial = load_serial(args.serial_helper.resolve())
        serial = WinSerial(args.port)

        harmonics = parse_harmonics(args.harmonics)
        signal = (sine_signal(args.case_id, args.f1_hz, args.upp_mv)
                  if harmonics == (1,)
                  else make_signal(args.case_id, args.f1_hz, args.upp_mv, harmonics))
        generator.configure(signal)
        generator.output_on()
        output_was_on = True
        time.sleep(1.0)
        measure_lines = command("MEASURE", "G_COMMAND_PASS command=MEASURE")
        for line in measure_lines:
            if line.startswith("G_RESULT "):
                result = numeric_result(parse_kv_line(line))
            elif line.startswith("G_COMPONENT "):
                item = parse_kv_line(line)
                components.append({
                    "capture_id": int(item["capture_id"]),
                    "harmonic": int(item["h"]),
                    "frequency_hz": float(item["frequency_hz"]),
                    "peak": float(item["peak"]),
                    "phase_rad": float(item["phase_rad"]),
                    "unit": item["unit"],
                })
        if result is None or len(components) != result["components"]:
            raise RuntimeError("MEASURE did not return a complete G_RESULT/component set")
        if float(result["elapsed_ms"]) >= 2000.0:
            raise RuntimeError(f"measurement exceeded 2 s: {result['elapsed_ms']} ms")
        if args.page == "SPECTRUM":
            command("PAGE SPECTRUM", "G_COMMAND_PASS command=PAGE_SPECTRUM")
        else:
            command("PAGE TIME", "G_COMMAND_PASS command=PAGE_TIME")
            command("PERIOD 1", "G_COMMAND_PASS command=PERIOD_1")

        live = {
            "utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "state": "OUTPUT_ON_AWAITING_DISPLAY_OBSERVATION",
            "signal": {**asdict(signal), "function": "SIN" if len(harmonics) == 1 else "ARB",
                       "offset_v": 0.0, "load_ohm": 50.0},
            "measurement": result,
            "components": components,
            "page": args.page,
            "periods": 1 if args.page == "TIME" else None,
            "scope_reference_used": False,
            "watchdog_seconds": args.watchdog,
            "stop_file": stop_file.name,
        }
        write_json(args.output / "live_state.json", live)
        print("G_DISPLAY_ONLY_OUTPUT_ON_READY " + json.dumps(live, sort_keys=True), flush=True)
        deadline = time.monotonic() + args.watchdog
        while time.monotonic() < deadline:
            if stop_file.exists():
                stop_reason = stop_file.read_text(encoding="utf-8", errors="replace").strip() or "STOP_REQUESTED"
                break
            time.sleep(0.1)
        else:
            stop_reason = "WATCHDOG_TIMEOUT"
    except Exception as exc:
        failure = f"{type(exc).__name__}: {exc}"
        stop_reason = "EXCEPTION"
    finally:
        if generator is not None:
            try:
                generator.output_off()
            except Exception as exc:
                if not failure:
                    failure = f"DG4162 OUTPUT OFF failure: {exc}"
        if serial is not None:
            serial.close()
        if generator is not None:
            generator.transport.close()
        if evidence is not None:
            evidence.close()
        if manager is not None:
            manager.close()

    (args.output / "uart.txt").write_text("\n".join(uart_lines) + "\n", encoding="utf-8", newline="\n")
    summary = {
        "started_utc": started.isoformat(),
        "completed_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "output_was_on": output_was_on,
        "final_output": "OFF" if generator is not None else "OFF_COMMAND_NOT_CONFIRMED",
        "stop_reason": stop_reason,
        "measurement": result,
        "components": components,
        "scope_reference_used": False,
        "failure": failure,
        "verdict": "PASS" if output_was_on and result is not None and not failure else "FAIL",
    }
    write_json(args.output / "summary.json", summary)
    print("G_DISPLAY_ONLY_LIVE_COMPLETE " + json.dumps(summary, sort_keys=True), flush=True)
    return 0 if summary["verdict"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
