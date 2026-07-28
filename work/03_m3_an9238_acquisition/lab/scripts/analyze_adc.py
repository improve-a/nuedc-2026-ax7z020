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


def sine_least_squares_frequency(
    signal: np.ndarray,
    sample_rate_hz: float,
    initial_frequency_hz: float,
    fft_bin_hz: float,
) -> float:
    """Refine frequency by minimizing a sinusoidal least-squares residual.

    The FFT result only selects the local main lobe.  Frequency is then fitted
    independently in the time domain using sine, cosine and DC basis vectors.
    This remains reliable for low-amplitude captures where raw zero crossings
    are dominated by quantization and broadband noise.
    """

    values = signal.astype(np.float64)
    sample_index = np.arange(len(values), dtype=np.float64)
    nyquist_hz = sample_rate_hz / 2.0
    lower_hz = max(1.0, initial_frequency_hz - 1.5 * fft_bin_hz)
    upper_hz = min(nyquist_hz - 1.0, initial_frequency_hz + 1.5 * fft_bin_hz)
    if not lower_hz < upper_hz:
        return math.nan

    def residual(frequency_hz: float) -> float:
        phase = 2.0 * np.pi * frequency_hz * sample_index / sample_rate_hz
        design = np.column_stack((np.sin(phase), np.cos(phase), np.ones(len(values))))
        coefficients = np.linalg.lstsq(design, values, rcond=None)[0]
        error = values - design @ coefficients
        return float(error @ error)

    best_hz = initial_frequency_hz
    for point_count in (33, 17, 17):
        candidates = np.linspace(lower_hz, upper_hz, point_count)
        scores = np.asarray([residual(float(item)) for item in candidates])
        best_index = int(np.argmin(scores))
        best_hz = float(candidates[best_index])
        step_hz = float(candidates[1] - candidates[0])
        lower_hz = max(1.0, best_hz - step_hz)
        upper_hz = min(nyquist_hz - 1.0, best_hz + step_hz)
    return best_hz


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
    time_frequency_hz = sine_least_squares_frequency(values, sample_rate_hz, fft_frequency_hz, bin_hz)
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
        "time_frequency_method": "SINE_LEAST_SQUARES",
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
