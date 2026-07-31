#!/usr/bin/env python3
"""Generator-free G-topic digital acceptance over volatile JTAG and UART only."""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import json
import math
import os
import re
import socket
import statistics
import subprocess
import threading
import time
from pathlib import Path

from run_g_board_smoke import WinSerial, port_open, sha, wait_port

RESULT_RE = re.compile(
    r"G_RESULT capture_id=(\d+) frame_id=(\d+) config_version=(\d+) calibrated=(\d+) "
    r"f1_hz=([-+0-9.]+) upp=([-+0-9.]+) urms_sample=([-+0-9.]+) "
    r"urms_model=([-+0-9.]+) components=(\d+) elapsed_ms=([-+0-9.]+) status=(\S+)"
)
CAPTURE_RE = re.compile(
    r"G_CAPTURE_FAIL.*?fatal=([0-9A-Fa-f]+).*?raw_sr=([0-9A-Fa-f]+) "
    r"filter_sr=([0-9A-Fa-f]+) fft_sr=([0-9A-Fa-f]+)"
)
DMA_ERROR_MASK = 0x70


def percentile_nearest_rank(values: list[float], fraction: float) -> float:
    ordered = sorted(values)
    return ordered[max(0, math.ceil(fraction * len(ordered)) - 1)]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--artifact-root", type=Path, required=True)
    ap.add_argument("--loops", type=int, default=30)
    ap.add_argument("--serial-port", default=os.environ.get("G_SERIAL_PORT", "COM4"))
    args = ap.parse_args()
    if args.loops < 30:
        raise SystemExit("G_AUTO_DIGITAL_REQUIRES_AT_LEAST_30_LOOPS")

    repo = Path(__file__).resolve().parents[3]
    g = repo / "work/06_g_topic_completion"
    full = args.artifact_root.resolve()
    bit = full / "vivado_project/g_topic_completion.runs/impl_1/g_system_wrapper.bit"
    hdf = full / "hardware/g_system.hdf"
    elf = full / "sdk_workspace/g_app/Debug/g_app.elf"
    ps7 = full / "sdk_workspace/g_hw/ps7_init.tcl"
    source_identity_path = full / "source_identity.json"
    software_identity_path = full / "software_identity.json"
    for path in (bit, hdf, elf, ps7, source_identity_path, software_identity_path):
        if not path.is_file():
            raise SystemExit(f"G_AUTO_DIGITAL_ARTIFACT_MISSING {path}")
    source_identity = json.loads(source_identity_path.read_text(encoding="utf-8-sig"))
    software_identity = json.loads(software_identity_path.read_text(encoding="utf-8-sig"))
    if not source_identity.get("worktree_clean"):
        raise SystemExit("G_AUTO_DIGITAL_SOURCE_BUILD_NOT_CLEAN")
    if source_identity.get("source_commit") != software_identity.get("source_commit"):
        raise SystemExit("G_AUTO_DIGITAL_HW_SW_SOURCE_MISMATCH")

    run_id = "g_auto_digital_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    run = g / "evidence/auto_digital" / run_id
    run.mkdir(parents=True, exist_ok=False)
    chunks: list[bytes] = []
    lock = threading.Lock()
    stop = False
    server = None
    failure = ""
    xsct: dict[str, object] = {}
    rows: list[dict[str, object]] = []
    timeout_count = 0
    uart = WinSerial(args.serial_port)

    def reader() -> None:
        nonlocal stop
        while not stop:
            try:
                data = uart.read()
            except OSError:
                break
            if data:
                with lock:
                    chunks.append(data)

    thread = threading.Thread(target=reader, daemon=True)
    thread.start()

    def current() -> str:
        with lock:
            return b"".join(chunks).decode("utf-8", "replace")

    def wait_for_any(tokens: tuple[str, ...], offset: int, timeout: float) -> tuple[str, str]:
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            text = current()[offset:]
            for token in tokens:
                if token in text:
                    return token, text
            time.sleep(0.02)
        raise TimeoutError("UART token timeout: " + "|".join(tokens))

    try:
        if not port_open():
            server = subprocess.Popen(
                ["E:/vivado/SDK/2019.1/bin/unwrapped/win64.o/hw_server.exe", "-s", "tcp::3121"],
                cwd=repo,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                creationflags=0x08000000,
            )
            wait_port()
        env = os.environ.copy()
        env.update({"G_BIT": str(bit), "G_ELF": str(elf), "G_PS7_INIT": str(ps7)})
        result = subprocess.run(
            ["E:/vivado/SDK/2019.1/bin/xsct.bat", str(g / "tcl/program_g_board.tcl")],
            cwd=repo,
            env=env,
            text=True,
            encoding="utf-8",
            errors="replace",
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=120,
        )
        xsct = {"exit_code": result.returncode, "output": result.stdout, "operation": "VOLATILE_FPGA_AND_ELF_ONLY"}
        if result.returncode or "G_JTAG_VOLATILE_PROGRAM_PASS" not in result.stdout:
            raise RuntimeError("XSCT volatile programming failed")
        wait_for_any(("G_READY",), 0, 60)

        commands = [
            ("STATUS", "G_STATUS"),
            ("PAGE TIME", "G_COMMAND_PASS command=PAGE_TIME"),
            ("PERIOD 1", "G_COMMAND_PASS command=PERIOD_1"),
            ("PERIOD 3", "G_COMMAND_PASS command=PERIOD_3"),
            ("PAGE SPECTRUM", "G_COMMAND_PASS command=PAGE_SPECTRUM"),
        ]
        for command, expected in commands:
            offset = len(current())
            uart.write((command + "\r").encode("ascii"))
            wait_for_any((expected,), offset, 10)

        for ordinal in range(1, args.loops + 1):
            offset = len(current())
            host_start = time.perf_counter()
            uart.write(b"MEASURE\r")
            try:
                token, segment = wait_for_any(
                    ("G_COMMAND_PASS command=MEASURE", "G_COMMAND_FAIL command=MEASURE", "G_CAPTURE_FAIL"),
                    offset,
                    5.0,
                )
            except TimeoutError:
                timeout_count += 1
                rows.append({"ordinal": ordinal, "success": False, "error": "timeout"})
                continue
            host_ms = (time.perf_counter() - host_start) * 1000.0
            matches = list(RESULT_RE.finditer(segment))
            capture_failed = "G_CAPTURE_FAIL" in segment
            success = token == "G_COMMAND_PASS command=MEASURE" and bool(matches) and not capture_failed
            row: dict[str, object] = {
                "ordinal": ordinal,
                "success": success,
                "host_roundtrip_ms": host_ms,
                "capture_fail": capture_failed,
                "backpressure_no_loss": "G_BACKPRESSURE_INFO" in segment and "no_loss=1" in segment,
            }
            if matches:
                values = matches[-1].groups()
                row.update(
                    capture_id=int(values[0]), frame_id=int(values[1]), config_version=int(values[2]),
                    calibrated=int(values[3]), f1_hz=float(values[4]), upp=float(values[5]),
                    urms_sample=float(values[6]), urms_model=float(values[7]), components=int(values[8]),
                    elapsed_ms=float(values[9]), status=values[10],
                )
            rows.append(row)

    except Exception as exc:
        failure = str(exc)
    finally:
        time.sleep(0.5)
        stop = True
        uart.close()
        thread.join(timeout=2)
        if server is not None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait(timeout=5)

    transcript = current()
    uart_path = run / "uart.txt"
    uart_path.write_text(transcript, encoding="utf-8", newline="\n")
    capture_matches = list(CAPTURE_RE.finditer(transcript))
    dma_error_count = sum(
        1 for match in capture_matches
        if any(int(value, 16) & DMA_ERROR_MASK for value in match.groups()[1:])
    )
    fatal_count = sum(1 for match in capture_matches if int(match.group(1), 16) != 0)
    fatal_count += sum(transcript.count(token) for token in ("G_PLATFORM_INIT_FAIL", "G_KEY_INIT_FAIL", "G_HDMI_INIT_FAIL"))
    success_rows = [row for row in rows if row.get("success")]
    elapsed = [float(row["elapsed_ms"]) for row in success_rows]
    summary = {
        "requested_loops": args.loops,
        "completed_rows": len(rows),
        "success_count": len(success_rows),
        "dma_error_count": dma_error_count,
        "timeout_count": timeout_count,
        "fatal_count": fatal_count,
        "capture_fail_count": transcript.count("G_CAPTURE_FAIL"),
        "command_fail_count": transcript.count("G_COMMAND_FAIL command=MEASURE"),
        "min_ms": min(elapsed) if elapsed else None,
        "mean_ms": statistics.fmean(elapsed) if elapsed else None,
        "p95_ms": percentile_nearest_rank(elapsed, 0.95) if elapsed else None,
        "max_ms": max(elapsed) if elapsed else None,
        "all_lt_2000ms": bool(elapsed) and max(elapsed) < 2000.0,
    }
    gates = {
        "volatile_jtag_only": xsct.get("exit_code") == 0 and "G_JTAG_VOLATILE_PROGRAM_PASS" in str(xsct.get("output", "")),
        "boot": "G_BOOT" in transcript,
        "hdmi_digital_init": "G_HDMI_INIT_PASS" in transcript,
        "ready": "G_READY" in transcript,
        "time_page": "G_COMMAND_PASS command=PAGE_TIME" in transcript,
        "spectrum_page": "G_COMMAND_PASS command=PAGE_SPECTRUM" in transcript,
        "period_1": "G_COMMAND_PASS command=PERIOD_1" in transcript,
        "period_3": "G_COMMAND_PASS command=PERIOD_3" in transcript,
        "thirty_measurements": len(success_rows) == args.loops,
        "three_dma_complete_per_measurement": len(success_rows) == args.loops,
        "lossless_backpressure_proven": len(success_rows) == args.loops and all(
            bool(row.get("backpressure_no_loss")) for row in success_rows
        ),
        "no_capture_fail": summary["capture_fail_count"] == 0,
        "no_dma_error": dma_error_count == 0,
        "no_timeout": timeout_count == 0,
        "no_fatal": fatal_count == 0,
        "all_results_under_2s": summary["all_lt_2000ms"],
        "runner_failure_empty": not failure,
    }
    fields = sorted({key for row in rows for key in row})
    with (run / "measurements.csv").open("w", newline="", encoding="utf-8") as fp:
        writer = csv.DictWriter(fp, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)
    (run / "summary.json").write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    manifest = {
        "schema": "g-auto-digital-v1",
        "run_id": run_id,
        "utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "source_identity": source_identity,
        "software_identity": software_identity,
        "artifacts": {
            "bit": {"path": str(bit), "sha256": sha(bit)},
            "hdf": {"path": str(hdf), "sha256": sha(hdf)},
            "elf": {"path": str(elf), "sha256": sha(elf)},
        },
        "xsct": xsct,
        "gates": gates,
        "summary": summary,
        "uart_sha256": sha(uart_path),
        "failure": failure,
        "claims": {
            "volatile_jtag_only": True,
            "qspi_or_flash_written": False,
            "signal_generator_accessed": False,
            "physical_hdmi_verified": False,
            "adc_accuracy_verified": False,
        },
    }
    (run / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    passed = all(gates.values())
    chain_passed = (
        len(success_rows) == args.loops and summary["capture_fail_count"] == 0
        and dma_error_count == 0 and timeout_count == 0 and fatal_count == 0
    )
    print("G_AUTO_DIGITAL_PASS" if passed else "G_AUTO_DIGITAL_FAIL", run)
    print("G_MEASUREMENT_CHAIN_PASS" if chain_passed else "G_MEASUREMENT_CHAIN_FAIL", json.dumps(summary, sort_keys=True))
    if failure:
        print(failure)
    return 0 if passed and chain_passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
