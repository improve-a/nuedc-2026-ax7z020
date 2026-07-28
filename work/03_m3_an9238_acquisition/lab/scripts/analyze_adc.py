#!/usr/bin/env python3
"""Numerical analysis for M3-LAB 12-bit ADC captures."""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np


def fold_frequency(frequency_hz: float, sample_rate_hz: float) -> float:
    return abs((frequency_hz + sample_rate_hz / 2.0) % sample_rate_hz - sample_rate_hz / 2.0)


def parabolic_peak(magnitude: np.ndarray, peak_bin: int) -> float:
    if peak_bin <= 0 or peak_bin >= len(magnitude) - 1:
        return float(peak_bin)
    values = np.log(np.maximum(magnitude[peak_bin - 1 : peak_bin + 2], 1e-300))
    denominator = values[0] - 2.0 * values[1] + values[2]
    delta = 0.0 if denominator == 0.0 else 0.5 * (values[0] - values[2]) / denominator
    return float(peak_bin + np.clip(delta, -0.5, 0.5))


def rising_zero_cross_frequency(signal: np.ndarray, sample_rate_hz: float) -> float:
    centered = signal.astype(np.float64) - float(np.mean(signal))
    crossings: list[float] = []
    for index in np.flatnonzero((centered[:-1] <= 0.0) & (centered[1:] > 0.0)):
        left = float(centered[index])
        right = float(centered[index + 1])
        denominator = right - left
        fraction = 0.0 if denominator == 0.0 else -left / denominator
        crossings.append(float(index) + fraction)
    if len(crossings) < 3:
        return math.nan
    intervals = np.diff(np.asarray(crossings, dtype=np.float64))
    median_interval = float(np.median(intervals))
    good = intervals[(intervals > 0.5 * median_interval) & (intervals < 1.5 * median_interval)]
    if len(good) < 2:
        return math.nan
    return float(sample_rate_hz / np.mean(good))


def local_magnitude(magnitude: np.ndarray, frequency_hz: float, bin_hz: float) -> float:
    index = int(round(frequency_hz / bin_hz))
    lo = max(1, index - 1)
    hi = min(len(magnitude), index + 2)
    return float(np.max(magnitude[lo:hi])) if lo < hi else 0.0


def analyze_samples(samples: np.ndarray, sample_rate_hz: float, set_frequency_hz: float) -> dict[str, float | int]:
    raw = np.asarray(samples, dtype=np.uint16)
    if raw.ndim != 1 or len(raw) < 16:
        raise ValueError("capture must be a one-dimensional array with at least 16 samples")
    if np.any(raw > 0x0FFF):
        raise ValueError("RAW capture contains values outside the 12-bit ADC container")

    values = raw.astype(np.float64)
    mean = float(np.mean(values))
    ac = values - mean
    count = len(values)
    window = np.hanning(count)
    spectrum = np.fft.rfft(ac * window)
    magnitude = np.abs(spectrum)
    magnitude[0] = 0.0
    peak_bin = int(np.argmax(magnitude[1:-1]) + 1)
    peak_position = parabolic_peak(magnitude, peak_bin)
    bin_hz = float(sample_rate_hz / count)
    fft_frequency_hz = float(peak_position * bin_hz)
    time_frequency_hz = rising_zero_cross_frequency(values, sample_rate_hz)
    expected_hz = fold_frequency(set_frequency_hz, sample_rate_hz)
    fundamental = max(float(magnitude[peak_bin]), 1e-300)
    h2_hz = fold_frequency(2.0 * set_frequency_hz, sample_rate_hz)
    h3_hz = fold_frequency(3.0 * set_frequency_hz, sample_rate_hz)
    h2 = local_magnitude(magnitude, h2_hz, bin_hz)
    h3 = local_magnitude(magnitude, h3_hz, bin_hz)

    fft_error_hz = abs(fft_frequency_hz - expected_hz)
    time_error_hz = abs(time_frequency_hz - expected_hz) if math.isfinite(time_frequency_hz) else math.inf
    return {
        "sample_count": int(count),
        "sample_rate_hz": float(sample_rate_hz),
        "fft_bin_hz": bin_hz,
        "set_frequency_hz": float(set_frequency_hz),
        "expected_alias_hz": expected_hz,
        "minimum": int(np.min(raw)),
        "maximum": int(np.max(raw)),
        "mean": mean,
        "peak_to_peak": int(np.max(raw) - np.min(raw)),
        "rms_ac": float(np.sqrt(np.mean(ac * ac))),
        "standard_deviation": float(np.std(values)),
        "dc_offset_from_midscale": mean - 2048.0,
        "endpoint_zero_count": int(np.count_nonzero(raw == 0)),
        "endpoint_fullscale_count": int(np.count_nonzero(raw == 4095)),
        "fft_peak_bin": peak_bin,
        "fft_peak_interpolated_bin": peak_position,
        "fft_frequency_hz": fft_frequency_hz,
        "fft_error_hz": fft_error_hz,
        "fft_relative_error": fft_error_hz / expected_hz,
        "time_frequency_hz": time_frequency_hz,
        "time_error_hz": time_error_hz,
        "time_relative_error": time_error_hz / expected_hz,
        "second_harmonic_relative_db": 20.0 * math.log10(max(h2, 1e-300) / fundamental),
        "third_harmonic_relative_db": 20.0 * math.log10(max(h3, 1e-300) / fundamental),
    }


def self_test() -> None:
    sample_rate_hz = 50_000_000.0
    count = 8192
    for frequency_hz in (100_000.0, 1_000_000.0, 5_000_000.0, 10_000_000.0, 15_000_000.0, 18_000_000.0):
        index = np.arange(count, dtype=np.float64)
        samples = np.rint(2048.0 + 700.0 * np.sin(2.0 * np.pi * frequency_hz * index / sample_rate_hz)).astype(np.uint16)
        result = analyze_samples(samples, sample_rate_hz, frequency_hz)
        fft_limit = max(2.0 * sample_rate_hz / count, 0.005 * frequency_hz)
        if result["fft_error_hz"] > fft_limit or result["time_relative_error"] > 0.01:
            raise AssertionError(result)
    print("M3_LAB_ADC_ANALYZER_SELFTEST_PASS")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("capture", nargs="?", type=Path)
    parser.add_argument("--fs-hz", type=float, default=50_000_000.0)
    parser.add_argument("--set-hz", type=float)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return 0
    if args.capture is None or args.set_hz is None:
        parser.error("capture and --set-hz are required unless --self-test is used")
    samples = np.load(args.capture)
    print(json.dumps(analyze_samples(samples, args.fs_hz, args.set_hz), indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
