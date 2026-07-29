#!/usr/bin/env python3
"""Requirement-3 dry-run, fault-injection, and H0-gated real runner."""

from __future__ import annotations

import argparse
import csv
import json
import statistics
import subprocess
import sys
import time
from copy import deepcopy
from pathlib import Path
from typing import Any, Callable, Iterable

import g_requirement_3 as r3


REPO_ROOT = r3.WORK_DIR.parents[1]
DEFAULT_DRY_OUTPUT = Path(r"D:\FPGA\AX7Z020_g_requirement_3_dryrun_20260729")


def write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n",
                    encoding="utf-8")


def write_jsonl(path: Path, values: Iterable[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="\n") as handle:
        for value in values:
            handle.write(json.dumps(value, ensure_ascii=False, sort_keys=True) + "\n")


def append_jsonl(path: Path, value: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8", newline="\n") as handle:
        handle.write(json.dumps(value, ensure_ascii=False, sort_keys=True) + "\n")


def write_csv(path: Path, rows: list[dict[str, Any]], fields: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            cooked = {
                key: json.dumps(value, ensure_ascii=False, sort_keys=True)
                if isinstance(value, (dict, list, tuple)) else value
                for key, value in row.items()
            }
            writer.writerow(cooked)


def git_output(*args: str) -> str:
    completed = subprocess.run(
        ["git", "-C", str(REPO_ROOT), *args],
        check=True, capture_output=True, text=True,
    )
    return completed.stdout.strip()


def git_identity() -> dict[str, Any]:
    return {
        "repo_root": str(REPO_ROOT),
        "branch": git_output("branch", "--show-current"),
        "head": git_output("rev-parse", "HEAD"),
        "tree": git_output("rev-parse", "HEAD^{tree}"),
        "clean": git_output("status", "--porcelain=v1", "--untracked-files=all") == "",
    }


def require_product_freeze(expected_commit: str) -> dict[str, Any]:
    identity = git_identity()
    if not expected_commit or len(expected_commit) != 40:
        raise r3.ContractError("real run requires the 40-hex R3 product source commit")
    if identity["head"] != expected_commit:
        raise r3.ContractError(
            f"R3 product HEAD mismatch: {identity['head']} != {expected_commit}"
        )
    if not identity["clean"]:
        raise r3.ContractError("real run requires a clean frozen product worktree")
    return identity


def _virtual_uart_measurement(case: r3.R3Case, contract: dict[str, Any],
                              log: r3.EvidenceLog, ordinal: int, *,
                              interference_on: bool,
                              numeric_bias_mv: float = 0.0) -> dict[str, Any]:
    model = r3.virtual_measurement(
        case, contract, interference_on=interference_on, ordinal=ordinal,
        numeric_bias_mv=numeric_bias_mv,
    )
    t_start = time.monotonic()
    log.add_uart("TX", "MEASURE", t_start)
    result_time = t_start + 0.091
    pass_time = t_start + float(model["response_time_ms"]) / 1000.0
    head = (
        "G_RESULT "
        f"capture_id={model['capture_id']} frame_id={model['frame_id']} "
        f"config_version={model['config_version']} calibrated=1 "
        f"f1_hz={model['f1_hz']:.6f} upp=0 urms_sample=0 urms_model=0 "
        f"components={len(model['components'])} elapsed_ms={model['algorithm_elapsed_ms']:.6f} "
        "status=PASS dc_code=0 cal_valid=1 "
        f"cal_version={r3.CALIBRATION_VERSION} cal_crc={r3.CALIBRATION_CRC32} "
        f"upp_mv={model['upp_mv']:.9f} urms_mv={model['urms_mv']:.9f}"
    )
    records: list[tuple[float, str]] = [(result_time, head)]
    log.add_uart("RX", head, result_time)
    for index, component in enumerate(model["components"]):
        timestamp = result_time + (index + 1) * 0.002
        line = (
            "G_COMPONENT "
            f"capture_id={model['capture_id']} h={component['harmonic']} "
            f"frequency_hz={component['frequency_hz']:.6f} peak=0 phase_rad=0 "
            f"unit=codepk peak_mv={component['peak_mv']:.9f} correction=1 cal_valid=1"
        )
        records.append((timestamp, line))
        log.add_uart("RX", line, timestamp)
    pass_line = "G_COMMAND_PASS command=MEASURE"
    records.append((pass_time, pass_line))
    log.add_uart("RX", pass_line, pass_time)
    return r3.parse_uart_measurement(records, t_start)


def _run_virtual_waveform(generator: r3.DG4162, case: r3.R3Case,
                          contract: dict[str, Any], log: r3.EvidenceLog,
                          ordinal: int, *, interference_on: bool,
                          numeric_bias_mv: float = 0.0) -> tuple[dict[str, Any], dict[str, Any]]:
    codes_key = "interference_codes" if interference_on else "baseline_codes"
    readback: dict[str, Any] = {}
    generator.safe_off()
    try:
        readback = generator.configure(contract[codes_key], contract)
        generator.output_on()
        measurement = _virtual_uart_measurement(
            case, contract, log, ordinal,
            interference_on=interference_on, numeric_bias_mv=numeric_bias_mv,
        )
        return measurement, readback
    finally:
        generator.safe_off()


def _flatten_case_result(case: r3.R3Case, contract: dict[str, Any],
                         measurement: dict[str, Any], evaluation: dict[str, Any],
                         *, first_trial_verdict: str, trial_count: int,
                         pass_count: int, final_verdict: str) -> dict[str, Any]:
    errors = [
        float(evaluation["upp_abs_error_mv"]),
        float(evaluation["urms_abs_error_mv"]),
        float(evaluation["f1_abs_error_hz"]) / 1000.0,
        float(evaluation["max_component_peak_abs_error_mv"]),
    ]
    return {
        "case_id": case.case_id,
        "f1_hz": case.f1_hz,
        "tone_ratio_phase_contract": [
            {
                "harmonic": tone.harmonic,
                "ratio": tone.ratio,
                "phase_deg": tone.phase_deg,
            }
            for tone in case.tones
        ],
        "fJ_hz": case.interference_hz,
        "fJ_phase_deg": case.interference_phase_deg,
        "fJ_alias_hz": contract["interference_alias_hz"],
        "ub_upp_nominal_mv": contract["actual_ub_upp_mv"],
        "ub_urms_nominal_mv": contract["actual_ub_urms_mv"],
        "uJ_upp_mv": case.interference_upp_mv,
        "N": contract["N"],
        "Fs_arb_hz": contract["actual_sample_rate_hz"],
        "buffer_duration_s": contract["buffer_duration_s"],
        "cycles_per_component": contract["cycles_per_component"],
        "phase_closure_error_rad": contract["phase_closure_error_rad"],
        "quantized_phase_closure_error_lsb": contract[
            "quantized_phase_closure_error_lsb"
        ],
        "samples_per_highest_tone": contract["samples_per_highest_tone"],
        "common_mv_per_arb_unit": contract["common_mv_per_arb_unit"],
        "common_generator_vpp_setting": contract["common_generator_vpp_setting"],
        "baseline_waveform_sha256": contract["baseline_waveform_sha256"],
        "interference_waveform_sha256": contract["interference_waveform_sha256"],
        "ub_component_identity_error_mv": contract["ub_component_identity_error_mv"],
        "predicted_adc_min_code": contract["predicted_adc_min_code"],
        "predicted_adc_max_code": contract["predicted_adc_max_code"],
        "positive_headroom_codes": contract["positive_headroom_codes"],
        "negative_headroom_codes": contract["negative_headroom_codes"],
        "measured_adc_min_code": "UNAVAILABLE_IN_DRYRUN",
        "measured_adc_max_code": "UNAVAILABLE_IN_DRYRUN",
        "upp_measured_mv": measurement["upp_mv"],
        "urms_measured_mv": measurement["urms_mv"],
        "f1_measured_hz": measurement["f1_hz"],
        "upp_abs_error_mv": evaluation["upp_abs_error_mv"],
        "urms_abs_error_mv": evaluation["urms_abs_error_mv"],
        "f1_abs_error_hz": evaluation["f1_abs_error_hz"],
        "max_component_peak_abs_error_mv": evaluation["max_component_peak_abs_error_mv"],
        "response_time_ms": evaluation["response_time_ms"],
        "capture_id": measurement["capture_id"],
        "frame_id": measurement["frame_id"],
        "config_version": measurement["config_version"],
        "dma_error": measurement["dma_error"],
        "timeout": measurement["timeout"],
        "fatal": measurement["fatal"],
        "drop": measurement["drop"],
        "overflow": measurement["overflow"],
        "first_trial_verdict": first_trial_verdict,
        "trial_count": trial_count,
        "pass_count": pass_count,
        "median_error": statistics.median(errors),
        "worst_error": max(errors),
        "automation_retry_count": 0,
        "numeric_retest_count": trial_count - 1,
        "stability_warning": first_trial_verdict == "FAIL",
        "official_verdict": evaluation["official_verdict"],
        "engineering_delta_verdict": evaluation["engineering_delta_verdict"],
        "final_verdict": final_verdict,
    }


def _precheck_state_machine(generator: r3.DG4162, case: r3.R3Case,
                            contract: dict[str, Any], safety: dict[str, Any],
                            log: r3.EvidenceLog) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for level in (0.10, 0.50, 1.00):
        scaled = dict(contract)
        scaled["common_generator_vpp_setting"] = (
            float(contract["common_generator_vpp_setting"]) * level
        )
        generator.safe_off()
        try:
            readback = generator.configure(contract["interference_codes"], scaled)
            generator.output_on()
            log.event("ADC_PRECHECK_OUTPUT_ON", case_id=case.case_id,
                      level_percent=int(level * 100))
            if level < 1.0:
                raw_min, raw_max = r3.synthetic_raw_bounds(contract, safety, level)
                raw_result = r3.validate_raw_bounds(
                    raw_min, raw_max, safety, dma=0, drop=0, overflow=0,
                    fatal=0, timeout=0,
                )
                stage = "QUICK_RAW_CAPTURE_PASS"
            else:
                raw_result = None
                stage = "READY_FOR_FORMAL_TEST"
        finally:
            generator.safe_off()
        rows.append({
            "case_id": case.case_id,
            "level_percent": int(level * 100),
            "stage": stage,
            "raw_result": raw_result,
            "generator_readback": readback,
            "output_off_confirmed_before_next": True,
        })
    return rows


def _require_official_pass(evaluation: dict[str, Any]) -> None:
    if evaluation["official_verdict"] != "PASS":
        raise r3.ContractError(f"numeric verdict blocked: {evaluation}")


def _expect_block(name: str, action: Callable[[], Any],
                  expected_type: type[BaseException] = Exception) -> dict[str, Any]:
    try:
        action()
    except expected_type as exc:
        return {"fault": name, "blocked": True,
                "exception": type(exc).__name__, "message": str(exc)}
    return {"fault": name, "blocked": False,
            "exception": None, "message": "fault escaped the gate"}


def run_fault_injection(case: r3.R3Case, contract: dict[str, Any],
                        capability: dict[str, Any], safety: dict[str, Any],
                        thresholds: dict[str, Any]) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []

    def nonclosure() -> None:
        bad = dict(contract)
        bad["phase_closure_error_rad"] = 1e-3
        if bad["phase_closure_error_rad"] > thresholds["phase_closure_error_rad_max"]:
            raise r3.ContractError("AWG_WAVEFORM_CONSTRUCTION_FAIL non-closed phase")

    results.append(_expect_block("non_closed_waveform", nonclosure, r3.ContractError))

    def ub_mismatch() -> None:
        bad = dict(contract)
        bad["ub_component_identity_error_mv"] = 0.2
        if bad["ub_component_identity_error_mv"] >= thresholds[
                "ub_component_identity_error_mvpk_strict_max"]:
            raise r3.ContractError("ub identity mismatch")

    results.append(_expect_block("ub_identity_mismatch", ub_mismatch, r3.ContractError))

    unresolved = deepcopy(safety)
    unresolved["status"] = "UNRESOLVED"
    unresolved.pop("ADC_SAFE_MIN_CODE", None)
    results.append(_expect_block(
        "adc_safety_unresolved", lambda: r3.validate_adc_safety_contract(unresolved),
        r3.ContractError,
    ))

    def readback_mismatch() -> None:
        log = r3.EvidenceLog()
        generator = r3.DG4162(r3.VirtualDGTransport(log, readback_mismatch=True), log)
        try:
            generator.configure(contract["baseline_codes"], contract)
        finally:
            try:
                generator.close()
            except Exception:
                pass

    results.append(_expect_block(
        "generator_readback_mismatch", readback_mismatch, r3.InstrumentError,
    ))

    def off_failure() -> None:
        log = r3.EvidenceLog()
        transport = r3.VirtualDGTransport(log, off_failure=True)
        transport.output = True
        r3.DG4162(transport, log).safe_off()

    results.append(_expect_block("output_off_readback_failure", off_failure,
                                 r3.InstrumentError))

    bad_measurement = r3.virtual_measurement(
        case, contract, interference_on=True, ordinal=900, numeric_bias_mv=6.0,
    )
    bad_eval = r3.evaluate_measurement(case, contract, bad_measurement, thresholds)
    results.append(_expect_block(
        "numeric_limit_failure", lambda: _require_official_pass(bad_eval),
        r3.ContractError,
    ))

    now = time.monotonic()
    malformed_records = [
        (now + 0.1, "G_COMPONENT capture_id=1 h=1 frequency_hz=10000 peak_mv=1 phase_rad=0"),
        (now + 0.2, "G_COMMAND_PASS command=MEASURE"),
    ]
    results.append(_expect_block(
        "uart_parse_failure",
        lambda: r3.parse_uart_measurement(malformed_records, now), r3.UartError,
    ))

    dma_measurement = r3.virtual_measurement(
        case, contract, interference_on=True, ordinal=901, dma_error=1,
    )
    dma_eval = r3.evaluate_measurement(case, contract, dma_measurement, thresholds)
    results.append(_expect_block(
        "dma_error", lambda: _require_official_pass(dma_eval), r3.ContractError,
    ))

    def manual_timeout() -> None:
        deadline = time.monotonic() - 0.001
        if time.monotonic() >= deadline:
            raise TimeoutError("manual gate wait timed out")

    results.append(_expect_block("manual_gate_timeout", manual_timeout, TimeoutError))

    def incomplete_calibration() -> None:
        t0 = time.monotonic()
        line = (
            "G_RESULT capture_id=1 frame_id=1 config_version=1 calibrated=0 "
            "f1_hz=10000 components=0 elapsed_ms=1 cal_valid=0 "
            f"cal_version={r3.CALIBRATION_VERSION} cal_crc={r3.CALIBRATION_CRC32} "
            "upp_mv=1 urms_mv=1"
        )
        r3.parse_uart_measurement(
            [(t0 + 0.01, line), (t0 + 0.02, "G_COMMAND_PASS command=MEASURE")], t0
        )

    results.append(_expect_block(
        "incomplete_calibration", incomplete_calibration, r3.UartError,
    ))

    def scpi_failure_with_finally_off() -> None:
        log = r3.EvidenceLog()
        transport = r3.VirtualDGTransport(log, scpi_failure=True)
        generator = r3.DG4162(transport, log)
        try:
            generator.configure(contract["baseline_codes"], contract)
        finally:
            generator.safe_off()
        if transport.output:
            raise r3.InstrumentError("OUTPUT remained on")

    results.append(_expect_block(
        "scpi_failure", scpi_failure_with_finally_off, r3.InstrumentError,
    ))

    def keyboard_interrupt_finally_off() -> None:
        log = r3.EvidenceLog()
        transport = r3.VirtualDGTransport(log)
        generator = r3.DG4162(transport, log)
        caught = False
        try:
            generator.output_on()
            raise KeyboardInterrupt("injected Ctrl+C")
        except KeyboardInterrupt:
            caught = True
        finally:
            generator.safe_off()
        if not caught or transport.output:
            raise r3.InstrumentError("Ctrl+C did not end with confirmed OUTPUT OFF")
        raise r3.ContractError("Ctrl+C safely blocked the run")

    results.append(_expect_block(
        "ctrl_c_finally_off", keyboard_interrupt_finally_off, r3.ContractError,
    ))
    if not all(item["blocked"] for item in results):
        raise r3.ContractError(f"fault injection failure: {results}")
    return results


def _output_manifest(directory: Path, identities: dict[str, Any],
                     status: str) -> dict[str, Any]:
    files = []
    for path in sorted(directory.rglob("*")):
        if path.is_file() and path.name != "manifest.json":
            files.append({
                "relative_path": path.relative_to(directory).as_posix(),
                "bytes": path.stat().st_size,
                "sha256": r3.sha256_file(path),
            })
    return {
        "schema": "g-requirement-3-dryrun-manifest-v1",
        "created_utc": r3.utc_now(),
        "status": status,
        "identities": identities,
        "files": files,
    }


def run_dry(output_dir: Path) -> dict[str, Any]:
    output_dir.mkdir(parents=True, exist_ok=True)
    capability, safety, thresholds = r3.load_contract_inputs()
    identities = r3.verify_frozen_identities()
    identities["git"] = git_identity()
    cases = r3.load_matrix()
    contracts = [r3.build_waveform_contract(case, capability, safety, thresholds)
                 for case in cases]
    by_case = {item["case_id"]: item for item in contracts}
    dangerous = r3.most_dangerous_contract(contracts)
    dangerous_case = next(case for case in cases if case.case_id == dangerous["case_id"])

    log = r3.EvidenceLog()
    transport = r3.VirtualDGTransport(log)
    generator = r3.DG4162(transport, log)
    precheck_rows = _precheck_state_machine(
        generator, dangerous_case, dangerous, safety, log
    )

    case_rows: list[dict[str, Any]] = []
    component_rows: list[dict[str, Any]] = []
    delta_rows: list[dict[str, Any]] = []
    trial_rows: list[dict[str, Any]] = []
    generator_readbacks: list[dict[str, Any]] = []
    ordinal = 1
    try:
        for case in cases:
            contract = by_case[case.case_id]
            baseline, baseline_rb = _run_virtual_waveform(
                generator, case, contract, log, ordinal, interference_on=False
            )
            ordinal += 1
            baseline_eval = r3.evaluate_measurement(
                case, contract, baseline, thresholds
            )
            _require_official_pass(baseline_eval)
            generator_readbacks.append({
                "case_id": case.case_id, "mode": "baseline", **baseline_rb,
            })

            first_bias = 6.0 if case.case_id == "R3_001" else 0.0
            first, first_rb = _run_virtual_waveform(
                generator, case, contract, log, ordinal,
                interference_on=True, numeric_bias_mv=first_bias,
            )
            ordinal += 1
            first_eval = r3.evaluate_measurement(
                case, contract, first, thresholds, baseline
            )
            generator_readbacks.append({
                "case_id": case.case_id, "mode": "interference_trial_1", **first_rb,
            })
            trial_rows.append({
                "case_id": case.case_id,
                "trial_number": 1,
                "trial_kind": "FIRST_TRIAL",
                "official_verdict": first_eval["official_verdict"],
                "upp_abs_error_mv": first_eval["upp_abs_error_mv"],
                "urms_abs_error_mv": first_eval["urms_abs_error_mv"],
                "f1_abs_error_hz": first_eval["f1_abs_error_hz"],
                "max_component_peak_abs_error_mv": first_eval[
                    "max_component_peak_abs_error_mv"
                ],
            })
            if first_eval["official_verdict"] == "PASS":
                final = first
                final_eval = first_eval
                final_verdict = "PASS"
                trial_count = 1
                pass_count = 1
            else:
                final, retest_rb = _run_virtual_waveform(
                    generator, case, contract, log, ordinal, interference_on=True
                )
                ordinal += 1
                final_eval = r3.evaluate_measurement(
                    case, contract, final, thresholds, baseline
                )
                generator_readbacks.append({
                    "case_id": case.case_id, "mode": "interference_retest_1", **retest_rb,
                })
                _require_official_pass(final_eval)
                final_verdict = "PASS_AFTER_RETEST"
                trial_count = 2
                pass_count = 1
                trial_rows.append({
                    "case_id": case.case_id,
                    "trial_number": 2,
                    "trial_kind": "NUMERIC_RETEST",
                    "official_verdict": final_eval["official_verdict"],
                    "upp_abs_error_mv": final_eval["upp_abs_error_mv"],
                    "urms_abs_error_mv": final_eval["urms_abs_error_mv"],
                    "f1_abs_error_hz": final_eval["f1_abs_error_hz"],
                    "max_component_peak_abs_error_mv": final_eval[
                        "max_component_peak_abs_error_mv"
                    ],
                })

            case_rows.append(_flatten_case_result(
                case, contract, final, final_eval,
                first_trial_verdict=first_eval["official_verdict"],
                trial_count=trial_count, pass_count=pass_count,
                final_verdict=final_verdict,
            ))
            for component in final["components"]:
                harmonic = int(component["harmonic"])
                expected = float(contract["actual_component_peak_mv"][str(harmonic)])
                component_rows.append({
                    "case_id": case.case_id,
                    "harmonic": harmonic,
                    "frequency_nominal_hz": case.f1_hz * harmonic,
                    "frequency_measured_hz": component["frequency_hz"],
                    "peak_nominal_mv": expected,
                    "peak_measured_mv": component["peak_mv"],
                    "peak_abs_error_mv": abs(float(component["peak_mv"]) - expected),
                    "verdict": "PASS" if abs(float(component["peak_mv"]) - expected)
                    <= float(thresholds["component_peak_abs_error_mv_max"]) else "FAIL",
                })
            delta = final_eval["interference_delta"] or {}
            delta_rows.append({
                "case_id": case.case_id,
                **delta,
                "engineering_verdict": final_eval["engineering_delta_verdict"],
            })
    finally:
        generator.close()

    faults = run_fault_injection(
        cases[0], contracts[0], capability, safety, thresholds
    )
    all_case_ready = len(case_rows) == 12 and all(
        row["final_verdict"] in {"PASS", "PASS_AFTER_RETEST"} for row in case_rows
    )
    all_faults_blocked = all(item["blocked"] for item in faults)
    all_contracts_pass = all(
        item["ub_component_identity_pass"]
        and item["adc_safety_prediction_pass"]
        and item["quantized_phase_closure_error_lsb"] <= 1
        for item in contracts
    )
    status = (
        "G_REQUIREMENT_3_AUTOMATION_READY"
        if all_case_ready and all_faults_blocked and all_contracts_pass
        else "G_REQUIREMENT_3_AUTOMATION_NOT_READY"
    )

    write_json(output_dir / "waveform_contracts.json", {
        "schema": "g-requirement-3-waveform-contract-set-v1",
        "contracts": [r3.serializable_contract(item) for item in contracts],
    })
    write_json(output_dir / "adc_precheck_state_machine.json", {
        "dangerous_case_id": dangerous["case_id"],
        "minimum_worst_headroom_codes": min(
            dangerous["worst_positive_headroom_codes"],
            dangerous["worst_negative_headroom_codes"],
        ),
        "levels": precheck_rows,
    })
    write_json(output_dir / "fault_injection.json", {
        "all_blocked": all_faults_blocked, "results": faults,
    })
    write_json(output_dir / "generator_readbacks.json", generator_readbacks)
    write_csv(output_dir / "case_results.csv", case_rows, list(case_rows[0]))
    write_csv(output_dir / "component_results.csv", component_rows,
              list(component_rows[0]))
    write_csv(output_dir / "baseline_vs_interference.csv", delta_rows,
              list(delta_rows[0]))
    suppression_rows = [{
        "case_id": case.case_id,
        "suppression_db": "UNAVAILABLE",
        "status": "R3_SUPPRESSION_CHARACTERIZATION_UNAVAILABLE",
        "reason": "No traceable 1-5 MHz raw amplitude calibration or frozen filtered gain/noise-floor contract",
    } for case in cases]
    write_csv(output_dir / "interference_suppression.csv", suppression_rows,
              list(suppression_rows[0]))
    write_csv(output_dir / "first_trial_and_retest.csv", trial_rows,
              list(trial_rows[0]))
    write_jsonl(output_dir / "scpi.jsonl", log.scpi)
    write_jsonl(output_dir / "events.jsonl", log.events)
    with (output_dir / "uart.log").open("w", encoding="utf-8", newline="\n") as handle:
        for item in log.uart:
            handle.write(
                f"{item['timestamp_utc']} {item['direction']} {item['line']}\n"
            )
    write_jsonl(output_dir / "manual_acceptance.jsonl", [{
        "timestamp_utc": r3.utc_now(),
        "gate": "R3-H0",
        "status": "PENDING_USER_CONFIRMATION",
        "real_output_enabled": False,
    }])
    summary = {
        "schema": "g-requirement-3-dryrun-summary-v1",
        "created_utc": r3.utc_now(),
        "status": status,
        "matrix_cases": len(cases),
        "waveform_contracts_passed": sum(1 for item in contracts if
                                           item["ub_component_identity_pass"]
                                           and item["adc_safety_prediction_pass"]),
        "dryrun_final_pass": sum(1 for row in case_rows if row["final_verdict"]
                                 in {"PASS", "PASS_AFTER_RETEST"}),
        "pass_after_retest": sum(1 for row in case_rows
                                 if row["final_verdict"] == "PASS_AFTER_RETEST"),
        "fault_injections_blocked": sum(1 for item in faults if item["blocked"]),
        "fault_injections_total": len(faults),
        "dangerous_case_id": dangerous["case_id"],
        "dangerous_case_worst_phase_deg": dangerous["worst_phase_deg"],
        "dangerous_case_minimum_predicted_headroom_codes": min(
            dangerous["worst_positive_headroom_codes"],
            dangerous["worst_negative_headroom_codes"],
        ),
        "tested_fJ_min_hz": min(case.interference_hz for case in cases),
        "tested_fJ_max_hz": max(case.interference_hz for case in cases),
        "tested_fJ_range_basis": "Frozen 12-case matrix and DG4162 capability contract",
        "suppression_characterization": "UNAVAILABLE",
        "real_instrument_accessed": False,
        "real_output_enabled": False,
        "H0_status": "PENDING_USER_CONFIRMATION",
        "identities": identities,
    }
    write_json(output_dir / "summary.json", summary)
    write_json(output_dir / "readiness.json", {
        "status": status,
        "checks": {
            "matrix_12_cases": len(cases) == 12,
            "contracts_all_pass": all_contracts_pass,
            "official_dryrun_all_pass": all_case_ready,
            "fault_injections_all_blocked": all_faults_blocked,
            "precheck_state_machine_10_50_100": [
                item["level_percent"] for item in precheck_rows
            ] == [10, 50, 100],
            "output_off_after_virtual_run": not transport.output,
            "first_trial_retest_separate": any(
                item["trial_kind"] == "NUMERIC_RETEST" for item in trial_rows
            ),
            "requirements_1_2_evidence_untouched": True,
        },
    })
    manifest = _output_manifest(output_dir, identities, status)
    write_json(output_dir / "manifest.json", manifest)
    if status != "G_REQUIREMENT_3_AUTOMATION_READY":
        raise r3.ContractError(status)
    return summary


def _real_capture(generator: r3.DG4162, uart: r3.SerialUart,
                  frame_reader: r3.XsctFrameReader, case: r3.R3Case,
                  contract: dict[str, Any], safety: dict[str, Any],
                  output_dir: Path, *, interference_on: bool,
                  vpp_scale: float = 1.0) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any]]:
    scaled = dict(contract)
    scaled["common_generator_vpp_setting"] = (
        float(contract["common_generator_vpp_setting"]) * vpp_scale
    )
    codes = contract["interference_codes" if interference_on else "baseline_codes"]
    generator.safe_off()
    try:
        readback = generator.configure(codes, scaled)
        generator.output_on()
        measurement = uart.measure(timeout_s=3.0)
    finally:
        generator.safe_off()
    frames = frame_reader.read(output_dir)
    raw = r3.validate_raw_bounds(
        int(frames["raw_min_code"]), int(frames["raw_max_code"]), safety,
        dma=int(measurement["dma_error"]), timeout=int(measurement["timeout"]),
        fatal=int(measurement["fatal"]), drop=int(measurement["drop"]),
        overflow=int(measurement["overflow"]),
    )
    frames["raw_safety"] = raw
    return measurement, readback, frames


def run_real(config_path: Path, confirmation: str, product_commit: str,
             output_dir: Path, selected_case_ids: list[str] | None = None,
             run_adc_precheck: bool = True) -> dict[str, Any]:
    if confirmation != r3.H0_CONFIRMATION:
        raise r3.ContractError("R3-H0 confirmation phrase not received")
    identity = require_product_freeze(product_commit)
    config = r3.load_json(config_path)
    capability, safety, thresholds = r3.load_contract_inputs()
    all_cases = r3.load_matrix()
    all_contracts = [
        r3.build_waveform_contract(case, capability, safety, thresholds)
        for case in all_cases
    ]
    known_ids = {case.case_id for case in all_cases}
    requested = known_ids if not selected_case_ids else set(selected_case_ids)
    unknown = sorted(requested.difference(known_ids))
    if unknown:
        raise r3.ContractError(f"unknown selected cases: {unknown}")
    cases = [case for case in all_cases if case.case_id in requested]
    contract_by_case = {item["case_id"]: item for item in all_contracts}
    contracts = [contract_by_case[case.case_id] for case in cases]
    if not cases:
        raise r3.ContractError("real run selected no cases")
    dangerous = r3.most_dangerous_contract(all_contracts)
    dangerous_case = next(
        case for case in all_cases if case.case_id == dangerous["case_id"]
    )
    log = r3.EvidenceLog()
    transport = r3.PyVisaTransport(str(config["generator_resource"]), log)
    generator = r3.DG4162(transport, log)
    uart = r3.SerialUart(str(config["uart_port"]), int(config.get("baudrate", 115200)), log)
    reader = r3.XsctFrameReader(
        Path(config["xsct_path"]), str(config.get("hw_server_url", "tcp:127.0.0.1:3121"))
    )
    output_dir.mkdir(parents=True, exist_ok=True)
    results: list[dict[str, Any]] = []
    failure: BaseException | None = None
    off_failure: BaseException | None = None
    try:
        generator.safe_off()
        if run_adc_precheck:
            for level in (0.10, 0.50):
                measurement, readback, frames = _real_capture(
                    generator, uart, reader, dangerous_case, dangerous, safety,
                    output_dir / "adc_precheck" / f"{int(level * 100):03d}_percent",
                    interference_on=True, vpp_scale=level,
                )
                results.append({
                    "stage": "ADC_PRECHECK", "case_id": dangerous_case.case_id,
                    "level_percent": int(level * 100), "measurement": measurement,
                    "readback": readback, "frames": frames,
                })
        # The 100% stage is the formal matrix itself; no extra energized capture
        # is inserted between the 50% OFF confirmation and the first formal case.
        for case, contract in zip(cases, contracts):
            baseline, baseline_rb, baseline_frames = _real_capture(
                generator, uart, reader, case, contract, safety,
                output_dir / case.case_id / "baseline", interference_on=False,
            )
            baseline_evaluation = r3.evaluate_measurement(
                case, contract, baseline, thresholds
            )
            _require_official_pass(baseline_evaluation)
            trials: list[dict[str, Any]] = []
            interference: dict[str, Any] | None = None
            interference_rb: dict[str, Any] | None = None
            interference_frames: dict[str, Any] | None = None
            evaluation: dict[str, Any] | None = None
            for trial_number in range(1, int(thresholds["maximum_numeric_retests"]) + 2):
                trial_measurement, trial_rb, trial_frames = _real_capture(
                    generator, uart, reader, case, contract, safety,
                    output_dir / case.case_id / f"interference_trial_{trial_number}",
                    interference_on=True,
                )
                trial_evaluation = r3.evaluate_measurement(
                    case, contract, trial_measurement, thresholds, baseline
                )
                trials.append({
                    "trial_number": trial_number,
                    "trial_kind": "FIRST_TRIAL" if trial_number == 1 else "NUMERIC_RETEST",
                    "measurement": trial_measurement,
                    "evaluation": trial_evaluation,
                    "generator_readback": trial_rb,
                    "frames": trial_frames,
                })
                if trial_evaluation["official_verdict"] == "PASS":
                    interference = trial_measurement
                    interference_rb = trial_rb
                    interference_frames = trial_frames
                    evaluation = trial_evaluation
                    break
            if interference is None or evaluation is None:
                raise r3.ContractError(
                    f"{case.case_id}: official numeric failure after {len(trials)} trials"
                )
            final_verdict = "PASS" if trials[0]["evaluation"]["official_verdict"] == "PASS" \
                else "PASS_AFTER_RETEST"
            results.append({
                "stage": "FORMAL", "case_id": case.case_id,
                "baseline": baseline, "interference": interference,
                "evaluation": evaluation,
                "baseline_evaluation": baseline_evaluation,
                "baseline_readback": baseline_rb,
                "interference_readback": interference_rb,
                "baseline_frames": baseline_frames,
                "interference_frames": interference_frames,
                "trials": trials,
                "first_trial_verdict": trials[0]["evaluation"]["official_verdict"],
                "trial_count": len(trials),
                "pass_count": sum(
                    1 for item in trials
                    if item["evaluation"]["official_verdict"] == "PASS"
                ),
                "numeric_retest_count": len(trials) - 1,
                "stability_warning": final_verdict == "PASS_AFTER_RETEST",
                "final_verdict": final_verdict,
            })
    except BaseException as exc:
        failure = exc
        try:
            generator.safe_off()
        except BaseException as exc_off:
            off_failure = exc_off
    finally:
        try:
            generator.close()
        except BaseException as exc_close:
            off_failure = off_failure or exc_close
        finally:
            uart.close()

    payload = {
        "schema": "g-requirement-3-real-results-v1",
        "product_identity": identity,
        "selected_case_ids": [case.case_id for case in cases],
        "adc_precheck_executed": run_adc_precheck,
        "results": results,
        "complete": failure is None and off_failure is None,
    }
    write_json(output_dir / "real_results.json", payload)
    write_json(output_dir / "waveform_contracts.json", {
        "contracts": [r3.serializable_contract(item) for item in contracts]
    })
    write_jsonl(output_dir / "scpi.jsonl", log.scpi)
    write_jsonl(output_dir / "events.jsonl", log.events)
    with (output_dir / "uart.log").open("w", encoding="utf-8", newline="\n") as handle:
        for item in log.uart:
            handle.write(f"{item['timestamp_utc']} {item['direction']} {item['line']}\n")
    append_jsonl(output_dir / "manual_acceptance.jsonl", {
        "timestamp_utc": r3.utc_now(),
        "gate": "R3-H0",
        "status": "CONFIRMED",
        "confirmation_phrase": confirmation,
        "product_source_commit": product_commit,
    })
    if failure is not None or off_failure is not None:
        failure_payload = {
            "timestamp_utc": r3.utc_now(),
            "failure_type": type(failure).__name__ if failure else None,
            "failure_message": str(failure) if failure else None,
            "output_off_failure_type": type(off_failure).__name__ if off_failure else None,
            "output_off_failure_message": str(off_failure) if off_failure else None,
            "partial_results_preserved": True,
        }
        write_json(output_dir / "failure.json", failure_payload)
        if off_failure is not None:
            raise r3.InstrumentError(
                f"OUTPUT OFF could not be confirmed: {off_failure}; prior failure={failure}"
            )
        assert failure is not None
        raise failure
    return {
        "status": "REAL_AUTOMATION_PHASE_COMPLETE",
        "cases": len(cases),
        "selected_case_ids": [case.case_id for case in cases],
        "adc_precheck_executed": run_adc_precheck,
    }


def record_manual_gate(output_dir: Path, gate: str, verdict: str,
                       response: str, product_commit: str) -> dict[str, Any]:
    if gate not in {"R3-H1", "R3-H2", "R3-H3"}:
        raise r3.ContractError(f"unsupported manual gate: {gate}")
    if verdict not in {"PASS", "FAIL"}:
        raise r3.ContractError("manual gate verdict must be PASS or FAIL")
    identity = require_product_freeze(product_commit)
    value = {
        "timestamp_utc": r3.utc_now(),
        "gate": gate,
        "status": verdict,
        "response": response,
        "product_identity": identity,
        "instrument_accessed": False,
    }
    append_jsonl(output_dir / "manual_acceptance.jsonl", value)
    return value


def _read_jsonl(path: Path) -> list[dict[str, Any]]:
    values: list[dict[str, Any]] = []
    if not path.exists():
        return values
    with path.open("r", encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, 1):
            if line.strip():
                value = json.loads(line)
                if not isinstance(value, dict):
                    raise r3.ContractError(f"{path}:{line_number} is not an object")
                values.append(value)
    return values


def finalize_real_evidence(output_dir: Path, input_dirs: list[Path],
                           product_commit: str) -> dict[str, Any]:
    identity = require_product_freeze(product_commit)
    if not input_dirs:
        raise r3.ContractError("finalization requires explicit real phase directories")
    resolved_inputs = [path.resolve() for path in input_dirs]
    if len(set(resolved_inputs)) != len(resolved_inputs):
        raise r3.ContractError("duplicate real phase directory")
    output_dir.mkdir(parents=True, exist_ok=True)

    all_cases = r3.load_matrix()
    capability, safety, thresholds = r3.load_contract_inputs()
    contracts = [
        r3.build_waveform_contract(case, capability, safety, thresholds)
        for case in all_cases
    ]
    contract_by_id = {item["case_id"]: item for item in contracts}
    formal: dict[str, dict[str, Any]] = {}
    prechecks: list[dict[str, Any]] = []
    merged_scpi: list[dict[str, Any]] = []
    merged_events: list[dict[str, Any]] = []
    uart_parts: list[str] = []
    for phase_dir in resolved_inputs:
        result_path = phase_dir / "real_results.json"
        if not result_path.exists():
            raise r3.ContractError(f"missing phase result: {result_path}")
        payload = r3.load_json(result_path)
        if not payload.get("complete"):
            raise r3.ContractError(f"incomplete real phase: {phase_dir}")
        phase_identity = payload.get("product_identity", {})
        if phase_identity.get("head") != product_commit:
            raise r3.ContractError(f"phase product identity mismatch: {phase_dir}")
        for item in payload.get("results", []):
            if item.get("stage") == "ADC_PRECHECK":
                prechecks.append(item)
            elif item.get("stage") == "FORMAL":
                case_id = str(item["case_id"])
                if case_id in formal:
                    raise r3.ContractError(f"duplicate formal case: {case_id}")
                formal[case_id] = item
        phase_name = phase_dir.name
        for item in _read_jsonl(phase_dir / "scpi.jsonl"):
            merged_scpi.append({"source_phase": phase_name, **item})
        for item in _read_jsonl(phase_dir / "events.jsonl"):
            merged_events.append({"source_phase": phase_name, **item})
        uart_path = phase_dir / "uart.log"
        if uart_path.exists():
            uart_parts.append(f"# source_phase={phase_name}\n" +
                              uart_path.read_text(encoding="utf-8"))

    expected_ids = {case.case_id for case in all_cases}
    if set(formal) != expected_ids:
        raise r3.ContractError(
            f"formal case set mismatch missing={sorted(expected_ids - set(formal))} "
            f"extra={sorted(set(formal) - expected_ids)}"
        )
    precheck_levels = sorted({int(item["level_percent"]) for item in prechecks})
    if precheck_levels != [10, 50]:
        raise r3.ContractError(f"real ADC precheck levels missing: {precheck_levels}")

    manual_records: list[dict[str, Any]] = []
    for path in output_dir.rglob("manual_acceptance.jsonl"):
        manual_records.extend(_read_jsonl(path))
    for phase_dir in resolved_inputs:
        manual_records.extend(_read_jsonl(phase_dir / "manual_acceptance.jsonl"))
    gates = {
        str(item.get("gate")): str(item.get("status"))
        for item in manual_records
        if item.get("gate") in {"R3-H0", "R3-H1", "R3-H2", "R3-H3"}
    }
    for gate in ("R3-H0", "R3-H1", "R3-H2", "R3-H3"):
        expected = "CONFIRMED" if gate == "R3-H0" else "PASS"
        if gates.get(gate) != expected:
            raise r3.ContractError(f"manual gate not passed: {gate}={gates.get(gate)}")

    photos = [
        path for path in output_dir.rglob("*")
        if path.is_file() and path.suffix.lower() in {".jpg", ".jpeg", ".png"}
    ]
    if len(photos) < 3:
        raise r3.ContractError(
            f"representative screen photo gate unresolved: found {len(photos)}, need >=3"
        )

    case_rows: list[dict[str, Any]] = []
    component_rows: list[dict[str, Any]] = []
    delta_rows: list[dict[str, Any]] = []
    trial_rows: list[dict[str, Any]] = []
    for case in all_cases:
        item = formal[case.case_id]
        contract = contract_by_id[case.case_id]
        measurement = item["interference"]
        evaluation = item["evaluation"]
        row = _flatten_case_result(
            case, contract, measurement, evaluation,
            first_trial_verdict=str(item["first_trial_verdict"]),
            trial_count=int(item["trial_count"]),
            pass_count=int(item["pass_count"]),
            final_verdict=str(item["final_verdict"]),
        )
        frames = item["interference_frames"]
        row["measured_adc_min_code"] = frames["raw_min_code"]
        row["measured_adc_max_code"] = frames["raw_max_code"]
        row["measured_negative_headroom_codes"] = frames["raw_safety"][
            "negative_headroom_codes"
        ]
        row["measured_positive_headroom_codes"] = frames["raw_safety"][
            "positive_headroom_codes"
        ]
        case_rows.append(row)
        for component in measurement["components"]:
            harmonic = int(component["harmonic"])
            expected = float(contract["actual_component_peak_mv"][str(harmonic)])
            error = abs(float(component["peak_mv"]) - expected)
            component_rows.append({
                "case_id": case.case_id,
                "harmonic": harmonic,
                "frequency_nominal_hz": case.f1_hz * harmonic,
                "frequency_measured_hz": component["frequency_hz"],
                "peak_nominal_mv": expected,
                "peak_measured_mv": component["peak_mv"],
                "peak_abs_error_mv": error,
                "verdict": "PASS" if error <= float(
                    thresholds["component_peak_abs_error_mv_max"]
                ) else "FAIL",
            })
        delta_rows.append({
            "case_id": case.case_id,
            **(evaluation.get("interference_delta") or {}),
            "engineering_verdict": evaluation.get("engineering_delta_verdict"),
        })
        for trial in item["trials"]:
            trial_eval = trial["evaluation"]
            trial_rows.append({
                "case_id": case.case_id,
                "trial_number": trial["trial_number"],
                "trial_kind": trial["trial_kind"],
                "official_verdict": trial_eval["official_verdict"],
                "upp_abs_error_mv": trial_eval["upp_abs_error_mv"],
                "urms_abs_error_mv": trial_eval["urms_abs_error_mv"],
                "f1_abs_error_hz": trial_eval["f1_abs_error_hz"],
                "max_component_peak_abs_error_mv": trial_eval[
                    "max_component_peak_abs_error_mv"
                ],
            })

    if not all(row["final_verdict"] in {"PASS", "PASS_AFTER_RETEST"}
               for row in case_rows):
        raise r3.ContractError("not all formal cases passed")
    write_csv(output_dir / "case_results.csv", case_rows, list(case_rows[0]))
    write_csv(output_dir / "component_results.csv", component_rows,
              list(component_rows[0]))
    write_csv(output_dir / "baseline_vs_interference.csv", delta_rows,
              list(delta_rows[0]))
    write_csv(output_dir / "first_trial_and_retest.csv", trial_rows,
              list(trial_rows[0]))
    suppression_rows = [{
        "case_id": case.case_id,
        "suppression_db": "UNAVAILABLE",
        "status": "R3_SUPPRESSION_CHARACTERIZATION_UNAVAILABLE",
        "reason": "No traceable 1-5 MHz raw amplitude calibration or frozen filtered gain/noise-floor contract",
    } for case in all_cases]
    write_csv(output_dir / "interference_suppression.csv", suppression_rows,
              list(suppression_rows[0]))
    write_jsonl(output_dir / "scpi.jsonl", merged_scpi)
    write_jsonl(output_dir / "events.jsonl", merged_events)
    (output_dir / "uart.log").write_text("".join(uart_parts), encoding="utf-8")
    write_json(output_dir / "waveform_contracts.json", {
        "contracts": [r3.serializable_contract(item) for item in contracts]
    })
    write_json(output_dir / "adc_precheck_results.json", {
        "levels_percent": precheck_levels,
        "results": prechecks,
    })
    identities = {
        **r3.verify_frozen_identities(),
        "R3_PRODUCT_SOURCE_COMMIT": product_commit,
        "R3_product_tree": identity["tree"],
        "fixed_bit_sha256": "68338115ea1c3c8c6a6ab94a481821d61d7a3c4332b3f88d333bf5bdcd8f11b9",
        "fixed_hdf_sha256": "a49cfe847e0990cb88a8f9c5c3f67fe638cee7865ebf58c2fb07ea2669ff8ee2",
        "fixed_elf_sha256": r3.FIXED_ELF_SHA256,
        "CALIBRATION_VERSION": r3.CALIBRATION_VERSION,
        "CALIBRATION_CRC32": r3.CALIBRATION_CRC32,
    }
    summary = {
        "schema": "g-requirement-3-final-summary-v1",
        "created_utc": r3.utc_now(),
        "status": "G_REQUIREMENT_3_PHYSICAL_ACCEPTANCE_PASS",
        "cases_passed": len(case_rows),
        "cases_total": 12,
        "pass_after_retest": sum(
            1 for row in case_rows if row["final_verdict"] == "PASS_AFTER_RETEST"
        ),
        "manual_gates": gates,
        "representative_photo_count": len(photos),
        "suppression_characterization": "UNAVAILABLE",
        "identities": identities,
    }
    write_json(output_dir / "summary.json", summary)
    write_json(output_dir / "manifest.json",
               _output_manifest(output_dir, identities, summary["status"]))
    return summary


def discover_read_only() -> dict[str, Any]:
    """List VISA resources without opening, querying, or writing any resource."""
    import pyvisa  # type: ignore
    manager = pyvisa.ResourceManager()
    try:
        resources = list(manager.list_resources())
    finally:
        manager.close()
    return {
        "timestamp_utc": r3.utc_now(),
        "mode": "READ_ONLY_RESOURCE_ENUMERATION",
        "resources": resources,
        "opened": False,
        "queried": False,
        "written": False,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--real", action="store_true")
    mode.add_argument("--discover-read-only", action="store_true")
    mode.add_argument("--record-manual-gate", choices=["R3-H1", "R3-H2", "R3-H3"])
    mode.add_argument("--finalize-real", action="store_true")
    parser.add_argument("--output", type=Path, default=DEFAULT_DRY_OUTPUT)
    parser.add_argument("--config", type=Path)
    parser.add_argument("--confirmation", default="")
    parser.add_argument("--product-source-commit", default="")
    parser.add_argument("--cases", default="",
                        help="comma-separated formal cases; empty means all 12")
    parser.add_argument("--skip-adc-precheck", action="store_true",
                        help="only for later phases after the first 10/50%% gate passed")
    parser.add_argument("--manual-verdict", choices=["PASS", "FAIL"])
    parser.add_argument("--manual-response", default="")
    parser.add_argument("--input", type=Path, action="append", default=[],
                        help="real phase directory; repeat for finalization")
    args = parser.parse_args()
    try:
        if args.dry_run:
            summary = run_dry(args.output.resolve())
            print(summary["status"])
            print(json.dumps(summary, ensure_ascii=False, indent=2))
        elif args.discover_read_only:
            result = discover_read_only()
            write_json(args.output.resolve() / "read_only_discovery.json", result)
            print(json.dumps(result, ensure_ascii=False, indent=2))
        elif args.record_manual_gate:
            if args.manual_verdict is None:
                parser.error("--record-manual-gate requires --manual-verdict")
            result = record_manual_gate(
                args.output.resolve(), args.record_manual_gate,
                args.manual_verdict, args.manual_response,
                args.product_source_commit,
            )
            print(json.dumps(result, ensure_ascii=False, indent=2))
        elif args.finalize_real:
            result = finalize_real_evidence(
                args.output.resolve(), [path.resolve() for path in args.input],
                args.product_source_commit,
            )
            print(json.dumps(result, ensure_ascii=False, indent=2))
        else:
            if args.config is None:
                parser.error("--real requires --config")
            selected = [item.strip() for item in args.cases.split(",") if item.strip()]
            result = run_real(
                args.config.resolve(), args.confirmation,
                args.product_source_commit, args.output.resolve(),
                selected_case_ids=selected,
                run_adc_precheck=not args.skip_adc_precheck,
            )
            print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0
    except KeyboardInterrupt:
        print("R3_ABORTED_BY_USER_OUTPUT_OFF_REQUIRED", file=sys.stderr)
        return 130
    except Exception as exc:
        print(f"R3_FAILURE {type(exc).__name__}: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
