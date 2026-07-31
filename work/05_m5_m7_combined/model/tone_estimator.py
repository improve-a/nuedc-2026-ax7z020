"""FFT coarse estimate, three-bin refinement, and same-frame correlation."""

from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np

from window_fft import HANN, coefficients_float, fft_float, magnitude_squared


@dataclass(frozen=True)
class PeakResult:
    k_peak: int
    left: float
    center: float
    right: float
    peak_at_boundary: bool
    peak_ambiguous: bool


@dataclass(frozen=True)
class ToneResult:
    frequency_hz: float
    amplitude_peak: float
    amplitude_rms: float
    phase_rad: float
    dc: float
    rms_total: float
    delta: float
    interpolation: str


def find_peak(metric: np.ndarray, low_bin: int, high_bin: int, excluded: set[int] | None = None) -> PeakResult:
    excluded = excluded or set()
    candidates = [(float(metric[k]), k) for k in range(low_bin, high_bin + 1) if k not in excluded]
    if not candidates:
        raise ValueError("empty search range")
    candidates.sort(reverse=True)
    center, k_peak = candidates[0]
    second = candidates[1][0] if len(candidates) > 1 else 0.0
    boundary = k_peak == low_bin or k_peak == high_bin or k_peak == 0 or k_peak == len(metric) - 1
    left = float(metric[k_peak - 1]) if k_peak > 0 else 0.0
    right = float(metric[k_peak + 1]) if k_peak + 1 < len(metric) else 0.0
    ambiguous = center <= 0.0 or second >= center * 0.95
    return PeakResult(k_peak, left, center, right, boundary, ambiguous)


def three_point_delta(left: float, center: float, right: float, method: str = "magnitude_squared") -> tuple[float, bool]:
    if method == "linear_amplitude":
        a, b, c = math.sqrt(max(left, 0.0)), math.sqrt(max(center, 0.0)), math.sqrt(max(right, 0.0))
    elif method == "log_amplitude":
        floor = max(center, 1.0) * 1e-15
        a, b, c = math.log(max(math.sqrt(max(left, 0.0)), floor)), math.log(max(math.sqrt(max(center, 0.0)), floor)), math.log(max(math.sqrt(max(right, 0.0)), floor))
    elif method == "magnitude_squared":
        a, b, c = left, center, right
    else:
        raise ValueError("unknown interpolation")
    denominator = a - 2.0 * b + c
    scale = max(abs(a), abs(b), abs(c), 1.0)
    if abs(denominator) < scale * 1e-12:
        return 0.0, False
    delta = 0.5 * (a - c) / denominator
    if not math.isfinite(delta) or abs(delta) > 1.0:
        return max(-1.0, min(1.0, delta if math.isfinite(delta) else 0.0)), False
    return delta, True


def estimate_tone(
    samples: np.ndarray,
    sample_rate_hz: float,
    window_mode: int = HANN,
    interpolation: str = "log_amplitude",
    low_bin: int = 1,
    high_bin: int | None = None,
) -> tuple[ToneResult, PeakResult]:
    real_samples = np.asarray(samples, dtype=np.float64)
    length = len(real_samples)
    high_bin = length // 2 - 1 if high_bin is None else high_bin
    spectrum = fft_float(real_samples, window_mode)
    metric = magnitude_squared(spectrum)
    peak = find_peak(metric, low_bin, high_bin, excluded={0})
    delta, valid = three_point_delta(peak.left, peak.center, peak.right, interpolation)
    if peak.peak_at_boundary or peak.peak_ambiguous or not valid:
        delta = 0.0
    frequency_hz = (peak.k_peak + delta) * sample_rate_hz / length
    window = coefficients_float(length, window_mode)
    index = np.arange(length, dtype=np.float64)
    # Scheme B exact same-frame refinement: maximize the windowed complex
    # correlation near the three-bin estimate. This executes in Python/PS,
    # while PL only needs to retain the same frame_id/capture_id mapping.
    half_bin = 0.5 * sample_rate_hz / length
    lower = max(0.0, frequency_hz - half_bin)
    upper = min(sample_rate_hz / 2.0, frequency_hz + half_bin)

    def correlation_power(frequency: float) -> float:
        value = np.sum(real_samples * window * np.exp(-2j * np.pi * frequency * index / sample_rate_hz))
        return float(value.real * value.real + value.imag * value.imag)

    golden = (math.sqrt(5.0) - 1.0) / 2.0
    left_probe = upper - golden * (upper - lower)
    right_probe = lower + golden * (upper - lower)
    left_power = correlation_power(left_probe)
    right_power = correlation_power(right_probe)
    for _ in range(36):
        if left_power < right_power:
            lower = left_probe
            left_probe = right_probe
            left_power = right_power
            right_probe = lower + golden * (upper - lower)
            right_power = correlation_power(right_probe)
        else:
            upper = right_probe
            right_probe = left_probe
            right_power = left_power
            left_probe = upper - golden * (upper - lower)
            left_power = correlation_power(left_probe)
    frequency_hz = 0.5 * (lower + upper)
    correlation = np.sum(real_samples * window * np.exp(-2j * np.pi * frequency_hz * index / sample_rate_hz))
    amplitude_peak = 2.0 * abs(correlation) / float(np.sum(window))
    dc = float(np.mean(real_samples))
    rms_total = float(np.sqrt(np.mean((real_samples - dc) ** 2)))
    return ToneResult(
        frequency_hz=frequency_hz,
        amplitude_peak=amplitude_peak,
        amplitude_rms=amplitude_peak / math.sqrt(2.0),
        phase_rad=float(np.angle(correlation)),
        dc=dc,
        rms_total=rms_total,
        delta=delta,
        interpolation=interpolation,
    ), peak


def interpolation_comparison(samples: np.ndarray, sample_rate_hz: float) -> dict[str, ToneResult]:
    return {method: estimate_tone(samples, sample_rate_hz, interpolation=method)[0] for method in ("linear_amplitude", "log_amplitude", "magnitude_squared")}
