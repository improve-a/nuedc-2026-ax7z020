#!/usr/bin/env python3
"""Send one non-measurement G-topic UART command and preserve its response."""
from __future__ import annotations

import argparse
import datetime as dt
import importlib.util
import json
import time
from pathlib import Path


TOKENS = {
    "PAGE TIME": "G_COMMAND_PASS command=PAGE_TIME",
    "PAGE SPECTRUM": "G_COMMAND_PASS command=PAGE_SPECTRUM",
    "PERIOD 1": "G_COMMAND_PASS command=PERIOD_1",
    "PERIOD 3": "G_COMMAND_PASS command=PERIOD_3",
    "STATUS": "G_STATUS",
}


def load_win_serial(path: Path):
    spec = importlib.util.spec_from_file_location("g_board_smoke_serial", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot import WinSerial from {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.WinSerial


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--command", choices=sorted(TOKENS), required=True)
    parser.add_argument("--serial-helper", type=Path, required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--port", default="COM4")
    parser.add_argument("--timeout", type=float, default=10.0)
    args = parser.parse_args()

    WinSerial = load_win_serial(args.serial_helper.resolve())
    response = bytearray()
    failure = ""
    serial = None
    try:
        serial = WinSerial(args.port)
        serial.write((args.command + "\r").encode("ascii"))
        deadline = time.monotonic() + args.timeout
        wanted = TOKENS[args.command].encode("ascii")
        while time.monotonic() < deadline and wanted not in response:
            data = serial.read()
            if data:
                response.extend(data)
        if wanted not in response:
            raise TimeoutError(f"UART token timeout: {TOKENS[args.command]}")
    except Exception as exc:
        failure = f"{type(exc).__name__}: {exc}"
    finally:
        if serial is not None:
            serial.close()

    text = response.decode("utf-8", "replace")
    passed = not failure and TOKENS[args.command] in text
    record = {
        "utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "port": args.port,
        "command": args.command,
        "expected_token": TOKENS[args.command],
        "response": text,
        "pass": passed,
        "failure": failure,
        "instrument_io_performed": False,
        "dg4162_output_changed": False,
        "measurement_triggered": False,
    }
    args.evidence.parent.mkdir(parents=True, exist_ok=True)
    args.evidence.write_text(
        json.dumps(record, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n"
    )
    print(text, end="")
    print("G_UART_SAFE_COMMAND_PASS" if passed else "G_UART_SAFE_COMMAND_FAIL", args.command)
    if failure:
        print(failure)
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
