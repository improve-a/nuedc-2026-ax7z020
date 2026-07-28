"""Floating and bit-accurate phase-accumulator NCO model."""

from __future__ import annotations

import math
from dataclasses import dataclass

from fixed_point import Q1_15, saturate


@dataclass
class NcoState:
    phase: int = 0


def phase_increment(frequency_hz: float, sample_rate_hz: float, phase_width: int = 32) -> int:
    return int(round(frequency_hz * (1 << phase_width) / sample_rate_hz)) & ((1 << phase_width) - 1)


def frequency_from_increment(phase_inc: int, sample_rate_hz: float, phase_width: int = 32) -> float:
    signed = phase_inc - (1 << phase_width) if phase_inc & (1 << (phase_width - 1)) else phase_inc
    return signed * sample_rate_hz / float(1 << phase_width)


def nco_float(count: int, phase_inc: int, phase_offset: int = 0, phase_width: int = 32) -> tuple[list[float], list[float]]:
    mask = (1 << phase_width) - 1
    phase = phase_offset & mask
    cos_out: list[float] = []
    sin_out: list[float] = []
    for _ in range(count):
        angle = 2.0 * math.pi * phase / float(1 << phase_width)
        cos_out.append(math.cos(angle))
        sin_out.append(math.sin(angle))
        phase = (phase + phase_inc) & mask
    return cos_out, sin_out


def _lut_q15(address_width: int = 8) -> list[int]:
    size = 1 << address_width
    result = []
    for index in range(size):
        q, _ = Q1_15.from_float(math.sin(2.0 * math.pi * index / size))
        result.append(q)
    return result


def nco_fixed(
    count: int,
    phase_inc: int,
    phase_offset: int = 0,
    phase_width: int = 32,
    address_width: int = 8,
) -> tuple[list[int], list[int], NcoState]:
    mask = (1 << phase_width) - 1
    phase = phase_offset & mask
    lut = _lut_q15(address_width)
    cos_out: list[int] = []
    sin_out: list[int] = []
    for _ in range(count):
        index = phase >> (phase_width - address_width)
        sin_out.append(lut[index])
        cos_out.append(lut[(index + (1 << (address_width - 2))) & ((1 << address_width) - 1)])
        phase = (phase + phase_inc) & mask
    return cos_out, sin_out, NcoState(phase)


def q15_lut(address_width: int = 8) -> list[int]:
    return [saturate(value, 16)[0] for value in _lut_q15(address_width)]

