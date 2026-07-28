"""Bit-accurate M4 leaky-mean DC blocker model."""

from __future__ import annotations

from dataclasses import dataclass

from fixed_point import require_signed, round_shift, saturate


@dataclass(frozen=True)
class DcResult:
    data: int
    unsettled: bool
    state_overflow: bool
    output_sat_pos: bool
    output_sat_neg: bool


class DcBlockerModel:
    def __init__(self, fixed_profile: dict[str, object]):
        self.state_w = int(fixed_profile["dc_state_w"])
        self.frac_w = int(fixed_profile["dc_frac_w"])
        self.shift_k = 16
        self.out_w = int(fixed_profile["dc_out_w"])
        self.warmup_samples = int(fixed_profile["dc_warmup_samples"])
        self.clear()

    def clear(self) -> None:
        self.mean = 0
        self.enabled_sample_count = 0

    def process(self, sample: int, enabled: bool = True) -> DcResult:
        require_signed(sample, 16, "canonical sample")
        if not enabled:
            return DcResult(sample, False, False, False, False)

        old_mean = self.mean
        x_fixed = sample << self.frac_w
        error = x_fixed - old_mean
        output_unbounded = round_shift(error, self.frac_w)
        output, sat_pos, sat_neg = saturate(output_unbounded, self.out_w)
        delta = round_shift(error, self.shift_k)
        self.mean, mean_sat_pos, mean_sat_neg = saturate(old_mean + delta, self.state_w)
        unsettled = self.enabled_sample_count < self.warmup_samples
        self.enabled_sample_count += 1
        return DcResult(
            data=output,
            unsettled=unsettled,
            state_overflow=mean_sat_pos or mean_sat_neg,
            output_sat_pos=sat_pos,
            output_sat_neg=sat_neg,
        )
