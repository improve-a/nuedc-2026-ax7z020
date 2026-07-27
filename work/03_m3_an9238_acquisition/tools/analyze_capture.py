#!/usr/bin/env python3
"""Analyze M3 UART SAMPLE records without modifying capture evidence."""

from __future__ import annotations

import argparse
import cmath
import json
import math
import re
from pathlib import Path

SAMPLE_RE = re.compile(r"^SAMPLE,(\d+),([0-9A-Fa-f]{1,4})$")


def expected_alias_hz(tx_hz: float, fs_hz: float) -> float:
    return abs((tx_hz + fs_hz / 2.0) % fs_hz - fs_hz / 2.0)


def read_uart_samples(path: Path) -> list[int]:
    indexed: dict[int, int] = {}
    for raw_line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        match = SAMPLE_RE.match(raw_line.strip())
        if match:
            indexed[int(match.group(1))] = int(match.group(2), 16)
    if not indexed:
        raise ValueError("no SAMPLE,index,hex records found")
    expected = list(range(max(indexed) + 1))
    if sorted(indexed) != expected:
        raise ValueError("sample indices are missing, duplicated, or nonzero-based")
    return [indexed[index] for index in expected]


def raw12_to_centered(value: int) -> int:
    if value & 0xE000:
        raise ValueError(f"invalid RAW container 0x{value:04x}")
    return (value & 0x0FFF) - 2048


def fft(values: list[complex]) -> list[complex]:
    count = len(values)
    if count == 0 or count & (count - 1):
        raise ValueError("FFT length must be a nonzero power of two")
    data = list(values)
    index = 0
    for cursor in range(1, count):
        bit = count >> 1
        while index & bit:
            index ^= bit
            bit >>= 1
        index ^= bit
        if cursor < index:
            data[cursor], data[index] = data[index], data[cursor]
    length = 2
    while length <= count:
        root = cmath.exp(-2j * math.pi / length)
        half = length // 2
        for start in range(0, count, length):
            twiddle = 1.0 + 0.0j
            for offset in range(half):
                even = data[start + offset]
                odd = data[start + offset + half] * twiddle
                data[start + offset] = even + odd
                data[start + offset + half] = even - odd
                twiddle *= root
        length <<= 1
    return data


def analyze(samples: list[int], fs_hz: float, tx_hz: float | None) -> dict[str, float | int | None]:
    centered = [raw12_to_centered(sample) for sample in samples]
    count = len(centered)
    fft_count = 1 << (count.bit_length() - 1)
    if fft_count < 16:
        raise ValueError("at least 16 samples are required")
    signal = centered[:fft_count]
    mean = sum(signal) / fft_count
    windowed = [
        (value - mean) * (0.5 - 0.5 * math.cos(2.0 * math.pi * index / (fft_count - 1)))
        for index, value in enumerate(signal)
    ]
    spectrum = fft([complex(value, 0.0) for value in windowed])
    powers = [abs(value) ** 2 for value in spectrum[: fft_count // 2 + 1]]
    peak_bin = max(range(1, len(powers) - 1), key=powers.__getitem__)
    left, center, right = powers[peak_bin - 1 : peak_bin + 2]
    denominator = left - 2.0 * center + right
    fraction = 0.0 if denominator == 0.0 else 0.5 * (left - right) / denominator
    observed_hz = (peak_bin + fraction) * fs_hz / fft_count
    rms = math.sqrt(sum((value - mean) ** 2 for value in signal) / fft_count)
    predicted = None if tx_hz is None else expected_alias_hz(tx_hz, fs_hz)
    return {
        "samples": count,
        "fft_samples": fft_count,
        "fs_hz": fs_hz,
        "tx_hz": tx_hz,
        "expected_alias_hz": predicted,
        "observed_peak_hz": observed_hz,
        "alias_error_hz": None if predicted is None else observed_hz - predicted,
        "raw_min": min(sample & 0x0FFF for sample in samples),
        "raw_max": max(sample & 0x0FFF for sample in samples),
        "centered_mean": mean,
        "centered_rms": rms,
        "low_clip_count": sum((sample & 0x0FFF) == 0 for sample in samples),
        "high_clip_count": sum((sample & 0x0FFF) == 0x0FFF for sample in samples),
    }


def self_test() -> None:
    fs_hz = 50_000_000.0
    tx_hz = 62_500_000.0
    alias_hz = expected_alias_hz(tx_hz, fs_hz)
    count = 4096
    samples = [
        int(round(2048 + 900 * math.sin(2.0 * math.pi * alias_hz * index / fs_hz))) & 0x0FFF
        for index in range(count)
    ]
    result = analyze(samples, fs_hz, tx_hz)
    bin_hz = fs_hz / count
    if abs(float(result["alias_error_hz"])) > 1.5 * bin_hz:
        raise AssertionError(result)
    print("M3_CAPTURE_ANALYZER_SELFTEST_PASS")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("capture", nargs="?", type=Path, help="UART log containing SAMPLE records")
    parser.add_argument("--fs-hz", type=float, default=50_000_000.0)
    parser.add_argument("--tx-hz", type=float)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return 0
    if args.capture is None:
        parser.error("capture is required unless --self-test is used")
    print(json.dumps(analyze(read_uart_samples(args.capture), args.fs_hz, args.tx_hz), indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
