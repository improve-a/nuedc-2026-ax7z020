"""Real-input DDC models with the frozen I=x*cos, Q=-x*sin convention."""

from __future__ import annotations

from fixed_point import round_shift_ties_away, saturate
from nco import nco_fixed, nco_float


def mix_float(samples: list[float], phase_inc: int, phase_offset: int = 0) -> tuple[list[float], list[float]]:
    cos_v, sin_v = nco_float(len(samples), phase_inc, phase_offset)
    return [x * c for x, c in zip(samples, cos_v)], [-x * s for x, s in zip(samples, sin_v)]


def mix_fixed(
    samples: list[int],
    phase_inc: int,
    phase_offset: int = 0,
    output_width: int = 20,
) -> tuple[list[int], list[int], list[bool]]:
    cos_q, sin_q, _ = nco_fixed(len(samples), phase_inc, phase_offset)
    i_out: list[int] = []
    q_out: list[int] = []
    overflow: list[bool] = []
    for sample, cos_value, sin_value in zip(samples, cos_q, sin_q):
        i_value, i_ovf = saturate(round_shift_ties_away(sample * cos_value, 15), output_width)
        q_value, q_ovf = saturate(round_shift_ties_away(-(sample * sin_value), 15), output_width)
        i_out.append(i_value)
        q_out.append(q_value)
        overflow.append(i_ovf or q_ovf)
    return i_out, q_out, overflow

