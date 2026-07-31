"""Deterministic floating/fixed M5-M7 golden-model regression."""

from __future__ import annotations

import datetime as dt
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np

from dac_formatter import DAC_MID, format_sample
from ddc import mix_fixed, mix_float
from decimator import PROFILE_BYPASS, PROFILE_DECIM4, decimate_fixed, decimate_float, quantized_coefficients
from fixed_point import bits_to_signed, quantize_float, resize, round_shift_ties_away, saturate, signed_to_bits
from harmonic_estimator import estimate_harmonics
from nco import frequency_from_increment, nco_fixed, nco_float, phase_increment
from tone_estimator import estimate_tone, interpolation_comparison, three_point_delta
from window_fft import HANN, RAW_RECTANGULAR, apply_fixed, coefficients_float, coefficients_q15, fft_fixed, magnitude_squared, metadata


SEED = 0x57A57
FS = 50_000_000.0
FFT_N = 1024


class Regression:
    def __init__(self) -> None:
        self.results: list[dict[str, object]] = []

    def check(self, domain: str, name: str, condition: bool, observed: object, limit: object) -> None:
        self.results.append({"domain": domain, "name": name, "pass": bool(condition), "observed": observed, "limit": limit})
        if not condition:
            raise AssertionError(f"{domain}:{name}: observed={observed!r} limit={limit!r}")


def phase_error(actual: float, expected: float) -> float:
    return abs(math.atan2(math.sin(actual - expected), math.cos(actual - expected)))


def dominant_frequency(values: np.ndarray, sample_rate: float) -> float:
    spectrum = np.fft.fft(np.asarray(values))
    index = int(np.argmax(np.abs(spectrum)))
    signed_index = index if index <= len(values) // 2 else index - len(values)
    return signed_index * sample_rate / len(values)


