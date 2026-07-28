"""Sample-accurate and cycle-aware M4 pipeline reference models."""

from __future__ import annotations

from dataclasses import dataclass, replace
from enum import IntEnum

from dc_model import DcBlockerModel
from fir_model import FirModel
from fixed_point import require_signed, saturating_increment


class Mode(IntEnum):
    RAW = 0
    DC_ONLY = 1
    FIR_ONLY = 2
    DC_FIR = 3


@dataclass(frozen=True)
class InputSample:
    data: int
    sample_index: int
    source_id: int
    m3_config_version: int


@dataclass(frozen=True)
class OutputSample:
    data: int
    sample_index: int
    source_id: int
    m3_config_version: int
    m4_config_version: int
    dc_unsettled: bool
    fir_unsettled: bool
    m4_unsettled: bool
    dc_state_overflow: bool
    output_sat_pos: bool
    output_sat_neg: bool


@dataclass(frozen=True)
class CycleResult:
    cycle: int
    in_ready: bool
    in_fire: bool
    out_valid: bool
    out_fire: bool
    out_sample: OutputSample | None
    m4_idle: bool
    inflight: int


class SamplePipelineModel:
    def __init__(self, build_profile: dict[str, object], mode: Mode = Mode.RAW):
        self.build = build_profile
        self.fixed = build_profile["fixed_point"]
        coefficients = build_profile["algorithm_profiles"]["quantized_coefficients"]["coefficients_int"]
        self.dc = DcBlockerModel(self.fixed)
        self.fir = FirModel(coefficients, self.fixed)
        self.mode = Mode(mode)
        self.m4_config_version = 0

    def clear_algorithm_state(self) -> None:
        self.dc.clear()
        self.fir.clear()

    def commit_mode(self, mode: Mode) -> bool:
        mode = Mode(mode)
        changed = mode != self.mode
        if changed:
            self.mode = mode
            self.m4_config_version = (self.m4_config_version + 1) & 0xFFFFFFFF
            self.clear_algorithm_state()
        return changed

    def process(self, sample: InputSample) -> OutputSample:
        require_signed(sample.data, 16, "canonical sample")
        dc_enabled = self.mode in (Mode.DC_ONLY, Mode.DC_FIR)
        fir_enabled = self.mode in (Mode.FIR_ONLY, Mode.DC_FIR)
        dc_result = self.dc.process(sample.data, dc_enabled)
        fir_result = self.fir.process(dc_result.data, fir_enabled)
        return OutputSample(
            data=fir_result.data,
            sample_index=sample.sample_index & 0xFFFFFFFFFFFFFFFF,
            source_id=sample.source_id & 0x3,
            m3_config_version=sample.m3_config_version & 0xFFFFFFFF,
            m4_config_version=self.m4_config_version,
            dc_unsettled=dc_result.unsettled,
            fir_unsettled=fir_result.unsettled,
            m4_unsettled=dc_result.unsettled or fir_result.unsettled,
            dc_state_overflow=dc_result.state_overflow,
            output_sat_pos=dc_result.output_sat_pos or fir_result.output_sat_pos,
            output_sat_neg=dc_result.output_sat_neg or fir_result.output_sat_neg,
        )


class CyclePipelineModel:
    """Cycle model of the frozen common-latency, finite-capacity stream."""

    def __init__(self, build_profile: dict[str, object], mode: Mode = Mode.RAW, upstream_pausable: bool | None = None):
        self.build = build_profile
        self.nominal_latency = int(build_profile["latency_plan"]["m4_nominal_latency_cycles"])
        self.capacity = int(build_profile["backpressure"]["fir_inflight_capacity"])
        if upstream_pausable is None:
            upstream_pausable = bool(build_profile["platform"]["upstream_pausable"])
        self.upstream_pausable = upstream_pausable
        self.sample_model = SamplePipelineModel(build_profile, mode)
        self.reset()

    def reset(self) -> None:
        mode = self.sample_model.mode
        self.sample_model = SamplePipelineModel(self.build, mode)
        self.queue: list[tuple[int, OutputSample]] = []
        self.cycle = 0
        self.input_overflow_count = 0
        self.input_drop_count = 0
        self.input_stall_cycles = 0
        self.output_sample_count = 0
        self.output_sat_pos_count = 0
        self.output_sat_neg_count = 0
        self.commit_reject_count = 0
        self.realtime_violation_sticky = False

    @property
    def output(self) -> OutputSample | None:
        if self.queue and self.queue[0][0] <= self.cycle:
            return self.queue[0][1]
        return None

    def _idle(self, input_stream_stopped: bool) -> bool:
        return input_stream_stopped and not self.queue

    def tick(
        self,
        in_valid: bool = False,
        in_sample: InputSample | None = None,
        out_ready: bool = True,
        *,
        input_stream_stopped: bool = False,
        commit_mode: Mode | None = None,
        algorithm_state_clear: bool = False,
        status_clear: bool = False,
        reset: bool = False,
    ) -> CycleResult:
        if reset:
            self.reset()
            return CycleResult(self.cycle, True, False, False, False, None, input_stream_stopped, 0)

        # Status clear precedes new events, so same-cycle events remain visible.
        if status_clear:
            self.input_overflow_count = 0
            self.input_drop_count = 0
            self.input_stall_cycles = 0
            self.output_sample_count = 0
            self.output_sat_pos_count = 0
            self.output_sat_neg_count = 0
            self.commit_reject_count = 0
            self.realtime_violation_sticky = False

        idle_before = self._idle(input_stream_stopped)
        if commit_mode is not None:
            if idle_before:
                self.sample_model.commit_mode(commit_mode)
            else:
                self.commit_reject_count = saturating_increment(self.commit_reject_count, 32)
        if algorithm_state_clear:
            if idle_before:
                self.sample_model.clear_algorithm_state()
                self.queue.clear()
            else:
                self.commit_reject_count = saturating_increment(self.commit_reject_count, 32)

        out_sample = self.output
        out_valid = out_sample is not None
        out_fire = bool(out_valid and out_ready)
        if out_fire:
            assert out_sample is not None
            self.queue.pop(0)
            self.output_sample_count = saturating_increment(self.output_sample_count, 32)
            if out_sample.output_sat_pos:
                self.output_sat_pos_count = saturating_increment(self.output_sat_pos_count, 32)
            if out_sample.output_sat_neg:
                self.output_sat_neg_count = saturating_increment(self.output_sat_neg_count, 32)

        # A simultaneous output fire frees one slot for a new input.
        in_ready = len(self.queue) < self.capacity
        in_fire = bool(in_valid and in_ready)
        if in_valid and in_sample is None:
            raise ValueError("in_sample is required while in_valid")
        if in_fire:
            assert in_sample is not None
            modeled = self.sample_model.process(in_sample)
            self.queue.append((self.cycle + self.nominal_latency, modeled))
        elif in_valid:
            self.input_stall_cycles = saturating_increment(self.input_stall_cycles, 32)
            if not self.upstream_pausable:
                self.input_overflow_count = saturating_increment(self.input_overflow_count, 32)
                self.input_drop_count = saturating_increment(self.input_drop_count, 32)
                self.realtime_violation_sticky = True

        result = CycleResult(
            cycle=self.cycle,
            in_ready=in_ready,
            in_fire=in_fire,
            out_valid=out_valid,
            out_fire=out_fire,
            out_sample=out_sample,
            m4_idle=self._idle(input_stream_stopped),
            inflight=len(self.queue),
        )
        self.cycle += 1
        return result
