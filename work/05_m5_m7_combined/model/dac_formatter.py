"""M7 signed-sample to M3/AN9767 14-bit offset-binary formatter."""

from __future__ import annotations

from dataclasses import dataclass

from fixed_point import round_shift_ties_away, saturate


DAC_MID = 0x2000
DAC_MIN = 0x0000
DAC_MAX = 0x3FFF


@dataclass(frozen=True)
class DacFormatResult:
    code: int
    signed_code: int
    overflow: bool
    safe_active: bool


def format_sample(
    sample: int,
    gain_q15: int = 1 << 15,
    right_shift: int = 0,
    enable: bool = True,
    safe_mode: bool = False,
) -> DacFormatResult:
    if not enable or safe_mode:
        return DacFormatResult(DAC_MID, 0, False, True)
    product = int(sample) * int(gain_q15)
    scaled = round_shift_ties_away(product, 15 + right_shift)
    signed_code, overflow = saturate(scaled, 14)
    return DacFormatResult(signed_code + DAC_MID, signed_code, overflow, False)

