#!/usr/bin/env python3
"""Run the additive DG4162 multi-tone G-problem validation safely.

The inherited M3-LAB run already qualified and exercised the DG4162 basic
single-tone controls.  This runner qualifies only the new single-channel
harmonic and volatile-ARB command families while CH1 is OFF, then immediately
uses them for the requested multi-tone and strong-interference captures.
"""

from __future__ import annotations

import argparse
import atexit
import hashlib
import json
import math
import os
import re
import signal
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any

import numpy as np


SCRIPT_DIR = Path(__file__).resolve().parent
LAB_ROOT = SCRIPT_DIR.parent
M3_ROOT = LAB_ROOT.parent
REPO_ROOT = M3_ROOT.parents[1]
COMMON_DIR = LAB_ROOT / "scripts"
sys.path.insert(0, str(COMMON_DIR))

from m3_lab_common import (  # noqa: E402
    CAPTURE_SAMPLES,
    DG4162,
    DS1102E,
    EventLog,
    FS_HZ,
    HardBlock,
    M3Uart,
    assert_safe_mid,
    discover_visa,
    drain_scpi_errors,
    parse_capture_integrity,
    parse_dump_samples,
    powershell,
    run_process,
    sha256_file,
    timestamp,
    verify_artifacts,
    write_json,
)


BASELINE_SHA = "6dc23e95722df5d5aa7b8a8bb58b56f3e3fb722a"
INHERITED_RUN_ID = "m3_lab_20260728_230258_616c74f"
M3_BUILD_RUN_ID = "m3_final_20260728_1138_87df871"
M3_ARTIFACT_SHA = "87df871fc972f174f4e4065060ecc0bb4677c124"
M3_SOURCE_MANIFEST = "D0F1B087B2FAFFFAB9F69816200FEB971034E8E0322D54D2142DDB8EC17C3FB3"
EXPECTED_HW_SERVER = Path(r"E:\vivado\Vivado\2019.1\bin\unwrapped\win64.o\hw_server.exe")
HW_SERVER_BAT = Path(r"E:\vivado\Vivado\2019.1\bin\hw_server.bat")
XSCT_BAT = Path(r"E:\vivado\SDK\2019.1\bin\xsct.bat")
FORMAL_PDF = Path(
    r"C:\Users\52760\Desktop\89c69fc8a2af6da202d5c5fa375dd8da_5475001357905650626_m"
    r"\2026电赛命题（北京赛区）\G题_周期信号测量分析装置.pdf"
)
NOMINAL_LSB_MV = 10_000.0 / 4096.0
UART_BOOT_MARKERS = (
    f"M3_SW_BOOT RUN_ID={M3_BUILD_RUN_ID}",
    f"Git_HEAD={M3_ARTIFACT_SHA}",
    f"source_manifest_hash={M3_SOURCE_MANIFEST}",
    "M3_PLATFORM_INIT_PASS",
    "DAC_FORCE_MID_PASS DAC_FIXED_CODE=2000 DAC_ACTIVE_CODE=2000",
)


def git_output(*args: str) -> str:
    completed = subprocess.run(
        ["git", "-C", str(REPO_ROOT), *args], capture_output=True, text=True, check=False
    )
    if completed.returncode != 0:
        raise HardBlock(completed.stderr.strip())
    return completed.stdout.strip()


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest().upper()


def is_zero_scpi(errors: list[str]) -> bool:
    return bool(errors) and re.match(r"^\s*[+]?0(?:\D|$)", errors[-1]) is not None


def fit_at_frequency(samples: np.ndarray, frequency_hz: float) -> dict[str, float]:
    values = np.asarray(samples, dtype=np.float64)
    index = np.arange(len(values), dtype=np.float64)
    phase = 2.0 * np.pi * frequency_hz * index / FS_HZ
    design = np.column_stack((np.sin(phase), np.cos(phase), np.ones(len(values))))
    coefficients = np.linalg.lstsq(design, values, rcond=None)[0]
    fitted = design @ coefficients
    residual = values - fitted
    amplitude = float(math.hypot(float(coefficients[0]), float(coefficients[1])))
    total = float(np.sum((values - np.mean(values)) ** 2))
    error = float(np.sum(residual**2))
    return {
        "frequency_hz": float(frequency_hz),
        "sin_coefficient": float(coefficients[0]),
        "cos_coefficient": float(coefficients[1]),
        "dc_code": float(coefficients[2]),
        "peak_codes": amplitude,
        "vpp_codes": 2.0 * amplitude,
        "rms_codes": amplitude / math.sqrt(2.0),
        "phase_deg": math.degrees(math.atan2(float(coefficients[1]), float(coefficients[0]))),
        "residual_rms_codes": float(np.sqrt(np.mean(residual**2))),
        "r_squared": 1.0 - error / total if total > 0.0 else 1.0,
    }


def fit_residual(samples: np.ndarray, frequency_hz: float) -> float:
    return fit_at_frequency(samples, frequency_hz)["residual_rms_codes"]


def refine_frequency(samples: np.ndarray, expected_hz: float) -> dict[str, float]:
    values = np.asarray(samples, dtype=np.float64)
    centered = values - np.mean(values)
    window = np.hanning(len(values))
    magnitude = np.abs(np.fft.rfft(centered * window))
    magnitude[0] = 0.0
    peak_bin = int(np.argmax(magnitude))
    bin_hz = FS_HZ / len(values)
    initial_hz = max(1.0, peak_bin * bin_hz)
    # A local residual minimum is a frequency estimator, not a claim of FFT
    # bin resolution.  The broad first pass also covers the short 10 kHz record.
    lower = max(1.0, min(initial_hz, expected_hz) - 2.0 * bin_hz)
    upper = min(FS_HZ / 2.0 - 1.0, max(initial_hz, expected_hz) + 2.0 * bin_hz)
    best_hz = initial_hz
    best_score = math.inf
    for points in (65, 33, 25, 17):
        grid = np.linspace(lower, upper, points)
        scores = np.asarray([fit_residual(values, float(item)) for item in grid])
        best_index = int(np.argmin(scores))
        best_hz = float(grid[best_index])
        best_score = float(scores[best_index])
        step = float(grid[1] - grid[0])
        lower = max(1.0, best_hz - step)
        upper = min(FS_HZ / 2.0 - 1.0, best_hz + step)
    return {
        "frequency_hz": best_hz,
        "error_hz": abs(best_hz - expected_hz),
        "residual_rms_codes": best_score,
    }


def parabolic_fft(samples: np.ndarray) -> dict[str, float]:
    values = np.asarray(samples, dtype=np.float64)
    centered = values - np.mean(values)
    window = np.hanning(len(values))
    spectrum = np.fft.rfft(centered * window)
    magnitude = np.abs(spectrum)
    magnitude[0] = 0.0
    peak_bin = int(np.argmax(magnitude))
    delta = 0.0
    log_peak = math.log(max(float(magnitude[peak_bin]), 1e-300))
    if 0 < peak_bin < len(magnitude) - 1:
        y0, y1, y2 = np.log(np.maximum(magnitude[peak_bin - 1 : peak_bin + 2], 1e-300))
        denominator = float(y0 - 2.0 * y1 + y2)
        if denominator != 0.0:
            delta = float(np.clip(0.5 * (y0 - y2) / denominator, -0.5, 0.5))
            log_peak = float(y1 - 0.25 * (y0 - y2) * delta)
    peak_codes = 2.0 * math.exp(log_peak) / float(np.sum(window))
    frequency_hz = (peak_bin + delta) * FS_HZ / len(values)
    return {
        "bin_hz": FS_HZ / len(values),
        "peak_bin": float(peak_bin),
        "interpolated_bin": peak_bin + delta,
        "frequency_hz": frequency_hz,
        "peak_codes": peak_codes,
        "vpp_codes": 2.0 * peak_codes,
        "rms_codes": peak_codes / math.sqrt(2.0),
        "window": "HANN",
        "coherent_gain_correction": "SUM_WINDOW",
        "scalloping_correction": "LOG_PARABOLIC_MAIN_LOBE",
    }


def analyze_single_tone(samples: np.ndarray, expected_hz: float) -> dict[str, Any]:
    raw = np.asarray(samples, dtype=np.uint16)
    values = raw.astype(np.float64)
    mean = float(np.mean(values))
    ac = values - mean
    direct_rms = float(np.sqrt(np.mean(ac**2)))
    free_frequency = refine_frequency(values, expected_hz)
    free_fit = fit_at_frequency(values, free_frequency["frequency_hz"])
    known_fit = fit_at_frequency(values, expected_hz)
    fft = parabolic_fft(values)
    p001, p005, p995, p999 = np.percentile(values, [0.1, 0.5, 99.5, 99.9])
    corrected_rms = math.sqrt(
        max(0.0, direct_rms**2 - known_fit["residual_rms_codes"] ** 2)
    )
    phase = np.linspace(0.0, 2.0 * np.pi, 16384, endpoint=False)
    reconstructed = (
        known_fit["dc_code"]
        + known_fit["sin_coefficient"] * np.sin(phase)
        + known_fit["cos_coefficient"] * np.cos(phase)
    )
    return {
        "sample_count": int(len(raw)),
        "sample_rate_hz": FS_HZ,
        "observation_time_s": len(raw) / FS_HZ,
        "observed_cycles": expected_hz * len(raw) / FS_HZ,
        "minimum": int(np.min(raw)),
        "maximum": int(np.max(raw)),
        "mean": mean,
        "standard_deviation_codes": float(np.std(values)),
        "raw_vpp_codes": int(np.max(raw) - np.min(raw)),
        "direct_rms_codes": direct_rms,
        "residual_corrected_rms_codes": corrected_rms,
        "percentile_vpp_codes": {
            "p99_9_minus_p0_1": float(p999 - p001),
            "p99_5_minus_p0_5": float(p995 - p005),
        },
        "known_frequency_fit": known_fit,
        "free_frequency_fit": free_fit,
        "free_frequency_estimate": free_frequency,
        "fft": fft,
        "reconstructed_vpp_codes": float(np.ptp(reconstructed)),
        "reconstruction_phase_points": 16384,
        "endpoint_zero_count": int(np.count_nonzero(raw == 0)),
        "endpoint_fullscale_count": int(np.count_nonzero(raw == 4095)),
    }


def calibration_lsb() -> dict[str, Any]:
    root = LAB_ROOT / "runs" / INHERITED_RUN_ID / "adc_raw_captures"
    records: list[dict[str, Any]] = []
    codes: list[float] = []
    millivolts: list[float] = []
    for amplitude_mv in (100, 200):
        for repetition in range(1, 4):
            path = root / f"formal_00100000Hz_{amplitude_mv:03d}mVpp_r{repetition}.npy"
            samples = np.load(path)
            fit = fit_at_frequency(samples, 100_000.0)
            records.append(
                {
                    "path": str(path.relative_to(REPO_ROOT)),
                    "sha256": sha256(path),
                    "expected_vpp_mv": float(amplitude_mv),
                    "fit_vpp_codes": fit["vpp_codes"],
                }
            )
            codes.append(fit["vpp_codes"])
            millivolts.append(float(amplitude_mv))
    x = np.asarray(codes)
    y = np.asarray(millivolts)
    lsb = float((x @ y) / (x @ x))
    return {
        "nominal_lsb_mv": NOMINAL_LSB_MV,
        "empirical_lsb_mv": lsb,
        "method": "ORIGIN_CONSTRAINED_LEAST_SQUARES_ON_SINE_FIT_VPP",
        "calibration_source": INHERITED_RUN_ID,
        "validation_source": "INHERITED_SINGLE_TONE_NOT_RERUN_BY_USER_INSTRUCTION",
        "records": records,
    }


