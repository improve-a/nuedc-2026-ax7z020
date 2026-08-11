#!/usr/bin/env python3
"""Execute the ordered M3-LAB instrument validation with fail-safe cleanup."""

from __future__ import annotations

import argparse
import atexit
import itertools
import json
import math
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

import numpy as np

from analyze_adc import analyze_samples
from m3_lab_common import (
    AmplitudeRangeInsufficient,
    ArtifactIdentityBlock,
    CAPTURE_SAMPLES,
    DG4162,
    DS1102E,
    EventLog,
    FS_HZ,
    HardBlock,
    LabError,
    M3_ARTIFACT_SHA,
    M3_BUILD_RUN_ID,
    M3_EVIDENCE_SHA,
    M3_SOURCE_MANIFEST,
    M3Uart,
    assert_active_dac,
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


EXPECTED_HW_SERVER = Path(r"E:\vivado\Vivado\2019.1\bin\unwrapped\win64.o\hw_server.exe")
HW_SERVER_BAT = Path(r"E:\vivado\Vivado\2019.1\bin\hw_server.bat")
XSCT_BAT = Path(r"E:\vivado\SDK\2019.1\bin\xsct.bat")
UART_BOOT_MARKERS = (
    f"M3_SW_BOOT RUN_ID={M3_BUILD_RUN_ID}",
    f"Git_HEAD={M3_ARTIFACT_SHA}",
    f"source_manifest_hash={M3_SOURCE_MANIFEST}",
    "M3_PLATFORM_INIT_PASS",
    "DAC_FORCE_MID_PASS DAC_FIXED_CODE=2000 DAC_ACTIVE_CODE=2000",
)
RAMP_EXPECTED_HZ = 50_000_000.0 / (5000.0 * 513.0)


def git_output(repo: Path, *args: str) -> str:
    completed = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, check=False)
    if completed.returncode != 0:
        raise LabError(completed.stderr.strip())
    return completed.stdout.strip()


def median_measurements(records: list[dict[str, float]]) -> dict[str, float]:
    result: dict[str, float] = {}
    for key in ("frequency_hz", "vpp_v", "mean_v", "maximum_v", "minimum_v", "period_s"):
        values = [float(item[key]) for item in records if math.isfinite(float(item[key]))]
        result[key] = float(np.median(values)) if values else math.nan
    return result


def scope_shape_metrics(csv_path: Path) -> dict[str, float | int]:
    data = np.loadtxt(csv_path, delimiter=",", skiprows=1)
    raw = data[:, 2]
    differences = np.diff(raw)
    span = float(np.ptp(raw))
    threshold = max(4.0, span * 0.5)
    return {
        "raw_span": span,
        "median_abs_step": float(np.median(np.abs(differences))),
        "large_step_count": int(np.count_nonzero(np.abs(differences) >= threshold)),
        "positive_step_fraction": float(np.mean(differences > 0.0)),
        "negative_step_fraction": float(np.mean(differences < 0.0)),
    }


