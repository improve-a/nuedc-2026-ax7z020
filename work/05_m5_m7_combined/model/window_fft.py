"""Rectangular/Hann window and FFT reference paths."""

from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np

from fixed_point import Q1_15, round_shift_ties_away, saturate


RAW_RECTANGULAR = 0
HANN = 1


@dataclass(frozen=True)
class WindowMetadata:
    mode: int
    coherent_gain: float
    rms_gain: float
    coefficient_width: int = 16
    coefficient_frac: int = 15


def coefficients_float(length: int, mode: int) -> np.ndarray:
    if mode == RAW_RECTANGULAR:
        return np.ones(length, dtype=np.float64)
    if mode != HANN:
        raise ValueError("unsupported window")
    if length < 2:
        raise ValueError("Hann length must be >= 2")
    index = np.arange(length, dtype=np.float64)
    return 0.5 * (1.0 - np.cos(2.0 * np.pi * index / (length - 1)))


def coefficients_q15(length: int, mode: int) -> list[int]:
    return [Q1_15.from_float(float(value))[0] for value in coefficients_float(length, mode)]


def metadata(length: int, mode: int) -> WindowMetadata:
    values = coefficients_float(length, mode)
    return WindowMetadata(mode, float(np.mean(values)), float(math.sqrt(np.mean(values * values))))


def apply_float(samples: np.ndarray, mode: int) -> np.ndarray:
    return np.asarray(samples) * coefficients_float(len(samples), mode)


def apply_fixed(samples: list[complex | int], mode: int, output_width: int = 22) -> tuple[list[complex], list[bool]]:
    coeffs = coefficients_q15(len(samples), mode)
    output: list[complex] = []
    flags: list[bool] = []
    for sample, coeff in zip(samples, coeffs):
        i_value = int(complex(sample).real)
        q_value = int(complex(sample).imag)
        i_out, i_ovf = saturate(round_shift_ties_away(i_value * coeff, 15), output_width)
        q_out, q_ovf = saturate(round_shift_ties_away(q_value * coeff, 15), output_width)
        output.append(complex(i_out, q_out))
        flags.append(i_ovf or q_ovf)
    return output, flags


def fft_float(samples: np.ndarray, mode: int = HANN) -> np.ndarray:
    return np.fft.fft(apply_float(np.asarray(samples), mode))


def fft_fixed(samples: list[complex | int], mode: int = HANN) -> tuple[np.ndarray, list[bool]]:
    windowed, flags = apply_fixed(samples, mode)
    return np.fft.fft(np.asarray(windowed, dtype=np.complex128)), flags


def magnitude_squared(spectrum: np.ndarray) -> np.ndarray:
    values = np.asarray(spectrum)
    return values.real * values.real + values.imag * values.imag

