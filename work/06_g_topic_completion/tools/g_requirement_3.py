#!/usr/bin/env python3
"""Deterministic waveform and safety core for G-topic requirement 3.

Importing this module never opens VISA, serial, JTAG, or any instrument.  Real
I/O is available only through explicitly constructed classes and is guarded by
the caller's R3-H0 confirmation.
"""

from __future__ import annotations

import csv
import hashlib
import json
import math
import re
import subprocess
import tempfile
import time
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterable, Protocol

import numpy as np


TOOLS_DIR = Path(__file__).resolve().parent
WORK_DIR = TOOLS_DIR.parent
CONFIG_DIR = WORK_DIR / "config"
MATRIX_PATH = CONFIG_DIR / "G_REQUIREMENT_3_MATRIX.csv"
AWG_CAPABILITY_PATH = CONFIG_DIR / "G_REQUIREMENT_3_AWG_CAPABILITY.json"
ADC_SAFETY_PATH = CONFIG_DIR / "G_REQUIREMENT_3_ADC_SAFETY.json"
DIAGNOSTIC_AUDIT_PATH = CONFIG_DIR / "G_REQUIREMENT_3_DIAGNOSTIC_AUDIT.json"
THRESHOLDS_PATH = CONFIG_DIR / "G_REQUIREMENT_3_THRESHOLDS.json"

H0_CONFIRMATION = "R3-H0确认，可以开始第三问低幅安全测试"
CALIBRATION_VERSION = "DGSET-700AE106"
CALIBRATION_CRC32 = "AB6EB214"
FIXED_ELF_SHA256 = "42667ba91da76ecb1f4ff0f89ad249af5c0bfc0d886d377bee85a4f9e005e3a2"
SCPI_FINITE_DECIMAL_RE = re.compile(
    r"^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$"
)


class R3Error(RuntimeError):
    """Base class for fail-closed requirement-3 errors."""


class ContractError(R3Error):
    """A frozen mathematical or safety contract was violated."""


class InstrumentError(R3Error):
    """An instrument command or readback failed."""


class UartError(R3Error):
    """The fixed ELF UART protocol failed or was incomplete."""


def parse_scpi_frequency_readback(raw: str, expected_hz: float) -> dict[str, Any]:
    """Parse a finite positive SCPI decimal and derive its displayed LSB.

    Decimal preserves both trailing zeroes and the exponent, so scientific
    notation such as ``2.777778E+4`` correctly has a 0.01 Hz resolution.
    The epsilon covers only binary-float conversion at the comparison edge.
    """
    text = str(raw).strip()
    if not SCPI_FINITE_DECIMAL_RE.fullmatch(text):
        raise InstrumentError(f"invalid generator frequency readback: {text!r}")
    try:
        decimal_value = Decimal(text)
    except InvalidOperation as exc:
        raise InstrumentError(
            f"invalid generator frequency readback: {text!r}"
        ) from exc
    value_hz = float(decimal_value)
    if not decimal_value.is_finite() or not math.isfinite(value_hz) or value_hz <= 0.0:
        raise InstrumentError(
            f"generator frequency readback must be finite and positive: {text!r}"
        )
    if not math.isfinite(expected_hz) or expected_hz <= 0.0:
        raise ContractError("expected generator repetition frequency is invalid")
    resolution_decimal = Decimal(1).scaleb(decimal_value.as_tuple().exponent)
    resolution_hz = float(resolution_decimal)
    epsilon_hz = 4.0 * max(math.ulp(value_hz), math.ulp(expected_hz))
    tolerance_hz = 0.5 * resolution_hz + epsilon_hz
    error_hz = abs(value_hz - expected_hz)
    return {
        "raw": text,
        "value_hz": value_hz,
        "resolution_hz": resolution_hz,
        "epsilon_hz": epsilon_hz,
        "tolerance_hz": tolerance_hz,
        "error_hz": error_hz,
        "within_tolerance": error_hz <= tolerance_hz,
    }


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def canonical_json_bytes(value: Any) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True,
                      separators=(",", ":")).encode("utf-8")


def load_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8") as handle:
        value = json.load(handle)
    if not isinstance(value, dict):
        raise ContractError(f"JSON object required: {path}")
    return value


@dataclass(frozen=True)
class Tone:
    harmonic: int
    frequency_hz: int
    ratio: float
    phase_deg: float


@dataclass(frozen=True)
class R3Case:
    case_id: str
    f1_hz: int
    tones: tuple[Tone, ...]
    interference_hz: int
    interference_phase_deg: float
    target_ub_upp_mv: float
    interference_upp_mv: float

    @property
    def all_frequencies_hz(self) -> tuple[int, ...]:
        return tuple(t.frequency_hz for t in self.tones) + (self.interference_hz,)


@dataclass(frozen=True)
class Grid:
    points: int
    gcd_hz: int
    duration_multiple: int
    duration_s: float
    effective_sample_rate_hz: float
    repetition_frequency_hz: float
    cycles_per_component: dict[str, int]
    samples_per_highest_tone: float
    phase_closure_error_rad: float


def _required_float(row: dict[str, str], key: str) -> float:
    value = row.get(key, "").strip()
    if not value:
        raise ContractError(f"matrix field {key} is required")
    number = float(value)
    if not math.isfinite(number):
        raise ContractError(f"matrix field {key} is not finite")
    return number


def _optional_tone(row: dict[str, str], prefix: str, f1_hz: int) -> Tone | None:
    number_text = row.get(f"{prefix}_num", "").strip()
    ratio_text = row.get(f"{prefix}_ratio", "").strip()
    phase_text = row.get(f"{prefix}_phase_deg", "").strip()
    if not number_text and not ratio_text and not phase_text:
        return None
    if not number_text or not ratio_text or not phase_text:
        raise ContractError(f"partial {prefix} specification in {row.get('case_id')}")
    harmonic = int(number_text)
    ratio = float(ratio_text)
    phase = float(phase_text)
    if harmonic <= 1 or ratio <= 0.0:
        raise ContractError(f"invalid {prefix} in {row.get('case_id')}")
    return Tone(harmonic, harmonic * f1_hz, ratio, phase)


