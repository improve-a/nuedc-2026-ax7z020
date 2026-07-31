"""Finite decimation profiles shared by the model and RTL."""

from __future__ import annotations

import math
from dataclasses import dataclass

from fixed_point import Q1_17, round_shift_ties_away, saturate


@dataclass(frozen=True)
class DecimationProfile:
    profile_id: int
    name: str
    ratio: int
    taps: int
    passband_hz: float
    stopband_hz: float
    warmup_input_samples: int


PROFILE_BYPASS = DecimationProfile(0, "BYPASS_R1", 1, 1, 20_000_000.0, 25_000_000.0, 0)
PROFILE_DECIM4 = DecimationProfile(1, "FIR31_R4", 4, 31, 2_000_000.0, 6_250_000.0, 31)


def design_decim4_coefficients(sample_rate_hz: float = 50_000_000.0) -> list[float]:
    taps = PROFILE_DECIM4.taps
    cutoff_hz = 3_750_000.0
    normalized = cutoff_hz / sample_rate_hz
    middle = (taps - 1) / 2.0
    coeffs = []
    for index in range(taps):
        delta = index - middle
        sinc = 2.0 * normalized if delta == 0 else math.sin(2.0 * math.pi * normalized * delta) / (math.pi * delta)
        window = 0.5 - 0.5 * math.cos(2.0 * math.pi * index / (taps - 1))
        coeffs.append(sinc * window)
    scale = sum(coeffs)
    return [value / scale for value in coeffs]


def quantized_coefficients() -> list[int]:
    values = [Q1_17.from_float(value)[0] for value in design_decim4_coefficients()]
    # Force exact unity DC gain in Q1.17 without breaking symmetry.
    values[len(values) // 2] += (1 << 17) - sum(values)
    return values


def decimate_float(samples: list[complex], profile: DecimationProfile = PROFILE_DECIM4) -> list[complex]:
    if profile.ratio == 1:
        return list(samples)
    coeffs = design_decim4_coefficients()
    delay = [0j] * len(coeffs)
    outputs: list[complex] = []
    phase = 0
    for sample in samples:
        delay = [complex(sample)] + delay[:-1]
        if phase == profile.ratio - 1:
            outputs.append(sum(c * x for c, x in zip(coeffs, delay)))
        phase = (phase + 1) % profile.ratio
    return outputs


def decimate_fixed(
    i_samples: list[int],
    q_samples: list[int],
    profile: DecimationProfile = PROFILE_DECIM4,
    output_width: int = 22,
) -> tuple[list[int], list[int], list[bool]]:
    if len(i_samples) != len(q_samples):
        raise ValueError("I/Q lengths differ")
    if profile.ratio == 1:
        i_values, q_values, flags = [], [], []
        for i_value, q_value in zip(i_samples, q_samples):
            i_sat, i_ovf = saturate(i_value, output_width)
            q_sat, q_ovf = saturate(q_value, output_width)
            i_values.append(i_sat)
            q_values.append(q_sat)
            flags.append(i_ovf or q_ovf)
        return i_values, q_values, flags
    coeffs = quantized_coefficients()
    i_delay = [0] * len(coeffs)
    q_delay = [0] * len(coeffs)
    i_out: list[int] = []
    q_out: list[int] = []
    flags: list[bool] = []
    phase = 0
    for i_sample, q_sample in zip(i_samples, q_samples):
        i_delay = [int(i_sample)] + i_delay[:-1]
        q_delay = [int(q_sample)] + q_delay[:-1]
        if phase == profile.ratio - 1:
            i_value, i_ovf = saturate(round_shift_ties_away(sum(c * x for c, x in zip(coeffs, i_delay)), 17), output_width)
            q_value, q_ovf = saturate(round_shift_ties_away(sum(c * x for c, x in zip(coeffs, q_delay)), 17), output_width)
            i_out.append(i_value)
            q_out.append(q_value)
            flags.append(i_ovf or q_ovf)
        phase = (phase + 1) % profile.ratio
    return i_out, q_out, flags

