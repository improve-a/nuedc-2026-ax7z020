"""Shared deterministic fixed-point rules for the M5-M7 baseline."""

from __future__ import annotations

from dataclasses import dataclass


def limits(width: int) -> tuple[int, int]:
    if width < 2:
        raise ValueError("signed width must be >= 2")
    return -(1 << (width - 1)), (1 << (width - 1)) - 1


def saturate(value: int, width: int) -> tuple[int, bool]:
    lo, hi = limits(width)
    clipped = min(max(int(value), lo), hi)
    return clipped, clipped != value


def round_shift_ties_away(value: int, shift: int) -> int:
    """Arithmetic right shift with nearest/ties-away-from-zero rounding."""
    if shift < 0:
        return int(value) << -shift
    if shift == 0:
        return int(value)
    half = 1 << (shift - 1)
    if value >= 0:
        return (int(value) + half) >> shift
    return -(((-int(value)) + half) >> shift)


def quantize_float(value: float, frac_width: int, width: int) -> tuple[int, bool]:
    scaled = value * (1 << frac_width)
    rounded = int(scaled + 0.5) if scaled >= 0 else -int(-scaled + 0.5)
    return saturate(rounded, width)


def resize(value: int, in_frac: int, out_width: int, out_frac: int) -> tuple[int, bool]:
    shifted = round_shift_ties_away(value, in_frac - out_frac)
    return saturate(shifted, out_width)


def signed_to_bits(value: int, width: int) -> int:
    lo, hi = limits(width)
    if not lo <= value <= hi:
        raise ValueError(f"{value} does not fit signed {width} bits")
    return value & ((1 << width) - 1)


def bits_to_signed(value: int, width: int) -> int:
    value &= (1 << width) - 1
    return value - (1 << width) if value & (1 << (width - 1)) else value


@dataclass(frozen=True)
class QFormat:
    width: int
    frac: int

    @property
    def minimum(self) -> int:
        return limits(self.width)[0]

    @property
    def maximum(self) -> int:
        return limits(self.width)[1]

    def from_float(self, value: float) -> tuple[int, bool]:
        return quantize_float(value, self.frac, self.width)

    def to_float(self, value: int) -> float:
        return float(value) / float(1 << self.frac)


Q1_15 = QFormat(16, 15)
Q1_17 = QFormat(18, 17)