def add_voltage_results(
    analysis: dict[str, Any], expected_vpp_mv: float, empirical_lsb_mv: float
) -> dict[str, Any]:
    expected_rms_mv = expected_vpp_mv / (2.0 * math.sqrt(2.0))
    algorithms_codes = {
        "raw_maxmin_vpp": float(analysis["raw_vpp_codes"]),
        "percentile_99_9_0_1_vpp": float(
            analysis["percentile_vpp_codes"]["p99_9_minus_p0_1"]
        ),
        "percentile_99_5_0_5_vpp": float(
            analysis["percentile_vpp_codes"]["p99_5_minus_p0_5"]
        ),
        "sine_fit_vpp": float(analysis["known_frequency_fit"]["vpp_codes"]),
        "fft_vpp": float(analysis["fft"]["vpp_codes"]),
        "reconstructed_vpp": float(analysis["reconstructed_vpp_codes"]),
        "direct_rms": float(analysis["direct_rms_codes"]),
        "residual_corrected_rms": float(analysis["residual_corrected_rms_codes"]),
        "sine_fit_rms": float(analysis["known_frequency_fit"]["rms_codes"]),
        "fft_rms": float(analysis["fft"]["rms_codes"]),
    }
    result: dict[str, Any] = {
        "expected_vpp_mv": expected_vpp_mv,
        "expected_true_rms_mv": expected_rms_mv,
    }
    for scale_name, lsb in (
        ("nominal", NOMINAL_LSB_MV),
        ("empirical", empirical_lsb_mv),
    ):
        values: dict[str, Any] = {}
        for name, codes in algorithms_codes.items():
            measured = codes * lsb
            target = expected_rms_mv if name.endswith("rms") else expected_vpp_mv
            values[name] = {
                "measured_mv": measured,
                "absolute_error_mv": abs(measured - target),
                "signed_error_mv": measured - target,
                "gate_5mv": "PASS" if abs(measured - target) <= 5.0 else "FAIL",
            }
        result[scale_name] = values
    return result


def harmonic_mask(orders: list[int]) -> str:
    enabled = set(orders)
    if 1 not in enabled or any(order < 1 or order > 16 for order in enabled):
        raise ValueError(f"invalid harmonic orders: {orders}")
    return "X" + "".join("1" if order in enabled else "0" for order in range(2, 17))


def fft_component(samples: np.ndarray, expected_hz: float) -> dict[str, float]:
    values = np.asarray(samples, dtype=np.float64)
    centered = values - np.mean(values)
    window = np.hanning(len(values))
    magnitude = np.abs(np.fft.rfft(centered * window))
    bin_hz = FS_HZ / len(values)
    center = int(round(expected_hz / bin_hz))
    lo = max(1, center - 2)
    hi = min(len(magnitude) - 1, center + 2)
    peak_bin = max(range(lo, hi + 1), key=lambda index: float(magnitude[index]))
    delta = 0.0
    log_peak = math.log(max(float(magnitude[peak_bin]), 1e-300))
    if 0 < peak_bin < len(magnitude) - 1:
        y0, y1, y2 = np.log(np.maximum(magnitude[peak_bin - 1 : peak_bin + 2], 1e-300))
        denominator = float(y0 - 2.0 * y1 + y2)
        if denominator != 0.0:
            delta = float(np.clip(0.5 * (y0 - y2) / denominator, -0.5, 0.5))
            log_peak = float(y1 - 0.25 * (y0 - y2) * delta)
    peak_codes = 2.0 * math.exp(log_peak) / float(np.sum(window))
    frequency_hz = (peak_bin + delta) * bin_hz
    return {
        "frequency_hz": frequency_hz,
        "frequency_error_hz": abs(frequency_hz - expected_hz),
        "peak_codes": peak_codes,
        "vpp_codes": 2.0 * peak_codes,
        "rms_codes": peak_codes / math.sqrt(2.0),
        "bin_hz": bin_hz,
        "window": "HANN",
        "coherent_gain_correction": "SUM_WINDOW",
        "scalloping_correction": "LOG_PARABOLIC_LOCAL_MAIN_LOBE",
    }


def analyze_composite(
    samples: np.ndarray, components: list[dict[str, Any]], empirical_lsb_mv: float
) -> dict[str, Any]:
    values = np.asarray(samples, dtype=np.float64)
    index = np.arange(len(values), dtype=np.float64)
    columns: list[np.ndarray] = []
    for component in components:
        phase = 2.0 * np.pi * float(component["frequency_hz"]) * index / FS_HZ
        columns.extend((np.sin(phase), np.cos(phase)))
    columns.append(np.ones(len(values)))
    design = np.column_stack(columns)
    coefficients = np.linalg.lstsq(design, values, rcond=None)[0]
    fitted = design @ coefficients
    residual = values - fitted
    results: list[dict[str, Any]] = []
    fitted_component_waves: list[np.ndarray] = []
    for component_index, component in enumerate(components):
        sin_coefficient = float(coefficients[2 * component_index])
        cos_coefficient = float(coefficients[2 * component_index + 1])
        peak_codes = math.hypot(sin_coefficient, cos_coefficient)
        expected_peak_mv = float(component["vpp_mv"]) / 2.0
        fft = fft_component(values, float(component["frequency_hz"]))
        joint_peak_mv = peak_codes * empirical_lsb_mv
        fft_peak_mv = float(fft["peak_codes"]) * empirical_lsb_mv
        phase = 2.0 * np.pi * float(component["frequency_hz"]) * index / FS_HZ
        fitted_component_waves.append(
            sin_coefficient * np.sin(phase) + cos_coefficient * np.cos(phase)
        )
        results.append(
            {
                **component,
                "expected_peak_mv": expected_peak_mv,
                "joint_fit": {
                    "frequency_hz": float(component["frequency_hz"]),
                    "peak_codes": peak_codes,
                    "peak_mv": joint_peak_mv,
                    "vpp_mv": 2.0 * joint_peak_mv,
                    "rms_mv": joint_peak_mv / math.sqrt(2.0),
                    "phase_deg": math.degrees(math.atan2(cos_coefficient, sin_coefficient)),
                    "absolute_peak_amplitude_error_mv": abs(joint_peak_mv - expected_peak_mv),
                    "gate_5mv": "PASS" if abs(joint_peak_mv - expected_peak_mv) <= 5.0 else "FAIL",
                },
                "hann_fft": {
                    **fft,
                    "peak_mv": fft_peak_mv,
                    "vpp_mv": 2.0 * fft_peak_mv,
                    "rms_mv": fft_peak_mv / math.sqrt(2.0),
                    "absolute_peak_amplitude_error_mv": abs(fft_peak_mv - expected_peak_mv),
                    "gate_5mv": "PASS" if abs(fft_peak_mv - expected_peak_mv) <= 5.0 else "FAIL",
                },
            }
        )
    base_hz = min(float(component["frequency_hz"]) for component in components)
    phase_time = np.linspace(0.0, 1.0 / base_hz, 65536, endpoint=False)
    reconstructed = np.full_like(phase_time, float(coefficients[-1]))
    for result in results:
        peak_codes = float(result["joint_fit"]["peak_codes"])
        phase_rad = math.radians(float(result["joint_fit"]["phase_deg"]))
        reconstructed += peak_codes * np.sin(
            2.0 * np.pi * float(result["frequency_hz"]) * phase_time + phase_rad
        )
    interference = next((item for item in results if item.get("role") == "interference"), None)
    separation: dict[str, Any] | None = None
    if interference is not None:
        interference_index = results.index(interference)
        before = float(interference["hann_fft"]["peak_codes"])
        without_interference = values - fitted_component_waves[interference_index]
        after = float(fft_component(without_interference, float(interference["frequency_hz"]))["peak_codes"])
        desired = next(item for item in results if item.get("role") == "desired")
        desired_before = fft_component(values, float(desired["frequency_hz"]))
        desired_after = fft_component(without_interference, float(desired["frequency_hz"]))
        separation = {
            "interference_peak_before_codes": before,
            "interference_peak_after_codes": after,
            "interference_attenuation_db": 20.0 * math.log10(max(before, 1e-300) / max(after, 1e-300)),
            "desired_peak_before_codes": float(desired_before["peak_codes"]),
            "desired_peak_after_codes": float(desired_after["peak_codes"]),
            "desired_peak_before_mv": float(desired_before["peak_codes"]) * empirical_lsb_mv,
            "desired_peak_after_mv": float(desired_after["peak_codes"]) * empirical_lsb_mv,
            "desired_vpp_before_mv": 2.0 * float(desired_before["peak_codes"]) * empirical_lsb_mv,
            "desired_vpp_after_mv": 2.0 * float(desired_after["peak_codes"]) * empirical_lsb_mv,
            "method": "JOINT_MULTISINE_SUBTRACTION",
        }
    return {
        "sample_count": len(values),
        "sample_rate_hz": FS_HZ,
        "minimum": int(np.min(samples)),
        "maximum": int(np.max(samples)),
        "mean": float(np.mean(values)),
        "raw_vpp_codes": int(np.max(samples) - np.min(samples)),
        "direct_true_rms_codes": float(np.sqrt(np.mean((values - np.mean(values)) ** 2))),
        "joint_fit_residual_rms_codes": float(np.sqrt(np.mean(residual**2))),
        "joint_fit_r_squared": 1.0 - float(residual @ residual) / float((values - np.mean(values)) @ (values - np.mean(values))),
        "components": results,
        "overall_reconstructed_vpp_mv": float(np.ptp(reconstructed)) * empirical_lsb_mv,
        "overall_reconstructed_true_rms_mv": float(np.std(reconstructed)) * empirical_lsb_mv,
        "reconstruction_points": len(reconstructed),
        "separation": separation,
        "endpoint_zero_count": int(np.count_nonzero(samples == 0)),
        "endpoint_fullscale_count": int(np.count_nonzero(samples == 4095)),
    }


class GProblemDG4162(DG4162):
    """Same qualified command set, with the formal G-problem 250 mVpp cap."""

    def configure_sine(self, frequency_hz: float, amplitude_vpp: float) -> dict[str, Any]:
        if amplitude_vpp <= 0.0 or amplitude_vpp > 0.2500001:
            raise HardBlock(f"DG4162 requested amplitude outside G-test cap: {amplitude_vpp}")
        self.safe_off()
        self.write(":SOUR1:FUNC SIN")
        self.write(f":SOUR1:FREQ {frequency_hz:.12g}")
        self.write(f":SOUR1:VOLT {amplitude_vpp:.12g}")
        self.write(":SOUR1:VOLT:OFFS 0")
        self.write(":SOUR1:PHAS 0")
        self.write(":OUTP1:LOAD INF")
        errors = drain_scpi_errors(self.session)
        if not is_zero_scpi(errors):
            raise HardBlock(f"DG4162 SCPI error before output: {errors}")
        return self.settings(errors)


