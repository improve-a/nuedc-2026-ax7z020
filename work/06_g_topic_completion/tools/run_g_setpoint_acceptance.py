#!/usr/bin/env python3
"""Run the remaining G-topic calibration and R1/R2 acceptance from DG4162 setpoints.

This runner deliberately does not inspect git, invoke Vivado, program JTAG, or use an
oscilloscope.  It preserves the already acquired zero and two valid frequency points,
then acquires only the missing calibration points before running the 27-case matrix.
"""
from __future__ import annotations

import argparse
import csv
import importlib.util
import json
import math
import statistics
import time
import zlib
from dataclasses import asdict
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import pyvisa

from g_acceptance_automation import (
    CAL_FREQUENCIES_HZ,
    DG4162,
    EvidenceLog,
    THRESHOLDS,
    VisaTransport,
    canonical_bytes,
    gain_at,
    make_signal,
    numeric_result,
    parse_harmonics,
    parse_kv_line,
    sine_signal,
    waveform_pp,
    write_csv,
    write_json,
)


CAL_SCHEMA = "g-calibration-dg4162-setpoint-v1"
OFFSET_CODES = (11.329101562, 11.235961914, 11.220458984, 11.264770508, 11.212280273)
OFFSET_CODE = statistics.mean(OFFSET_CODES)
CAL_FIELDS = (
    "point_id", "frequency_hz", "upp_reference_mv", "peak_reference_mv",
    "peak_measured_code", "raw_mv_per_code", "capture_id", "dut_elapsed_ms",
    "host_response_ms", "provenance",
)
CASE_FIELDS = (
    "case_id", "requirement", "attempt_count", "f1_reference_hz", "f1_measured_hz",
    "f1_abs_error_hz", "upp_reference_mv", "upp_measured_mv", "upp_abs_error_mv",
    "urms_reference_mv", "urms_measured_mv", "urms_abs_error_mv", "response_time_ms",
    "max_component_peak_abs_error_mv", "component_results_json", "calibration_version",
    "calibration_crc32", "load_ohm", "generator_id", "reference_mode", "dma_error",
    "timeout", "fatal", "verdict", "failure_reasons",
)
ATTEMPT_FIELDS = (
    "case_id", "requirement", "attempt", "f1_measured_hz", "upp_measured_mv",
    "urms_measured_mv", "response_time_ms", "component_results_json", "verdict",
    "failure_reasons", "capture_id", "frame_id", "config_version",
)
COMPONENT_FIELDS = (
    "case_id", "requirement", "harmonic", "frequency_reference_hz",
    "frequency_measured_hz", "peak_reference_mv", "peak_measured_mv",
    "peak_abs_error_mv", "phase_programmed_deg", "phase_measured_rad", "verdict",
)


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def load_win_serial(path: Path):
    spec = importlib.util.spec_from_file_location("g_win_serial", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot import serial helper: {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.WinSerial


class UartClient:
    def __init__(self, serial: Any, evidence: EvidenceLog):
        self.serial = serial
        self.evidence = evidence
        self.pending = ""

    def command(self, command: str, expected: str, timeout_s: float = 3.0) -> list[str]:
        self.evidence.uart("TX", command)
        self.serial.write((command + "\r\n").encode("ascii"))
        deadline = time.monotonic() + timeout_s
        lines: list[str] = []
        while time.monotonic() < deadline:
            data = self.serial.read()
            if data:
                self.pending += data.decode("ascii", "replace")
                while "\n" in self.pending:
                    line, self.pending = self.pending.split("\n", 1)
                    line = line.strip()
                    if not line:
                        continue
                    lines.append(line)
                    self.evidence.uart("RX", line)
                    if line.startswith(("G_CAPTURE_FAIL", "G_ALGORITHM_FAIL", "G_COMMAND_FAIL")):
                        raise RuntimeError(f"UART failure: {line}")
                    if expected in line:
                        return lines
            time.sleep(0.005)
        raise TimeoutError(f"UART timeout waiting for {expected}")

    def measure(self, timeout_s: float = 3.0) -> dict[str, Any]:
        started = time.monotonic()
        lines = self.command("MEASURE", "G_COMMAND_PASS command=MEASURE", timeout_s)
        result: dict[str, Any] | None = None
        components: list[dict[str, Any]] = []
        for line in lines:
            if line.startswith("G_RESULT "):
                result = numeric_result(parse_kv_line(line))
            elif line.startswith("G_COMPONENT "):
                item = parse_kv_line(line)
                components.append({
                    "capture_id": int(item["capture_id"]),
                    "harmonic": int(item["h"]),
                    "frequency_hz": float(item["frequency_hz"]),
                    "peak": float(item["peak"]),
                    "phase_rad": float(item["phase_rad"]),
                    "unit": item["unit"],
                })
        if result is None or len(components) != result["components"]:
            raise RuntimeError("MEASURE did not return a complete G_RESULT/component set")
        if result["status"] not in {"UNCALIBRATED", "OK"}:
            raise RuntimeError(f"unexpected DUT status: {result['status']}")
        if any(item["unit"].lower() not in {"codepk", "code"} for item in components):
            raise RuntimeError("acceptance runner requires code-domain UART components")
        result["component_rows"] = components
        result["host_response_ms"] = (time.monotonic() - started) * 1000.0
        return result

    def close(self) -> None:
        self.serial.close()


def query_float(generator: DG4162, command: str) -> float:
    value = float(generator._query(command))
    if not math.isfinite(value):
        raise RuntimeError(f"non-finite DG4162 readback for {command}: {value}")
    return value


def verify_readback(generator: DG4162, signal: Any) -> dict[str, Any]:
    row = {
        "frequency_hz": query_float(generator, ":SOUR1:FREQ?"),
        "amplitude_vpp": query_float(generator, ":SOUR1:VOLT?"),
        "offset_v": query_float(generator, ":SOUR1:VOLT:OFFS?"),
        "load_ohm": query_float(generator, ":OUTP1:LOAD?"),
        "output": generator._query(":OUTP1?"),
    }
    if abs(row["frequency_hz"] - signal.f1_hz) > max(0.5, signal.f1_hz * 1.0e-6):
        raise RuntimeError(f"DG4162 frequency readback mismatch: {row}")
    if abs(row["amplitude_vpp"] - signal.upp_mv / 1000.0) > 1.0e-6:
        raise RuntimeError(f"DG4162 amplitude readback mismatch: {row}")
    if abs(row["offset_v"]) > 1.0e-6 or abs(row["load_ohm"] - 50.0) > 0.01:
        raise RuntimeError(f"DG4162 offset/load readback mismatch: {row}")
    if row["output"].strip().upper() not in {"0", "OFF"}:
        raise RuntimeError(f"DG4162 output was not OFF before enable: {row}")
    return row


def acquire(generator: DG4162, uart: UartClient, evidence: EvidenceLog,
            signal: Any, settle_s: float) -> tuple[dict[str, Any], dict[str, Any]]:
    generator.configure(signal)
    readback = verify_readback(generator, signal)
    evidence.event("generator_readback_verified", case_id=signal.case_id, **readback)
    try:
        generator.output_on()
        time.sleep(settle_s)
        result = uart.measure()
    finally:
        generator.output_off()
    detected = {item["harmonic"] for item in result["component_rows"]}
    expected = {item.harmonic for item in signal.components}
    missing = expected - detected
    if missing:
        raise RuntimeError(f"programmed harmonics missing for {signal.case_id}: {sorted(missing)}")
    if result["upp"] <= 0.0 or result["upp"] >= 15_000.0:
        raise RuntimeError(f"ADC overrange/invalid code span for {signal.case_id}: {result['upp']}")
    return result, readback


def inherited_calibration_rows() -> list[dict[str, Any]]:
    return [
        {
            "point_id": "CAL_050K_050MV_INHERITED", "frequency_hz": 50_000.0,
            "upp_reference_mv": 50.0, "peak_reference_mv": 25.0,
            "peak_measured_code": 20.869, "raw_mv_per_code": 25.0 / 20.869,
            "capture_id": 1191182338, "dut_elapsed_ms": 24.588,
            "host_response_ms": 24.588, "provenance": "inherited_valid_physical_capture",
        },
        {
            "point_id": "CAL_500K_050MV_INHERITED", "frequency_hz": 500_000.0,
            "upp_reference_mv": 50.0, "peak_reference_mv": 25.0,
            "peak_measured_code": 20.726, "raw_mv_per_code": 25.0 / 20.726,
            "capture_id": 1191182342, "dut_elapsed_ms": 24.622,
            "host_response_ms": 24.622, "provenance": "inherited_valid_physical_capture",
        },
        {
            "point_id": "CAL_010K_050MV_RESUMED", "frequency_hz": 10_000.0,
            "upp_reference_mv": 50.0, "peak_reference_mv": 25.0,
            "peak_measured_code": 20.945, "raw_mv_per_code": 25.0 / 20.945,
            "capture_id": 1191182345, "dut_elapsed_ms": 41.979,
            "host_response_ms": 104.503, "provenance": "resumed_valid_physical_capture",
        },
    ]


def resumed_calibration_rows(directory: Path) -> list[dict[str, Any]]:
    with (directory / "calibration_points.csv").open(newline="", encoding="utf-8-sig") as stream:
        rows = list(csv.DictReader(stream))
    numeric = {
        "frequency_hz", "upp_reference_mv", "peak_reference_mv", "peak_measured_code",
        "raw_mv_per_code", "dut_elapsed_ms", "host_response_ms",
    }
    parsed: list[dict[str, Any]] = []
    for source in rows:
        row: dict[str, Any] = dict(source)
        for key in numeric:
            row[key] = float(row[key])
        row["capture_id"] = int(row["capture_id"])
        parsed.append(row)

    # A single-tone may be labeled H2 when the estimator reports a tiny 1/2-frequency
    # subharmonic.  Calibration follows the configured physical frequency, not that label.
    components_by_capture: dict[int, list[dict[str, float]]] = {}
    for line in (directory / "uart.log").read_text(encoding="utf-8", errors="replace").splitlines():
        marker = line.find("G_COMPONENT ")
        if marker < 0:
            continue
        item = parse_kv_line(line[marker:])
        capture_id = int(item["capture_id"])
        components_by_capture.setdefault(capture_id, []).append({
            "frequency_hz": float(item["frequency_hz"]), "peak": float(item["peak"]),
        })
    for row in parsed:
        candidates = components_by_capture.get(row["capture_id"], [])
        if not candidates:
            continue
        best = min(candidates, key=lambda item: abs(item["frequency_hz"] - row["frequency_hz"]))
        if abs(best["frequency_hz"] - row["frequency_hz"]) <= 1_000.0:
            row["peak_measured_code"] = best["peak"]
            row["raw_mv_per_code"] = row["peak_reference_mv"] / best["peak"]
            row["provenance"] = str(row["provenance"]) + ";frequency_matched_from_raw_uart"
    return parsed


def build_calibration(rows: list[dict[str, Any]], generator_id: str) -> dict[str, Any]:
    anchor = [row for row in rows if row["frequency_hz"] == 50_000.0]
    numerator = sum(row["peak_measured_code"] * row["peak_reference_mv"] for row in anchor)
    denominator = sum(row["peak_measured_code"] ** 2 for row in anchor)
    mv_per_code = numerator / denominator
    residuals = [row["peak_reference_mv"] - row["peak_measured_code"] * mv_per_code for row in anchor]
    corrections: list[float] = []
    raw_by_frequency: dict[str, float] = {}
    for frequency in CAL_FREQUENCIES_HZ:
        values = [row["raw_mv_per_code"] for row in rows if row["frequency_hz"] == float(frequency)]
        if not values:
            raise RuntimeError(f"missing calibration frequency: {frequency}")
        ratio = statistics.median(values)
        raw_by_frequency[str(frequency)] = ratio
        corrections.append(ratio / mv_per_code)
    calibration: dict[str, Any] = {
        "schema": CAL_SCHEMA,
        "complete": True,
        "created_utc": utc_now(),
        "reference_mode": "DG4162_SETPOINT",
        "scope_reference_used": False,
        "offset_code": OFFSET_CODE,
        "offset_samples_code": list(OFFSET_CODES),
        "offset_sample_stddev_code": statistics.stdev(OFFSET_CODES),
        "mv_per_code": mv_per_code,
        "frequency_hz": list(CAL_FREQUENCIES_HZ),
        "gain_correction": corrections,
        "raw_mv_per_code_by_frequency": raw_by_frequency,
        "linearity_residual_mv": residuals,
        "linearity_max_abs_residual_mv": max(abs(value) for value in residuals),
        "zero_sample_count": len(OFFSET_CODES),
        "calibration_point_count": len(rows),
        "load_ohm": 50.0,
        "generator_id": generator_id,
        "oscilloscope_id": "NOT_USED_DG4162_SETPOINT_REFERENCE",
    }
    payload = {key: calibration[key] for key in sorted(calibration)}
    encoded = canonical_bytes(payload)
    calibration["calibration_version"] = "DGSET-" + f"{zlib.crc32(encoded) & 0xFFFFFFFF:08X}"
    calibration["crc32"] = f"{zlib.crc32(canonical_bytes({k: calibration[k] for k in calibration if k != 'crc32'})) & 0xFFFFFFFF:08X}"
    return calibration


def measured_values(signal: Any, raw: dict[str, Any], calibration: dict[str, Any]) -> dict[str, Any]:
    measured_components: list[dict[str, Any]] = []
    detected_by_harmonic: dict[int, dict[str, Any]] = {}
    for item in raw["component_rows"]:
        previous = detected_by_harmonic.get(item["harmonic"])
        if previous is None or item["peak"] > previous["peak"]:
            detected_by_harmonic[item["harmonic"]] = item
    for reference in signal.components:
        item = detected_by_harmonic.get(reference.harmonic)
        if item is None:
            raise RuntimeError(f"harmonic H{reference.harmonic} missing for {signal.case_id}")
        peak_mv = item["peak"] * calibration["mv_per_code"] * gain_at(calibration, item["frequency_hz"])
        measured_components.append({
            "harmonic": reference.harmonic,
            "frequency_reference_hz": reference.frequency_hz,
            "frequency_measured_hz": item["frequency_hz"],
            "peak_reference_mv": reference.peak_mv,
            "peak_measured_mv": peak_mv,
            "peak_abs_error_mv": abs(peak_mv - reference.peak_mv),
            "phase_programmed_deg": reference.phase_deg,
            "phase_measured_rad": item["phase_rad"],
        })
    model = tuple(
        type(signal.components[0])(
            item["harmonic"], item["frequency_measured_hz"], item["peak_measured_mv"],
            math.degrees(item["phase_measured_rad"]),
        )
        for item in measured_components
    )
    return {
        "f1_hz": raw["f1_hz"],
        "upp_mv": waveform_pp(model, 65_536),
        "urms_mv": math.sqrt(sum(item["peak_measured_mv"] ** 2 / 2.0 for item in measured_components)),
        "response_time_ms": max(raw["elapsed_ms"], raw["host_response_ms"]),
        "components": measured_components,
        "capture_id": raw["capture_id"],
        "frame_id": raw["frame_id"],
        "config_version": raw["config_version"],
    }


def evaluate(signal: Any, measured: dict[str, Any]) -> tuple[list[str], dict[str, float]]:
    urms_reference = math.sqrt(sum(component.peak_mv ** 2 / 2.0 for component in signal.components))
    metrics = {
        "f1_abs_error_hz": abs(measured["f1_hz"] - signal.f1_hz),
        "upp_abs_error_mv": abs(measured["upp_mv"] - signal.upp_mv),
        "urms_abs_error_mv": abs(measured["urms_mv"] - urms_reference),
        "max_component_peak_abs_error_mv": max(item["peak_abs_error_mv"] for item in measured["components"]),
        "response_time_ms": measured["response_time_ms"],
        "urms_reference_mv": urms_reference,
    }
    reasons: list[str] = []
    if metrics["upp_abs_error_mv"] > THRESHOLDS["upp_abs_error_mv_max"]:
        reasons.append("UPP_ERROR")
    if metrics["urms_abs_error_mv"] > THRESHOLDS["urms_abs_error_mv_max"]:
        reasons.append("URMS_ERROR")
    if metrics["f1_abs_error_hz"] > THRESHOLDS["f1_abs_error_hz_max"]:
        reasons.append("F1_ERROR")
    if metrics["max_component_peak_abs_error_mv"] > THRESHOLDS["component_peak_abs_error_mv_max"]:
        reasons.append("COMPONENT_ERROR")
    if metrics["response_time_ms"] >= THRESHOLDS["response_time_ms_strict_max"]:
        reasons.append("RESPONSE_TIME")
    return reasons, metrics


def median_attempt(signal: Any, attempts: list[dict[str, Any]]) -> dict[str, Any]:
    components: list[dict[str, Any]] = []
    for index, reference in enumerate(signal.components):
        rows = [attempt["measured"]["components"][index] for attempt in attempts]
        peak = statistics.median(row["peak_measured_mv"] for row in rows)
        components.append({
            "harmonic": reference.harmonic,
            "frequency_reference_hz": reference.frequency_hz,
            "frequency_measured_hz": statistics.median(row["frequency_measured_hz"] for row in rows),
            "peak_reference_mv": reference.peak_mv,
            "peak_measured_mv": peak,
            "peak_abs_error_mv": abs(peak - reference.peak_mv),
            "phase_programmed_deg": reference.phase_deg,
            "phase_measured_rad": statistics.median(row["phase_measured_rad"] for row in rows),
        })
    return {
        "f1_hz": statistics.median(attempt["measured"]["f1_hz"] for attempt in attempts),
        "upp_mv": statistics.median(attempt["measured"]["upp_mv"] for attempt in attempts),
        "urms_mv": statistics.median(attempt["measured"]["urms_mv"] for attempt in attempts),
        "response_time_ms": statistics.median(attempt["measured"]["response_time_ms"] for attempt in attempts),
        "components": components,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--generator", required=True)
    parser.add_argument("--serial-helper", type=Path, required=True)
    parser.add_argument("--matrix", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--port", default="COM4")
    parser.add_argument("--settle-s", type=float, default=0.35)
    parser.add_argument("--resume-calibration-dir", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)

    evidence: EvidenceLog | None = None
    generator: DG4162 | None = None
    uart: UartClient | None = None
    manager = None
    calibration_rows = (resumed_calibration_rows(args.resume_calibration_dir)
                        if args.resume_calibration_dir else inherited_calibration_rows())
    case_rows: list[dict[str, Any]] = []
    attempt_rows: list[dict[str, Any]] = []
    component_rows: list[dict[str, Any]] = []
    failure = ""
    calibration: dict[str, Any] | None = None
    distinct_failed_cases: list[str] = []
    error_totals = {"dma_error": 0, "timeout": 0, "fatal": 0}

    try:
        evidence = EvidenceLog(args.output)
        evidence.event("run_started", reference_mode="DG4162_SETPOINT", bitstream_regenerated=False,
                       inherited_zero=True, inherited_calibration_points=len(calibration_rows))
        manager = pyvisa.ResourceManager()
        resource = manager.open_resource(args.generator)
        resource.timeout = 5000
        generator = DG4162(VisaTransport(resource), evidence)
        generator.output_off()
        WinSerial = load_win_serial(args.serial_helper.resolve())
        uart = UartClient(WinSerial(args.port), evidence)
        print(f"CALIBRATION {len(calibration_rows)}/10", flush=True)

        existing_points = {(int(row["frequency_hz"]), int(row["upp_reference_mv"]))
                           for row in calibration_rows}
        required_points = (
            (10_000, 50), (20_000, 50), (50_000, 50), (50_000, 100), (50_000, 250),
            (100_000, 50), (200_000, 50), (300_000, 50), (400_000, 50), (500_000, 50),
        )
        missing = tuple(point for point in required_points if point not in existing_points)
        for frequency, upp_mv in missing:
            point_id = f"CAL_{frequency // 1000:03d}K_{upp_mv:03d}MV"
            signal = sine_signal(point_id, frequency, upp_mv)
            last_exc: Exception | None = None
            for acquisition_try in range(1, 4):
                try:
                    raw, _ = acquire(generator, uart, evidence, signal, args.settle_s)
                    component = max((item for item in raw["component_rows"] if item["harmonic"] == 1),
                                    key=lambda item: item["peak"])
                    peak_code = component["peak"]
                    if not math.isfinite(peak_code) or peak_code <= 0.0:
                        raise RuntimeError(f"invalid peak code at {point_id}: {peak_code}")
                    calibration_rows.append({
                        "point_id": point_id, "frequency_hz": float(frequency),
                        "upp_reference_mv": float(upp_mv), "peak_reference_mv": upp_mv / 2.0,
                        "peak_measured_code": peak_code,
                        "raw_mv_per_code": (upp_mv / 2.0) / peak_code,
                        "capture_id": raw["capture_id"], "dut_elapsed_ms": raw["elapsed_ms"],
                        "host_response_ms": raw["host_response_ms"], "provenance": "new_physical_capture",
                    })
                    last_exc = None
                    break
                except (TimeoutError, ValueError) as exc:
                    last_exc = exc
                    evidence.event("calibration_transient_retry", point_id=point_id,
                                   attempt=acquisition_try, error=str(exc))
                    if isinstance(exc, TimeoutError):
                        error_totals["timeout"] += 1
                    if generator is not None:
                        generator.output_off()
                    time.sleep(0.15)
            if last_exc is not None:
                raise last_exc
            print(f"CALIBRATION {len(calibration_rows)}/10", flush=True)

        calibration = build_calibration(calibration_rows, generator.idn)
        write_csv(args.output / "calibration_points.csv", calibration_rows, CAL_FIELDS)
        write_json(args.output / "calibration.json", calibration)
        evidence.event("calibration_complete", calibration_version=calibration["calibration_version"],
                       crc32=calibration["crc32"], mv_per_code=calibration["mv_per_code"])

        with args.matrix.open(newline="", encoding="utf-8-sig") as stream:
            specs = [row for row in csv.DictReader(stream) if row["requirement"].strip() in {"1", "2"}]
        if len(specs) != 27:
            raise RuntimeError(f"acceptance matrix must have 27 cases, found {len(specs)}")

        progress = {"R1": 0, "R2": 0}
        totals = {"R1": 12, "R2": 15}
        for spec in specs:
            requirement = "R" + spec["requirement"].strip()
            signal = make_signal(
                spec["case_id"].strip(), float(spec["f1_hz"]), float(spec["upp_mv"]),
                parse_harmonics(spec["harmonics"]),
            )
            attempts: list[dict[str, Any]] = []
            first_failed = False
            for attempt_index in range(1, 4):
                try:
                    raw, _ = acquire(generator, uart, evidence, signal, args.settle_s)
                    measured = measured_values(signal, raw, calibration)
                    reasons, metrics = evaluate(signal, measured)
                    attempt = {"raw": raw, "measured": measured, "reasons": reasons, "metrics": metrics}
                    attempts.append(attempt)
                    attempt_rows.append({
                        "case_id": signal.case_id, "requirement": requirement, "attempt": attempt_index,
                        "f1_measured_hz": measured["f1_hz"], "upp_measured_mv": measured["upp_mv"],
                        "urms_measured_mv": measured["urms_mv"],
                        "response_time_ms": measured["response_time_ms"],
                        "component_results_json": json.dumps(measured["components"], sort_keys=True),
                        "verdict": "PASS" if not reasons else "FAIL",
                        "failure_reasons": ";".join(reasons), "capture_id": raw["capture_id"],
                        "frame_id": raw["frame_id"], "config_version": raw["config_version"],
                    })
                    if attempt_index == 1 and not reasons:
                        break
                    if attempt_index == 1:
                        first_failed = True
                    if first_failed and attempt_index < 3:
                        time.sleep(0.10)
                        continue
                    break
                except TimeoutError as exc:
                    error_totals["timeout"] += 1
                    evidence.event("case_transient_retry", case_id=signal.case_id,
                                   attempt=attempt_index, error=str(exc))
                    if attempt_index == 3:
                        raise
                    first_failed = True
                    generator.output_off()
                    time.sleep(0.15)
                except RuntimeError as exc:
                    text = str(exc).lower()
                    if "dma" in text:
                        error_totals["dma_error"] += 1
                        raise
                    if "fatal" in text or "capture_fail" in text or "algorithm_fail" in text:
                        error_totals["fatal"] += 1
                        raise
                    if "uart" in text and "failure" in text:
                        raise
                    raise

            if not attempts:
                raise RuntimeError(f"no valid attempts for {signal.case_id}")
            final_measured = median_attempt(signal, attempts) if len(attempts) == 3 else attempts[-1]["measured"]
            final_reasons, final_metrics = evaluate(signal, final_measured)
            if final_reasons:
                distinct_failed_cases.append(signal.case_id)
            for item in final_measured["components"]:
                component_rows.append({
                    "case_id": signal.case_id, "requirement": requirement, **item,
                    "verdict": "PASS" if item["peak_abs_error_mv"] <= 5.0 else "FAIL",
                })
            case_rows.append({
                "case_id": signal.case_id, "requirement": requirement,
                "attempt_count": len(attempts), "f1_reference_hz": signal.f1_hz,
                "f1_measured_hz": final_measured["f1_hz"],
                "f1_abs_error_hz": final_metrics["f1_abs_error_hz"],
                "upp_reference_mv": signal.upp_mv, "upp_measured_mv": final_measured["upp_mv"],
                "upp_abs_error_mv": final_metrics["upp_abs_error_mv"],
                "urms_reference_mv": final_metrics["urms_reference_mv"],
                "urms_measured_mv": final_measured["urms_mv"],
                "urms_abs_error_mv": final_metrics["urms_abs_error_mv"],
                "response_time_ms": final_metrics["response_time_ms"],
                "max_component_peak_abs_error_mv": final_metrics["max_component_peak_abs_error_mv"],
                "component_results_json": json.dumps(final_measured["components"], sort_keys=True),
                "calibration_version": calibration["calibration_version"],
                "calibration_crc32": calibration["crc32"], "load_ohm": 50.0,
                "generator_id": generator.idn, "reference_mode": "DG4162_SETPOINT",
                **error_totals, "verdict": "PASS" if not final_reasons else "FAIL",
                "failure_reasons": ";".join(final_reasons),
            })
            progress[requirement] += 1
            print(f"{requirement} {progress[requirement]}/{totals[requirement]}", flush=True)
            if len(distinct_failed_cases) >= 2:
                raise RuntimeError("two distinct cases exceeded fixed numerical thresholds: " +
                                   ",".join(distinct_failed_cases))

        write_csv(args.output / "case_results.csv", case_rows, CASE_FIELDS)
        write_csv(args.output / "case_attempts.csv", attempt_rows, ATTEMPT_FIELDS)
        write_csv(args.output / "component_results.csv", component_rows, COMPONENT_FIELDS)
        summary: dict[str, Any] = {
            "completed_utc": utc_now(), "bitstream_regenerated": False,
            "reference_mode": "DG4162_SETPOINT", "thresholds": THRESHOLDS,
            "calibration": calibration, "error_totals": error_totals,
            "requirements": {}, "failed_cases": distinct_failed_cases,
        }
        for requirement, total in (("R1", 12), ("R2", 15)):
            rows = [row for row in case_rows if row["requirement"] == requirement]
            summary["requirements"][requirement] = {
                "passed": sum(row["verdict"] == "PASS" for row in rows), "total": total,
                "max_upp_abs_error_mv": max(row["upp_abs_error_mv"] for row in rows),
                "max_urms_abs_error_mv": max(row["urms_abs_error_mv"] for row in rows),
                "max_f1_abs_error_hz": max(row["f1_abs_error_hz"] for row in rows),
                "max_component_peak_abs_error_mv": max(row["max_component_peak_abs_error_mv"] for row in rows),
                "max_response_time_ms": max(row["response_time_ms"] for row in rows),
            }
        summary["all_pass"] = (
            summary["requirements"]["R1"]["passed"] == 12
            and summary["requirements"]["R2"]["passed"] == 15
            and not any(error_totals.values())
        )
        write_json(args.output / "summary.json", summary)
        evidence.event("run_complete", all_pass=summary["all_pass"])
        print("G_SETPOINT_ACCEPTANCE_PASS" if summary["all_pass"] else "G_SETPOINT_ACCEPTANCE_FAIL", flush=True)
        return 0 if summary["all_pass"] else 1
    except Exception as exc:
        failure = str(exc)
        if evidence is not None:
            evidence.event("run_failed", error=failure)
        print(f"G_SETPOINT_ACCEPTANCE_FAIL {failure}", flush=True)
        return 1
    finally:
        if generator is not None:
            try:
                generator.output_off()
            except Exception as exc:
                if evidence is not None:
                    evidence.event("output_off_failure", error=str(exc))
        if uart is not None:
            uart.close()
        if generator is not None:
            try:
                generator.transport.close()
            except Exception:
                pass
        if manager is not None:
            manager.close()
        if evidence is not None:
            write_csv(args.output / "calibration_points.partial.csv", calibration_rows, CAL_FIELDS)
            write_csv(args.output / "case_results.partial.csv", case_rows, CASE_FIELDS)
            write_csv(args.output / "case_attempts.partial.csv", attempt_rows, ATTEMPT_FIELDS)
            write_csv(args.output / "component_results.partial.csv", component_rows, COMPONENT_FIELDS)
            if failure:
                write_json(args.output / "failure.json", {"utc": utc_now(), "error": failure,
                                                            "bitstream_regenerated": False})
            evidence.close()


if __name__ == "__main__":
    raise SystemExit(main())
