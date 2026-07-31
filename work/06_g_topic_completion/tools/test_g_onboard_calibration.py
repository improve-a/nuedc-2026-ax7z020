#!/usr/bin/env python3
"""Focused consistency test for the embedded DGSET-700AE106 calibration."""
from __future__ import annotations

import argparse
import csv
import json
import math
import re
import zlib
from pathlib import Path


def parse_kv(line: str) -> dict[str, str]:
    return dict(re.findall(r"([A-Za-z0-9_]+)=([^\s]+)", line))


def gain_at(frequencies: list[float], corrections: list[float], frequency: float) -> float:
    if frequency <= frequencies[0]:
        return corrections[0]
    for index in range(1, len(frequencies)):
        if frequency <= frequencies[index]:
            alpha = (frequency - frequencies[index - 1]) / (frequencies[index] - frequencies[index - 1])
            return corrections[index - 1] + alpha * (corrections[index] - corrections[index - 1])
    return corrections[-1]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--calibration", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    args = parser.parse_args()

    calibration = json.loads(args.calibration.read_text(encoding="utf-8"))
    source = args.source.read_text(encoding="utf-8")
    expected_crc = calibration["crc32"].upper()
    payload = {key: value for key, value in calibration.items() if key != "crc32"}
    encoded = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    actual_crc = f"{zlib.crc32(encoded) & 0xFFFFFFFF:08X}"
    assert actual_crc == expected_crc == "AB6EB214"
    assert calibration["calibration_version"] == "DGSET-700AE106"
    assert "G_CALIBRATION_EXPECTED_CRC32" in source
    assert "G_CALIBRATION_EXPECTED_VERSION" in source
    assert "1.1912841691" in source and "11.2525146482" in source

    frequencies = [float(value) for value in calibration["frequency_hz"]]
    corrections = [float(value) for value in calibration["gain_correction"]]
    assert frequencies == sorted(set(frequencies)) and len(frequencies) == 8
    assert gain_at(frequencies, corrections, 1.0) == corrections[0]
    assert gain_at(frequencies, corrections, 600_000.0) == corrections[-1]
    assert all(math.isfinite(value) and value > 0.0 for value in corrections)

    attempts = list(csv.DictReader((args.evidence / "case_attempts.csv").open(newline="", encoding="utf-8-sig")))
    attempt = next(row for row in attempts if row["case_id"] == "R2_001" and row["attempt"] == "1")
    capture_id = int(attempt["capture_id"])
    components = []
    for line in (args.evidence / "uart.log").read_text(encoding="utf-8", errors="replace").splitlines():
        marker = line.find("G_COMPONENT ")
        if marker < 0:
            continue
        item = parse_kv(line[marker:])
        if int(item["capture_id"]) == capture_id:
            frequency = float(item["frequency_hz"])
            components.append({
                "peak_mv": float(item["peak"]) * calibration["mv_per_code"] *
                           gain_at(frequencies, corrections, frequency),
                "harmonic": int(item["h"]),
                "phase_rad": float(item["phase_rad"]),
            })
    assert len(components) == 3
    urms_mv = math.sqrt(sum(item["peak_mv"] ** 2 / 2.0 for item in components))
    samples = []
    for index in range(4096):
        phase = 2.0 * math.pi * index / 4096.0
        samples.append(sum(item["peak_mv"] * math.sin(item["harmonic"] * phase + item["phase_rad"])
                           for item in components))
    upp_mv = max(samples) - min(samples)
    row_upp = float(attempt["upp_measured_mv"])
    row_urms = float(attempt["urms_measured_mv"])
    assert abs(upp_mv - row_upp) < 0.01
    assert abs(urms_mv - row_urms) < 0.01

    print(json.dumps({
        "status": "PASS", "calibration_version": calibration["calibration_version"],
        "crc32": actual_crc, "r2_001_upp_mv": upp_mv, "r2_001_urms_mv": urms_mv,
        "interpolation_low": corrections[0], "interpolation_high": corrections[-1],
    }, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