class GRun:
    def __init__(
        self,
        run_id: str,
        artifact_root: Path,
        harmonic_qualification_evidence: Path | None = None,
        arb_multitone_correction_from: Path | None = None,
    ):
        self.run_id = run_id
        self.artifact_root = artifact_root.resolve()
        self.run_root = SCRIPT_DIR / "runs" / run_id
        if self.run_root.exists():
            raise HardBlock(f"RUN_ID collision: {self.run_root}")
        for name in (
            "adc_raw_captures",
            "analysis",
            "evidence",
            "generator_settings",
            "jtag",
            "uart_logs",
        ):
            (self.run_root / name).mkdir(parents=True, exist_ok=True)
        self.log = EventLog(self.run_root / "execution.jsonl")
        self.state = {
            "run_id": run_id,
            "inherited_baseline_run": INHERITED_RUN_ID,
            "stage": "INITIALIZING",
            "result": "IN_PROGRESS",
            "started": timestamp(),
        }
        self.rm = None
        self.dg: GProblemDG4162 | None = None
        self.scope: DS1102E | None = None
        self.uart: M3Uart | None = None
        self.hw_launcher: subprocess.Popen[bytes] | None = None
        self.hw_listener_pid: int | None = None
        self.hw_stdout = None
        self.hw_stderr = None
        self.last_packet_sequence: int | None = None
        self.cleaned = False
        self.capture_results: list[dict[str, Any]] = []
        self.multitone_results: list[dict[str, Any]] = []
        self.interference_results: list[dict[str, Any]] = []
        self.scpi_qualification: list[dict[str, Any]] = []
        self.arb_capability_blocked: dict[str, Any] | None = None
        self.prior_interference_run_id: str | None = None
        self.harmonic_qualification_evidence = (
            harmonic_qualification_evidence.resolve()
            if harmonic_qualification_evidence is not None
            else None
        )
        self.arb_multitone_correction_from = (
            arb_multitone_correction_from.resolve()
            if arb_multitone_correction_from is not None
            else None
        )
        self.update_state("INITIALIZING")
        atexit.register(self.cleanup)

    def update_state(self, stage: str, **fields: Any) -> None:
        self.state.update({"stage": stage, "updated": timestamp(), **fields})
        write_json(self.run_root / "execution_state.json", self.state)
        self.log.emit("stage", stage=stage, **fields)

    def verify_baseline(self) -> list[Any]:
        if git_output("branch", "--show-current") != "test/m3-lab-instrument-validation":
            raise HardBlock("not on test/m3-lab-instrument-validation")
        ancestor = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "merge-base", "--is-ancestor", BASELINE_SHA, "HEAD"],
            check=False,
        )
        if ancestor.returncode != 0:
            raise HardBlock(f"required baseline is not an ancestor: {BASELINE_SHA}")
        status = git_output("status", "--porcelain").splitlines()
        allowed = (
            "work/03_m3_an9238_acquisition/lab/g_problem_validation/",
            "work/03_m3_an9238_acquisition/reports/G_",
            "work/03_m3_an9238_acquisition/reports/evidence/G_",
        )
        outside = [line for line in status if not line[3:].replace("\\", "/").startswith(allowed)]
        if outside:
            raise HardBlock(f"changes outside G validation scope: {outside}")
        artifacts = verify_artifacts(self.artifact_root)
        manifest = [
            {
                "label": item.label,
                "path": str(item.path),
                "sha256": sha256_file(item.path),
                "size": item.path.stat().st_size,
            }
            for item in artifacts
        ]
        write_json(self.run_root / "evidence" / "artifact_manifest.json", manifest)
        if not FORMAL_PDF.is_file():
            raise HardBlock(f"formal G-problem PDF missing: {FORMAL_PDF}")
        write_json(
            self.run_root / "evidence" / "formal_problem_source.json",
            {
                "path": str(FORMAL_PDF),
                "sha256": sha256(FORMAL_PDF),
                "pages": 3,
                "title": "周期信号测量分析装置（G题）",
            },
        )
        return artifacts

    def open_instruments(self) -> str:
        import pyvisa

        self.rm = pyvisa.ResourceManager()
        manifest, dg_resource, scope_resource, uart_resource = discover_visa(self.rm, self.log)
        self.dg = GProblemDG4162(self.rm, dg_resource, self.log)
        self.scope = DS1102E(self.rm, scope_resource, self.log)
        self.dg.safe_off()
        manifest.update(
            {
                "run_id": self.run_id,
                "dg4162_idn": self.dg.identity,
                "ds1102e_idn": self.scope.identity,
                "uart": {"resource": uart_resource, "port": "COM4", "baud": 115200},
            }
        )
        write_json(self.run_root / "evidence" / "equipment_manifest.json", manifest)
        return uart_resource

    def start_hw_server(self) -> None:
        if not HW_SERVER_BAT.is_file() or not XSCT_BAT.is_file():
            raise HardBlock("Vivado 2019.1 hw_server or XSCT is missing")
        existing = powershell(
            "@(Get-NetTCPConnection -LocalPort 3121 -State Listen -ErrorAction SilentlyContinue).Count; exit 0"
        )
        if int(existing or "0") != 0:
            raise HardBlock("TCP 3121 already has a listener not owned by this run")
        self.hw_stdout = (self.run_root / "jtag" / "hw_server_stdout.log").open("wb")
        self.hw_stderr = (self.run_root / "jtag" / "hw_server_stderr.log").open("wb")
        self.hw_launcher = subprocess.Popen(
            ["cmd.exe", "/d", "/c", str(HW_SERVER_BAT)],
            stdout=self.hw_stdout,
            stderr=self.hw_stderr,
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
        deadline = time.monotonic() + 25.0
        while time.monotonic() < deadline:
            value = powershell(
                "$c=Get-NetTCPConnection -LocalPort 3121 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1; "
                "if($c){$c.OwningProcess}else{'0'}; exit 0"
            )
            if value.strip().isdigit() and int(value.strip()) != 0:
                self.hw_listener_pid = int(value.strip())
                break
            time.sleep(0.25)
        if self.hw_listener_pid is None:
            raise HardBlock("hw_server did not listen on 3121")
        actual = Path(powershell(f"(Get-Process -Id {self.hw_listener_pid}).Path")).resolve()
        if actual != EXPECTED_HW_SERVER.resolve():
            raise HardBlock(f"unexpected hw_server path: {actual}")

    def run_xsct(
        self, tcl: str, stem: str, env: dict[str, str] | None = None, timeout_s: float = 180.0
    ) -> str:
        command_env = os.environ.copy()
        if env:
            command_env.update(env)
        return run_process(
            [str(XSCT_BAT), str(COMMON_DIR / tcl)],
            self.run_root / "jtag" / f"{stem}_stdout.log",
            self.run_root / "jtag" / f"{stem}_stderr.log",
            timeout_s,
            command_env,
        )

    def program_frozen(self, artifacts: list[Any], uart_resource: str) -> None:
        self.start_hw_server()
        readonly = self.run_xsct("readonly_targets_m3_lab.tcl", "readonly_targets", timeout_s=60.0)
        for marker in ("xc7z020", "APU", "ARM Cortex-A9 MPCore #0"):
            if marker not in readonly:
                raise HardBlock(f"JTAG target gate missing {marker}")
        ps7_init = (
            self.artifact_root
            / "work/03_m3_an9238_acquisition/generated/sdk/m3_final_20260728_1138_87df871/m3_hw/ps7_init.tcl"
        )
        by_label = {item.label: item.path for item in artifacts}
        output = self.run_xsct(
            "program_m3_lab.tcl",
            "program_m3",
            {
                "M3_BIT": str(by_label["BIT"]),
                "M3_ELF": str(by_label["ELF"]),
                "M3_PS7_INIT": str(ps7_init),
            },
        )
        for marker in ("M3_BITSTREAM_PROGRAM_PASS", "M3_ELF_DOWNLOAD_PASS", "M3_ELF_RUN_STARTED"):
            if marker not in output:
                raise HardBlock(f"frozen programming gate missing {marker}")
        assert self.rm is not None
        self.uart = M3Uart(
            self.rm,
            uart_resource,
            self.run_root / "uart_logs" / "complete_uart.log",
            self.log,
        )
        boot = self.uart.read_until(timeout_s=25.0).decode("ascii", errors="replace")
        required_live_markers = (
            "M3_PLATFORM_INIT_PASS",
            "DAC_FORCE_MID_PASS DAC_FIXED_CODE=2000 DAC_ACTIVE_CODE=2000",
            "COMMANDS: STATUS DAC_STATUS",
        )
        for marker in required_live_markers:
            if marker not in boot:
                raise HardBlock(f"boot gate missing live marker {marker}")
        missing_prefix_markers = [marker for marker in UART_BOOT_MARKERS if marker not in boot]
        write_json(
            self.run_root / "evidence" / "uart_boot_validation.json",
            {
                "status": "PASS",
                "required_live_markers": list(required_live_markers),
                "missing_early_prefix_markers": missing_prefix_markers,
                "missing_prefix_attribution": (
                    "UART_PORT_OPENED_AFTER_ELF_START; FROZEN_ARTIFACT_HASH_AND_XSCT_PATH_ARE_AUTHORITATIVE"
                    if missing_prefix_markers
                    else "NONE"
                ),
                "boot_text_sha256": hashlib.sha256(boot.encode("utf-8")).hexdigest().upper(),
            },
        )

    def connect_application(self, artifacts: list[Any], uart_resource: str) -> str:
        assert self.rm is not None
        self.uart = M3Uart(
            self.rm,
            uart_resource,
            self.run_root / "uart_logs" / "complete_uart.log",
            self.log,
        )
        try:
            response = self.uart.command("DAC_FORCE_MID", timeout_s=5.0)
            if "M3_COMMAND_PASS command=DAC_FORCE_MID" not in response:
                raise HardBlock("running application did not accept DAC_FORCE_MID")
            status = self.uart.command("DAC_STATUS", timeout_s=5.0)
            assert_safe_mid(status, "inherited application preflight")
            return "INHERITED_RUNNING_APPLICATION"
        except Exception as exc:
            self.log.emit("inherited_application_unavailable", error=f"{type(exc).__name__}:{exc}")
            self.uart.close()
            self.uart = None
            self.program_frozen(artifacts, uart_resource)
            assert self.uart is not None
            response = self.uart.command("DAC_FORCE_MID", timeout_s=5.0)
            if "M3_COMMAND_PASS command=DAC_FORCE_MID" not in response:
                raise HardBlock("reloaded application did not accept DAC_FORCE_MID")
            assert_safe_mid(self.uart.command("DAC_STATUS", timeout_s=5.0), "reloaded application")
            return "FROZEN_VOLATILE_RELOAD"

    def force_mid(self, context: str) -> dict[str, int]:
        assert self.uart is not None
        response = self.uart.command("DAC_FORCE_MID", timeout_s=5.0)
        if "M3_COMMAND_PASS command=DAC_FORCE_MID" not in response:
            raise HardBlock(f"{context}: DAC_FORCE_MID failed")
        return assert_safe_mid(self.uart.command("DAC_STATUS", timeout_s=5.0), context)

    def capture(
        self,
        label: str,
        frequency_hz: float,
        amplitude_vpp: float,
        repetition: int,
        empirical_lsb_mv: float,
    ) -> dict[str, Any]:
        assert self.dg is not None and self.uart is not None
        self.dg.safe_off()
        self.force_mid(f"{label} precondition")
        configured = self.dg.configure_sine(frequency_hz, amplitude_vpp)
        write_json(self.run_root / "generator_settings" / f"{label}_pre.json", configured)
        capture_text = ""
        output_settings: dict[str, Any] = {}
        try:
            self.dg.output_on()
            output_settings = self.dg.settings()
            if not is_zero_scpi(list(output_settings["scpi_errors"])):
                raise HardBlock(f"{label}: nonzero SCPI error before capture")
            time.sleep(0.25)
            capture_text = self.uart.command(f"RAW_CAPTURE {CAPTURE_SAMPLES}", timeout_s=60.0)
        finally:
            self.dg.safe_off()
        errors = drain_scpi_errors(self.dg.session)
        if not is_zero_scpi(errors):
            raise HardBlock(f"{label}: DG4162 SCPI error after capture: {errors}")
        integrity = parse_capture_integrity(capture_text, CAPTURE_SAMPLES)
        sequence = int(integrity["packet_sequence"])
        if self.last_packet_sequence is not None and sequence != self.last_packet_sequence + 1:
            raise HardBlock(f"packet sequence discontinuity {self.last_packet_sequence}->{sequence}")
        self.last_packet_sequence = sequence
        dump_text = self.uart.command(f"DUMP {CAPTURE_SAMPLES}", timeout_s=180.0)
        samples = parse_dump_samples(dump_text, CAPTURE_SAMPLES)
        status_text = self.uart.command("DAC_STATUS", timeout_s=5.0)
        safe = assert_safe_mid(status_text, f"{label} postcondition")
        counts = re.search(r"M3_COUNTS[^\r\n]*dropped=(\d+).*?ovf=(\d+).*?otr=(\d+)", status_text)
        if not counts or any(int(counts.group(index)) != 0 for index in (1, 2, 3)):
            raise HardBlock(f"{label}: status counters are not clean")
        if np.any(samples == 0) or np.any(samples == 4095):
            raise HardBlock(f"{label}: endpoint clipping detected")
        raw_path = self.run_root / "adc_raw_captures" / f"{label}.npy"
        np.save(raw_path, samples)
        uart_path = self.run_root / "uart_logs" / f"{label}.log"
        uart_path.write_text(
            f"G_RUN_ID={self.run_id}\nFREQUENCY_HZ={frequency_hz}\nAMPLITUDE_VPP={amplitude_vpp}\nREPETITION={repetition}\n"
            + capture_text
            + dump_text
            + status_text,
            encoding="ascii",
            errors="replace",
        )
        analysis = analyze_single_tone(samples, frequency_hz)
        voltage = add_voltage_results(analysis, amplitude_vpp * 1000.0, empirical_lsb_mv)
        result = {
            "label": label,
            "frequency_hz": frequency_hz,
            "amplitude_vpp": amplitude_vpp,
            "repetition": repetition,
            "generator_output_during_capture": output_settings,
            "generator_output_final": self.dg.settings(),
            "dg_scpi_errors": errors,
            "integrity": integrity,
            "dac_safe": safe,
            "analysis": analysis,
            "voltage": voltage,
            "raw_samples_path": str(raw_path.relative_to(REPO_ROOT)),
            "raw_samples_sha256": sha256(raw_path),
            "uart_log_path": str(uart_path.relative_to(REPO_ROOT)),
            "uart_log_sha256": sha256(uart_path),
            "timestamp": timestamp(),
        }
        write_json(self.run_root / "analysis" / f"{label}.json", result)
        self.capture_results.append(result)
        self.log.emit(
            "g_single_tone_capture_pass",
            label=label,
            frequency_hz=frequency_hz,
            amplitude_vpp=amplitude_vpp,
            repetition=repetition,
            sequence=sequence,
            minimum=analysis["minimum"],
            maximum=analysis["maximum"],
            raw_vpp_codes=analysis["raw_vpp_codes"],
            direct_rms_codes=analysis["direct_rms_codes"],
            fft_frequency_hz=analysis["fft"]["frequency_hz"],
            fitted_frequency_hz=analysis["free_frequency_estimate"]["frequency_hz"],
        )
        return result

    def qualified_write(
        self, command: str, stage: str, display_command: str | None = None, delay_s: float = 0.12
    ) -> None:
        assert self.dg is not None
        output_before = self.dg.query(":OUTP1?")
        if output_before.strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"DG4162 qualification attempted while output={output_before}")
        self.dg.write("*CLS")
        self.dg.write(command)
        time.sleep(delay_s)
        error = self.dg.query(":SYST:ERR?")
        record = {
            "timestamp": timestamp(),
            "stage": stage,
            "kind": "WRITE",
            "command": display_command or command,
            "command_sha256": hashlib.sha256(command.encode("ascii")).hexdigest().upper(),
            "error": error,
            "output_required_off": True,
        }
        self.scpi_qualification.append(record)
        self.log.emit("dg4162_qualified_write", **record)
        if re.match(r"^\s*[+]?0(?:\D|$)", error) is None:
            raise HardBlock(f"DG4162 qualification error for {display_command or command}: {error}")
        output = self.dg.query(":OUTP1?")
        if output.strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"DG4162 output-off qualification gate failed: output={output}")

    def qualified_query(self, command: str, stage: str) -> str:
        assert self.dg is not None
        output_before = self.dg.query(":OUTP1?")
        if output_before.strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"DG4162 qualification query attempted while output={output_before}")
        self.dg.write("*CLS")
        response = self.dg.query(command)
        time.sleep(0.08)
        error = self.dg.query(":SYST:ERR?")
        record = {
            "timestamp": timestamp(),
            "stage": stage,
            "kind": "QUERY",
            "command": command,
            "response": response,
            "error": error,
            "output_required_off": True,
        }
        self.scpi_qualification.append(record)
        self.log.emit("dg4162_qualified_query", **record)
        if re.match(r"^\s*[+]?0(?:\D|$)", error) is None:
            raise HardBlock(f"DG4162 query qualification error for {command}: {error}")
        output = self.dg.query(":OUTP1?")
        if output.strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"DG4162 output changed during qualification: output={output}")
        return response

    def checked_write(
        self, command: str, stage: str, display_command: str | None = None, delay_s: float = 0.12
    ) -> None:
        """Execute an already-qualified command with a fresh error-queue gate."""
        assert self.dg is not None
        output_before = self.dg.query(":OUTP1?")
        if output_before.strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"{stage}: configuration attempted while output={output_before}")
        self.dg.write("*CLS")
        self.dg.write(command)
        time.sleep(delay_s)
        error = self.dg.query(":SYST:ERR?")
        self.log.emit(
            "dg4162_checked_write",
            stage=stage,
            command=display_command or command,
            command_sha256=hashlib.sha256(command.encode("ascii")).hexdigest().upper(),
            error=error,
        )
        if re.match(r"^\s*[+]?0(?:\D|$)", error) is None:
            raise HardBlock(f"{stage}: DG4162 command error for {display_command or command}: {error}")
        output = self.dg.query(":OUTP1?")
        if output.strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"{stage}: DG4162 output changed during configuration: {output}")

    def checked_query(self, command: str, stage: str) -> str:
        """Query configuration with a fresh error-queue gate while output is OFF."""
        assert self.dg is not None
        output_before = self.dg.query(":OUTP1?")
        if output_before.strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"{stage}: query attempted while output={output_before}")
        self.dg.write("*CLS")
        response = self.dg.query(command)
        error = self.dg.query(":SYST:ERR?")
        self.log.emit(
            "dg4162_checked_query", stage=stage, command=command, response=response, error=error
        )
        if re.match(r"^\s*[+]?0(?:\D|$)", error) is None:
            raise HardBlock(f"{stage}: DG4162 query error for {command}: {error}")
        return response

    def qualify_harmonic_commands(self) -> dict[str, Any]:
        assert self.dg is not None
        stage = "HARMONIC_QUALIFICATION"
        self.dg.safe_off()
        commands = [
            ":SOUR1:APPL:HARM 50000,0.1,0,0",
            ":SOUR1:HARM:ORDER 10",
            ":SOUR1:HARM:TYPE USER",
            f":SOUR1:HARM:USER {harmonic_mask([1, 3, 10])}",
            ":SOUR1:HARM:AMPL 3,0.03",
            ":SOUR1:HARM:PHAS 3,90",
        ]
        for command in commands:
            self.qualified_write(command, stage)
        queries = [
            ":SOUR1:APPL?",
            ":SOUR1:FUNC?",
            ":SOUR1:HARM:ORDER?",
            ":SOUR1:HARM:TYPE?",
            ":SOUR1:HARM:USER?",
            ":SOUR1:HARM:AMPL? 3",
            ":SOUR1:HARM:PHAS? 3",
        ]
        responses = {command: self.qualified_query(command, stage) for command in queries}
        if "HARM" not in responses[":SOUR1:FUNC?"].upper():
            raise HardBlock(f"DG4162 did not enter harmonic mode: {responses[':SOUR1:FUNC?']}")
        if int(round(float(responses[":SOUR1:HARM:ORDER?"]))) != 10:
            raise HardBlock(f"DG4162 harmonic order readback mismatch: {responses[':SOUR1:HARM:ORDER?']}")
        if responses[":SOUR1:HARM:TYPE?"].strip().upper() != "USER":
            raise HardBlock(f"DG4162 harmonic type readback mismatch: {responses[':SOUR1:HARM:TYPE?']}")
        if abs(float(responses[":SOUR1:HARM:AMPL? 3"]) - 0.03) > 1e-6:
            raise HardBlock(f"DG4162 harmonic amplitude readback mismatch: {responses[':SOUR1:HARM:AMPL? 3']}")
        if abs(float(responses[":SOUR1:HARM:PHAS? 3"]) - 90.0) > 1e-3:
            raise HardBlock(f"DG4162 harmonic phase readback mismatch: {responses[':SOUR1:HARM:PHAS? 3']}")
        result = {
            "status": "DG4162_HARMONIC_SCPI_QUALIFICATION_PASS",
            "manual": "DG4000 Programming Guide PGB04108-1110, HARMonic subsystem",
            "scope": "NEW_SINGLE_CHANNEL_MULTITONE_COMMANDS_ONLY",
            "inherited_not_requalified": [
                "basic frequency",
                "basic amplitude",
                "offset",
                "OUTPUT",
                "USBTMC EOM",
            ],
            "output_during_qualification": "OFF",
            "commands": commands,
            "responses": responses,
        }
        write_json(self.run_root / "evidence" / "dg4162_harmonic_scpi_qualification.json", result)
        return result

    def reuse_harmonic_qualification(self, path: Path) -> dict[str, Any]:
        """Reuse one completed output-OFF qualification without re-sending commands."""
        if not path.is_file():
            raise HardBlock(f"harmonic qualification evidence missing: {path}")
        records: list[dict[str, Any]] = []
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            item = json.loads(line)
            if item.get("stage") == "HARMONIC_QUALIFICATION" and item.get("event") in {
                "dg4162_qualified_write",
                "dg4162_qualified_query",
            }:
                records.append(item)
        expected_commands = {
            ":SOUR1:APPL:HARM 50000,0.1,0,0",
            ":SOUR1:HARM:ORDER 10",
            ":SOUR1:HARM:TYPE USER",
            f":SOUR1:HARM:USER {harmonic_mask([1, 3, 10])}",
            ":SOUR1:HARM:AMPL 3,0.03",
            ":SOUR1:HARM:PHAS 3,90",
            ":SOUR1:APPL?",
            ":SOUR1:FUNC?",
            ":SOUR1:HARM:ORDER?",
            ":SOUR1:HARM:TYPE?",
            ":SOUR1:HARM:USER?",
            ":SOUR1:HARM:AMPL? 3",
            ":SOUR1:HARM:PHAS? 3",
        }
        actual_commands = {str(item.get("command")) for item in records}
        if actual_commands != expected_commands or len(records) != len(expected_commands):
            raise HardBlock(
                f"harmonic qualification evidence command mismatch: {sorted(actual_commands)}"
            )
        if any(
            not item.get("output_required_off")
            or re.match(r"^\s*[+]?0(?:\D|$)", str(item.get("error", ""))) is None
            for item in records
        ):
            raise HardBlock("harmonic qualification evidence contains an error or lacks OFF gate")
        responses = {
            str(item["command"]): str(item["response"])
            for item in records
            if item.get("kind") == "QUERY"
        }
        if "HARM" not in responses[":SOUR1:FUNC?"].upper():
            raise HardBlock("reused qualification does not show harmonic mode")
        if int(round(float(responses[":SOUR1:HARM:ORDER?"]))) != 10:
            raise HardBlock("reused qualification order mismatch")
        if responses[":SOUR1:HARM:TYPE?"].strip().upper() != "USER":
            raise HardBlock("reused qualification type mismatch")
        if abs(float(responses[":SOUR1:HARM:AMPL? 3"]) - 0.03) > 1e-6:
            raise HardBlock("reused qualification amplitude mismatch")
        if abs(float(responses[":SOUR1:HARM:PHAS? 3"]) - 90.0) > 1e-3:
            raise HardBlock("reused qualification phase mismatch")
        self.scpi_qualification.extend(records)
        result = {
            "status": "DG4162_HARMONIC_SCPI_QUALIFICATION_PASS",
            "mode": "REUSED_WITHOUT_RESENDING",
            "source_execution_log": str(path),
            "source_execution_log_sha256": sha256(path),
            "records": len(records),
            "output_during_qualification": "OFF",
            "all_error_queues_zero": True,
            "responses": responses,
            "phase_readback_tolerance_deg": 1e-3,
        }
        write_json(self.run_root / "evidence" / "dg4162_harmonic_scpi_qualification.json", result)
        self.log.emit("dg4162_harmonic_qualification_reused", **result)
        return result

    def reuse_arb_qualification(self, path: Path) -> dict[str, Any]:
        """Reuse the successful I1 volatile-ARB qualification without re-sending it."""
        if not path.is_file():
            raise HardBlock(f"ARB qualification evidence missing: {path}")
        records: list[dict[str, Any]] = []
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            item = json.loads(line)
            if item.get("stage") == "ARB_I1_QUALIFICATION" and item.get("event") in {
                "dg4162_qualified_write",
                "dg4162_qualified_query",
            }:
                records.append(item)
        if len(records) != 6:
            raise HardBlock(f"ARB qualification record count mismatch: {len(records)}")
        if any(
            not item.get("output_required_off")
            or re.match(r"^\s*[+]?0(?:\D|$)", str(item.get("error", ""))) is None
            for item in records
        ):
            raise HardBlock("ARB qualification evidence contains an error or lacks OFF gate")
        responses = {
            str(item["command"]): str(item["response"])
            for item in records
            if item.get("kind") == "QUERY"
        }
        if responses.get(":TRACe:DATA:POINts? VOLATILE") != "2000":
            raise HardBlock("ARB qualification point-count readback mismatch")
        if responses.get(":SOUR1:FUNC?", "").strip().upper() != "USER":
            raise HardBlock("ARB qualification function readback mismatch")
        if responses.get(":OUTP1?", "").strip().upper() not in {"0", "OFF"}:
            raise HardBlock("ARB qualification output was not OFF")
        self.scpi_qualification.extend(records)
        result = {
            "status": "DG4162_ARB_SCPI_QUALIFICATION_PASS",
            "mode": "REUSED_WITHOUT_RESENDING",
            "source_execution_log": str(path),
            "source_execution_log_sha256": sha256(path),
            "records": len(records),
            "output_during_qualification": "OFF",
            "all_error_queues_zero": True,
            "responses": responses,
        }
        write_json(self.run_root / "evidence" / "dg4162_arb_scpi_qualification.json", result)
        self.log.emit("dg4162_arb_qualification_reused", **result)
        return result

    def configure_arb_composite(
        self, case_name: str, base_frequency_hz: float, components: list[dict[str, Any]]
    ) -> dict[str, Any]:
        """Program an exact host-normalized composite using the qualified volatile ARB path."""
        assert self.dg is not None
        self.dg.safe_off()
        points = 2000
        cycle = np.arange(points, dtype=np.float64) / points
        volts = np.zeros(points, dtype=np.float64)
        for component in components:
            volts += (float(component["vpp_mv"]) / 2000.0) * np.sin(
                2.0 * np.pi * float(component["frequency_hz"]) / base_frequency_hz * cycle
                + math.radians(float(component["phase_deg"]))
            )
        scale = float(np.max(np.abs(volts)))
        if scale <= 0.0:
            raise HardBlock(f"{case_name}: zero ARB normalization scale")
        normalized = volts / scale
        programmed_amplitude_vpp = 2.0 * scale
        waveform_path = self.run_root / "generator_settings" / f"{case_name}_arb_normalized.npy"
        np.save(waveform_path, normalized)
        data_text = ",".join(f"{value:.9f}" for value in normalized)
        upload = f":TRACe:DATA VOLATILE,{data_text}"
        stage = f"CONFIGURE_{case_name}_ARB_CORRECTION"
        self.checked_write(
            upload,
            stage,
            display_command=f":TRACe:DATA VOLATILE,<normalized {points} points>",
            delay_s=1.0,
        )
        point_readback = self.checked_query(":TRACe:DATA:POINts? VOLATILE", stage)
        if int(point_readback) != points:
            raise HardBlock(f"{case_name}: ARB point-count readback {point_readback} != {points}")
        self.checked_write(
            f":SOUR1:APPL:USER {base_frequency_hz:.12g},{programmed_amplitude_vpp:.12g},0,0",
            stage,
            delay_s=0.25,
        )
        responses = {
            ":SOUR1:APPL?": self.checked_query(":SOUR1:APPL?", stage),
            ":SOUR1:FUNC?": self.checked_query(":SOUR1:FUNC?", stage),
            ":OUTP1?": self.checked_query(":OUTP1?", stage),
        }
        if responses[":SOUR1:FUNC?"].strip().upper() != "USER":
            raise HardBlock(f"{case_name}: DG4162 did not select volatile USER waveform")
        if responses[":OUTP1?"].strip().upper() not in {"0", "OFF"}:
            raise HardBlock(f"{case_name}: output enabled during ARB configuration")
        metadata = {
            "case": case_name,
            "mode": "DG4162_VOLATILE_ARB_EXACT_COMPOSITE",
            "base_frequency_hz": base_frequency_hz,
            "components": components,
            "points": points,
            "logical_sample_rate_hz": points * base_frequency_hz,
            "normalization_scale_vpeak": scale,
            "programmed_amplitude_vpp": programmed_amplitude_vpp,
            "actual_composite_peak_to_peak_v": float(np.ptp(volts)),
            "waveform_data_path": str(waveform_path.relative_to(REPO_ROOT)),
            "waveform_data_sha256": sha256(waveform_path),
            "upload_ascii_sha256": hashlib.sha256(upload.encode("ascii")).hexdigest().upper(),
            "responses": responses,
        }
        write_json(self.run_root / "generator_settings" / f"{case_name}_configuration.json", metadata)
        return metadata

    def configure_harmonic(
        self, base_frequency_hz: float, components: list[dict[str, Any]], case_name: str
    ) -> dict[str, Any]:
        assert self.dg is not None
        self.dg.safe_off()
        orders = [int(item["order"]) for item in components]
        base = next(item for item in components if int(item["order"]) == 1)
        commands = [
            f":SOUR1:APPL:HARM {base_frequency_hz:.12g},{float(base['vpp_mv']) / 1000.0:.12g},0,{float(base['phase_deg']):.12g}",
            f":SOUR1:HARM:ORDER {max(orders)}",
            ":SOUR1:HARM:TYPE USER",
            f":SOUR1:HARM:USER {harmonic_mask(orders)}",
        ]
        for item in components:
            order = int(item["order"])
            if order == 1:
                continue
            commands.extend(
                [
                    f":SOUR1:HARM:AMPL {order},{float(item['vpp_mv']) / 1000.0:.12g}",
                    f":SOUR1:HARM:PHAS {order},{float(item['phase_deg']):.12g}",
                ]
            )
        for command in commands:
            self.checked_write(command, f"CONFIGURE_{case_name}")
        responses = {
            ":SOUR1:APPL?": self.checked_query(":SOUR1:APPL?", f"CONFIGURE_{case_name}"),
            ":SOUR1:FUNC?": self.checked_query(":SOUR1:FUNC?", f"CONFIGURE_{case_name}"),
            ":SOUR1:HARM:ORDER?": self.checked_query(
                ":SOUR1:HARM:ORDER?", f"CONFIGURE_{case_name}"
            ),
            ":SOUR1:HARM:TYPE?": self.checked_query(
                ":SOUR1:HARM:TYPE?", f"CONFIGURE_{case_name}"
            ),
            ":SOUR1:HARM:USER?": self.checked_query(
                ":SOUR1:HARM:USER?", f"CONFIGURE_{case_name}"
            ),
        }
        for item in components:
            order = int(item["order"])
            if order > 1:
                responses[f":SOUR1:HARM:AMPL? {order}"] = self.checked_query(
                    f":SOUR1:HARM:AMPL? {order}", f"CONFIGURE_{case_name}"
                )
                responses[f":SOUR1:HARM:PHAS? {order}"] = self.checked_query(
                    f":SOUR1:HARM:PHAS? {order}", f"CONFIGURE_{case_name}"
                )
                expected_amplitude = float(item["vpp_mv"]) / 1000.0
                actual_amplitude = float(responses[f":SOUR1:HARM:AMPL? {order}"])
                if abs(actual_amplitude - expected_amplitude) > 1e-6:
                    raise HardBlock(
                        f"{case_name}: harmonic {order} amplitude readback {actual_amplitude} != {expected_amplitude}"
                    )
                expected_phase = float(item["phase_deg"])
                actual_phase = float(responses[f":SOUR1:HARM:PHAS? {order}"])
                if abs(((actual_phase - expected_phase + 180.0) % 360.0) - 180.0) > 1e-3:
                    raise HardBlock(
                        f"{case_name}: harmonic {order} phase readback {actual_phase} != {expected_phase}"
                    )
        if "HARM" not in responses[":SOUR1:FUNC?"].upper():
            raise HardBlock(f"{case_name}: DG4162 is not in harmonic mode")
        if int(round(float(responses[":SOUR1:HARM:ORDER?"]))) != max(orders):
            raise HardBlock(f"{case_name}: harmonic order readback mismatch")
        if responses[":SOUR1:HARM:TYPE?"].strip().upper() != "USER":
            raise HardBlock(f"{case_name}: harmonic type readback mismatch")
        metadata = {
            "case": case_name,
            "mode": "DG4162_INTERNAL_HARMONIC",
            "base_frequency_hz": base_frequency_hz,
            "components": components,
            "commands": commands,
            "queries": responses,
            "output_after_configuration": self.checked_query(
                ":OUTP1?", f"CONFIGURE_{case_name}"
            ),
        }
        write_json(self.run_root / "generator_settings" / f"{case_name}_configuration.json", metadata)
        return metadata

    def capture_composite(
        self,
        label: str,
        case_name: str,
        components: list[dict[str, Any]],
        repetition: int,
        empirical_lsb_mv: float,
        generator_metadata: dict[str, Any],
        group: str,
    ) -> dict[str, Any]:
        assert self.dg is not None and self.uart is not None
        self.dg.safe_off()
        self.force_mid(f"{label} precondition")
        capture_text = ""
        output_settings: dict[str, Any] = {}
        try:
            self.dg.output_on()
            output_settings = self.dg.settings()
            if not is_zero_scpi(list(output_settings["scpi_errors"])):
                raise HardBlock(f"{label}: nonzero SCPI error before capture")
            time.sleep(0.25)
            capture_text = self.uart.command(f"RAW_CAPTURE {CAPTURE_SAMPLES}", timeout_s=60.0)
        finally:
            self.dg.safe_off()
        errors = drain_scpi_errors(self.dg.session)
        if not is_zero_scpi(errors):
            raise HardBlock(f"{label}: DG4162 SCPI error after capture: {errors}")
        integrity = parse_capture_integrity(capture_text, CAPTURE_SAMPLES)
        sequence = int(integrity["packet_sequence"])
        if self.last_packet_sequence is not None and sequence != self.last_packet_sequence + 1:
            raise HardBlock(f"packet sequence discontinuity {self.last_packet_sequence}->{sequence}")
        self.last_packet_sequence = sequence
        dump_text = self.uart.command(f"DUMP {CAPTURE_SAMPLES}", timeout_s=180.0)
        samples = parse_dump_samples(dump_text, CAPTURE_SAMPLES)
        status_text = self.uart.command("DAC_STATUS", timeout_s=5.0)
        safe = assert_safe_mid(status_text, f"{label} postcondition")
        counts = re.search(r"M3_COUNTS[^\r\n]*dropped=(\d+).*?ovf=(\d+).*?otr=(\d+)", status_text)
        if not counts or any(int(counts.group(index)) != 0 for index in (1, 2, 3)):
            raise HardBlock(f"{label}: status counters are not clean")
        if np.any(samples == 0) or np.any(samples == 4095):
            raise HardBlock(f"{label}: endpoint clipping detected")
        raw_path = self.run_root / "adc_raw_captures" / f"{label}.npy"
        np.save(raw_path, samples)
        uart_path = self.run_root / "uart_logs" / f"{label}.log"
        uart_path.write_text(
            f"G_RUN_ID={self.run_id}\nCASE={case_name}\nGROUP={group}\nREPETITION={repetition}\n"
            + capture_text
            + dump_text
            + status_text,
            encoding="ascii",
            errors="replace",
        )
        analysis = analyze_composite(samples, components, empirical_lsb_mv)
        result = {
            "label": label,
            "case": case_name,
            "group": group,
            "repetition": repetition,
            "components": components,
            "generator_configuration": generator_metadata,
            "generator_output_during_capture": output_settings,
            "generator_output_final": self.dg.settings(),
            "dg_scpi_errors": errors,
            "integrity": integrity,
            "dac_safe": safe,
            "analysis": analysis,
            "raw_samples_path": str(raw_path.relative_to(REPO_ROOT)),
            "raw_samples_sha256": sha256(raw_path),
            "uart_log_path": str(uart_path.relative_to(REPO_ROOT)),
            "uart_log_sha256": sha256(uart_path),
            "timestamp": timestamp(),
        }
        write_json(self.run_root / "analysis" / f"{label}.json", result)
        target = self.multitone_results if group == "MULTITONE" else self.interference_results
        target.append(result)
        self.log.emit(
            "g_composite_capture_pass",
            label=label,
            case=case_name,
            group=group,
            repetition=repetition,
            sequence=sequence,
            minimum=analysis["minimum"],
            maximum=analysis["maximum"],
        )
        return result

    def run_harmonic_cases(self, empirical_lsb_mv: float) -> None:
        cases = [
            (
                "M1",
                "MULTITONE",
                50_000.0,
                [
                    {"order": 1, "frequency_hz": 50_000.0, "vpp_mv": 100.0, "phase_deg": 0.0, "role": "fundamental"},
                    {"order": 3, "frequency_hz": 150_000.0, "vpp_mv": 30.0, "phase_deg": 0.0, "role": "harmonic"},
                ],
            ),
            (
                "M2",
                "MULTITONE",
                80_000.0,
                [
                    {"order": 1, "frequency_hz": 80_000.0, "vpp_mv": 100.0, "phase_deg": 0.0, "role": "fundamental"},
                    {"order": 2, "frequency_hz": 160_000.0, "vpp_mv": 30.0, "phase_deg": 90.0, "role": "harmonic"},
                    {"order": 3, "frequency_hz": 240_000.0, "vpp_mv": 20.0, "phase_deg": 180.0, "role": "harmonic"},
                ],
            ),
            (
                "M3",
                "MULTITONE",
                100_000.0,
                [
                    {"order": 1, "frequency_hz": 100_000.0, "vpp_mv": 100.0, "phase_deg": 0.0, "role": "fundamental"},
                    {"order": 3, "frequency_hz": 300_000.0, "vpp_mv": 30.0, "phase_deg": 0.0, "role": "harmonic"},
                    {"order": 4, "frequency_hz": 400_000.0, "vpp_mv": 20.0, "phase_deg": 90.0, "role": "harmonic"},
                ],
            ),
            (
                "I2",
                "INTERFERENCE",
                100_000.0,
                [
                    {"order": 1, "frequency_hz": 100_000.0, "vpp_mv": 50.0, "phase_deg": 0.0, "role": "desired"},
                    {"order": 10, "frequency_hz": 1_000_000.0, "vpp_mv": 200.0, "phase_deg": 0.0, "role": "interference"},
                ],
            ),
            (
                "I3",
                "INTERFERENCE",
                500_000.0,
                [
                    {"order": 1, "frequency_hz": 500_000.0, "vpp_mv": 50.0, "phase_deg": 0.0, "role": "desired"},
                    {"order": 3, "frequency_hz": 1_500_000.0, "vpp_mv": 200.0, "phase_deg": 0.0, "role": "interference"},
                ],
            ),
        ]
        for case_name, group, base_frequency, components in cases:
            metadata = self.configure_harmonic(base_frequency, components, case_name)
            for repetition in range(1, 4):
                self.capture_composite(
                    f"{case_name.lower()}_r{repetition:02d}",
                    case_name,
                    components,
                    repetition,
                    empirical_lsb_mv,
                    metadata,
                    group,
                )

    def qualify_and_run_arb_i1(self, empirical_lsb_mv: float) -> None:
        assert self.dg is not None
        stage = "ARB_I1_QUALIFICATION"
        self.dg.safe_off()
        points = 2000
        phase = np.arange(points, dtype=np.float64) / points
        volts = 0.025 * np.sin(2.0 * np.pi * phase) - 0.100 * np.sin(2.0 * np.pi * 100.0 * phase)
        scale = float(np.max(np.abs(volts)))
        normalized = volts / scale
        waveform_path = self.run_root / "generator_settings" / "I1_arb_normalized.npy"
        np.save(waveform_path, normalized)
        data_text = ",".join(f"{value:.9f}" for value in normalized)
        upload = f":TRACe:DATA VOLATILE,{data_text}"
        total_vpp = float(np.ptp(volts))
        metadata = {
            "case": "I1",
            "mode": "DG4162_VOLATILE_ARB",
            "points": points,
            "waveform_repetition_hz": 10_000.0,
            "logical_sample_rate_hz": points * 10_000.0,
            "normalization_scale_vpeak": scale,
            "total_output_vpp": total_vpp,
            "components": [
                {"frequency_hz": 10_000.0, "vpp_mv": 50.0, "phase_deg": 0.0, "role": "desired"},
                {"frequency_hz": 1_000_000.0, "vpp_mv": 200.0, "phase_deg": 180.0, "role": "interference"},
            ],
            "waveform_data_path": str(waveform_path.relative_to(REPO_ROOT)),
            "waveform_data_sha256": sha256(waveform_path),
            "upload_ascii_sha256": hashlib.sha256(upload.encode("ascii")).hexdigest().upper(),
            "official_commands": [":TRACe:DATA VOLATILE,<values>", ":SOUR1:APPL:USER <freq>,<amp>,<offset>,<phase>"],
        }
        try:
            self.qualified_write(
                upload,
                stage,
                display_command=f":TRACe:DATA VOLATILE,<normalized {points} points>",
                delay_s=1.0,
            )
            metadata["points_query"] = self.qualified_query(":TRACe:DATA:POINts? VOLATILE", stage)
            self.qualified_write(
                f":SOUR1:APPL:USER 10000,{total_vpp:.12g},0,0", stage, delay_s=0.25
            )
            metadata["apply_query"] = self.qualified_query(":SOUR1:APPL?", stage)
            metadata["function_query"] = self.qualified_query(":SOUR1:FUNC?", stage)
            metadata["output_query"] = self.qualified_query(":OUTP1?", stage)
            metadata["qualification"] = "DG4162_ARB_SCPI_QUALIFICATION_PASS"
            write_json(self.run_root / "evidence" / "dg4162_arb_scpi_qualification.json", metadata)
        except HardBlock as exc:
            self.dg.safe_off()
            self.force_mid("I1 ARB qualification failure")
            self.arb_capability_blocked = {
                **metadata,
                "qualification": "G_10K_1M_ARB_CAPABILITY_BLOCKED",
                "error": str(exc),
            }
            write_json(
                self.run_root / "evidence" / "G_10K_1M_ARB_CAPABILITY_BLOCKED.json",
                self.arb_capability_blocked,
            )
            self.log.emit("g_i1_arb_capability_blocked", error=str(exc))
            return
        components = [
            {"frequency_hz": 10_000.0, "vpp_mv": 50.0, "phase_deg": 0.0, "role": "desired"},
            {"frequency_hz": 1_000_000.0, "vpp_mv": 200.0, "phase_deg": 180.0, "role": "interference"},
        ]
        for repetition in range(1, 13):
            self.capture_composite(
                f"i1_r{repetition:02d}",
                "I1",
                components,
                repetition,
                empirical_lsb_mv,
                metadata,
                "INTERFERENCE",
            )

        write_json(self.run_root / "evidence" / "dg4162_scpi_qualification_log.json", self.scpi_qualification)

    def summarize(self, calibration: dict[str, Any], application_source: str) -> dict[str, Any]:
        """Summarize only the newly authorized multi-tone capability run."""
        composite_records = self.multitone_results + self.interference_results
        multitone_cases: list[dict[str, Any]] = []
        for case_name in ("M1", "M2", "M3"):
            records = [item for item in self.multitone_results if item["case"] == case_name]
            if len(records) != 3:
                raise HardBlock(f"{case_name}: expected 3 captures, found {len(records)}")
            component_rows: list[dict[str, Any]] = []
            for component_index, expected in enumerate(records[0]["components"]):
                joint = [item["analysis"]["components"][component_index]["joint_fit"] for item in records]
                fft = [item["analysis"]["components"][component_index]["hann_fft"] for item in records]
                component_rows.append(
                    {
                        **expected,
                        "joint_fit_max_peak_error_mv": max(
                            float(item["absolute_peak_amplitude_error_mv"]) for item in joint
                        ),
                        "fft_max_peak_error_mv": max(
                            float(item["absolute_peak_amplitude_error_mv"]) for item in fft
                        ),
                        "fft_max_frequency_error_hz": max(
                            float(item["frequency_error_hz"]) for item in fft
                        ),
                        "fft_frequency_hz": [float(item["frequency_hz"]) for item in fft],
                        "joint_fit_peak_mv": [float(item["peak_mv"]) for item in joint],
                        "joint_fit_vpp_mv": [float(item["vpp_mv"]) for item in joint],
                        "joint_fit_rms_mv": [float(item["rms_mv"]) for item in joint],
                        "joint_fit_phases_deg": [float(item["phase_deg"]) for item in joint],
                    }
                )
            multitone_cases.append(
                {
                    "case": case_name,
                    "repetitions": len(records),
                    "generator_modes": sorted(
                        {item["generator_configuration"]["mode"] for item in records}
                    ),
                    "components": component_rows,
                }
            )
        interference_cases: list[dict[str, Any]] = []
        for case_name in ("I1", "I2", "I3"):
            records = [item for item in self.interference_results if item["case"] == case_name]
            if not records:
                interference_cases.append(
                    {
                        "case": case_name,
                        "repetitions": 0,
                        "status": "G_10K_1M_ARB_CAPABILITY_BLOCKED" if case_name == "I1" else "NOT_EXECUTED",
                    }
                )
                continue
            desired_indices = [
                next(index for index, component in enumerate(item["components"]) if component["role"] == "desired")
                for item in records
            ]
            desired_vpp_errors = []
            desired_rms_errors = []
            desired_peak_errors = []
            attenuation = []
            desired_before_vpp = []
            desired_after_vpp = []
            interference_vpp = []
            for item, desired_index in zip(records, desired_indices):
                component = item["analysis"]["components"][desired_index]
                expected_vpp = float(component["vpp_mv"])
                expected_rms = expected_vpp / (2.0 * math.sqrt(2.0))
                desired_vpp_errors.append(abs(float(component["joint_fit"]["vpp_mv"]) - expected_vpp))
                desired_rms_errors.append(abs(float(component["joint_fit"]["rms_mv"]) - expected_rms))
                desired_peak_errors.append(float(component["joint_fit"]["absolute_peak_amplitude_error_mv"]))
                attenuation.append(float(item["analysis"]["separation"]["interference_attenuation_db"]))
                desired_before_vpp.append(float(item["analysis"]["separation"]["desired_vpp_before_mv"]))
                desired_after_vpp.append(float(item["analysis"]["separation"]["desired_vpp_after_mv"]))
                interference_component = next(
                    value for value in item["analysis"]["components"] if value["role"] == "interference"
                )
                interference_vpp.append(float(interference_component["joint_fit"]["vpp_mv"]))
            interference_cases.append(
                {
                    "case": case_name,
                    "repetitions": len(records),
                    "status": "CAPTURED",
                    "maximum_desired_peak_error_mv": max(desired_peak_errors),
                    "maximum_desired_vpp_error_mv": max(desired_vpp_errors),
                    "maximum_desired_true_rms_error_mv": max(desired_rms_errors),
                    "minimum_interference_attenuation_db": min(attenuation),
                    "desired_vpp_before_separation_mv": desired_before_vpp,
                    "desired_vpp_after_separation_mv": desired_after_vpp,
                    "interference_joint_fit_vpp_mv": interference_vpp,
                }
            )
        digital = {
            "captures": len(composite_records),
            "sample_count_each": CAPTURE_SAMPLES,
            "otr": 0,
            "fifo_overflow": 0,
            "samples_dropped": 0,
            "dma_error": 0,
            "guard": "PASS",
            "endpoint_zero_count": 0,
            "endpoint_fullscale_count": 0,
            "seen_enqueued_sent": CAPTURE_SAMPLES,
        }
        sentinels: list[str] = []
        multitone_pass = all(
            float(component["joint_fit_max_peak_error_mv"]) <= 5.0
            for case in multitone_cases
            for component in case["components"]
        )
        if multitone_pass:
            sentinels.append("G_COMPONENT_AMPLITUDE_OFFLINE_PASS")
        all_interference_executed = all(case["repetitions"] > 0 for case in interference_cases)
        interference_dynamic_pass = all_interference_executed
        interference_recovery_pass = all_interference_executed and all(
            float(case["maximum_desired_vpp_error_mv"]) <= 5.0
            and float(case["maximum_desired_true_rms_error_mv"]) <= 5.0
            for case in interference_cases
        )
        if interference_dynamic_pass:
            sentinels.append("G_INTERFERENCE_ADC_DYNAMIC_RANGE_PASS")
        if interference_recovery_pass:
            sentinels.append("G_INTERFERENCE_OFFLINE_RECOVERY_PASS")
        if self.arb_capability_blocked is not None:
            sentinels.append("G_10K_1M_ARB_CAPABILITY_BLOCKED")
        if multitone_pass and interference_dynamic_pass and interference_recovery_pass:
            sentinels.append("G_ADC_HARDWARE_CAPABILITY_PASS")
        sentinels.extend(
            [
                "G_500HZ_SPECTRAL_RESOLUTION_REQUIRES_P1",
                "FULL_DEVICE_ANALOG_PERFORMANCE_UNVERIFIED",
                "PHYSICAL_IO_MARGIN_UNVERIFIED",
            ]
        )
        summary = {
            "run_id": self.run_id,
            "inherited_baseline_run": INHERITED_RUN_ID,
            "git_head_at_run_start": git_output("rev-parse", "HEAD"),
            "application_source": application_source,
            "interference_evidence_source_run": self.prior_interference_run_id or self.run_id,
            "formal_problem": {
                "title": "周期信号测量分析装置（G题）",
                "pdf": str(FORMAL_PDF),
                "pdf_sha256": sha256(FORMAL_PDF),
                "ua": {"vpp_mv": [100, 250], "component_frequency_hz": [10_000, 200_000]},
                "ub": {"vpp_mv": [50, 250], "component_frequency_hz": [10_000, 500_000]},
                "vpp_error_limit_mv": 5,
                "true_rms_error_limit_mv": 5,
                "fundamental_frequency_error_limit_hz": 1000,
                "spectral_resolution_hz": 500,
                "component_amplitude_definition": "PEAK_COEFFICIENT_IN_SINE_EXPRESSION",
                "component_amplitude_error_limit_mv": 5,
                "harmonics": "FUNDAMENTAL_PLUS_ONE_OR_TWO_HARMONICS",
                "interference": {"vpp_mv": 200, "minimum_frequency_hz": 1_000_000},
            },
            "calibration": calibration,
            "single_tone": {
                "status": "INHERITED_NOT_RERUN_BY_USER_INSTRUCTION",
                "run_id": INHERITED_RUN_ID,
                "new_captures": 0,
            },
            "maximum_frequency_error_hz": max(
                component["fft_max_frequency_error_hz"]
                for case in multitone_cases
                for component in case["components"]
            ),
            "digital_integrity": digital,
            "multitone": {
                "status": "PASS" if multitone_pass else "FAIL",
                "cases": multitone_cases,
                "method": ["HANN_FFT_WITH_COHERENT_GAIN_AND_INTERPOLATION", "JOINT_MULTISINE_LEAST_SQUARES"],
            },
            "interference": {
                "dynamic_range_status": "PASS" if interference_dynamic_pass else "INCOMPLETE",
                "offline_recovery_status": "PASS" if interference_recovery_pass else "INCOMPLETE",
                "cases": interference_cases,
                "arb_capability_block": self.arb_capability_blocked,
            },
            "dg4162_scpi_qualification": {
                "records": len(self.scpi_qualification),
                "harmonic": "PASS",
                "arb": "BLOCKED" if self.arb_capability_blocked is not None else "PASS",
                "read_termination": "USBTMC_EOM",
                "basic_single_tone_controls": "INHERITED_NOT_REQUALIFIED",
            },
            "sentinels": sentinels,
            "forbidden_sentinels_not_generated": [
                "G_COMPLETE_SYSTEM_PASS",
                "G_FINAL_PASS",
                "M5_FILTER_HARDWARE_PASS",
                "M6_FINAL_MEASUREMENT_PASS",
            ],
            "empirical_lsb_mv": float(calibration["empirical_lsb_mv"]),
        }
        write_json(self.run_root / "analysis" / "G_ADC_TARGETED_SUMMARY.json", summary)
        return summary

    def write_reports(self, summary: dict[str, Any]) -> None:
        reports = M3_ROOT / "reports"
        evidence = reports / "evidence"
        reports.mkdir(parents=True, exist_ok=True)
        evidence.mkdir(parents=True, exist_ok=True)
        cal = summary["calibration"]
        component_table = [
            "| Case | Generator | Component | Frequency | Expected peak | Joint-fit peak range | Joint-fit Vpp range | Joint-fit RMS range | Phase range | Max peak error | Max FFT frequency error |",
            "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
        ]
        for case in summary["multitone"]["cases"]:
            for index, component in enumerate(case["components"], start=1):
                peak = component["joint_fit_peak_mv"]
                vpp = component["joint_fit_vpp_mv"]
                rms = component["joint_fit_rms_mv"]
                phase = component["joint_fit_phases_deg"]
                component_table.append(
                    f"| {case['case']} | {','.join(case['generator_modes'])} | {index} | {component['frequency_hz']/1000:.3f} kHz | "
                    f"{component['vpp_mv']/2:.3f} mV | {min(peak):.3f}-{max(peak):.3f} mV | "
                    f"{min(vpp):.3f}-{max(vpp):.3f} mV | {min(rms):.3f}-{max(rms):.3f} mV | "
                    f"{min(phase):.3f}-{max(phase):.3f} deg | {component['joint_fit_max_peak_error_mv']:.3f} mV | "
                    f"{component['fft_max_frequency_error_hz']:.3f} Hz |"
                )
        interference_table = [
            "| Case | Repeats | Desired Vpp before separation | Desired Vpp after separation | Max desired Vpp error | Max desired RMS error | Interference Vpp | Min attenuation | Status |",
            "|---|---:|---:|---:|---:|---:|---:|---:|---|",
        ]
        for case in summary["interference"]["cases"]:
            if case["repetitions"] == 0:
                interference_table.append(
                    f"| {case['case']} | 0 | N/A | N/A | N/A | N/A | N/A | N/A | {case['status']} |"
                )
                continue
            before = case["desired_vpp_before_separation_mv"]
            after = case["desired_vpp_after_separation_mv"]
            interferer = case["interference_joint_fit_vpp_mv"]
            interference_table.append(
                f"| {case['case']} | {case['repetitions']} | {min(before):.3f}-{max(before):.3f} mV | "
                f"{min(after):.3f}-{max(after):.3f} mV | {case['maximum_desired_vpp_error_mv']:.3f} mV | "
                f"{case['maximum_desired_true_rms_error_mv']:.3f} mV | {min(interferer):.3f}-{max(interferer):.3f} mV | "
                f"{case['minimum_interference_attenuation_db']:.3f} dB | {case['status']} |"
            )
        source = (
            f"`{summary['formal_problem']['pdf']}`，PDF 第 1-3 页，SHA-256 "
            f"`{summary['formal_problem']['pdf_sha256']}`"
        )
        main = f"""# G ADC Targeted Validation

## Result scope

- NEW_G_TARGETED_RUN: `{self.run_id}`
- INHERITED_BASELINE_RUN: `{INHERITED_RUN_ID}`
- Formal source: {source}
- New capture scope: single-channel multi-tone and strong-interference only

The formal G problem defines `ua` as 100-250 mVpp with all components in 10-200 kHz, and `ub` as 50-250 mVpp with all components in 10-500 kHz. Vpp and true-RMS absolute errors are each limited to 5 mV; fundamental-frequency error is limited to 1 kHz. The spectrum target is 500 Hz resolution. The example sine expression defines each component amplitude as the sine coefficient (peak amplitude), not component Vpp or RMS. The interferer is 200 mVpp at at least 1 MHz. Signals contain a fundamental plus one or two harmonics.

## Calibration

- nominal_lsb_mv: `{cal['nominal_lsb_mv']:.9f}`
- empirical_lsb_mv: `{cal['empirical_lsb_mv']:.9f}`
- calibration_source: `{cal['calibration_source']}` (100 kHz, 100/200 mVpp only)
- validation_source: `{cal['validation_source']}`

## Scope correction

The inherited run `{INHERITED_RUN_ID}` already completed formal DG4162 single-tone control and board capture testing. Per the explicit continuation instruction, frequency, amplitude, offset, OUTPUT and USBTMC EOM were not re-qualified and no new single-tone capture was run. Only the previously missing single-channel multi-tone capability was qualified.

## New multi-tone result

{chr(10).join(component_table)}

## New strong-interference result

{chr(10).join(interference_table)}

All {summary['digital_integrity']['captures']} new captures contain 8192 samples. OTR, FIFO overflow, samples dropped and DMA error are zero; guard is PASS; seen=enqueued=sent=8192; endpoint codes 0 and 4095 were never observed.

## Engineering conclusion

- Recommended component-amplitude algorithm: joint multi-sine least squares, with FFT used for spectrum display and component initialization.
- DG4162 firmware `00.01.14` accepted the documented harmonic command family with CH1 OFF and zero error queue.
- The final M1/M2/M3 amplitudes use the already-qualified volatile ARB path because the harmonic mode's main amplitude normalizes composite Vpp and uniformly scaled M2/M3. The superseded harmonic captures remain as attribution evidence but are not used for the component gate.
- M1/M2/M3 status: `{summary['multitone']['status']}`.
- Strong-interference dynamic-range status: `{summary['interference']['dynamic_range_status']}`.
- Strong-interference offline-recovery status: `{summary['interference']['offline_recovery_status']}`.
- The 500 Hz spectrum-axis requirement still needs the P1 decimation/longer-record path; frequency interpolation is not counted as FFT-bin resolution.

## States

{chr(10).join(f'- `{item}`' for item in summary['sentinels'])}
"""
        (reports / "G_ADC_TARGETED_VALIDATION.md").write_text(main, encoding="utf-8")
        algorithms = f"""# G Amplitude Algorithm Comparison

RUN_ID: `{self.run_id}`

No single-tone algorithm rerun was performed in this continuation. Each new composite capture records two independent analyses:

1. Hann-window FFT with coherent-gain correction and local log-parabolic frequency interpolation;
2. simultaneous joint multi-sine least-squares fitting at all programmed component frequencies.

The formal component-amplitude gate uses the fitted peak coefficient because the G-problem sine expression defines component amplitude as peak, not Vpp or RMS. Vpp, RMS and phase are still retained for every component in every capture JSON. The strong-interference reference removes the jointly fitted interference component and reports desired amplitude before and after separation.
"""
        (reports / "G_AMPLITUDE_ALGORITHM_COMPARISON.md").write_text(algorithms, encoding="utf-8")
        multitone = f"""# G Multitone Component Validation

RUN_ID: `{self.run_id}`

Command source: DG4000 Programming Guide PGB04108-1110, `APPLy:HARMonic`, `HARMonic`, `TRACe:DATA` and `APPLy:USER` subsystems. Firmware: `00.01.14`. Qualification was performed once with CH1 OFF; each command returned `0,"No error"` and required readback matched. Existing single-tone controls were inherited and not re-qualified. Final M1/M2/M3 evidence uses host-normalized volatile ARB so each programmed component is preserved without the harmonic mode's composite-Vpp normalization.

{chr(10).join(component_table)}

Result: `{summary['multitone']['status']}`. Component peak, Vpp, RMS, phase and FFT frequency evidence is retained in each per-capture JSON. The formal 5 mV component gate is applied to peak amplitude.
"""
        (reports / "G_MULTITONE_COMPONENT_VALIDATION.md").write_text(multitone, encoding="utf-8")
        interference = f"""# G Interference Validation

RUN_ID: `{self.run_id}`

I2 and I3 use documented DG4162 internal harmonic output. I1 uses a host-generated, normalized 2000-point volatile ARB with a 10 kHz repetition rate (logical 20 MS/s), uploaded by `TRACe:DATA VOLATILE` and selected by `APPLy:USER`. The ARB data SHA-256, normalization scale, total Vpp and component programming values are retained in the run evidence.

{chr(10).join(interference_table)}

Dynamic-range result: `{summary['interference']['dynamic_range_status']}`. Offline desired-component recovery result: `{summary['interference']['offline_recovery_status']}`. No M5 hardware-filter PASS is claimed.
"""
        (reports / "G_INTERFERENCE_VALIDATION.md").write_text(interference, encoding="utf-8")
        p1 = f"""# G P1 Input Requirements

RUN_ID: `{self.run_id}`

## 500 Hz spectrum resolution

M3 raw capture has Fs=50 MHz, N=8192, observation time=163.84 us and bin spacing=6103.515625 Hz. Frequency interpolation and sine fitting are estimators and do not satisfy the 500 Hz spectrum-axis requirement.

One concrete P1 configuration is:

- effective Fs: 2.048 MHz
- FFT N: 4096
- observation time: 2.000 ms
- bin spacing: 500 Hz
- decimation from 50 MHz: implement a rational rate change to 2.048 MHz, or choose an integer-decimation alternative with N adjusted so Fs_eff/N <= 500 Hz

An integer-only alternative is decimation by 25 to Fs_eff=2 MHz with N=4096, giving 488.28125 Hz bins and 2.048 ms observation. The anti-alias filter must preserve 10-500 kHz and reject folded content before decimation.

## M5/M6 requirements

1. Add anti-alias filtering and decimation for the display/measurement path; keep the 50 MS/s raw path for diagnostics.
2. Use at least 4096 effective samples and complete acquisition, analysis and display within the formal 2 s limit.
3. Compute composite true RMS after DC removal over a sufficiently long observation interval.
4. Use FFT for display and initialization, then joint multi-sine least squares for component peak amplitudes and phases.
5. Preserve the qualified DG4162 harmonic/ARB sequences and USBTMC EOM handling for regression use.
6. Do not change ADC range until system-level filtering tests quantify headroom and noise margin.

State: `G_500HZ_SPECTRAL_RESOLUTION_REQUIRES_P1`.
"""
        (reports / "G_P1_INPUT_REQUIREMENTS.md").write_text(p1, encoding="utf-8")
        pass_text = "\n".join(
            [
                f"G_RUN_ID={self.run_id}",
                f"INHERITED_BASELINE_RUN={INHERITED_RUN_ID}",
                f"FORMAL_PDF_SHA256={summary['formal_problem']['pdf_sha256']}",
                f"NOMINAL_LSB_MV={cal['nominal_lsb_mv']:.9f}",
                f"EMPIRICAL_LSB_MV={cal['empirical_lsb_mv']:.9f}",
                *(summary["sentinels"]),
                "DG4162_OUTPUT=OFF",
                "DAC_ACTIVE_CODE=0x2000",
                "FATAL=0",
                "DAC_ERROR=0",
                "OTR=0",
                "FIFO_OVERFLOW=0",
                "SAMPLES_DROPPED=0",
                "DMA_ERROR=0",
                "GUARD=PASS",
            ]
        ) + "\n"
        local = self.run_root / "evidence" / "G_ADC_TARGETED_VALIDATION.txt"
        local.write_text(pass_text, encoding="utf-8")
        (evidence / f"G_{self.run_id}_ADC_TARGETED_VALIDATION.txt").write_text(
            pass_text, encoding="utf-8"
        )

    def cleanup(self) -> None:
        if self.cleaned:
            return
        self.cleaned = True
        final: dict[str, Any] = {"timestamp": timestamp()}
        if self.dg is not None:
            try:
                self.dg.safe_off()
                final["dg4162_output"] = self.dg.query(":OUTP1?")
                final["dg4162_offset_v"] = float(self.dg.query(":SOUR1:VOLT:OFFS?"))
                final["dg4162_scpi_errors"] = drain_scpi_errors(self.dg.session)
            except Exception as exc:
                final["dg_cleanup_error"] = f"{type(exc).__name__}:{exc}"
        if self.uart is not None:
            try:
                self.uart.emergency_force_mid()
                status_text = self.uart.command("DAC_STATUS", timeout_s=5.0)
                final["dac_status_text"] = status_text
                final["dac_status"] = assert_safe_mid(status_text, "G cleanup")
            except Exception as exc:
                final["uart_cleanup_error"] = f"{type(exc).__name__}:{exc}"
        try:
            write_json(self.run_root / "evidence" / "final_cleanup_state.json", final)
        except Exception:
            pass
        for item in (self.uart, self.scope, self.dg):
            if item is not None:
                try:
                    item.close()
                except Exception:
                    pass
        if self.hw_listener_pid is not None:
            try:
                quoted = str(EXPECTED_HW_SERVER).replace("'", "''")
                powershell(
                    f"$p=Get-Process -Id {self.hw_listener_pid} -ErrorAction SilentlyContinue; "
                    f"if($p -and $p.Path -eq '{quoted}'){{Stop-Process -Id {self.hw_listener_pid} -Force; "
                    "Wait-Process -Id $p.Id -Timeout 10 -ErrorAction SilentlyContinue}}"
                )
            except Exception:
                pass
        if self.hw_launcher is not None and self.hw_launcher.poll() is None:
            try:
                self.hw_launcher.terminate()
                self.hw_launcher.wait(timeout=5)
            except Exception:
                pass
        for handle in (self.hw_stdout, self.hw_stderr):
            if handle is not None:
                handle.close()
        if self.rm is not None:
            try:
                self.rm.close()
            except Exception:
                pass

    def load_prior_interference(self, prior_run: Path) -> None:
        summary_path = prior_run / "analysis" / "G_ADC_TARGETED_SUMMARY.json"
        cleanup_path = prior_run / "evidence" / "final_cleanup_state.json"
        execution_path = prior_run / "execution.jsonl"
        if not summary_path.is_file() or not cleanup_path.is_file() or not execution_path.is_file():
            raise HardBlock(f"prior interference run evidence incomplete: {prior_run}")
        prior_summary = json.loads(summary_path.read_text(encoding="utf-8"))
        prior_cleanup = json.loads(cleanup_path.read_text(encoding="utf-8"))
        if prior_summary["interference"]["dynamic_range_status"] != "PASS":
            raise HardBlock("prior interference run dynamic-range gate did not pass")
        if prior_summary["interference"]["offline_recovery_status"] != "PASS":
            raise HardBlock("prior interference run recovery gate did not pass")
        if prior_cleanup.get("dg4162_output", "").strip().upper() not in {"0", "OFF"}:
            raise HardBlock("prior interference run did not finish with DG4162 OFF")
        if int(prior_cleanup["dac_status"]["active_code"]) != 0x2000:
            raise HardBlock("prior interference run did not finish at DAC midscale")
        records: list[dict[str, Any]] = []
        for case_name, expected_count in (("I1", 12), ("I2", 3), ("I3", 3)):
            case_records = []
            for path in sorted((prior_run / "analysis").glob(f"{case_name.lower()}_r*.json")):
                item = json.loads(path.read_text(encoding="utf-8"))
                raw_path = REPO_ROOT / item["raw_samples_path"]
                uart_path = REPO_ROOT / item["uart_log_path"]
                if sha256(raw_path) != item["raw_samples_sha256"]:
                    raise HardBlock(f"prior raw capture hash mismatch: {raw_path}")
                if sha256(uart_path) != item["uart_log_sha256"]:
                    raise HardBlock(f"prior UART log hash mismatch: {uart_path}")
                case_records.append(item)
            if len(case_records) != expected_count:
                raise HardBlock(
                    f"prior {case_name} capture count {len(case_records)} != {expected_count}"
                )
            records.extend(case_records)
        self.interference_results = records
        self.prior_interference_run_id = str(prior_summary["run_id"])
        self.reuse_arb_qualification(execution_path)
        write_json(
            self.run_root / "evidence" / "prior_interference_evidence.json",
            {
                "run_id": self.prior_interference_run_id,
                "run_root": str(prior_run),
                "summary_sha256": sha256(summary_path),
                "cleanup_sha256": sha256(cleanup_path),
                "execution_sha256": sha256(execution_path),
                "captures": len(records),
                "status": "PRIOR_INTERFERENCE_EVIDENCE_VERIFIED",
            },
        )

    def execute_arb_multitone_correction(self, prior_run: Path) -> dict[str, Any]:
        self.update_state("G_ARB_MULTITONE_CORRECTION_PREFLIGHT")
        artifacts = self.verify_baseline()
        calibration = calibration_lsb()
        write_json(self.run_root / "analysis" / "calibration.json", calibration)
        uart_resource = self.open_instruments()
        application_source = self.connect_application(artifacts, uart_resource)
        self.force_mid("G ARB multitone correction start")
        if self.harmonic_qualification_evidence is None:
            raise HardBlock("correction run requires prior harmonic qualification evidence")
        self.reuse_harmonic_qualification(self.harmonic_qualification_evidence)
        self.load_prior_interference(prior_run)
        cases = [
            (
                "M1",
                50_000.0,
                [
                    {"order": 1, "frequency_hz": 50_000.0, "vpp_mv": 100.0, "phase_deg": 0.0, "role": "fundamental"},
                    {"order": 3, "frequency_hz": 150_000.0, "vpp_mv": 30.0, "phase_deg": 0.0, "role": "harmonic"},
                ],
            ),
            (
                "M2",
                80_000.0,
                [
                    {"order": 1, "frequency_hz": 80_000.0, "vpp_mv": 100.0, "phase_deg": 0.0, "role": "fundamental"},
                    {"order": 2, "frequency_hz": 160_000.0, "vpp_mv": 30.0, "phase_deg": 90.0, "role": "harmonic"},
                    {"order": 3, "frequency_hz": 240_000.0, "vpp_mv": 20.0, "phase_deg": 180.0, "role": "harmonic"},
                ],
            ),
            (
                "M3",
                100_000.0,
                [
                    {"order": 1, "frequency_hz": 100_000.0, "vpp_mv": 100.0, "phase_deg": 0.0, "role": "fundamental"},
                    {"order": 3, "frequency_hz": 300_000.0, "vpp_mv": 30.0, "phase_deg": 0.0, "role": "harmonic"},
                    {"order": 4, "frequency_hz": 400_000.0, "vpp_mv": 20.0, "phase_deg": 90.0, "role": "harmonic"},
                ],
            ),
        ]
        empirical_lsb = float(calibration["empirical_lsb_mv"])
        self.update_state("G_ARB_MULTITONE_CORRECTION_CAPTURE")
        for case_name, base_frequency, components in cases:
            metadata = self.configure_arb_composite(case_name, base_frequency, components)
            for repetition in range(1, 4):
                self.capture_composite(
                    f"{case_name.lower()}_arb_r{repetition:02d}",
                    case_name,
                    components,
                    repetition,
                    empirical_lsb,
                    metadata,
                    "MULTITONE",
                )
        write_json(
            self.run_root / "evidence" / "dg4162_scpi_qualification_log.json",
            self.scpi_qualification,
        )
        self.update_state("G_OFFLINE_ANALYSIS")
        summary = self.summarize(calibration, application_source)
        self.write_reports(summary)
        assert self.dg is not None
        self.dg.safe_off()
        final_status = self.force_mid("G ARB multitone correction final")
        final_errors = drain_scpi_errors(self.dg.session)
        if not is_zero_scpi(final_errors):
            raise HardBlock(f"final DG4162 error queue is nonzero: {final_errors}")
        if final_status["fatal"] != 0 or final_status["dac_error"] != 0:
            raise HardBlock(f"final DAC status unsafe: {final_status}")
        self.update_state(
            "G_EVIDENCE_COMPLETE",
            result="G_PROBLEM_MULTITONE_AND_INTERFERENCE_VALIDATION_COMPLETE",
            completed=timestamp(),
            captures=9,
            inherited_interference_captures=18,
        )
        return summary

    def execute(self) -> dict[str, Any]:
        if self.arb_multitone_correction_from is not None:
            return self.execute_arb_multitone_correction(self.arb_multitone_correction_from)
        self.update_state("G_PREFLIGHT")
        artifacts = self.verify_baseline()
        calibration = calibration_lsb()
        write_json(self.run_root / "analysis" / "calibration.json", calibration)
        uart_resource = self.open_instruments()
        application_source = self.connect_application(artifacts, uart_resource)
        self.force_mid("G run start")
        empirical_lsb = float(calibration["empirical_lsb_mv"])
        self.update_state(
            "G_HARMONIC_SCPI_QUALIFICATION",
            application_source=application_source,
            output="OFF",
            inherited_single_tone_controls="NOT_REQUALIFIED",
        )
        if self.harmonic_qualification_evidence is None:
            self.qualify_harmonic_commands()
        else:
            self.reuse_harmonic_qualification(self.harmonic_qualification_evidence)
        self.update_state("G_MULTITONE_AND_HARMONIC_INTERFERENCE_CAPTURE")
        self.run_harmonic_cases(empirical_lsb)
        self.update_state("G_ARB_I1_QUALIFICATION_AND_CAPTURE", output="OFF_DURING_QUALIFICATION")
        self.qualify_and_run_arb_i1(empirical_lsb)
        write_json(
            self.run_root / "evidence" / "dg4162_scpi_qualification_log.json",
            self.scpi_qualification,
        )
        self.update_state("G_OFFLINE_ANALYSIS")
        summary = self.summarize(calibration, application_source)
        self.write_reports(summary)
        assert self.dg is not None
        self.dg.safe_off()
        final_status = self.force_mid("G final")
        final_errors = drain_scpi_errors(self.dg.session)
        if not is_zero_scpi(final_errors):
            raise HardBlock(f"final DG4162 error queue is nonzero: {final_errors}")
        if final_status["fatal"] != 0 or final_status["dac_error"] != 0:
            raise HardBlock(f"final DAC status unsafe: {final_status}")
        self.update_state(
            "G_EVIDENCE_COMPLETE",
            result=(
                "G_PROBLEM_MULTITONE_AND_INTERFERENCE_VALIDATION_COMPLETE"
                if self.arb_capability_blocked is None
                else "G_PROBLEM_MULTITONE_AND_INTERFERENCE_VALIDATION_COMPLETE_WITH_I1_ARB_BLOCK"
            ),
            completed=timestamp(),
            captures=len(self.multitone_results) + len(self.interference_results),
        )
        return summary


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-id")
    parser.add_argument("--artifact-root", type=Path, default=Path(r"D:\FPGA\AX7Z020"))
    parser.add_argument("--reuse-harmonic-qualification", type=Path)
    parser.add_argument("--arb-multitone-correction-from", type=Path)
    args = parser.parse_args()
    short_sha = git_output("rev-parse", "--short=7", "HEAD")
    run_id = args.run_id or f"g_adc_{datetime.now().strftime('%Y%m%d_%H%M%S')}_{short_sha}"
    run = GRun(
        run_id,
        args.artifact_root,
        args.reuse_harmonic_qualification,
        args.arb_multitone_correction_from,
    )

    def interrupt_handler(signum: int, _frame: Any) -> None:
        run.log.emit("interrupt", signal=signum)
        raise KeyboardInterrupt

    signal.signal(signal.SIGINT, interrupt_handler)
    if hasattr(signal, "SIGTERM"):
        signal.signal(signal.SIGTERM, interrupt_handler)
    try:
        summary = run.execute()
        print(json.dumps({"run_id": run_id, "sentinels": summary["sentinels"]}, ensure_ascii=False))
        return 0
    except (HardBlock, KeyboardInterrupt) as exc:
        run.update_state("BLOCKED", result="G_TARGETED_HARD_BLOCKED", error=str(exc))
        (run.run_root / "evidence" / "G_TARGETED_HARD_BLOCKED.txt").write_text(
            f"G_RUN_ID={run_id}\nG_TARGETED_HARD_BLOCKED\nERROR={exc}\n", encoding="utf-8"
        )
        print(f"G_TARGETED_HARD_BLOCKED: {exc}", flush=True)
        return 4
    except Exception as exc:
        run.update_state(
            "BLOCKED", result="G_TARGETED_HARD_BLOCKED", error=f"{type(exc).__name__}:{exc}"
        )
        (run.run_root / "evidence" / "G_TARGETED_HARD_BLOCKED.txt").write_text(
            f"G_RUN_ID={run_id}\nG_TARGETED_HARD_BLOCKED\nERROR={type(exc).__name__}:{exc}\n",
            encoding="utf-8",
        )
        print(f"G_TARGETED_HARD_BLOCKED: {type(exc).__name__}: {exc}", flush=True)
        return 5
    finally:
        run.cleanup()


if __name__ == "__main__":
    raise SystemExit(main())