def load_matrix(path: Path = MATRIX_PATH) -> list[R3Case]:
    expected_fields = [
        "case_id", "f1_hz", "h1_num", "h1_ratio", "h1_phase_deg",
        "h2_num", "h2_ratio", "h2_phase_deg", "f0_phase_deg",
        "fJ_hz", "fJ_phase_deg", "ub_upp_mv", "uJ_upp_mv",
    ]
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        if reader.fieldnames != expected_fields:
            raise ContractError(f"matrix fields differ: {reader.fieldnames}")
        rows = list(reader)
    if len(rows) != 12:
        raise ContractError(f"matrix must contain exactly 12 cases, got {len(rows)}")

    cases: list[R3Case] = []
    for index, row in enumerate(rows, 1):
        expected_id = f"R3_{index:03d}"
        if row["case_id"] != expected_id:
            raise ContractError(f"expected {expected_id}, got {row['case_id']}")
        f1_hz = int(_required_float(row, "f1_hz"))
        fundamental = Tone(1, f1_hz, 1.0, _required_float(row, "f0_phase_deg"))
        tones = [fundamental]
        for prefix in ("h1", "h2"):
            tone = _optional_tone(row, prefix, f1_hz)
            if tone is not None:
                tones.append(tone)
        case = R3Case(
            case_id=expected_id,
            f1_hz=f1_hz,
            tones=tuple(tones),
            interference_hz=int(_required_float(row, "fJ_hz")),
            interference_phase_deg=_required_float(row, "fJ_phase_deg"),
            target_ub_upp_mv=_required_float(row, "ub_upp_mv"),
            interference_upp_mv=_required_float(row, "uJ_upp_mv"),
        )
        if case.interference_upp_mv != 200.0:
            raise ContractError(f"{case.case_id}: uJ Upp is not frozen at 200 mV")
        cases.append(case)
    if len({case.case_id for case in cases}) != len(cases):
        raise ContractError("duplicate case_id")
    return cases


def _gcd_many(values: Iterable[int]) -> int:
    result = 0
    for value in values:
        if value <= 0:
            raise ContractError("frequencies must be positive integer Hz")
        result = math.gcd(result, value)
    if result <= 0:
        raise ContractError("empty frequency set")
    return result


