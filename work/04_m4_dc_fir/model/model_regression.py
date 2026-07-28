"""Deterministic M4-B sample/cycle model regression and evidence runner."""

from __future__ import annotations

import datetime as dt
import json
import math
import random
from pathlib import Path

from dc_model import DcBlockerModel
from fir_model import FirModel, post_scale_quantize
from fixed_point import round_shift, saturate, signed_limits, to_signed
from gen_vectors import generate
from pipeline_model import CyclePipelineModel, InputSample, Mode, SamplePipelineModel


def check(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def rms(values: list[int]) -> float:
    return math.sqrt(sum(value * value for value in values) / len(values))


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    m4 = root / "work/04_m4_dc_fir"
    build = json.loads((m4 / "config/m4_build_profile_v1.json").read_text(encoding="utf-8"))
    fixed = build["fixed_point"]
    coefficients = build["algorithm_profiles"]["quantized_coefficients"]["coefficients_int"]
    tests: list[str] = []

    def passed(name: str) -> None:
        tests.append(name)

    # Finite-width and all exact half-way signs, including minimum-negative operands.
    check([round_shift(v, 1) for v in (1, -1, 3, -3, 2, -2)] == [1, -1, 2, -2, 1, -1], "ties-away rounding")
    check(round_shift(-(1 << 34), 17) == -(1 << 17), "minimum-negative safe shift")
    check(to_signed(0xFFFF, 16) == -1 and signed_limits(18) == (-131072, 131071), "two's complement")
    check(saturate(200000, 18) == (131071, True, False), "positive saturation")
    check(saturate(-200000, 18) == (-131072, False, True), "negative saturation")
    passed("fixed_point_edges_and_rounding_ties")

    # DC reference recurrence and bypass/state semantics.
    dc = DcBlockerModel(fixed)
    first = dc.process(1000, True)
    check(first.data == 1000 and dc.mean == 1000 and first.unsettled, "DC old-mean update order")
    held_mean = dc.mean
    bypass = dc.process(-2048, False)
    check(bypass.data == -2048 and dc.mean == held_mean and not bypass.unsettled, "DC bypass must not advance")
    dc.clear()
    boundary = None
    for index in range(int(fixed["dc_warmup_samples"]) + 1):
        boundary = dc.process(2047, True)
        if index == int(fixed["dc_warmup_samples"]) - 1:
            check(boundary.unsettled, "last DC warmup sample")
    assert boundary is not None
    check(not boundary.unsettled and abs(boundary.data) <= 3, "DC 1000-ppm warmup boundary")
    for _ in range(120000):
        boundary = dc.process(2047, True)
    check(boundary.data == 0, "DC final fixed-point residual")
    passed("dc_zero_signed_dc_step_residual_warmup_bypass")

    # FIR impulse exposes exact integer coefficient order before quantization.
    fir = FirModel(coefficients, fixed)
    impulse_acc = [fir.process(2047 if n == 0 else 0, True).accumulator for n in range(63)]
    check(impulse_acc == [2047 * value for value in coefficients], "Type-I impulse response")
    check(all(coefficients[n] == coefficients[-1 - n] for n in range(63)), "Type-I symmetry")
    fir = FirModel(coefficients, fixed)
    flags = [fir.process(0, True).unsettled for _ in range(63)]
    check(all(flags[:62]) and not flags[62], "FIR warmup boundary")
    check(post_scale_quantize((1 << 16), fixed)[0] == 1, "positive output tie")
    check(post_scale_quantize(-(1 << 16), fixed)[0] == -1, "negative output tie")
    passed("fir_impulse_symmetry_quantizer_and_warmup")

    # Passband/stopband, multitone, noise and full-scale transitions.
    def tone(freq: float) -> list[int]:
        return [int(round(1800 * math.sin(2 * math.pi * freq * n))) for n in range(2048)]

    pass_model = SamplePipelineModel(build, Mode.FIR_ONLY)
    stop_model = SamplePipelineModel(build, Mode.FIR_ONLY)
    pass_out = [pass_model.process(InputSample(x, n, 0, 0)).data for n, x in enumerate(tone(0.05))][256:]
    stop_out = [stop_model.process(InputSample(x, n, 0, 0)).data for n, x in enumerate(tone(0.30))][256:]
    check(rms(pass_out) > 1000 and rms(stop_out) < 2, "pass/stop tone response")
    rng = random.Random(0x4D34)
    stress = [2047, -2048] * 64 + [rng.randint(-2048, 2047) for _ in range(512)]
    for mode in Mode:
        model = SamplePipelineModel(build, mode)
        results = [model.process(InputSample(x, n, n & 3, 0x1234)) for n, x in enumerate(stress)]
        check(all(signed_limits(18)[0] <= item.data <= signed_limits(18)[1] for item in results), f"mode {mode.name} range")
        check([item.sample_index for item in results] == list(range(len(stress))), f"mode {mode.name} identity")
    passed("four_modes_tones_multitone_noise_and_limits")

    # Cycle-level bubbles, finite stall stability, no loss/duplication and drain.
    cycle_model = CyclePipelineModel(build, Mode.DC_FIR, upstream_pausable=True)
    accepted: list[int] = []
    observed: list[int] = []
    stalled_sample = None
    for cycle in range(300):
        valid = cycle < 100 and cycle % 5 != 2
        sample = InputSample((cycle * 37) % 4096 - 2048, cycle, cycle & 3, 9) if valid else None
        ready = not (80 <= cycle < 88)
        result = cycle_model.tick(valid, sample, ready)
        if result.in_fire:
            accepted.append(cycle)
        if result.out_valid and not ready:
            if stalled_sample is None:
                stalled_sample = result.out_sample
            else:
                check(result.out_sample == stalled_sample, "stalled output changed")
        if result.out_fire:
            assert result.out_sample is not None
            observed.append(result.out_sample.sample_index)
        if ready:
            stalled_sample = None
    while cycle_model.queue:
        result = cycle_model.tick(False, None, True, input_stream_stopped=True)
        if result.out_fire:
            assert result.out_sample is not None
            observed.append(result.out_sample.sample_index)
    check(observed == accepted, "bubble/stall drain lost or duplicated samples")
    check(cycle_model.output_sample_count == len(accepted), "output counter")
    passed("valid_bubbles_finite_stall_output_stability_and_pipeline_drain")

    # All modes share the frozen no-stall nominal latency.
    for mode in Mode:
        model = CyclePipelineModel(build, mode, upstream_pausable=True)
        model.tick(True, InputSample(123, 55, 2, 77), True)
        fire_cycle = None
        for _ in range(60):
            result = model.tick(False, None, True, input_stream_stopped=True)
            if result.out_fire:
                fire_cycle = result.cycle
                check(result.out_sample is not None and result.out_sample.sample_index == 55, "sideband preservation")
                break
        check(fire_cycle == int(build["latency_plan"]["m4_nominal_latency_cycles"]), f"{mode.name} latency")
    passed("common_nominal_latency_and_sideband_alignment")

    # Config, reset, clear priority, busy rejection and non-pausable negative case.
    control = CyclePipelineModel(build, Mode.RAW, upstream_pausable=False)
    control.tick(True, InputSample(1, 0, 0, 1), False)
    control.tick(False, None, False, input_stream_stopped=False, commit_mode=Mode.FIR_ONLY)
    check(control.sample_model.mode == Mode.RAW and control.commit_reject_count == 1, "busy commit rejection")
    old_queue = list(control.queue)
    control.tick(False, None, False, status_clear=True)
    check(control.queue == old_queue and control.commit_reject_count == 0, "status clear changed algorithm state")
    control.tick(False, None, True, reset=True)
    check(not control.queue and control.sample_model.m4_config_version == 0, "reset")
    control.tick(False, None, True, input_stream_stopped=True, commit_mode=Mode.FIR_ONLY)
    check(control.sample_model.mode == Mode.FIR_ONLY and control.sample_model.m4_config_version == 1, "idle commit")
    control.tick(False, None, True, input_stream_stopped=True, algorithm_state_clear=True)
    check(not control.queue, "algorithm clear")
    for n in range(control.capacity):
        control.tick(True, InputSample(n, n, 0, 0), False)
    overflow = control.tick(True, InputSample(0, 999, 0, 0), False)
    check(not overflow.in_ready and control.input_overflow_count == 1 and control.input_drop_count == 1, "non-pausable overflow")
    check(control.realtime_violation_sticky, "realtime violation sticky")
    passed("reset_algorithm_status_clear_commit_and_nonpausable_overflow_negative")

    vectors = generate(root)
    vector_path = m4 / "vectors/m4_model_vectors.json"
    vector_path.parent.mkdir(parents=True, exist_ok=True)
    vector_path.write_text(json.dumps(vectors, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    check(len(vectors["cases"]) == 48, "deterministic vector case count")
    passed("deterministic_vector_generation")

    run_id = "m4_model_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    report = {
        "run_id": run_id,
        "status": "M4_MODEL_PASS",
        "tests": tests,
        "test_count": len(tests),
        "vector_case_count": len(vectors["cases"]),
    }
    report_path = m4 / "reports/M4_MODEL_STATUS.json"
    report_path.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    evidence = m4 / "reports/evidence" / f"M4_{run_id}_MODEL_PASS.txt"
    evidence.write_text(
        f"RUN_ID={run_id}\nMODEL_TEST_COUNT={len(tests)}\nMODEL_VECTOR_CASE_COUNT={len(vectors['cases'])}\nM4_MODEL_PASS\n",
        encoding="utf-8",
        newline="\n",
    )
    print(f"M4_MODEL_PASS tests={len(tests)} vector_cases={len(vectors['cases'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