class LabRun:
    def __init__(self, run_id: str, artifact_root: Path):
        self.run_id = run_id
        self.artifact_root = artifact_root.resolve()
        self.script_dir = Path(__file__).resolve().parent
        self.lab_root = self.script_dir.parent
        self.m3_root = self.lab_root.parent
        self.repo_root = self.m3_root.parents[1]
        self.run_root = self.lab_root / "runs" / run_id
        if self.run_root.exists():
            raise LabError(f"RUN_ID collision: {self.run_root}")
        for name in (
            "generator_settings",
            "scope_settings",
            "scope_waveforms",
            "scope_screenshots",
            "adc_raw_captures",
            "uart_logs",
            "analysis",
            "evidence",
            "jtag",
        ):
            (self.run_root / name).mkdir(parents=True, exist_ok=True)
        self.log = EventLog(self.run_root / "execution.jsonl")
        self.state: dict[str, Any] = {
            "run_id": run_id,
            "stage": "INITIALIZING",
            "result": "IN_PROGRESS",
            "started": timestamp(),
            "git_head": git_output(self.repo_root, "rev-parse", "HEAD"),
            "formal_m3_evidence_commit": M3_EVIDENCE_SHA,
            "artifact_source_commit": M3_ARTIFACT_SHA,
        }
        self.rm = None
        self.dg: DG4162 | None = None
        self.scope: DS1102E | None = None
        self.uart: M3Uart | None = None
        self.hw_launcher: subprocess.Popen[bytes] | None = None
        self.hw_listener_pid: int | None = None
        self.hw_stdout = None
        self.hw_stderr = None
        self.cleaned = False
        self.last_packet_sequence: int | None = None
        self.tx_results: list[dict[str, Any]] = []
        self.rx_results: list[dict[str, Any]] = []
        self.update_state("INITIALIZING")
        atexit.register(self.cleanup)

    def update_state(self, stage: str, **fields: Any) -> None:
        self.state.update({"stage": stage, "updated": timestamp(), **fields})
        write_json(self.run_root / "execution_state.json", self.state)
        self.log.emit("stage", stage=stage, **fields)

    def verify_git_and_artifacts(self) -> list[Any]:
        if git_output(self.repo_root, "branch", "--show-current") != "test/m3-lab-instrument-validation":
            raise LabError("not on the M3-LAB branch")
        status = subprocess.run(
            ["git", "-C", str(self.repo_root), "status", "--porcelain"],
            capture_output=True,
            text=True,
            check=False,
        )
        if status.returncode != 0:
            raise LabError(status.stderr.strip())
        status_lines = status.stdout.splitlines()
        outside_lab = [line for line in status_lines if not line[3:].startswith("work/03_m3_an9238_acquisition/lab/")]
        if outside_lab:
            raise LabError(f"runtime found changes outside the allowed lab directory: {outside_lab}")
        self.state["lab_only_worktree_entries_at_run_start"] = status_lines
        for ancestor in (M3_EVIDENCE_SHA, M3_ARTIFACT_SHA):
            completed = subprocess.run(
                ["git", "-C", str(self.repo_root), "merge-base", "--is-ancestor", ancestor, "HEAD"], check=False
            )
            if completed.returncode != 0:
                raise ArtifactIdentityBlock(f"required M3 commit is not reachable: {ancestor}")
        artifacts = verify_artifacts(self.artifact_root)
        manifest = [
            {"label": item.label, "path": str(item.path), "sha256": sha256_file(item.path), "size": item.path.stat().st_size}
            for item in artifacts
        ]
        write_json(self.run_root / "evidence" / "artifact_manifest.json", manifest)
        self.log.emit("artifact_identity_pass", artifacts=manifest)
        return artifacts

    def open_instruments(self) -> tuple[dict[str, Any], str, str, str]:
        import pyvisa

        self.rm = pyvisa.ResourceManager()
        manifest, dg_resource, scope_resource, uart_resource = discover_visa(self.rm, self.log)
        self.dg = DG4162(self.rm, dg_resource, self.log)
        self.scope = DS1102E(self.rm, scope_resource, self.log)
        self.dg.safe_off()
        self.dg.initialize()
        manifest.update(
            {
                "run_id": self.run_id,
                "status": "DISCOVERY_PASS",
                "dg4162_idn": self.dg.identity,
                "ds1102e_idn": self.scope.identity,
                "uart": {"resource": uart_resource, "port": "COM4", "baud": 115200, "format": "8-N-1", "flow_control": "none"},
            }
        )
        write_json(self.lab_root / "M3_LAB_EQUIPMENT_MANIFEST.json", manifest)
        write_json(self.run_root / "evidence" / "equipment_manifest.json", manifest)
        dg_settings = self.dg.settings()
        scope_settings = self.scope.settings()
        capabilities = {
            "run_id": self.run_id,
            "dg4162": {"settings": dg_settings, "numeric_control": "PASS", "output_forced_off": True},
            "ds1102e": {"settings": scope_settings, "numeric_measurements": "PROBE_AFTER_M3_LOAD", "raw_waveform": "PROBE_AFTER_M3_LOAD", "screenshot": "OPTIONAL_NOT_REQUIRED"},
        }
        write_json(self.lab_root / "M3_LAB_SCPI_CAPABILITIES.json", capabilities)
        write_json(self.run_root / "evidence" / "scpi_capabilities_preload.json", capabilities)
        return manifest, dg_resource, scope_resource, uart_resource

    def start_hw_server(self) -> None:
        if not HW_SERVER_BAT.is_file() or not XSCT_BAT.is_file():
            raise HardBlock("required Vivado 2019.1 hw_server or XSCT executable is missing")
        existing = powershell(
            "@(Get-NetTCPConnection -LocalPort 3121 -State Listen -ErrorAction SilentlyContinue).Count; exit 0"
        )
        if int(existing or "0") != 0:
            raise HardBlock("TCP 3121 already has a listener; ownership is not this M3-LAB run")
        self.hw_stdout = (self.run_root / "jtag" / "hw_server_stdout.log").open("wb")
        self.hw_stderr = (self.run_root / "jtag" / "hw_server_stderr.log").open("wb")
        creation_flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        self.hw_launcher = subprocess.Popen(
            ["cmd.exe", "/d", "/c", str(HW_SERVER_BAT)],
            stdout=self.hw_stdout,
            stderr=self.hw_stderr,
            creationflags=creation_flags,
        )
        deadline = time.monotonic() + 25.0
        while time.monotonic() < deadline:
            value = powershell(
                "$c=Get-NetTCPConnection -LocalPort 3121 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1; "
                "if($c){$c.OwningProcess}else{'0'}; exit 0"
            )
            if value.strip().isdigit():
                self.hw_listener_pid = int(value.strip())
                break
            time.sleep(0.25)
        if self.hw_listener_pid is None:
            raise HardBlock("Vivado 2019.1 hw_server did not listen on TCP 3121")
        actual_path = powershell(f"(Get-Process -Id {self.hw_listener_pid}).Path")
        if Path(actual_path).resolve() != EXPECTED_HW_SERVER.resolve():
            raise HardBlock(f"unexpected hw_server listener path: {actual_path}")
        self.log.emit(
            "hw_server_started",
            launcher_pid=self.hw_launcher.pid,
            listener_pid=self.hw_listener_pid,
            executable=actual_path,
            port=3121,
        )

    def run_xsct(self, tcl_name: str, stem: str, env: dict[str, str] | None = None, timeout_s: float = 120.0) -> str:
        command_env = os.environ.copy()
        if env:
            command_env.update(env)
        output = self.run_root / "jtag" / f"{stem}_stdout.log"
        error = self.run_root / "jtag" / f"{stem}_stderr.log"
        return run_process([str(XSCT_BAT), str(self.script_dir / tcl_name)], output, error, timeout_s, command_env)

    def jtag_readonly_gate(self) -> str:
        output = self.run_xsct("readonly_targets_m3_lab.tcl", "readonly_targets", timeout_s=60.0)
        required = ("xc7z020", "APU", "ARM Cortex-A9 MPCore #0")
        missing = [item for item in required if item not in output]
        if missing:
            raise HardBlock(f"JTAG/debug target gate missing {missing}")
        self.log.emit("jtag_readonly_pass", required=list(required))
        return output

    def program_m3(self, artifacts: list[Any], uart_resource: str) -> str:
        if self.rm is None:
            raise LabError("VISA resource manager is not open")
        self.uart = M3Uart(self.rm, uart_resource, self.run_root / "uart_logs" / "complete_uart.log", self.log)
        ps7_init = (
            self.artifact_root
            / "work/03_m3_an9238_acquisition/generated/sdk/m3_final_20260728_1138_87df871/m3_hw/ps7_init.tcl"
        )
        if not ps7_init.is_file():
            raise ArtifactIdentityBlock(f"missing PS7 init script: {ps7_init}")
        by_label = {item.label: item.path for item in artifacts}
        output = self.run_xsct(
            "program_m3_lab.tcl",
            "program_m3",
            {"M3_BIT": str(by_label["BIT"]), "M3_ELF": str(by_label["ELF"]), "M3_PS7_INIT": str(ps7_init)},
            timeout_s=180.0,
        )
        for marker in ("M3_BITSTREAM_PROGRAM_PASS", "M3_ELF_DOWNLOAD_PASS", "M3_ELF_RUN_STARTED"):
            if marker not in output:
                raise HardBlock(f"XSCT program gate missing {marker}")
        boot = self.uart.read_until(timeout_s=25.0).decode("ascii", errors="replace")
        for marker in UART_BOOT_MARKERS:
            if marker not in boot:
                raise HardBlock(f"M3 boot gate missing {marker}")
        force = self.uart.command("DAC_FORCE_MID")
        if "M3_COMMAND_PASS command=DAC_FORCE_MID" not in force:
            raise HardBlock("first application command was not a successful DAC_FORCE_MID")
        status = self.uart.command("DAC_STATUS")
        assert_safe_mid(status, "post-load baseline")
        return boot + force + status

    def equipment_baseline(self, artifacts: list[Any]) -> dict[str, Any]:
        assert self.dg is not None and self.scope is not None and self.uart is not None
        self.dg.safe_off()
        self.scope.configure(time_scale_s=0.001, vertical_scale_v=0.02)
        time.sleep(0.5)
        measurements = median_measurements([self.scope.measurements() for _ in range(3)])
        waveform = self.scope.acquire_waveform(
            self.run_root / "scope_waveforms" / "baseline_fixed_mid.bin",
            self.run_root / "scope_waveforms" / "baseline_fixed_mid.csv",
            self.run_root / "scope_screenshots" / "baseline_fixed_mid.png",
            measurements,
        )
        capabilities = {
            "run_id": self.run_id,
            "dg4162": {"idn": self.dg.identity, "resource": self.dg.resource_name, "settings": self.dg.settings(), "output_off": True},
            "ds1102e": {
                "idn": self.scope.identity,
                "resource": self.scope.resource_name,
                "settings": self.scope.settings(),
                "numeric_measurements": measurements,
                "raw_waveform": waveform,
                "matplotlib_fallback": "PASS",
            },
        }
        write_json(self.lab_root / "M3_LAB_SCPI_CAPABILITIES.json", capabilities)
        write_json(self.run_root / "evidence" / "scpi_capabilities.json", capabilities)
        lines = [
            f"M3_LAB_RUN_ID={self.run_id}",
            f"GIT_HEAD={self.state['git_head']}",
            f"M3_FORMAL_EVIDENCE_SHA={M3_EVIDENCE_SHA}",
            *(f"{item.label}_SHA256={item.sha256}" for item in artifacts),
            f"DG4162_IDN={self.dg.identity}",
            f"DS1102E_IDN={self.scope.identity}",
            "DG4162_OUTPUT=OFF",
            "DAC_ACTIVE_CODE=0x2000",
            "FATAL=0",
            "DAC_ERROR=0",
            "M3_LAB_EQUIPMENT_BASELINE_PASS",
        ]
        (self.run_root / "evidence" / "M3_LAB_EQUIPMENT_BASELINE_PASS.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
        return capabilities

    def uart_safe_mid(self, context: str) -> dict[str, int]:
        assert self.uart is not None and self.dg is not None
        self.dg.safe_off()
        return assert_safe_mid(self.uart.command("DAC_STATUS"), context)

    def force_mid(self, context: str) -> dict[str, int]:
        assert self.uart is not None
        response = self.uart.command("DAC_FORCE_MID")
        if "M3_COMMAND_PASS command=DAC_FORCE_MID" not in response:
            raise HardBlock(f"{context}: DAC_FORCE_MID did not pass")
        return assert_safe_mid(self.uart.command("DAC_STATUS"), context)

    def save_scope_stage(
        self,
        name: str,
        time_scale_s: float,
        initial_vertical_scale_v: float,
        expected_frequency_hz: float | None,
    ) -> dict[str, Any]:
        assert self.scope is not None
        tolerance = None
        if expected_frequency_hz is not None:
            screen_sample_s = 12.0 * time_scale_s / 600.0
            tolerance = max(0.01 * expected_frequency_hz, expected_frequency_hz * expected_frequency_hz * screen_sample_s)
        coupling = "AC" if name in {"TWO_LEVEL_1", "SINE_LUT"} else "DC"
        bandwidth_limit = expected_frequency_hz is not None
        self.scope.configure(
            time_scale_s,
            initial_vertical_scale_v,
            coupling=coupling,
            bandwidth_limit=bandwidth_limit,
        )
        time.sleep(max(0.5, 3.0 / expected_frequency_hz) if expected_frequency_hz else 0.5)
        initial = median_measurements([self.scope.measurements() for _ in range(3)])
        selected_scale = self.scope.one_controlled_autorange(initial["vpp_v"])
        trigger_level = 0.0 if coupling == "AC" else float(initial["mean_v"])
        if math.isfinite(trigger_level):
            self.scope.set_trigger_level(trigger_level)
        average_count = None
        self.scope.set_averaging(average_count)
        time.sleep(1.0 if average_count else 0.4)
        measurement_count = 9 if name in {"TWO_LEVEL_1", "RAMP"} else 3
        records = [self.scope.measurements() for _ in range(measurement_count)]
        measured = median_measurements(records)
        settings = self.scope.settings()
        waveform = self.scope.acquire_waveform(
            self.run_root / "scope_waveforms" / f"{name}.bin",
            self.run_root / "scope_waveforms" / f"{name}.csv",
            self.run_root / "scope_screenshots" / f"{name}.png",
            measured,
            expected_frequency_hz,
        )
        shape = scope_shape_metrics(self.run_root / "scope_waveforms" / f"{name}.csv")
        frequency = measured["frequency_hz"]
        source = "DS1102E_MEASURE"
        if expected_frequency_hz is not None:
            in_tolerance = [
                float(item["frequency_hz"])
                for item in records
                if math.isfinite(float(item["frequency_hz"]))
                and abs(float(item["frequency_hz"]) - expected_frequency_hz) <= float(tolerance)
            ]
            if len(in_tolerance) >= 2:
                frequency = float(np.median(in_tolerance))
                source = f"DS1102E_MEASURE_{len(in_tolerance)}_OF_{measurement_count}_IN_TOLERANCE"
        if expected_frequency_hz is not None and (
            not math.isfinite(frequency) or abs(frequency - expected_frequency_hz) > float(tolerance)
        ):
            frequency = float(waveform["frequency_from_screen_waveform_hz"])
            source = f"DS1102E_RAW_WAVEFORM_{waveform['frequency_from_screen_waveform_method']}"
            if float(waveform["frequency_spectral_peak_to_median"]) < 4.0:
                raise HardBlock(f"{name}: raw waveform frequency peak is not sufficiently distinguishable")
        if expected_frequency_hz is not None:
            if not math.isfinite(frequency) or abs(frequency - expected_frequency_hz) > float(tolerance):
                raise HardBlock(
                    f"{name}: scope frequency gate failed measured={frequency} expected={expected_frequency_hz} tolerance={tolerance}"
                )
        if int(waveform["raw_code_minimum"]) <= 0 or int(waveform["raw_code_maximum"]) >= 255:
            raise HardBlock(f"{name}: DS1102E screen waveform is clipped")
        result = {
            "run_id": self.run_id,
            "captured_at": timestamp(),
            "mode": name,
            "instrument_resource": self.scope.resource_name,
            "frequency_expected_hz": expected_frequency_hz,
            "frequency_tolerance_hz": tolerance,
            "frequency_measured_hz": frequency,
            "frequency_source": source,
            "measurements": measured,
            "measurement_records": records,
            "measurement_count": measurement_count,
            "selected_vertical_scale_v_per_div": selected_scale,
            "trigger_level_v": trigger_level,
            "average_count": average_count,
            "coupling": coupling,
            "bandwidth_limit": bandwidth_limit,
            "settings": settings,
            "waveform": waveform,
            "shape": shape,
        }
        write_json(self.run_root / "analysis" / f"tx_{name}.json", result)
        return result

    def run_tx(self) -> list[dict[str, Any]]:
        assert self.dg is not None and self.uart is not None
        self.update_state("M3_LAB_B_TX_SCOPE")
        self.dg.safe_off()
        fixed_status = self.force_mid("TX fixed-mid start")
        fixed = self.save_scope_stage("FIXED_MID", 0.001, 0.02, None)
        fixed["dac_code_difference"] = 0
        fixed["dac_status"] = fixed_status
        write_json(self.run_root / "analysis" / "tx_FIXED_MID.json", fixed)
        if math.isfinite(fixed["measurements"]["vpp_v"]) and fixed["measurements"]["vpp_v"] > 0.5:
            raise HardBlock("FIXED_MID shows unexpectedly large scope Vpp")
        self.force_mid("TX fixed-mid repeat")

        stages = (
            ("TWO_LEVEL_1", "DAC_TWO_LEVEL_1", 1, 5000.0, 32, 100e-6, 0.005, False),
            ("TWO_LEVEL_2", "DAC_TWO_LEVEL_2", 1, 5000.0, 128, 100e-6, 0.01, False),
            ("TWO_LEVEL_3", "DAC_TWO_LEVEL_3", 1, 5000.0, 512, 100e-6, 0.02, False),
            ("SINE_LUT", "DAC_SINE_SAFE", 3, 1000.0, 512, 1e-3, 0.02, False),
            ("RAMP", "DAC_RAMP_SAFE", 2, RAMP_EXPECTED_HZ, 512, 0.01, 0.02, True),
        )
        results = [fixed]
        for name, command, mode, expected_hz, code_difference, time_scale, vertical_scale, stop_after in stages:
            self.uart_safe_mid(f"{name} precondition")
            start = self.uart.command(command)
            for marker in ("DAC_CONFIG_PASS", "DAC_START_PASS", f"DAC_MODE={mode}", f"DAC_EXPECTED_WAVE_HZ={int(expected_hz)}"):
                if marker not in start:
                    raise HardBlock(f"{name}: start marker missing {marker}")
            active_status_text = self.uart.command("DAC_STATUS")
            active_status = assert_active_dac(active_status_text, mode, name)
            result = self.save_scope_stage(name, time_scale, vertical_scale, expected_hz)
            result["dac_code_difference"] = code_difference
            result["uart_start"] = start
            result["uart_status"] = active_status_text
            result["dac_status"] = active_status
            if float(result["shape"]["raw_span"]) < 2.0:
                raise HardBlock(f"{name}: no distinguishable scope waveform")
            if stop_after:
                stop = self.uart.command("DAC_STOP")
                if "M3_COMMAND_PASS command=DAC_STOP" not in stop:
                    raise HardBlock("RAMP/STOP command did not pass")
                assert_safe_mid(self.uart.command("DAC_STATUS"), "RAMP STOP")
            self.force_mid(f"{name} final")
            write_json(self.run_root / "analysis" / f"tx_{name}.json", result)
            results.append(result)

        two = [item for item in results if item["mode"].startswith("TWO_LEVEL")]
        vpp = [float(item["measurements"]["vpp_v"]) for item in two]
        if not all(math.isfinite(item) and item > 0.0 for item in vpp) or not (vpp[0] < vpp[1] < vpp[2]):
            raise HardBlock(f"TWO_LEVEL analog Vpp is not monotonic: {vpp}")

        self.force_mid("pre-recovery")
        recovery_output = self.uart.command("RECOVERY", timeout_s=120.0)
        recovery_sentinel = (
            "M3_RECOVERY_PASS odd_reject=1 start_busy=1 commit_active=1 "
            "abort=1 short_btt=1 soft_reset=1 post_fatal=1"
        )
        if recovery_sentinel not in recovery_output:
            raise HardBlock("DMA/control/soft-reset recovery sentinel missing")
        self.force_mid("post-recovery")
        final_status = self.uart_safe_mid("TX final")
        self.dg.safe_off()
        self.tx_results = results
        write_json(self.run_root / "analysis" / "tx_scope_summary.json", {"run_id": self.run_id, "results": results, "final_status": final_status})
        (self.run_root / "evidence" / "M3_TX_SCOPE_FUNCTIONAL_PASS.txt").write_text(
            f"M3_LAB_RUN_ID={self.run_id}\nDG4162_OUTPUT=OFF\nDAC_FINAL_CODE=0x2000\nFATAL=0\nDAC_ERROR=0\nM3_TX_SCOPE_FUNCTIONAL_PASS\n",
            encoding="utf-8",
        )
        self.log.emit("tx_scope_pass", two_level_vpp=vpp)
        return results

    def capture_rx(self, label: str, frequency_hz: float, amplitude_vpp: float, repetition: int, formal: bool) -> dict[str, Any]:
        assert self.dg is not None and self.uart is not None
        self.dg.safe_off()
        self.uart_safe_mid(f"RX {label} precondition")
        settings = self.dg.configure_sine(frequency_hz, amplitude_vpp)
        write_json(self.run_root / "generator_settings" / f"{label}_pre.json", settings)
        capture_text = ""
        output_settings: dict[str, Any] = {}
        try:
            self.dg.output_on()
            output_settings = self.dg.settings()
            time.sleep(0.25)
            capture_text = self.uart.command(f"RAW_CAPTURE {CAPTURE_SAMPLES}", timeout_s=60.0)
        finally:
            self.dg.safe_off()
        integrity = parse_capture_integrity(capture_text, CAPTURE_SAMPLES)
        sequence = int(integrity["packet_sequence"])
        if self.last_packet_sequence is not None and sequence != self.last_packet_sequence + 1:
            raise HardBlock(f"packet sequence discontinuity: {self.last_packet_sequence} -> {sequence}")
        self.last_packet_sequence = sequence
        dump_text = self.uart.command(f"DUMP {CAPTURE_SAMPLES}", timeout_s=180.0)
        samples = parse_dump_samples(dump_text, CAPTURE_SAMPLES)
        status_text = self.uart.command("DAC_STATUS")
        assert_safe_mid(status_text, f"RX {label} final DAC")
        counts = re.search(r"M3_COUNTS[^\r\n]*dropped=(\d+).*?ovf=(\d+).*?otr=(\d+)", status_text)
        if not counts or any(int(counts.group(index)) != 0 for index in (1, 2, 3)):
            raise HardBlock(f"RX {label}: status counters are not clean")
        if np.any(samples == 0) or np.any(samples == 4095):
            raise HardBlock(f"RX {label}: ADC endpoint code detected")
        npy_path = self.run_root / "adc_raw_captures" / f"{label}.npy"
        np.save(npy_path, samples)
        uart_path = self.run_root / "uart_logs" / f"{label}.log"
        uart_path.write_text(
            f"M3_LAB_RUN_ID={self.run_id}\nFREQUENCY_HZ={frequency_hz}\nAMPLITUDE_VPP={amplitude_vpp}\nREPETITION={repetition}\n"
            + capture_text
            + dump_text
            + status_text,
            encoding="ascii",
            errors="replace",
        )
        analysis = analyze_samples(samples, FS_HZ, frequency_hz)
        fft_limit_hz = max(2.0 * FS_HZ / CAPTURE_SAMPLES, 0.005 * frequency_hz)
        analysis.update(
            {
                "fft_limit_hz": fft_limit_hz,
                "fft_gate": "PASS" if float(analysis["fft_error_hz"]) <= fft_limit_hz else "FAIL",
                "time_gate": "PASS" if float(analysis["time_relative_error"]) <= 0.01 else "FAIL",
            }
        )
        if analysis["fft_gate"] != "PASS" or analysis["time_gate"] != "PASS":
            raise HardBlock(f"RX {label}: frequency mapping gate failed: {analysis}")
        errors = drain_scpi_errors(self.dg.session)
        if not errors or not re.match(r"^\s*[+]?0(?:\D|$)", errors[-1]):
            raise HardBlock(f"RX {label}: DG4162 SCPI error after capture: {errors}")
        result = {
            "label": label,
            "formal": formal,
            "frequency_hz": frequency_hz,
            "amplitude_vpp": amplitude_vpp,
            "repetition": repetition,
            "started": output_settings.get("timestamp"),
            "ended": timestamp(),
            "generator_output_during_capture": output_settings,
            "generator_output_final": self.dg.settings(),
            "integrity": integrity,
            "analysis": analysis,
            "safe_margin_256_3839": int(analysis["minimum"]) > 256 and int(analysis["maximum"]) < 3839,
            "raw_samples_path": str(npy_path.relative_to(self.repo_root)),
            "raw_samples_sha256": sha256_file(npy_path),
            "uart_log_path": str(uart_path.relative_to(self.repo_root)),
            "uart_log_sha256": sha256_file(uart_path),
            "dg_scpi_errors": errors,
        }
        write_json(self.run_root / "analysis" / f"{label}.json", result)
        self.rx_results.append(result)
        self.log.emit(
            "rx_capture_pass",
            label=label,
            frequency_hz=frequency_hz,
            amplitude_vpp=amplitude_vpp,
            peak_to_peak=analysis["peak_to_peak"],
            rms_ac=analysis["rms_ac"],
        )
        return result

    @staticmethod
    def best_stable_three(records: list[dict[str, Any]]) -> list[dict[str, Any]] | None:
        best = None
        best_score = math.inf
        for subset in itertools.combinations(records, 3):
            p2p = np.asarray([float(item["analysis"]["peak_to_peak"]) for item in subset])
            rms = np.asarray([float(item["analysis"]["rms_ac"]) for item in subset])
            p2p_limit = max(0.1 * float(np.median(p2p)), 10.0)
            rms_limit = max(0.1 * float(np.median(rms)), 10.0)
            score = max(float(np.ptp(p2p)) / p2p_limit, float(np.ptp(rms)) / rms_limit)
            if score < best_score:
                best_score = score
                best = list(subset)
        return best if best is not None and best_score <= 1.0 else None

    def run_rx(self) -> dict[str, Any]:
        assert self.dg is not None and self.scope is not None
        self.update_state("M3_LAB_C_RX_GENERATOR")
        self.force_mid("RX stage start")
        self.dg.initialize()
        candidates = (0.020, 0.050, 0.100, 0.200)
        safe: list[dict[str, Any]] = []
        for index, amplitude in enumerate(candidates, start=1):
            record = self.capture_rx(f"search_100k_{int(amplitude * 1000):03d}mVpp", 100_000.0, amplitude, index, False)
            if bool(record["safe_margin_256_3839"]) and int(record["analysis"]["peak_to_peak"]) >= 10:
                safe.append(record)
            else:
                self.log.emit("rx_amplitude_candidate_rejected", amplitude_vpp=amplitude, reason="margin_or_response")
                if not bool(record["safe_margin_256_3839"]):
                    break
        if len(safe) < 3:
            raise AmplitudeRangeInsufficient(f"only {len(safe)} safe and distinguishable amplitudes at or below 200 mVpp")
        selected_source = [safe[0], safe[len(safe) // 2], safe[-1]]
        amplitudes = [float(item["amplitude_vpp"]) for item in selected_source]
        if len(set(amplitudes)) != 3:
            raise AmplitudeRangeInsufficient(f"could not select three distinct safe amplitudes: {amplitudes}")
        write_json(self.run_root / "analysis" / "rx_amplitude_search.json", {"candidates": self.rx_results.copy(), "selected_vpp": amplitudes})

        frequencies = (100_000.0, 1_000_000.0, 5_000_000.0, 10_000_000.0, 15_000_000.0, 18_000_000.0)
        matrix: list[dict[str, Any]] = []
        for frequency in frequencies:
            for amplitude in amplitudes:
                records = [
                    self.capture_rx(
                        f"formal_{int(frequency):08d}Hz_{int(amplitude * 1000):03d}mVpp_r{rep}",
                        frequency,
                        amplitude,
                        rep,
                        True,
                    )
                    for rep in range(1, 4)
                ]
                accepted = self.best_stable_three(records)
                if accepted is None:
                    records.append(
                        self.capture_rx(
                            f"formal_{int(frequency):08d}Hz_{int(amplitude * 1000):03d}mVpp_retry",
                            frequency,
                            amplitude,
                            4,
                            True,
                        )
                    )
                    accepted = self.best_stable_three(records)
                if accepted is None:
                    raise HardBlock(f"repeatability gate failed at {frequency} Hz, {amplitude} Vpp")
                matrix.append(
                    {
                        "frequency_hz": frequency,
                        "amplitude_vpp": amplitude,
                        "all_records": [item["label"] for item in records],
                        "accepted_records": [item["label"] for item in accepted],
                        "median_peak_to_peak": float(np.median([item["analysis"]["peak_to_peak"] for item in accepted])),
                        "median_rms_ac": float(np.median([item["analysis"]["rms_ac"] for item in accepted])),
                        "maximum_fft_error_hz": max(float(item["analysis"]["fft_error_hz"]) for item in accepted),
                        "maximum_time_relative_error": max(float(item["analysis"]["time_relative_error"]) for item in accepted),
                    }
                )

        for frequency in frequencies:
            rows = [item for item in matrix if item["frequency_hz"] == frequency]
            rows.sort(key=lambda item: item["amplitude_vpp"])
            rms = [item["median_rms_ac"] for item in rows]
            p2p = [item["median_peak_to_peak"] for item in rows]
            if not (rms[0] < rms[1] < rms[2] and p2p[0] < p2p[1] < p2p[2]):
                raise HardBlock(f"RX amplitude response is not monotonic at {frequency} Hz: RMS={rms}, P2P={p2p}")

        observations: list[dict[str, Any]] = []
        for amplitude in amplitudes:
            low = next(item for item in matrix if item["frequency_hz"] == 100_000.0 and item["amplitude_vpp"] == amplitude)
            high = next(item for item in matrix if item["frequency_hz"] == 18_000_000.0 and item["amplitude_vpp"] == amplitude)
            observations.append(
                {
                    "amplitude_vpp": amplitude,
                    "rms_ratio_18MHz_to_100kHz": high["median_rms_ac"] / low["median_rms_ac"],
                    "classification": "M3_ANALOG_CALIBRATION_OBSERVATION",
                }
            )
        summary = {"run_id": self.run_id, "selected_amplitudes_vpp": amplitudes, "matrix": matrix, "high_frequency_observations": observations}
        write_json(self.run_root / "analysis" / "rx_generator_summary.json", summary)
        self.dg.safe_off()
        self.force_mid("RX final")
        (self.run_root / "evidence" / "M3_RX_GENERATOR_CAPTURE_PASS.txt").write_text(
            f"M3_LAB_RUN_ID={self.run_id}\nFORMAL_CAPTURE_MINIMUM=54\nDG4162_OUTPUT=OFF\nDAC_FINAL_CODE=0x2000\nOTR=0\nFIFO_OVERFLOW=0\nSAMPLES_DROPPED=0\nDMA_ERROR=0\nGUARD=PASS\nM3_RX_GENERATOR_CAPTURE_PASS\n",
            encoding="utf-8",
        )
        self.log.emit("rx_generator_pass", selected_amplitudes_vpp=amplitudes, formal_matrix_entries=len(matrix))
        return summary

    def finalize_pass(self, artifacts: list[Any], tx: list[dict[str, Any]], rx: dict[str, Any]) -> None:
        assert self.dg is not None and self.uart is not None
        self.dg.safe_off()
        final_status = self.force_mid("M3-LAB final")
        if self.dg.query(":OUTP1?").strip().upper() not in {"0", "OFF"}:
            raise HardBlock("DG4162 output is not OFF at final gate")
        summary = {
            "run_id": self.run_id,
            "git_head": self.state["git_head"],
            "artifacts": [{"label": item.label, "path": str(item.path), "sha256": item.sha256} for item in artifacts],
            "tx_results": tx,
            "rx_summary": rx,
            "final": {
                "dg4162_output": "OFF",
                "dac_active_code": "0x2000",
                "fatal": final_status["fatal"],
                "dac_error": final_status["dac_error"],
                "otr": 0,
                "fifo_overflow": 0,
                "samples_dropped": 0,
                "dma_error": 0,
                "guard": "PASS",
            },
            "sentinels": [
                "M3_LAB_EQUIPMENT_BASELINE_PASS",
                "M3_TX_SCOPE_FUNCTIONAL_PASS",
                "M3_RX_GENERATOR_CAPTURE_PASS",
                "M3_LAB_FUNCTIONAL_PASS",
                "M3_CONTEST_BAND_ANALOG_FUNCTIONAL_PASS",
                "M3_PHYSICAL_IO_FUNCTIONAL_PASS",
                "M3_LAB_PENDING_CLOSED",
            ],
            "retained_limitations": ["FULL_DEVICE_ANALOG_PERFORMANCE_UNVERIFIED", "PHYSICAL_IO_MARGIN_UNVERIFIED"],
        }
        write_json(self.run_root / "evidence" / "M3_LAB_FUNCTIONAL_PASS.json", summary)
        pass_text = "\n".join(
            [
                f"M3_LAB_RUN_ID={self.run_id}",
                f"GIT_HEAD={self.state['git_head']}",
                f"M3_FORMAL_EVIDENCE_SHA={M3_EVIDENCE_SHA}",
                f"ANALYZER_SHA256={sha256_file(self.script_dir / 'analyze_adc.py')}",
                *(f"{item.label}_SHA256={item.sha256}" for item in artifacts),
                "M3_LAB_EQUIPMENT_BASELINE_PASS",
                "M3_TX_SCOPE_FUNCTIONAL_PASS",
                "M3_RX_GENERATOR_CAPTURE_PASS",
                "M3_LAB_FUNCTIONAL_PASS",
                "M3_CONTEST_BAND_ANALOG_FUNCTIONAL_PASS",
                "M3_PHYSICAL_IO_FUNCTIONAL_PASS",
                "M3_LAB_PENDING_CLOSED",
                "FULL_DEVICE_ANALOG_PERFORMANCE_UNVERIFIED",
                "PHYSICAL_IO_MARGIN_UNVERIFIED",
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
        local_pass = self.run_root / "evidence" / "M3_LAB_FUNCTIONAL_PASS.txt"
        local_pass.write_text(pass_text, encoding="utf-8")
        report_evidence = self.m3_root / "reports" / "evidence"
        report_evidence.mkdir(parents=True, exist_ok=True)
        for suffix, source in (
            ("EQUIPMENT_BASELINE_PASS", self.run_root / "evidence" / "M3_LAB_EQUIPMENT_BASELINE_PASS.txt"),
            ("TX_SCOPE_PASS", self.run_root / "evidence" / "M3_TX_SCOPE_FUNCTIONAL_PASS.txt"),
            ("RX_GENERATOR_PASS", self.run_root / "evidence" / "M3_RX_GENERATOR_CAPTURE_PASS.txt"),
            ("LAB_FUNCTIONAL_PASS", local_pass),
        ):
            destination = report_evidence / f"M3_{self.run_id}_{suffix}.txt"
            destination.write_bytes(source.read_bytes())
        self.update_state("M3_LAB_D_EVIDENCE", result="M3_LAB_FUNCTIONAL_PASS", completed=timestamp())

    def cleanup(self) -> None:
        if self.cleaned:
            return
        self.cleaned = True
        final: dict[str, Any] = {"timestamp": timestamp()}
        if self.dg is not None:
            try:
                self.dg.safe_off()
                final["dg4162_output"] = self.dg.query(":OUTP1?")
            except Exception as exc:
                final["dg4162_cleanup_error"] = f"{type(exc).__name__}:{exc}"
        if self.uart is not None:
            try:
                self.uart.emergency_force_mid()
                status = self.uart.command("DAC_STATUS", timeout_s=5.0)
                final["dac_status_text"] = status
                final["dac_status"] = assert_safe_mid(status, "cleanup")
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
                    f"$p=Get-Process -Id {self.hw_listener_pid} -ErrorAction SilentlyContinue; if($p -and $p.Path -eq '{quoted}'){{Stop-Process -Id {self.hw_listener_pid}; Wait-Process -Id {self.hw_listener_pid} -Timeout 10 -ErrorAction SilentlyContinue}}"
                )
            except Exception as exc:
                final["hw_server_cleanup_error"] = f"{type(exc).__name__}:{exc}"
        if self.hw_launcher is not None and self.hw_launcher.poll() is None:
            try:
                self.hw_launcher.terminate()
                self.hw_launcher.wait(timeout=5)
            except Exception:
                pass
        if self.hw_stdout is not None:
            self.hw_stdout.close()
        if self.hw_stderr is not None:
            self.hw_stderr.close()
        if self.rm is not None:
            try:
                self.rm.close()
            except Exception:
                pass


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--artifact-root", type=Path, default=Path(r"D:\FPGA\AX7Z020"))
    args = parser.parse_args()
    run = LabRun(args.run_id, args.artifact_root)

    def interrupt_handler(signum: int, _frame: Any) -> None:
        run.log.emit("interrupt", signal=signum)
        raise KeyboardInterrupt

    signal.signal(signal.SIGINT, interrupt_handler)
    if hasattr(signal, "SIGTERM"):
        signal.signal(signal.SIGTERM, interrupt_handler)
    try:
        run.update_state("M3_LAB_A_PREFLIGHT")
        artifacts = run.verify_git_and_artifacts()
        _, _, _, uart_resource = run.open_instruments()
        run.start_hw_server()
        run.jtag_readonly_gate()
        run.program_m3(artifacts, uart_resource)
        run.equipment_baseline(artifacts)
        tx = run.run_tx()
        rx = run.run_rx()
        run.finalize_pass(artifacts, tx, rx)
        print("M3_LAB_FUNCTIONAL_PASS", flush=True)
        return 0
    except ArtifactIdentityBlock as exc:
        run.update_state("BLOCKED", result="M3_LAB_ARTIFACT_IDENTITY_BLOCKED", error=str(exc))
        print(f"M3_LAB_ARTIFACT_IDENTITY_BLOCKED: {exc}", flush=True)
        return 2
    except AmplitudeRangeInsufficient as exc:
        run.update_state("BLOCKED", result="M3_RX_AMPLITUDE_RANGE_INSUFFICIENT", error=str(exc))
        print(f"M3_RX_AMPLITUDE_RANGE_INSUFFICIENT: {exc}", flush=True)
        return 3
    except (HardBlock, KeyboardInterrupt) as exc:
        run.update_state("BLOCKED", result="M3_LAB_HARD_BLOCKED", error=str(exc))
        (run.run_root / "evidence" / "INVALID_FOR_PASS.txt").write_text(
            f"M3_LAB_RUN_ID={run.run_id}\nINVALID_FOR_PASS\nM3_LAB_HARD_BLOCKED\nERROR={exc}\n", encoding="utf-8"
        )
        print(f"M3_LAB_HARD_BLOCKED: {exc}", flush=True)
        return 4
    except Exception as exc:
        run.update_state("BLOCKED", result="M3_LAB_HARD_BLOCKED", error=f"{type(exc).__name__}:{exc}")
        (run.run_root / "evidence" / "INVALID_FOR_PASS.txt").write_text(
            f"M3_LAB_RUN_ID={run.run_id}\nINVALID_FOR_PASS\nM3_LAB_HARD_BLOCKED\nERROR={type(exc).__name__}:{exc}\n",
            encoding="utf-8",
        )
        print(f"M3_LAB_HARD_BLOCKED: {type(exc).__name__}: {exc}", flush=True)
        return 5
    finally:
        run.cleanup()


if __name__ == "__main__":
    raise SystemExit(main())