def run_float(reg: Regression) -> None:
    for label, frequency in (
        ("nco_dc", 0.0), ("nco_low", 10_000.0), ("nco_mid", 6_250_000.0),
        ("nco_near_nyquist", 24_000_000.0), ("nco_negative", -3_125_000.0),
    ):
        inc = phase_increment(frequency, FS)
        observed = frequency_from_increment(inc, FS)
        reg.check("float", label, abs(observed - frequency) <= FS / (1 << 32), observed, FS / (1 << 32))
    cos_v, sin_v = nco_float(1, 0, 1 << 30)
    reg.check("float", "nco_phase_offset", abs(cos_v[0]) < 1e-12 and abs(sin_v[0] - 1.0) < 1e-12, [cos_v[0], sin_v[0]], 1e-12)
    first_inc = phase_increment(1_000_000.0, FS)
    first = nco_float(64, first_inc)[0]
    second_phase = (first_inc * 64) & 0xFFFFFFFF
    second = nco_float(64, phase_increment(2_000_000.0, FS), second_phase)[0]
    expected_last = math.cos(2.0 * math.pi * ((first_inc * 63) & 0xFFFFFFFF) / float(1 << 32))
    expected_second = math.cos(2.0 * math.pi * second_phase / float(1 << 32))
    reg.check("float", "nco_dynamic_phase_inc_continuity", abs(first[-1] - expected_last) < 1e-12 and abs(second[0] - expected_second) < 1e-12, second[0], "continuous quantized phase, new increment")

    index = np.arange(4096)
    for label, offset_hz in (("ddc_equal", 0.0), ("ddc_above", 1_000_000.0), ("ddc_below", -1_000_000.0)):
        nco_hz = 7_000_000.0
        samples = np.cos(2 * np.pi * (nco_hz + offset_hz) * index / FS)
        i_values, q_values = mix_float(samples.tolist(), phase_increment(nco_hz, FS))
        baseband = np.asarray(i_values) + 1j * np.asarray(q_values)
        correlation = np.mean(baseband[256:] * np.exp(-2j * np.pi * offset_hz * index[256:] / FS))
        observed = abs(correlation)
        reg.check("float", label, abs(observed - 0.5) < 0.002, observed, "target signed-difference component magnitude 0.5 +/-0.002")
    two_tone = np.cos(2 * np.pi * 7_000_000 * index / FS) + 0.25 * np.cos(2 * np.pi * 10_000_000 * index / FS)
    i_values, q_values = mix_float(two_tone.tolist(), phase_increment(7_000_000.0, FS))
    reg.check("float", "ddc_two_tone", np.std(i_values) > 0.3 and np.std(q_values) > 0.1, [float(np.std(i_values)), float(np.std(q_values))], "both components retained")
    near_zero_i, near_zero_q = mix_float([1e-12] * 16, phase_increment(1_000_000.0, FS))
    reg.check("float", "ddc_near_zero", max(abs(x) for x in near_zero_i + near_zero_q) <= 1e-12, max(abs(x) for x in near_zero_i + near_zero_q), 1e-12)

    impulse = [1.0 + 0j] + [0j] * 126
    decimated_impulse = decimate_float(impulse)
    reg.check("float", "decimator_impulse_count", len(decimated_impulse) == len(impulse) // 4, len(decimated_impulse), len(impulse) // 4)
    pass_tone = np.exp(2j * np.pi * 1_000_000 * np.arange(4096) / FS)
    stop_tone = np.exp(2j * np.pi * 12_500_000 * np.arange(4096) / FS)
    pass_out = np.asarray(decimate_float(pass_tone.tolist()))[64:]
    stop_out = np.asarray(decimate_float(stop_tone.tolist()))[64:]
    pass_gain = float(np.sqrt(np.mean(np.abs(pass_out) ** 2)))
    stop_gain = float(np.sqrt(np.mean(np.abs(stop_out) ** 2)))
    reg.check("float", "decimator_passband", abs(pass_gain - 1.0) < 0.03, pass_gain, "gain error <3%")
    reg.check("float", "decimator_stopband", stop_gain < 0.01, stop_gain, "gain <0.01")
    reg.check("float", "decimator_bypass", decimate_float([1 + 2j, 3 + 4j], PROFILE_BYPASS) == [1 + 2j, 3 + 4j], "identity", "identity")

    for mode, coherent_target, rms_target, name in (
        (RAW_RECTANGULAR, 1.0, 1.0, "window_rect_gain"),
        (HANN, (FFT_N - 1) / (2 * FFT_N), math.sqrt(3 * (FFT_N - 1) / (8 * FFT_N)), "window_hann_gain"),
    ):
        info = metadata(FFT_N, mode)
        reg.check("float", name, abs(info.coherent_gain - coherent_target) < 1e-12 and abs(info.rms_gain - rms_target) < 1e-12, [info.coherent_gain, info.rms_gain], [coherent_target, rms_target])

    amplitude = 1200.0
    phase = 0.37
    frequency = 6_123_456.0
    samples = amplitude * np.cos(2 * np.pi * frequency * np.arange(FFT_N) / FS + phase) + 73.0
    comparison = interpolation_comparison(samples, FS)
    errors = {key: abs(value.frequency_hz - frequency) for key, value in comparison.items()}
    reg.check("float", "three_interpolators_executed", set(errors) == {"linear_amplitude", "log_amplitude", "magnitude_squared"}, errors, "three methods")
    result, peak = estimate_tone(samples, FS)
    reg.check("float", "tone_refined_frequency", abs(result.frequency_hz - frequency) < 3_000.0, result.frequency_hz - frequency, "<3 kHz")
    reg.check("float", "tone_amplitude", abs(result.amplitude_peak - amplitude) / amplitude < 0.01, result.amplitude_peak, "<1%")
    reg.check("float", "tone_phase", phase_error(result.phase_rad, phase) < 0.02, result.phase_rad, "<0.02 rad")
    reg.check("float", "tone_dc", abs(result.dc - 73.0) < 2.0, result.dc, "<2 codes")
    reg.check("float", "tone_rms", abs(result.rms_total - amplitude / math.sqrt(2)) / amplitude < 0.002, result.rms_total, "<0.2% of peak")
    reg.check("float", "peak_neighbors", peak.left > 0 and peak.center > peak.left and peak.center > peak.right, [peak.left, peak.center, peak.right], "center maximum")
    delta, valid = three_point_delta(1.0, 1.0, 1.0)
    reg.check("float", "interpolation_flat_guard", not valid and delta == 0.0, [delta, valid], "invalid zero delta")

    harmonics = amplitude * np.cos(2 * np.pi * 2_000_000 * np.arange(FFT_N) / FS + 0.2)
    harmonics += 120.0 * np.cos(2 * np.pi * 4_000_000 * np.arange(FFT_N) / FS - 0.1)
    harmonics += 60.0 * np.cos(2 * np.pi * 6_000_000 * np.arange(FFT_N) / FS + 0.5)
    harmonic_result = estimate_harmonics(harmonics, FS, 2_000_000.0)
    expected_thd = math.sqrt(120.0**2 + 60.0**2) / amplitude
    reg.check("float", "harmonic_amplitudes", abs(float(harmonic_result.amplitudes_peak[1]) - 120.0) < 1.0 and abs(float(harmonic_result.amplitudes_peak[2]) - 60.0) < 1.0, harmonic_result.amplitudes_peak, "A2/A3 <1 code")
    reg.check("float", "thd", abs(float(harmonic_result.thd) - expected_thd) < 0.001, harmonic_result.thd, "<0.001 absolute")


def run_fixed(reg: Regression) -> None:
    rounding_cases = [(3, 1, 2), (1, 1, 1), (-3, 1, -2), (-1, 1, -1), (7, 2, 2), (-7, 2, -2)]
    for value, shift, expected in rounding_cases:
        observed = round_shift_ties_away(value, shift)
        reg.check("fixed", f"round_{value}_{shift}", observed == expected, observed, expected)
    for value, width, expected in ((999, 8, 127), (-999, 8, -128), (127, 8, 127), (-128, 8, -128)):
        observed, overflow = saturate(value, width)
        reg.check("fixed", f"saturate_{value}_{width}", observed == expected and overflow == (value != expected), [observed, overflow], expected)
    for value in (-32768, -1, 0, 1, 32767):
        reg.check("fixed", f"signed_roundtrip_{value}", bits_to_signed(signed_to_bits(value, 16), 16) == value, value, value)
    reg.check("fixed", "resize_q", resize(3, 1, 8, 0)[0] == 2 and resize(-3, 1, 8, 0)[0] == -2, [resize(3, 1, 8, 0), resize(-3, 1, 8, 0)], [2, -2])
    reg.check("fixed", "quantize_q15_one", quantize_float(1.0, 15, 16) == (32767, True), quantize_float(1.0, 15, 16), [32767, True])

    for label, frequency in (("nco_q_dc", 0.0), ("nco_q_low", 10_000.0), ("nco_q_mid", 6_250_000.0), ("nco_q_near_nyquist", 24_000_000.0), ("nco_q_negative", -3_125_000.0)):
        inc = phase_increment(frequency, FS)
        cos_q, sin_q, _ = nco_fixed(4096, inc)
        magnitude_error = max(abs(math.hypot(c / 32768.0, s / 32768.0) - 1.0) for c, s in zip(cos_q, sin_q))
        reg.check("fixed", label, magnitude_error < 0.001, magnitude_error, "<0.001 LUT magnitude error")
    _, _, long_state = nco_fixed(1_000_003, 0xFEDCBA98, 0x12345678)
    expected_phase = (0x12345678 + 1_000_003 * 0xFEDCBA98) & 0xFFFFFFFF
    reg.check("fixed", "nco_long_accumulator", long_state.phase == expected_phase, f"0x{long_state.phase:08X}", f"0x{expected_phase:08X}")

    # 6.25 MHz maps exactly to phase_inc=2^29. After discarding 128 samples,
    # the 2048-sample observation spans an integer number of sum-term periods.
    index = np.arange(2176)
    input_samples = np.rint(1800.0 * np.cos(2 * np.pi * 6_250_000 * index / FS)).astype(int).tolist()
    i_values, q_values, flags = mix_fixed(input_samples, phase_increment(6_250_000.0, FS))
    reg.check("fixed", "ddc_q_equal_dc", abs(float(np.mean(i_values[128:])) - 900.0) < 2.0 and abs(float(np.mean(q_values[128:]))) < 2.0, [float(np.mean(i_values[128:])), float(np.mean(q_values[128:]))], [900.0, 0.0])
    reg.check("fixed", "ddc_q_no_overflow_nominal", not any(flags), sum(flags), 0)
    full_i, full_q, full_flags = mix_fixed([131071, -131072] * 32, phase_increment(6_250_000.0, FS))
    reg.check("fixed", "ddc_q_fullscale", max(full_i + full_q) <= 131071 and min(full_i + full_q) >= -131072 and not any(full_flags), [min(full_i + full_q), max(full_i + full_q)], "18-bit input fits 20-bit output")
    zero_i, zero_q, zero_flags = mix_fixed([0] * 64, phase_increment(5_000_000.0, FS))
    reg.check("fixed", "ddc_q_zero", not any(zero_i) and not any(zero_q) and not any(zero_flags), [sum(zero_i), sum(zero_q), sum(zero_flags)], 0)

    coeffs = quantized_coefficients()
    reg.check("fixed", "decimator_coeff_sum", sum(coeffs) == 1 << 17, sum(coeffs), 1 << 17)
    q_pass = np.rint(1000 * np.cos(2 * np.pi * 1_000_000 * np.arange(4096) / FS)).astype(int).tolist()
    q_stop = np.rint(1000 * np.cos(2 * np.pi * 12_500_000 * np.arange(4096) / FS)).astype(int).tolist()
    pass_i, _, pass_flags = decimate_fixed(q_pass, [0] * len(q_pass))
    stop_i, _, stop_flags = decimate_fixed(q_stop, [0] * len(q_stop))
    pass_rms = float(np.sqrt(np.mean(np.asarray(pass_i[64:], dtype=float) ** 2)))
    stop_rms = float(np.sqrt(np.mean(np.asarray(stop_i[64:], dtype=float) ** 2)))
    reg.check("fixed", "decimator_q_passband", abs(pass_rms - 1000 / math.sqrt(2)) < 25.0, pass_rms, "<25 codes RMS")
    reg.check("fixed", "decimator_q_stopband", stop_rms < 12.0, stop_rms, "<12 codes RMS")
    reg.check("fixed", "decimator_q_no_overflow", not any(pass_flags) and not any(stop_flags), [sum(pass_flags), sum(stop_flags)], 0)
    bypass_i, bypass_q, bypass_flags = decimate_fixed([1, -2], [3, -4], PROFILE_BYPASS)
    reg.check("fixed", "decimator_q_bypass", bypass_i == [1, -2] and bypass_q == [3, -4] and not any(bypass_flags), [bypass_i, bypass_q], [[1, -2], [3, -4]])

    rect = coefficients_q15(FFT_N, RAW_RECTANGULAR)
    hann = coefficients_q15(FFT_N, HANN)
    reg.check("fixed", "window_rect_q15", min(rect) == 32767 and max(rect) == 32767, [min(rect), max(rect)], 32767)
    reg.check("fixed", "window_hann_endpoints", hann[0] == 0 and hann[-1] == 0 and hann[FFT_N // 2] == 32767, [hann[0], hann[FFT_N // 2], hann[-1]], [0, 32767, 0])
    windowed, window_flags = apply_fixed([1000] * FFT_N, HANN)
    reg.check("fixed", "window_no_overflow", not any(window_flags) and max(v.real for v in windowed) <= 1000, [sum(window_flags), max(v.real for v in windowed)], [0, 1000])
    fft_values, fft_flags = fft_fixed(np.rint(1000 * np.cos(2 * np.pi * 83 * np.arange(FFT_N) / FFT_N)).astype(int).tolist())
    peak_bin = int(np.argmax(magnitude_squared(fft_values[: FFT_N // 2])))
    reg.check("fixed", "fft_integer_bin", peak_bin == 83 and not any(fft_flags), peak_bin, 83)

    dac_cases = [
        ("dac_min", -8192, 0x0000, False), ("dac_negative_small", -1, 0x1FFF, False),
        ("dac_zero", 0, 0x2000, False), ("dac_positive_small", 1, 0x2001, False),
        ("dac_max", 8191, 0x3FFF, False), ("dac_positive_overflow", 8192, 0x3FFF, True),
        ("dac_negative_overflow", -8193, 0x0000, True),
    ]
    for name, sample, code, overflow in dac_cases:
        result = format_sample(sample)
        reg.check("fixed", name, result.code == code and result.overflow == overflow, [result.code, result.overflow], [code, overflow])
    reg.check("fixed", "dac_reset_safe", format_sample(123, enable=False).code == DAC_MID and format_sample(123, enable=False).safe_active, format_sample(123, enable=False).__dict__, DAC_MID)
    reg.check("fixed", "dac_safe_mode", format_sample(123, safe_mode=True).code == DAC_MID and format_sample(123, safe_mode=True).safe_active, format_sample(123, safe_mode=True).__dict__, DAC_MID)
    reg.check("fixed", "dac_gain_round", format_sample(3, gain_q15=16384).signed_code == 2 and format_sample(-3, gain_q15=16384).signed_code == -2, [format_sample(3, gain_q15=16384).signed_code, format_sample(-3, gain_q15=16384).signed_code], [2, -2])


def main() -> int:
    base = Path(__file__).resolve().parents[1]
    run_id = "m5m7_model_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    subprocess.run([sys.executable, str(Path(__file__).with_name("generate_vectors.py"))], check=True)
    regression = Regression()
    status = "M5_M7_MODEL_FAIL"
    error = None
    try:
        run_float(regression)
        run_fixed(regression)
        status = "M5_M7_MODEL_PASS"
    except Exception as exc:  # evidence must preserve the first failure
        error = f"{type(exc).__name__}: {exc}"
    counts = {
        domain: {"total": sum(item["domain"] == domain for item in regression.results), "passed": sum(item["domain"] == domain and item["pass"] for item in regression.results)}
        for domain in ("float", "fixed")
    }
    report = {
        "run_id": run_id,
        "status": status,
        "git_commit": subprocess.run(["git", "rev-parse", "HEAD"], cwd=base.parents[1], text=True, capture_output=True, check=True).stdout.strip(),
        "python": sys.version,
        "numpy": np.__version__,
        "seed": SEED,
        "configuration": {"sample_rate_hz": FS, "fft_n": FFT_N, "input_width": 18, "nco_q": "Q1.15", "rounding": "nearest_ties_away", "saturation": "signed_clamp"},
        "counts": counts,
        "error": error,
        "results": regression.results,
    }
    reports = base / "reports"
    reports.mkdir(parents=True, exist_ok=True)
    (reports / "M5_M7_MODEL_STATUS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    evidence = base / "evidence"
    evidence.mkdir(parents=True, exist_ok=True)
    (evidence / f"{run_id}_MODEL_RESULTS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    if status == "M5_M7_MODEL_PASS":
        (evidence / f"{run_id}_MODEL_PASS.txt").write_text(f"RUN_ID={run_id}\nFLOAT_TESTS={counts['float']['passed']}/{counts['float']['total']}\nFIXED_TESTS={counts['fixed']['passed']}/{counts['fixed']['total']}\nM5_M7_MODEL_PASS\n", encoding="ascii")
    print(f"RUN_ID={run_id}")
    print(f"FLOAT_TESTS={counts['float']['passed']}/{counts['float']['total']}")
    print(f"FIXED_TESTS={counts['fixed']['passed']}/{counts['fixed']['total']}")
    print(status)
    if error:
        print(error)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