def search_grid(case: R3Case, capability: dict[str, Any],
                thresholds: dict[str, Any]) -> Grid:
    min_points = int(capability["DG4162_ARB_MIN_POINTS"])
    max_points = int(capability["DG4162_ARB_MAX_POINTS"])
    max_rate = float(capability["DG4162_ARB_MAX_SAMPLE_RATE_HZ"])
    min_spt = float(thresholds["minimum_samples_per_highest_tone"])
    preferred = [n for n in (32768, 16384) if min_points <= n <= max_points]
    if max_points not in preferred:
        preferred.append(max_points)

    frequencies = case.all_frequencies_hz
    gcd_hz = _gcd_many(frequencies)
    highest = max(frequencies)
    for points in preferred:
        numerator = points * gcd_hz
        k_min = max(1, math.ceil(numerator / max_rate - 1e-15))
        k_max = math.floor(numerator / (min_spt * highest) + 1e-15)
        if k_min > k_max:
            continue
        k = k_min
        duration_s = k / gcd_hz
        sample_rate = points / duration_s
        cycles = {str(freq): freq * k // gcd_hz for freq in frequencies}
        if any(freq * k % gcd_hz for freq in frequencies):
            continue
        closure = max(abs(math.remainder(2.0 * math.pi * cycle, 2.0 * math.pi))
                      for cycle in cycles.values())
        samples_per_highest = sample_rate / highest
        if sample_rate > max_rate * (1.0 + 1e-12) or samples_per_highest < min_spt:
            continue
        return Grid(
            points=points,
            gcd_hz=gcd_hz,
            duration_multiple=k,
            duration_s=duration_s,
            effective_sample_rate_hz=sample_rate,
            repetition_frequency_hz=1.0 / duration_s,
            cycles_per_component=cycles,
            samples_per_highest_tone=samples_per_highest,
            phase_closure_error_rad=closure,
        )
    raise ContractError(f"AWG_WAVEFORM_CONSTRUCTION_FAIL {case.case_id}")


def _tone_sum(times: np.ndarray, tones: Iterable[Tone]) -> np.ndarray:
    result = np.zeros(times.shape, dtype=np.float64)
    for tone in tones:
        result += tone.ratio * np.sin(
            2.0 * np.pi * tone.frequency_hz * times + np.deg2rad(tone.phase_deg)
        )
    return result


def _quantize_mv(values_mv: np.ndarray, mv_per_arb_unit: float) -> np.ndarray:
    normalized = values_mv / mv_per_arb_unit
    if float(np.max(np.abs(normalized))) > 1.0 + 1e-12:
        raise ContractError("waveform exceeds common ARB mapping")
    codes = np.rint((np.clip(normalized, -1.0, 1.0) + 1.0) * 8191.5)
    return codes.astype("<u2")


def _dequantize_mv(codes: np.ndarray, mv_per_arb_unit: float) -> np.ndarray:
    return (codes.astype(np.float64) / 8191.5 - 1.0) * mv_per_arb_unit


def _coherent_peak(values: np.ndarray, cycles: int) -> float:
    n = np.arange(values.size, dtype=np.float64)
    kernel = np.exp(-2j * np.pi * cycles * n / values.size)
    return float(2.0 * abs(np.dot(values, kernel)) / values.size)


def alias_frequency(frequency_hz: float, fs_out_hz: float) -> float:
    return abs(((frequency_hz + fs_out_hz / 2.0) % fs_out_hz) - fs_out_hz / 2.0)


def validate_adc_safety_contract(safety: dict[str, Any]) -> None:
    required = [
        "ADC_SAFE_MIN_CODE", "ADC_SAFE_MAX_CODE", "ADC_CLIP_MARGIN_CODES",
        "MAX_SAFE_INPUT_POSITIVE_MV", "MAX_SAFE_INPUT_NEGATIVE_MV",
    ]
    missing = [key for key in required if key not in safety]
    if missing or safety.get("status") != "RESOLVED":
        raise ContractError(f"ADC_SAFETY_GATE_UNRESOLVED missing={missing}")
    if int(safety["ADC_SAFE_MIN_CODE"]) >= int(safety["ADC_SAFE_MAX_CODE"]):
        raise ContractError("ADC safe code interval is empty")


def _predict_codes(min_mv: float, max_mv: float,
                   safety: dict[str, Any]) -> tuple[float, float]:
    cal = safety["formal_calibration"]
    policy = safety["prediction_policy"]
    offset = float(cal["offset_code"])
    mv_per_code = float(cal["mv_per_code"])
    gain_guard = float(policy["amplitude_gain_uncertainty_guard"])
    rail_guard = float(policy["additional_guard_codes_each_rail"])
    predicted_min = offset + min_mv / mv_per_code * gain_guard - rail_guard
    predicted_max = offset + max_mv / mv_per_code * gain_guard + rail_guard
    return predicted_min, predicted_max


def build_waveform_contract(case: R3Case, capability: dict[str, Any],
                            safety: dict[str, Any],
                            thresholds: dict[str, Any]) -> dict[str, Any]:
    validate_adc_safety_contract(safety)
    grid = search_grid(case, capability, thresholds)
    dense_points = max(grid.points * 16, 262144)
    dense_times = np.arange(dense_points, dtype=np.float64) * grid.duration_s / dense_points
    unscaled_dense = _tone_sum(dense_times, case.tones)
    dense_upp = float(np.ptp(unscaled_dense))
    if dense_upp <= 0.0:
        raise ContractError(f"{case.case_id}: zero ub span")
    scale_mv = case.target_ub_upp_mv / dense_upp

    times = np.arange(grid.points, dtype=np.float64) / grid.effective_sample_rate_hz
    ub_mv = scale_mv * _tone_sum(times, case.tones)
    interference_mv = (case.interference_upp_mv / 2.0) * np.sin(
        2.0 * np.pi * case.interference_hz * times
        + np.deg2rad(case.interference_phase_deg)
    )
    combined_mv = ub_mv + interference_mv

    worst_peak = -1.0
    worst_phase = 0
    worst_min = 0.0
    worst_max = 0.0
    omega = 2.0 * np.pi * case.interference_hz * times
    for phase in range(360):
        candidate = ub_mv + (case.interference_upp_mv / 2.0) * np.sin(
            omega + np.deg2rad(float(phase))
        )
        candidate_min = float(np.min(candidate))
        candidate_max = float(np.max(candidate))
        peak = max(abs(candidate_min), abs(candidate_max))
        if peak > worst_peak:
            worst_peak = peak
            worst_phase = phase
            worst_min = candidate_min
            worst_max = candidate_max

    actual_min = float(np.min(combined_mv))
    actual_max = float(np.max(combined_mv))
    actual_peak = max(abs(actual_min), abs(actual_max))
    baseline_min = float(np.min(ub_mv))
    baseline_max = float(np.max(ub_mv))
    common_peak_mv = 1.01 * max(abs(baseline_min), abs(baseline_max),
                                abs(actual_min), abs(actual_max))
    if common_peak_mv <= 0.0:
        raise ContractError("invalid common physical scale")
    generator_vpp = 2.0 * common_peak_mv / 1000.0
    amplitude = capability["DG4162_ARB_AMPLITUDE_RANGE"]
    if not float(amplitude["minimum_vpp"]) <= generator_vpp <= float(amplitude["maximum_vpp"]):
        raise ContractError(f"{case.case_id}: generator amplitude out of capability")

    baseline_codes = _quantize_mv(ub_mv, common_peak_mv)
    interference_codes = _quantize_mv(combined_mv, common_peak_mv)
    baseline_q_mv = _dequantize_mv(baseline_codes, common_peak_mv)
    interference_q_mv = _dequantize_mv(interference_codes, common_peak_mv)

    tone_nominal: dict[str, float] = {}
    baseline_peaks: dict[str, float] = {}
    interference_peaks: dict[str, float] = {}
    identity_errors: dict[str, float] = {}
    for tone in case.tones:
        key = str(tone.harmonic)
        cycles = tone.frequency_hz * grid.duration_multiple // grid.gcd_hz
        nominal = scale_mv * tone.ratio
        baseline_peak = _coherent_peak(baseline_q_mv, cycles)
        interference_peak = _coherent_peak(interference_q_mv, cycles)
        tone_nominal[key] = nominal
        baseline_peaks[key] = baseline_peak
        interference_peaks[key] = interference_peak
        identity_errors[key] = abs(baseline_peak - interference_peak)
    identity_error = max(identity_errors.values())
    identity_pass = identity_error < float(
        thresholds["ub_component_identity_error_mvpk_strict_max"]
    )
    if not identity_pass:
        raise ContractError(f"{case.case_id}: ub identity mismatch {identity_error} mVpk")

    # The theoretical sample at index N is used only for the closure check and is
    # never uploaded, so the table contains no duplicate endpoint.
    time_n = grid.duration_s
    ub_n = scale_mv * sum(
        tone.ratio * math.sin(2.0 * math.pi * tone.frequency_hz * time_n
                              + math.radians(tone.phase_deg))
        for tone in case.tones
    )
    j_n = (case.interference_upp_mv / 2.0) * math.sin(
        2.0 * math.pi * case.interference_hz * time_n
        + math.radians(case.interference_phase_deg)
    )
    baseline_n_code = int(_quantize_mv(np.array([ub_n]), common_peak_mv)[0])
    interference_n_code = int(_quantize_mv(np.array([ub_n + j_n]), common_peak_mv)[0])
    quantized_closure_lsb = max(
        abs(baseline_n_code - int(baseline_codes[0])),
        abs(interference_n_code - int(interference_codes[0])),
    )
    if grid.phase_closure_error_rad > float(thresholds["phase_closure_error_rad_max"]):
        raise ContractError(f"{case.case_id}: non-closed phase")
    if quantized_closure_lsb > int(thresholds["quantized_phase_closure_error_lsb_max"]):
        raise ContractError(f"{case.case_id}: quantized closure exceeds one LSB")

    predicted_min_code, predicted_max_code = _predict_codes(actual_min, actual_max, safety)
    worst_predicted_min, worst_predicted_max = _predict_codes(worst_min, worst_max, safety)
    safe_min = float(safety["ADC_SAFE_MIN_CODE"])
    safe_max = float(safety["ADC_SAFE_MAX_CODE"])
    positive_headroom = safe_max - predicted_max_code
    negative_headroom = predicted_min_code - safe_min
    worst_positive_headroom = safe_max - worst_predicted_max
    worst_negative_headroom = worst_predicted_min - safe_min
    safety_pass = min(worst_positive_headroom, worst_negative_headroom) > 0.0
    if not safety_pass:
        raise ContractError(f"{case.case_id}: predicted ADC safety failure")

    ub_rms = float(np.sqrt(np.mean(np.square(ub_mv))))
    ub_peak_abs = max(abs(baseline_min), abs(baseline_max))
    component_cycles = {
        f"h{tone.harmonic}_{tone.frequency_hz}":
            tone.frequency_hz * grid.duration_multiple // grid.gcd_hz
        for tone in case.tones
    }
    component_cycles[f"j_{case.interference_hz}"] = (
        case.interference_hz * grid.duration_multiple // grid.gcd_hz
    )
    fs_out = float(thresholds["fs_out_hz"])
    alias = alias_frequency(float(case.interference_hz), fs_out)
    return {
        "schema": "g-requirement-3-waveform-contract-v1",
        "case_id": case.case_id,
        "f1_hz": case.f1_hz,
        "interference_hz": case.interference_hz,
        "interference_phase_deg": case.interference_phase_deg,
        "target_ub_upp_mv": case.target_ub_upp_mv,
        "interference_upp_mv": case.interference_upp_mv,
        "N": grid.points,
        "actual_sample_rate_hz": grid.effective_sample_rate_hz,
        "buffer_repetition_frequency_hz": grid.repetition_frequency_hz,
        "buffer_duration_s": grid.duration_s,
        "cycles_per_component": component_cycles,
        "phase_closure_error_rad": grid.phase_closure_error_rad,
        "quantized_phase_closure_error_lsb": quantized_closure_lsb,
        "samples_per_highest_tone": grid.samples_per_highest_tone,
        "dense_scaling_grid_points": dense_points,
        "actual_component_peak_mv": tone_nominal,
        "actual_ub_upp_mv": float(np.ptp(ub_mv)),
        "actual_ub_urms_mv": ub_rms,
        "crest_factor": ub_peak_abs / ub_rms,
        "baseline_total_min_mv": baseline_min,
        "baseline_total_max_mv": baseline_max,
        "interference_total_min_mv": actual_min,
        "interference_total_max_mv": actual_max,
        "actual_case_peak_mv": actual_peak,
        "worst_phase_envelope_peak_mv": worst_peak,
        "worst_phase_deg": worst_phase,
        "worst_phase_total_min_mv": worst_min,
        "worst_phase_total_max_mv": worst_max,
        "baseline_ub_component_peaks_mv": baseline_peaks,
        "interference_ub_component_peaks_mv": interference_peaks,
        "ub_component_identity_error_mv": identity_error,
        "ub_component_identity_error_by_harmonic_mv": identity_errors,
        "ub_component_identity_pass": identity_pass,
        "ub_array_sha256": sha256_bytes(ub_mv.astype("<f8").tobytes()),
        "baseline_waveform_sha256": sha256_bytes(baseline_codes.tobytes()),
        "interference_waveform_sha256": sha256_bytes(interference_codes.tobytes()),
        "common_mv_per_arb_unit": common_peak_mv,
        "common_generator_vpp_setting": generator_vpp,
        "generator_offset_v": 0.0,
        "baseline_codes": baseline_codes,
        "interference_codes": interference_codes,
        "predicted_total_min_mv": actual_min,
        "predicted_total_max_mv": actual_max,
        "predicted_adc_min_code": predicted_min_code,
        "predicted_adc_max_code": predicted_max_code,
        "positive_headroom_codes": positive_headroom,
        "negative_headroom_codes": negative_headroom,
        "worst_predicted_adc_min_code": worst_predicted_min,
        "worst_predicted_adc_max_code": worst_predicted_max,
        "worst_positive_headroom_codes": worst_positive_headroom,
        "worst_negative_headroom_codes": worst_negative_headroom,
        "adc_safety_prediction_pass": safety_pass,
        "fs_out_hz": fs_out,
        "nyquist_hz": fs_out / 2.0,
        "interference_alias_hz": alias,
    }


def serializable_contract(contract: dict[str, Any]) -> dict[str, Any]:
    return {key: value for key, value in contract.items()
            if key not in {"baseline_codes", "interference_codes"}}


class ScpiTransport(Protocol):
    def write(self, command: str, *, summary: str | None = None) -> None: ...
    def query(self, command: str) -> str: ...
    def close(self) -> None: ...


class EvidenceLog:
    def __init__(self) -> None:
        self.scpi: list[dict[str, Any]] = []
        self.uart: list[dict[str, Any]] = []
        self.events: list[dict[str, Any]] = []

    def add_scpi(self, direction: str, command: str, response: str | None = None) -> None:
        self.scpi.append({"timestamp_utc": utc_now(), "direction": direction,
                          "command": command, "response": response})

    def add_uart(self, direction: str, line: str, monotonic_s: float | None = None) -> None:
        self.uart.append({"timestamp_utc": utc_now(), "direction": direction,
                          "line": line, "monotonic_s": monotonic_s})

    def event(self, event: str, **fields: Any) -> None:
        self.events.append({"timestamp_utc": utc_now(), "event": event, **fields})


class VirtualDGTransport:
    """Stateful DG4162 model used only by dry-run and fault injection."""

    def __init__(self, log: EvidenceLog | None = None, *,
                 readback_mismatch: bool = False, off_failure: bool = False,
                 scpi_failure: bool = False) -> None:
        self.log = log or EvidenceLog()
        self.readback_mismatch = readback_mismatch
        self.off_failure = off_failure
        self.scpi_failure = scpi_failure
        self.output = False
        self.load_ohm = 50.0
        self.frequency_hz = 1000.0
        self.points = 16384
        self.interpolation = "LINEAR"
        self.function = "ARB"
        self.vpp = 1.0
        self.offset_v = 0.0
        self.codes: np.ndarray | None = None
        self.closed = False

    def write(self, command: str, *, summary: str | None = None) -> None:
        shown = summary or command
        self.log.add_scpi("TX", shown)
        upper = command.strip().upper()
        if self.scpi_failure and ":TRACE:DATA:DAC" in upper:
            raise InstrumentError("injected SCPI upload failure")
        if upper == ":OUTP1 OFF":
            if not self.off_failure:
                self.output = False
        elif upper == ":OUTP1 ON":
            self.output = True
        elif upper.startswith(":OUTP1:LOAD "):
            self.load_ohm = float(command.split()[-1])
        elif upper.startswith(":SOUR1:FREQ "):
            self.frequency_hz = float(command.split()[-1])
        elif upper.startswith(":SOUR1:VOLT:OFFS "):
            self.offset_v = float(command.split()[-1])
        elif upper.startswith(":SOUR1:VOLT "):
            self.vpp = float(command.split()[-1])
        elif upper.startswith(":TRACE:DATA:POINTS:INTERPOLATE "):
            self.interpolation = command.split()[-1].upper()
        elif upper.startswith(":SOUR1:FUNC "):
            self.function = command.split()[-1].upper()

    def upload_codes(self, codes: np.ndarray) -> None:
        self.codes = np.array(codes, dtype="<u2", copy=True)
        self.points = int(self.codes.size)
        self.write(":TRACE:DATA:DAC VOLATILE,<virtual>",
                   summary=f":TRACE:DATA:DAC VOLATILE,<points={self.points}>")

    def query(self, command: str) -> str:
        upper = command.strip().upper()
        if upper == ":OUTP1?":
            response = "1" if self.output else "0"
        elif upper == ":OUTP1:LOAD?":
            response = f"{self.load_ohm:.12g}"
        elif upper == ":SOUR1:FREQ?":
            value = self.frequency_hz * (1.01 if self.readback_mismatch else 1.0)
            response = f"{value:.12g}"
        elif upper == ":TRACE:DATA:POINTS? VOLATILE":
            response = str(self.points + (1 if self.readback_mismatch else 0))
        elif upper == ":TRACE:DATA:POINTS:INTERPOLATE?":
            response = self.interpolation
        elif upper == ":SOUR1:FUNC?":
            response = self.function
        elif upper == ":SOUR1:VOLT?":
            response = f"{self.vpp:.12g}"
        elif upper == ":SOUR1:VOLT:OFFS?":
            response = f"{self.offset_v:.12g}"
        elif upper == ":SYST:ERR?":
            response = '0,"No error"'
        else:
            raise InstrumentError(f"unsupported virtual query: {command}")
        self.log.add_scpi("QUERY", command, response)
        return response

    def close(self) -> None:
        self.closed = True


class PyVisaTransport:
    """Thin real transport. Construction is the explicit instrument-open point."""

    def __init__(self, resource: str, log: EvidenceLog, timeout_ms: int = 10000) -> None:
        import pyvisa  # type: ignore
        self.manager = pyvisa.ResourceManager()
        self.instrument = self.manager.open_resource(resource)
        self.instrument.timeout = timeout_ms
        self.log = log

    def write(self, command: str, *, summary: str | None = None) -> None:
        self.log.add_scpi("TX", summary or command)
        self.instrument.write(command)

    def upload_codes(self, codes: np.ndarray) -> None:
        text = ":TRACE:DATA:DAC VOLATILE," + ",".join(
            str(int(value)) for value in codes
        )
        self.write(text, summary=f":TRACE:DATA:DAC VOLATILE,<points={codes.size}>")

    def query(self, command: str) -> str:
        response = str(self.instrument.query(command)).strip()
        self.log.add_scpi("QUERY", command, response)
        return response

    def close(self) -> None:
        try:
            self.instrument.close()
        finally:
            self.manager.close()


class DG4162:
    def __init__(self, transport: ScpiTransport, log: EvidenceLog) -> None:
        self.transport = transport
        self.log = log

    def safe_off(self, retries: int = 3) -> None:
        last = ""
        for attempt in range(1, retries + 1):
            self.transport.write(":OUTP1 OFF")
            last = self.transport.query(":OUTP1?").strip().upper()
            self.log.event("OUTPUT_OFF_READBACK", attempt=attempt, response=last)
            if last in {"0", "OFF"}:
                return
        raise InstrumentError(f"OUTPUT OFF readback failed: {last}")

    def output_on(self) -> None:
        self.transport.write(":OUTP1 ON")
        readback = self.transport.query(":OUTP1?").strip().upper()
        if readback not in {"1", "ON"}:
            raise InstrumentError(f"OUTPUT ON readback failed: {readback}")

    def configure(self, codes: np.ndarray, contract: dict[str, Any]) -> dict[str, Any]:
        self.safe_off()
        codes_view = np.asarray(codes, dtype="<u2")
        waveform_sha256_before = sha256_bytes(codes_view.tobytes())
        expected_waveform_hashes = {
            str(contract["baseline_waveform_sha256"]),
            str(contract["interference_waveform_sha256"]),
        }
        if waveform_sha256_before not in expected_waveform_hashes:
            raise ContractError("ARB waveform array does not match the frozen contract")
        self.transport.write(":OUTP1:LOAD 50")
        if not math.isclose(float(self.transport.query(":OUTP1:LOAD?")), 50.0,
                            rel_tol=0.0, abs_tol=0.05):
            raise InstrumentError("DG4162 load readback mismatch")
        uploader = getattr(self.transport, "upload_codes", None)
        if uploader is None:
            text = ":TRACE:DATA:DAC VOLATILE," + ",".join(str(int(x)) for x in codes)
            self.transport.write(text, summary=f":TRACE:DATA:DAC VOLATILE,<points={codes.size}>")
        else:
            uploader(codes)
        waveform_sha256_after = sha256_bytes(
            np.asarray(codes, dtype="<u2").tobytes()
        )
        if waveform_sha256_after != waveform_sha256_before:
            raise ContractError("ARB waveform array changed during configuration")
        self.transport.write(":TRACE:DATA:POINTS:INTERPOLATE LINEAR")
        self.transport.write(":SOUR1:FUNC ARB")
        repeat_hz = float(contract["buffer_repetition_frequency_hz"])
        vpp = float(contract["common_generator_vpp_setting"])
        self.transport.write(f":SOUR1:FREQ {repeat_hz:.12g}")
        self.transport.write(f":SOUR1:VOLT {vpp:.12g}")
        self.transport.write(":SOUR1:VOLT:OFFS 0")

        points_rb = int(float(self.transport.query(":TRACE:DATA:POINTS? VOLATILE")))
        function_rb_raw = self.transport.query(":SOUR1:FUNC?").strip()
        function_rb = function_rb_raw.upper()
        repeat_rb_raw = self.transport.query(":SOUR1:FREQ?").strip()
        repeat_quantization = parse_scpi_frequency_readback(repeat_rb_raw, repeat_hz)
        repeat_rb = float(repeat_quantization["value_hz"])
        interpolation_rb = self.transport.query(
            ":TRACE:DATA:POINTS:INTERPOLATE?"
        ).strip().upper()
        vpp_rb = float(self.transport.query(":SOUR1:VOLT?"))
        offset_rb = float(self.transport.query(":SOUR1:VOLT:OFFS?"))
        error = self.transport.query(":SYST:ERR?").strip()
        actual_rate = points_rb * repeat_rb
        expected_rate = float(contract["actual_sample_rate_hz"])
        sample_rate_tolerance_hz = (
            int(contract["N"]) * float(repeat_quantization["tolerance_hz"])
        )
        sample_rate_error_hz = abs(actual_rate - expected_rate)
        if points_rb != int(contract["N"]):
            raise InstrumentError(f"generator point readback mismatch: {points_rb}")
        # DG4162 accepts ``ARB`` when selecting a downloaded arbitrary
        # waveform, but identifies that active waveform class as ``USER``
        # in the subsequent FUNC? readback.  Both spellings therefore mean
        # the required ARB mode; built-in functions (for example SIN) do not.
        if function_rb not in {"ARB", "USER"}:
            raise InstrumentError(f"generator function is not ARB: {function_rb_raw}")
        if interpolation_rb != "LINEAR":
            raise InstrumentError(f"generator interpolation mismatch: {interpolation_rb}")
        if not bool(repeat_quantization["within_tolerance"]):
            raise InstrumentError(
                "generator repetition-frequency readback exceeds half-LSB tolerance: "
                f"raw={repeat_rb_raw} error_hz={repeat_quantization['error_hz']} "
                f"tolerance_hz={repeat_quantization['tolerance_hz']}"
            )
        if sample_rate_error_hz > sample_rate_tolerance_hz:
            raise InstrumentError(
                "generator rate readback mismatch after quantization allowance: "
                f"{actual_rate} != {expected_rate}, "
                f"error_hz={sample_rate_error_hz}, "
                f"tolerance_hz={sample_rate_tolerance_hz}"
            )
        thresholds = load_json(THRESHOLDS_PATH)
        if float(contract["phase_closure_error_rad"]) > float(
                thresholds["phase_closure_error_rad_max"]):
            raise ContractError("ARB phase closure no longer satisfies the frozen contract")
        if int(contract["quantized_phase_closure_error_lsb"]) > int(
                thresholds["quantized_phase_closure_error_lsb_max"]):
            raise ContractError("ARB quantized closure no longer satisfies the frozen contract")
        highest_tone_hz = expected_rate / float(contract["samples_per_highest_tone"])
        samples_per_highest_tone_rb = actual_rate / highest_tone_hz
        if samples_per_highest_tone_rb < float(
                thresholds["minimum_samples_per_highest_tone"]):
            raise ContractError("ARB readback violates samples-per-highest-tone contract")
        if not math.isclose(vpp_rb, vpp, rel_tol=1e-6, abs_tol=1e-6):
            raise InstrumentError(f"generator Vpp readback mismatch: {vpp_rb} != {vpp}")
        if abs(offset_rb) > 1e-6:
            raise InstrumentError(f"generator offset is not zero: {offset_rb}")
        if not error.startswith("0"):
            raise InstrumentError(f"generator SCPI error: {error}")
        if self.transport.query(":OUTP1?").strip().upper() not in {"0", "OFF"}:
            raise InstrumentError("generator became energized during configuration")
        return {
            "points_readback": points_rb,
            "function_readback_raw": function_rb_raw,
            "function_readback": function_rb,
            "function_arb_mode_verified": True,
            "repetition_frequency_hz_readback_raw": repeat_rb_raw,
            "repetition_frequency_hz_readback": repeat_rb,
            "repetition_frequency_resolution_hz": repeat_quantization["resolution_hz"],
            "repetition_frequency_epsilon_hz": repeat_quantization["epsilon_hz"],
            "repetition_frequency_tolerance_hz": repeat_quantization["tolerance_hz"],
            "repetition_frequency_error_hz": repeat_quantization["error_hz"],
            "actual_sample_rate_hz_readback": actual_rate,
            "actual_sample_rate_error_hz": sample_rate_error_hz,
            "actual_sample_rate_tolerance_hz": sample_rate_tolerance_hz,
            "samples_per_highest_tone_readback": samples_per_highest_tone_rb,
            "phase_closure_error_rad": contract["phase_closure_error_rad"],
            "quantized_phase_closure_error_lsb": contract[
                "quantized_phase_closure_error_lsb"
            ],
            "waveform_sha256": waveform_sha256_after,
            "waveform_contract_hash_match": True,
            "interpolation_readback": interpolation_rb,
            "vpp_readback": vpp_rb,
            "offset_v_readback": offset_rb,
            "scpi_error": error,
        }

    def close(self) -> None:
        try:
            self.safe_off()
        finally:
            self.transport.close()


KV_RE = re.compile(r"([A-Za-z0-9_]+)=([^\s]+)")


def parse_kv_line(line: str) -> dict[str, str]:
    return {match.group(1): match.group(2) for match in KV_RE.finditer(line)}


def parse_uart_measurement(records: Iterable[tuple[float, str]],
                           t_start: float) -> dict[str, Any]:
    result: dict[str, str] | None = None
    components: list[dict[str, str]] = []
    numeric_done: float | None = None
    display_done: float | None = None
    raw_lines: list[str] = []
    for timestamp, line in records:
        clean = line.strip()
        raw_lines.append(clean)
        if clean.startswith("G_CAPTURE_FAIL") or clean.startswith("G_CAPTURE_DIAG"):
            raise UartError(clean)
        if clean.startswith("G_COMMAND_FAIL command=MEASURE"):
            raise UartError(clean)
        if clean.startswith("G_RESULT "):
            result = parse_kv_line(clean)
            numeric_done = timestamp
        elif clean.startswith("G_COMPONENT "):
            components.append(parse_kv_line(clean))
        elif clean.startswith("G_COMMAND_PASS command=MEASURE"):
            display_done = timestamp
            break
    if result is None or numeric_done is None or display_done is None:
        raise UartError("UART MEASURE missing G_RESULT or display-complete equivalent")
    required = {
        "capture_id", "frame_id", "config_version", "calibrated", "f1_hz",
        "components", "elapsed_ms", "cal_valid", "cal_version", "cal_crc",
        "upp_mv", "urms_mv",
    }
    missing = sorted(required.difference(result))
    if missing:
        raise UartError(f"G_RESULT missing fields: {missing}")
    expected_components = int(result["components"])
    if len(components) != expected_components:
        raise UartError(
            f"G_COMPONENT count mismatch: {len(components)} != {expected_components}"
        )
    if result["calibrated"] != "1" or result["cal_valid"] != "1":
        raise UartError("fixed ELF is not calibrated")
    if result["cal_version"] != CALIBRATION_VERSION:
        raise UartError(f"calibration version mismatch: {result['cal_version']}")
    if result["cal_crc"].upper() != CALIBRATION_CRC32:
        raise UartError(f"calibration CRC mismatch: {result['cal_crc']}")
    parsed_components = [
        {
            "harmonic": int(item["h"]),
            "frequency_hz": float(item["frequency_hz"]),
            "peak_mv": float(item["peak_mv"]),
            "phase_rad": float(item["phase_rad"]),
        }
        for item in components
    ]
    return {
        "capture_id": int(result["capture_id"]),
        "frame_id": int(result["frame_id"]),
        "config_version": int(result["config_version"]),
        "f1_hz": float(result["f1_hz"]),
        "upp_mv": float(result["upp_mv"]),
        "urms_mv": float(result["urms_mv"]),
        "algorithm_elapsed_ms": float(result["elapsed_ms"]),
        "components": parsed_components,
        "response_time_ms": 1000.0 * (max(numeric_done, display_done) - t_start),
        "numeric_done_monotonic_s": numeric_done,
        "display_done_monotonic_s": display_done,
        "display_done_event": "G_COMMAND_PASS command=MEASURE",
        "dma_error": 0,
        "timeout": 0,
        "fatal": 0,
        "drop": 0,
        "overflow": 0,
        "raw_lines": raw_lines,
    }


class SerialUart:
    """Real fixed-ELF UART session. Construction opens only the requested port."""

    def __init__(self, port: str, baudrate: int, log: EvidenceLog,
                 timeout_s: float = 0.1) -> None:
        import serial  # type: ignore
        self.serial = serial.Serial(port=port, baudrate=baudrate, timeout=timeout_s)
        self.log = log

    def measure(self, timeout_s: float = 3.0) -> dict[str, Any]:
        self.serial.reset_input_buffer()
        self.serial.write(b"MEASURE\r\n")
        self.serial.flush()
        t_start = time.monotonic()
        self.log.add_uart("TX", "MEASURE", t_start)
        deadline = t_start + timeout_s
        records: list[tuple[float, str]] = []
        while time.monotonic() < deadline:
            raw = self.serial.readline()
            if not raw:
                continue
            timestamp = time.monotonic()
            line = raw.decode("utf-8", errors="replace").strip()
            self.log.add_uart("RX", line, timestamp)
            records.append((timestamp, line))
            if line.startswith("G_COMMAND_PASS command=MEASURE"):
                return parse_uart_measurement(records, t_start)
            if line.startswith("G_COMMAND_FAIL command=MEASURE"):
                raise UartError(line)
        raise UartError("UART MEASURE timeout")

    def close(self) -> None:
        self.serial.close()


class XsctFrameReader:
    """Read fixed DDR buffers without changing the ELF or target memory."""

    def __init__(self, xsct_path: Path, hw_server_url: str = "tcp:127.0.0.1:3121") -> None:
        self.xsct_path = xsct_path
        self.hw_server_url = hw_server_url

    @staticmethod
    def _tcl_path(path: Path) -> str:
        return "{" + path.resolve().as_posix() + "}"

    def read(self, output_dir: Path) -> dict[str, Any]:
        output_dir.mkdir(parents=True, exist_ok=True)
        raw_path = output_dir / "raw_dma_s32le.bin"
        filtered_path = output_dir / "filtered_dma_s32le.bin"
        script = "\n".join([
            f"connect -url {self.hw_server_url}",
            'targets -set -nocase -filter {name =~ "*Cortex-A9*#0"}',
            f"mrd -size w -bin -file {self._tcl_path(raw_path)} 0x10000000 164160",
            f"mrd -size w -bin -file {self._tcl_path(filtered_path)} 0x10100000 8192",
            "disconnect",
            "exit",
            "",
        ])
        with tempfile.TemporaryDirectory(prefix="g_r3_xsct_") as temp_dir:
            script_path = Path(temp_dir) / "read_frames.tcl"
            script_path.write_text(script, encoding="utf-8")
            completed = subprocess.run(
                [str(self.xsct_path), str(script_path)],
                check=False, capture_output=True, text=True, timeout=60,
            )
        if completed.returncode != 0:
            raise R3Error(f"XSCT frame read failed: {completed.stdout}\n{completed.stderr}")
        if raw_path.stat().st_size != 164160 * 4:
            raise R3Error(f"raw frame size mismatch: {raw_path.stat().st_size}")
        if filtered_path.stat().st_size != 8192 * 4:
            raise R3Error(f"filtered frame size mismatch: {filtered_path.stat().st_size}")
        raw = np.fromfile(raw_path, dtype="<i4")
        filtered = np.fromfile(filtered_path, dtype="<i4")
        return {
            "raw_path": str(raw_path),
            "raw_sha256": sha256_file(raw_path),
            "raw_min_code": int(np.min(raw)),
            "raw_max_code": int(np.max(raw)),
            "filtered_path": str(filtered_path),
            "filtered_sha256": sha256_file(filtered_path),
            "filtered_min_code": int(np.min(filtered)),
            "filtered_max_code": int(np.max(filtered)),
            "xsct_stdout": completed.stdout,
        }


def evaluate_measurement(case: R3Case, contract: dict[str, Any],
                         measurement: dict[str, Any], thresholds: dict[str, Any],
                         baseline: dict[str, Any] | None = None) -> dict[str, Any]:
    expected_components = {
        int(h): float(value) for h, value in contract["actual_component_peak_mv"].items()
    }
    measured_components = {
        int(item["harmonic"]): float(item["peak_mv"])
        for item in measurement["components"]
    }
    missing = sorted(set(expected_components).difference(measured_components))
    if missing:
        raise UartError(f"measurement missing components {missing}")
    component_errors = {
        str(h): abs(measured_components[h] - expected)
        for h, expected in expected_components.items()
    }
    upp_error = abs(float(measurement["upp_mv"]) - float(contract["actual_ub_upp_mv"]))
    urms_error = abs(float(measurement["urms_mv"]) - float(contract["actual_ub_urms_mv"]))
    f1_error = abs(float(measurement["f1_hz"]) - case.f1_hz)
    response_time = float(measurement["response_time_ms"])
    official_checks = {
        "upp": upp_error <= float(thresholds["upp_abs_error_mv_max"]),
        "urms": urms_error <= float(thresholds["urms_abs_error_mv_max"]),
        "f1": f1_error <= float(thresholds["f1_abs_error_hz_max"]),
        "components": max(component_errors.values()) <= float(
            thresholds["component_peak_abs_error_mv_max"]
        ),
        "response_time": response_time < float(thresholds["response_time_ms_strict_max"]),
        "errors_zero": all(int(measurement.get(key, 1)) == 0 for key in (
            "dma_error", "timeout", "fatal", "drop", "overflow"
        )),
    }
    delta: dict[str, Any] | None = None
    engineering_pass: bool | None = None
    if baseline is not None:
        baseline_components = {
            int(item["harmonic"]): float(item["peak_mv"])
            for item in baseline["components"]
        }
        delta_components = {
            str(h): measured_components[h] - baseline_components[h]
            for h in expected_components
        }
        delta = {
            "Delta_Upp_mv": float(measurement["upp_mv"]) - float(baseline["upp_mv"]),
            "Delta_Urms_mv": float(measurement["urms_mv"]) - float(baseline["urms_mv"]),
            "Delta_f1_hz": float(measurement["f1_hz"]) - float(baseline["f1_hz"]),
            "Delta_component_peak_mv": delta_components,
        }
        engineering_pass = (
            abs(delta["Delta_Upp_mv"]) <= float(thresholds["engineering_delta_upp_mv_max"])
            and abs(delta["Delta_Urms_mv"]) <= float(thresholds["engineering_delta_urms_mv_max"])
            and abs(delta["Delta_f1_hz"]) <= float(thresholds["engineering_delta_f1_hz_max"])
            and max(abs(value) for value in delta_components.values())
            <= float(thresholds["engineering_delta_component_peak_mv_max"])
        )
    return {
        "case_id": case.case_id,
        "upp_abs_error_mv": upp_error,
        "urms_abs_error_mv": urms_error,
        "f1_abs_error_hz": f1_error,
        "component_peak_abs_error_mv": component_errors,
        "max_component_peak_abs_error_mv": max(component_errors.values()),
        "response_time_ms": response_time,
        "official_checks": official_checks,
        "official_verdict": "PASS" if all(official_checks.values()) else "FAIL",
        "interference_delta": delta,
        "engineering_delta_verdict": (
            None if engineering_pass is None else
            "R3_INTERFERENCE_DELTA_ENGINEERING_PASS" if engineering_pass else
            "R3_INTERFERENCE_DELTA_ENGINEERING_FAIL"
        ),
    }


def virtual_measurement(case: R3Case, contract: dict[str, Any], *,
                        interference_on: bool, ordinal: int,
                        numeric_bias_mv: float = 0.0,
                        dma_error: int = 0) -> dict[str, Any]:
    sign = -1.0 if ordinal % 2 else 1.0
    small = 0.08 * sign
    if interference_on:
        small += 0.06
    components = [
        {
            "harmonic": int(h),
            "frequency_hz": case.f1_hz * int(h) + 0.25 * sign,
            "peak_mv": float(value) + small / max(1, int(h)),
            "phase_rad": 0.0,
        }
        for h, value in contract["actual_component_peak_mv"].items()
    ]
    return {
        "capture_id": ordinal,
        "frame_id": ordinal + 100,
        "config_version": 1,
        "f1_hz": case.f1_hz + 0.25 * sign,
        "upp_mv": float(contract["actual_ub_upp_mv"]) + small + numeric_bias_mv,
        "urms_mv": float(contract["actual_ub_urms_mv"]) + small / 2.0 + numeric_bias_mv,
        "algorithm_elapsed_ms": 91.0,
        "components": components,
        "response_time_ms": 108.0,
        "display_done_event": "G_COMMAND_PASS command=MEASURE",
        "dma_error": dma_error,
        "timeout": 0,
        "fatal": 0,
        "drop": 0,
        "overflow": 0,
    }


def synthetic_raw_bounds(contract: dict[str, Any], safety: dict[str, Any],
                         level_fraction: float) -> tuple[int, int]:
    cal = safety["formal_calibration"]
    offset = float(cal["offset_code"])
    mv_per_code = float(cal["mv_per_code"])
    minimum = offset + level_fraction * float(contract["interference_total_min_mv"]) / mv_per_code
    maximum = offset + level_fraction * float(contract["interference_total_max_mv"]) / mv_per_code
    return math.floor(minimum), math.ceil(maximum)


def validate_raw_bounds(raw_min: int, raw_max: int,
                        safety: dict[str, Any], **errors: int) -> dict[str, Any]:
    safe_min = int(safety["ADC_SAFE_MIN_CODE"])
    safe_max = int(safety["ADC_SAFE_MAX_CODE"])
    errors_zero = all(value == 0 for value in errors.values())
    passed = raw_min >= safe_min and raw_max <= safe_max and errors_zero
    result = {
        "raw_min_code": raw_min,
        "raw_max_code": raw_max,
        "negative_headroom_codes": raw_min - safe_min,
        "positive_headroom_codes": safe_max - raw_max,
        "errors": errors,
        "verdict": "PASS" if passed else "FAIL",
    }
    if not passed:
        raise ContractError(f"ADC raw precheck failed: {result}")
    return result


def load_contract_inputs() -> tuple[dict[str, Any], dict[str, Any], dict[str, Any]]:
    capability = load_json(AWG_CAPABILITY_PATH)
    safety = load_json(ADC_SAFETY_PATH)
    thresholds = load_json(THRESHOLDS_PATH)
    if capability.get("status") != "RESOLVED":
        raise ContractError("R3_AWG_CAPABILITY_UNRESOLVED")
    validate_adc_safety_contract(safety)
    return capability, safety, thresholds


def build_all_contracts() -> tuple[list[R3Case], list[dict[str, Any]]]:
    capability, safety, thresholds = load_contract_inputs()
    cases = load_matrix()
    contracts = [build_waveform_contract(case, capability, safety, thresholds)
                 for case in cases]
    return cases, contracts


def most_dangerous_contract(contracts: Iterable[dict[str, Any]]) -> dict[str, Any]:
    return min(
        contracts,
        key=lambda item: min(float(item["worst_positive_headroom_codes"]),
                             float(item["worst_negative_headroom_codes"])),
    )


def verify_frozen_identities() -> dict[str, Any]:
    diagnostic = load_json(DIAGNOSTIC_AUDIT_PATH)
    if diagnostic.get("status") != "R3_DIAGNOSTIC_ACCESS_AUDIT_PASS":
        raise ContractError("R3_DIAGNOSTIC_ACCESS_AUDIT failed")
    if diagnostic.get("fixed_elf_sha256") != FIXED_ELF_SHA256:
        raise ContractError("fixed ELF identity differs from diagnostic audit")
    return {
        "tool_sha256": sha256_file(TOOLS_DIR / "g_requirement_3.py"),
        "runner_sha256": sha256_file(TOOLS_DIR / "run_g_requirement_3.py"),
        "matrix_sha256": sha256_file(MATRIX_PATH),
        "awg_capability_sha256": sha256_file(AWG_CAPABILITY_PATH),
        "adc_safety_sha256": sha256_file(ADC_SAFETY_PATH),
        "diagnostic_audit_sha256": sha256_file(DIAGNOSTIC_AUDIT_PATH),
        "thresholds_sha256": sha256_file(THRESHOLDS_PATH),
        "fixed_elf_sha256": FIXED_ELF_SHA256,
        "calibration_version": CALIBRATION_VERSION,
        "calibration_crc32": CALIBRATION_CRC32,
    }
