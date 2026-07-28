"""Integer-coefficient FIR and M4 post-scale quantizer models."""

from __future__ import annotations

from dataclasses import dataclass

from fixed_point import require_signed, round_shift, saturate


@dataclass(frozen=True)
class FirResult:
    data: int
    accumulator: int
    unsettled: bool
    output_sat_pos: bool
    output_sat_neg: bool


def post_scale_quantize(accumulator: int, fixed_profile: dict[str, object]) -> tuple[int, bool, bool]:
    require_signed(accumulator, int(fixed_profile["acc_w"]), "FIR accumulator")
    total_shift = int(fixed_profile["coef_frac_w"]) + int(fixed_profile["fir_output_shift"])
    rounded = round_shift(accumulator, total_shift)
    return saturate(rounded, int(fixed_profile["m4_out_w"]))


class FirModel:
    def __init__(self, coefficients: list[int], fixed_profile: dict[str, object]):
        self.coefficients = [int(value) for value in coefficients]
        if len(self.coefficients) != 63:
            raise ValueError("M4 reference FIR must have 63 taps")
        self.fixed = fixed_profile
        self.acc_w = int(fixed_profile["acc_w"])
        self.clear()

    def clear(self) -> None:
        self.history = [0] * len(self.coefficients)
        self.enabled_sample_count = 0

    def process(self, sample: int, enabled: bool = True) -> FirResult:
        require_signed(sample, int(self.fixed["fir_in_w"]), "FIR input")
        if not enabled:
            return FirResult(sample, sample << int(self.fixed["coef_frac_w"]), False, False, False)

        self.history = [sample, *self.history[:-1]]
        accumulator = sum(coef * datum for coef, datum in zip(self.coefficients, self.history, strict=True))
        require_signed(accumulator, self.acc_w, "full-precision FIR accumulator")
        output, sat_pos, sat_neg = post_scale_quantize(accumulator, self.fixed)
        unsettled = self.enabled_sample_count < len(self.coefficients) - 1
        self.enabled_sample_count += 1
        return FirResult(output, accumulator, unsettled, sat_pos, sat_neg)
