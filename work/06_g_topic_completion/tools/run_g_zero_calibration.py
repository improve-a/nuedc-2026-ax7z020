#!/usr/bin/env python3
"""Acquire the five H3 zero-offset samples over UART with DG4162 kept OFF."""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import importlib.util
import json
import math
import re
import statistics
import time
from pathlib import Path


ZERO_RE = re.compile(
    r"G_CAL_ZERO offset_code=([^\s]+) samples=(\d+) capture_id=(\d+) "
    r"frame_id=(\d+) config_version=(\d+) elapsed_ms=([^\s]+)"
)
ERROR_TOKENS = ("G_CAL_ZERO_FAIL", "G_CAPTURE_FAIL", "G_COMMAND_FAIL command=CAL_ZERO")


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
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--port", default="COM4")
    parser.add_argument("--count", type=int, default=5)
    parser.add_argument("--timeout", type=float, default=3.0)
    args = parser.parse_args()
    if args.count != 5:
        raise SystemExit("H3 requires exactly five zero samples")

    args.output.mkdir(parents=True, exist_ok=False)
    started = dt.datetime.now(dt.timezone.utc)
    rows: list[dict[str, object]] = []
    transcript = ""
    failure = ""
    serial = None
    try:
        WinSerial = load_serial(args.serial_helper.resolve())
        serial = WinSerial(args.port)
        for index in range(args.count):
            command_start = time.monotonic()
            serial.write(b"CAL ZERO\r\n")
            segment = ""
            deadline = command_start + args.timeout
            passed = False
            match = None
            while time.monotonic() < deadline:
                data = serial.read()
                if data:
                    text = data.decode("utf-8", "replace")
                    transcript += text
                    segment += text
                    if any(token in segment for token in ERROR_TOKENS):
                        raise RuntimeError(f"zero sample {index + 1} returned failure token")
                    matches = list(ZERO_RE.finditer(segment))
                    if matches:
                        match = matches[-1]
                    if "G_COMMAND_PASS command=CAL_ZERO" in segment:
                        passed = True
                        break
                time.sleep(0.01)
            if match is None or not passed:
                raise TimeoutError(f"zero sample {index + 1} incomplete")
            offset = float(match.group(1))
            elapsed = float(match.group(6))
            if not math.isfinite(offset) or not math.isfinite(elapsed):
                raise RuntimeError(f"zero sample {index + 1} contains invalid numeric value")
            rows.append({
                "sample_index": index + 1,
                "offset_code": offset,
                "samples": int(match.group(2)),
                "capture_id": int(match.group(3)),
                "frame_id": int(match.group(4)),
                "config_version": int(match.group(5)),
                "elapsed_ms": elapsed,
                "host_response_ms": (time.monotonic() - command_start) * 1000.0,
            })
            if index + 1 < args.count:
                time.sleep(0.2)
    except Exception as exc:
        failure = f"{type(exc).__name__}: {exc}"
    finally:
        if serial is not None:
            serial.close()

    offsets = [float(row["offset_code"]) for row in rows]
    mean = statistics.mean(offsets) if offsets else None
    stddev = statistics.stdev(offsets) if len(offsets) > 1 else None
    median = statistics.median(offsets) if offsets else None
    deviations = [abs(value - median) for value in offsets] if median is not None else []
    mad = statistics.median(deviations) if deviations else None
    outlier_indices: list[int] = []
    if mad is not None and mad > 0.0 and median is not None:
        outlier_indices = [
            index + 1 for index, value in enumerate(offsets)
            if 0.6745 * abs(value - median) / mad > 3.5
        ]

    gates = {
        "five_samples": len(rows) == 5,
        "fft_sample_count_8192": len(rows) == 5 and all(row["samples"] == 8192 for row in rows),
        "response_under_2s": len(rows) == 5 and all(float(row["elapsed_ms"]) < 2000.0 for row in rows),
        "finite_offsets": len(rows) == 5 and all(math.isfinite(value) for value in offsets),
        "outlier_count_zero": len(outlier_indices) == 0,
        "failure_empty": not failure,
    }
    summary = {
        "started_utc": started.isoformat(),
        "completed_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "mode": "H3_ZERO_ONLY",
        "port": args.port,
        "uart_commands_sent": ["CAL ZERO"] * len(rows),
        "instrument_io_performed": False,
        "dg4162_output": "OFF",
        "rows": rows,
        "statistics": {
            "count": len(offsets),
            "mean_offset_code": mean,
            "sample_stddev_code": stddev,
            "min_offset_code": min(offsets) if offsets else None,
            "max_offset_code": max(offsets) if offsets else None,
            "median_offset_code": median,
            "mad_code": mad,
            "outlier_sample_indices": outlier_indices,
        },
        "error_token_counts": {token: transcript.count(token) for token in ERROR_TOKENS},
        "gates": gates,
        "failure": failure,
        "verdict": "PASS" if all(gates.values()) else "FAIL",
    }
    (args.output / "uart.txt").write_text(transcript, encoding="utf-8", newline="\n")
    (args.output / "zero_summary.json").write_text(
        json.dumps(summary, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n"
    )
    with (args.output / "zero_samples.csv").open("w", encoding="utf-8", newline="") as stream:
        fields = list(rows[0].keys()) if rows else ["sample_index", "offset_code"]
        writer = csv.DictWriter(stream, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)
    print("G_H3_ZERO_PASS" if all(gates.values()) else "G_H3_ZERO_FAIL")
    print(json.dumps(summary, sort_keys=True))
    return 0 if all(gates.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
