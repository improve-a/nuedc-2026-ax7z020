"""Finite-width helpers shared by the M4 bit-accurate models."""

from __future__ import annotations


def signed_limits(width: int) -> tuple[int, int]:
    if width < 1:
        raise ValueError("width must be positive")
    return -(1 << (width - 1)), (1 << (width - 1)) - 1


def to_signed(value: int, width: int) -> int:
    """Interpret the low *width* bits of value as two's complement."""
    mask = (1 << width) - 1
    value &= mask
    sign = 1 << (width - 1)
    return value - (1 << width) if value & sign else value


def require_signed(value: int, width: int, name: str = "value") -> int:
    minimum, maximum = signed_limits(width)
    if not minimum <= value <= maximum:
        raise ValueError(f"{name}={value} is outside signed {width}-bit range")
    return value


def round_shift(value: int, shift: int) -> int:
    """Arithmetic right shift, nearest with exact ties away from zero."""
    if shift < 0:
        return value << -shift
    if shift == 0:
        return value
    half = 1 << (shift - 1)
    if value >= 0:
        return (value + half) >> shift
    # This form maps directly to a W+1-bit RTL implementation and never
    # negates a potentially minimum-negative finite-width operand.
    return (value + half - 1) >> shift


def saturate(value: int, width: int) -> tuple[int, bool, bool]:
    """Return saturated value, positive-overflow event, negative-overflow event."""
    minimum, maximum = signed_limits(width)
    if value > maximum:
        return maximum, True, False
    if value < minimum:
        return minimum, False, True
    return value, False, False


def saturating_increment(value: int, width: int, amount: int = 1) -> int:
    if amount < 0:
        raise ValueError("counter increment cannot be negative")
    maximum = (1 << width) - 1
    return min(maximum, value + amount)
