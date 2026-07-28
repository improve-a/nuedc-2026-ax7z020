"""Same-frame Fourier-series harmonic and THD estimator."""

from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np

from window_fft import HANN, coefficients_float


@dataclass(frozen=True)
class HarmonicResult:
    amplitudes_peak: tuple[float | None, ...]
    phases_rad: tuple[float | None, ...]
    valid: tuple[bool, ...]
    thd: float | None


def estimate_harmonics(
    samples: np.ndarray,
    sample_rate_hz: float,
    fundamental_hz: float,
    harmonic_count: int = 5,
    window_mode: int = HANN,
) -> HarmonicResult:
    values = np.asarray(samples, dtype=np.float64)
    window = coefficients_float(len(values), window_mode)
    index = np.arange(len(values), dtype=np.float64)
    amplitudes: list[float | None] = []
    phases: list[float | None] = []
    valid: list[bool] = []
    for harmonic in range(1, harmonic_count + 1):
        frequency = harmonic * fundamental_hz
        is_valid = frequency < sample_rate_hz / 2.0
        valid.append(is_valid)
        if not is_valid:
            amplitudes.append(None)
            phases.append(None)
            continue
        coefficient = np.sum(values * window * np.exp(-2j * np.pi * frequency * index / sample_rate_hz))
        amplitudes.append(2.0 * abs(coefficient) / float(np.sum(window)))
        phases.append(float(np.angle(coefficient)))
    if not amplitudes or amplitudes[0] in (None, 0.0):
        thd = None
    else:
        harmonic_power = sum(float(value) ** 2 for value in amplitudes[1:] if value is not None)
        thd = math.sqrt(harmonic_power) / float(amplitudes[0])
    return HarmonicResult(tuple(amplitudes), tuple(phases), tuple(valid), thd)

