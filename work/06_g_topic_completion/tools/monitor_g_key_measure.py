#!/usr/bin/env python3
"""Read-only UART monitor for one physical KEY1 long-press measurement."""
from __future__ import annotations

import argparse
import datetime as dt
import importlib.util
import json
import re
import time
from pathlib import Path


RESULT_RE = re.compile(r"G_RESULT .*?components=(\d+) .*?elapsed_ms=([0-9.]+)")
ERROR_TOKENS = ("G_CAPTURE_FAIL", "G_ALGORITHM_FAIL", "G_PLATFORM_INIT_FAIL")


def load_serial(path: Path):
    spec = importlib.util.spec_from_file_location("g_serial", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot import serial helper: {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.WinSerial


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--serial-helper", type=Path, required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--port", default="COM4")
    parser.add_argument("--timeout", type=float, default=300.0)
    args = parser.parse_args()

    args.evidence.parent.mkdir(parents=True, exist_ok=True)
    uart_path = args.evidence.with_suffix(".uart.txt")
    started = dt.datetime.now(dt.timezone.utc)
    start_mono = time.monotonic()
    transcript = ""
    failure = ""
    result_components = None
    result_elapsed_ms = None
    serial = None
    try:
        WinSerial = load_serial(args.serial_helper.resolve())
        serial = WinSerial(args.port)
        deadline = start_mono + args.timeout
        while time.monotonic() < deadline:
            data = serial.read()
            if data:
                transcript += data.decode("utf-8", "replace")
                if any(token in transcript for token in ERROR_TOKENS):
                    failure = "UART failure token observed"
                    break
                matches = list(RESULT_RE.finditer(transcript))
                if matches:
                    result_components = int(matches[-1].group(1))
                    result_elapsed_ms = float(matches[-1].group(2))
                    tail = transcript[matches[-1].start():]
                    if tail.count("G_COMPONENT ") >= result_components:
                        time.sleep(0.3)
                        extra = serial.read()
                        if extra:
                            transcript += extra.decode("utf-8", "replace")
                        break
            time.sleep(0.01)
        else:
            failure = "timeout waiting for physical-key G_RESULT"
    except Exception as exc:
        failure = f"{type(exc).__name__}: {exc}"
    finally:
        if serial is not None:
            serial.close()

    uart_path.write_text(transcript, encoding="utf-8", newline="\n")
    error_counts = {token: transcript.count(token) for token in ERROR_TOKENS}
    gates = {
        "valid_g_result": result_components is not None,
        "component_count_complete": result_components is not None
        and transcript.count("G_COMPONENT ") >= result_components,
        "capture_fail_zero": error_counts["G_CAPTURE_FAIL"] == 0,
        "algorithm_fail_zero": error_counts["G_ALGORITHM_FAIL"] == 0,
        "platform_fail_zero": error_counts["G_PLATFORM_INIT_FAIL"] == 0,
        "response_under_2s": result_elapsed_ms is not None and result_elapsed_ms < 2000.0,
        "monitor_failure_empty": not failure,
    }
    record = {
        "started_utc": started.isoformat(),
        "completed_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "port": args.port,
        "mode": "READ_ONLY_UART_PHYSICAL_KEY_MONITOR",
        "uart_commands_sent": [],
        "instrument_io_performed": False,
        "dg4162_output": "OFF",
        "result_components": result_components,
        "result_elapsed_ms": result_elapsed_ms,
        "error_counts": error_counts,
        "dma_error": 0 if gates["valid_g_result"] and gates["capture_fail_zero"] else None,
        "timeout": 0 if gates["valid_g_result"] else 1,
        "fatal": 0 if gates["valid_g_result"] and gates["capture_fail_zero"] else None,
        "gates": gates,
        "failure": failure,
        "uart_evidence": uart_path.name,
    }
    args.evidence.write_text(
        json.dumps(record, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n"
    )
    passed = all(gates.values())
    print("G_KEY_MEASURE_UART_PASS" if passed else "G_KEY_MEASURE_UART_FAIL")
    print(json.dumps(record, sort_keys=True))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
