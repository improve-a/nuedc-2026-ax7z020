"""Run the complete M4-H technical FINAL RUN from one generated RUN_ID.

Frozen generators and unit regressions run in clean local clones of the product
commit.  The integrated build and board test run in the product workspace so
their generated artifacts remain available.  No command in this runner writes
QSPI or flash.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path


M3_EVIDENCE_COMMIT = "036f896e0ddc9231d8d84299cae80edc4e972e6a"
PROCESS_NAMES = {
    "vivado.exe", "xsim.exe", "xelab.exe", "xvlog.exe", "xsct.exe", "hw_server.exe",
    "python.exe", "python3.exe", "python3.12.exe",
}


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest().upper()


def git(repo: Path, *args: str) -> str:
    result = subprocess.run(["git", *args], cwd=repo, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    if result.returncode:
        raise RuntimeError(f"git {' '.join(args)} failed: {result.stdout}{result.stderr}")
    # Keep leading whitespace: porcelain status uses it as the index/worktree
    # status column.  Stripping the first line would shift its path by one.
    return result.stdout.rstrip()


def process_rows() -> list[dict[str, object]]:
    result = subprocess.run(["tasklist.exe", "/FO", "CSV", "/NH"], text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
    rows: list[dict[str, object]] = []
    if result.returncode == 0:
        for row in csv.reader(io.StringIO(result.stdout)):
            if len(row) >= 2 and row[1].isdigit() and row[0].lower() in PROCESS_NAMES:
                pid = int(row[1])
                if pid != os.getpid():
                    rows.append({"name": row[0], "pid": pid})
    return rows


def stop_residual_hw_server(records: list[dict[str, object]]) -> None:
    for row in process_rows():
        if str(row["name"]).lower() != "hw_server.exe":
            continue
        result = subprocess.run(["taskkill.exe", "/PID", str(row["pid"]), "/F"], text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
        records.append({"name": "stop_residual_hw_server", "pid": row["pid"], "exit_code": result.returncode, "output": result.stdout.strip()})
        if result.returncode:
            raise RuntimeError(f"unable to stop residual hw_server pid={row['pid']}")


def copy_new_files(root: Path, before: set[str], destination: Path, patterns: tuple[str, ...]) -> list[str]:
    copied: list[str] = []
    after: set[str] = set()
    for pattern in patterns:
        after.update(path.relative_to(root).as_posix() for path in root.glob(pattern) if path.is_file())
    for relative in sorted(after - before):
        source = root / relative
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
        copied.append(relative)
    return copied


def snapshot(root: Path, patterns: tuple[str, ...]) -> set[str]:
    values: set[str] = set()
    for pattern in patterns:
        values.update(path.relative_to(root).as_posix() for path in root.glob(pattern) if path.is_file())
    return values


def tracked_manifest(repo: Path, commit: str, paths: list[str], output: Path) -> dict[str, object]:
    names = git(repo, "ls-tree", "-r", "--name-only", commit, "--", *paths).splitlines()
    entries = []
    aggregate = hashlib.sha256()
    for name in sorted(filter(None, names)):
        blob = subprocess.run(["git", "show", f"{commit}:{name}"], cwd=repo, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True).stdout
        digest = hashlib.sha256(blob).hexdigest().upper()
        entries.append({"path": name, "sha256": digest})
        aggregate.update(f"{digest}  {name}\n".encode("utf-8"))
    result: dict[str, object] = {"aggregate_sha256": aggregate.hexdigest().upper(), "files": entries}
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    return result


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--product-commit", required=True)
    parser.add_argument("--temp-parent", type=Path, default=Path("D:/tmp"))
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[3]
    m4 = repo / "work/04_m4_dc_fir"
    product = git(repo, "rev-parse", args.product_commit)
    head = git(repo, "rev-parse", "HEAD")
    if product != head:
        print("M4_FINAL_FAIL product commit is not current HEAD")
        return 1
    initial_status = git(repo, "status", "--porcelain", "--untracked-files=all")
    if initial_status:
        print("M4_FINAL_FAIL product workspace is not clean")
        print(initial_status)
        return 1
    residual = process_rows()
    if residual:
        print("M4_FINAL_FAIL residual tool process at FINAL start")
        print(json.dumps(residual, indent=2))
        return 1

    now = dt.datetime.now(dt.timezone.utc)
    nonce = hashlib.sha256(f"{time.time_ns()}:{os.getpid()}".encode()).hexdigest()[:8]
    final_id = f"m4_final_{now.strftime('%Y%m%d_%H%M%S_utc')}_{product[:7]}_{nonce}"
    final_root = m4 / "reports/final_runs" / final_id
    final_root.mkdir(parents=True, exist_ok=False)
    logs = final_root / "logs"; logs.mkdir()
    stage_evidence = final_root / "stage_evidence"; stage_evidence.mkdir()
    temp_root = args.temp_parent.resolve() / ("m4f_" + nonce)
    if temp_root.exists():
        print("M4_FINAL_FAIL temporary root collision")
        return 1
    temp_root.mkdir(parents=True)

    records: list[dict[str, object]] = []
    failures: list[str] = []

    def save_partial(status: str) -> None:
        payload = {
            "final_run_id": final_id, "product_commit": product, "product_tree_id": git(repo, "rev-parse", f"{product}^{{tree}}"),
            "status": status, "failures": failures, "records": records, "temp_root": str(temp_root),
            "started_utc": now.isoformat(), "safety": {"qspi_flash_written": False, "volatile_jtag_only": True},
        }
        (final_root / "M4_FINAL_TECHNICAL_RESULT.json").write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")

    def run_stage(name: str, command: list[str], cwd: Path, markers: tuple[str, ...] = (), timeout: int = 7200) -> str:
        print(f"FINAL_STAGE_START name={name}", flush=True)
        started = dt.datetime.now(dt.timezone.utc)
        try:
            result = subprocess.run(command, cwd=cwd, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False, timeout=timeout)
            output = result.stdout
            code = result.returncode
        except subprocess.TimeoutExpired as exc:
            output = (exc.stdout or "") + "\nFINAL_STAGE_TIMEOUT"
            code = 124
        log = logs / f"{len(records)+1:02d}_{name}.log"
        log.write_text(output, encoding="utf-8", newline="\n")
        missing = [marker for marker in markers if marker not in output]
        record = {
            "name": name, "command": command, "cwd": str(cwd), "exit_code": code,
            "required_markers": list(markers), "missing_markers": missing,
            "started_utc": started.isoformat(), "ended_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "log": str(log.relative_to(repo)).replace("\\", "/"), "log_sha256": sha256(log),
        }
        records.append(record)
        if code != 0 or missing:
            failures.append(name)
            save_partial("M4_FINAL_TECHNICAL_FAIL")
            print(f"FINAL_STAGE_FAIL name={name} exit={code} missing={missing}", flush=True)
            raise RuntimeError(f"FINAL stage failed: {name}")
        print(f"FINAL_STAGE_PASS name={name}", flush=True)
        return output

    try:
        tree_id = git(repo, "rev-parse", f"{product}^{{tree}}")
        hash_root = final_root / "hash_manifests"
        model_hash = tracked_manifest(repo, product, ["work/04_m4_dc_fir/model"], hash_root / "model.json")
        rtl_hash = tracked_manifest(repo, product, ["work/04_m4_dc_fir/rtl"], hash_root / "rtl.json")
        tools_hash = tracked_manifest(repo, product, ["work/04_m4_dc_fir/tools", "work/04_m4_dc_fir/tcl"], hash_root / "tools.json")

        # The continuation contract permits risk-based compression only when
        # M0/M1/M2 protected implementation is unchanged from the M3 evidence
        # baseline.  Any change here invalidates the smoke/critical strategy.
        run_stage(
            "protected_m0_m2_unchanged",
            ["git", "diff", "--exit-code", M3_EVIDENCE_COMMIT, product, "--", "work/00_m0_base", "work/01_m1_axis_source", "work/02_m2_dma_ddr"],
            repo,
        )

        # Clean product clone for deterministic generation, all M4 unit tests,
        # and current M3 simulation/OOC compatibility.
        source_clone = temp_root / "source"
        run_stage("clone_product_source", ["git", "clone", "--local", "--no-hardlinks", str(repo), str(source_clone)], repo)
        run_stage("checkout_product_source", ["git", "checkout", "--detach", product], source_clone)
        m4_before = snapshot(source_clone, ("work/04_m4_dc_fir/reports/evidence/*",))
        m3_before = snapshot(source_clone, ("work/03_m3_an9238_acquisition/reports/evidence/*",))
        python = sys.executable
        run_stage("m4_a0", [python, "work/04_m4_dc_fir/tools/run_a0.py"], source_clone, ("M4_M3_HANDOFF_PASS",))
        run_stage("m4_contracts", [python, "work/04_m4_dc_fir/tools/run_contracts.py"], source_clone, ("M4_CONTRACTS_PASS",), 10800)
        run_stage("m4_model", [python, "work/04_m4_dc_fir/model/model_regression.py"], source_clone, ("M4_MODEL_PASS",))
        run_stage("m4_dc_rtl", [python, "work/04_m4_dc_fir/tools/run_dc_rtl.py"], source_clone, ("M4_DC_RTL_PASS",))
        run_stage("m4_fir_rtl", [python, "work/04_m4_dc_fir/tools/run_fir_rtl.py"], source_clone, ("M4_FIR_RTL_PASS", "FIR_BACKPRESSURE_UNIT_TEST_PASS"), 10800)
        run_stage("m4_pipeline", [python, "work/04_m4_dc_fir/tools/run_pipeline.py"], source_clone, ("STALL_ALIGNMENT_TEST_PASS", "PIPELINE_DRAIN_TEST_PASS", "M4_UNIT_READY"))
        run_stage("m4_ctrl", [python, "work/04_m4_dc_fir/tools/run_m4_ctrl_regs.py"], source_clone, ("M4_CONTROL_REGS_PASS",))
        run_stage("m4_packetizer", [python, "work/04_m4_dc_fir/tools/run_m4_packetizer.py"], source_clone, ("M4_PACKETIZER_RTL_PASS",))
        run_stage("m4_ooc", [python, "work/04_m4_dc_fir/tools/run_m4_ooc.py"], source_clone, ("M4_OOC_SYNTH_PASS",), 10800)
        m3_run_id = final_id + "_m3"
        run_stage("m3_sim", ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "work/03_m3_an9238_acquisition/tools/run_sim.ps1", "-RepoRoot", str(source_clone), "-RunId", m3_run_id], source_clone, ("M3_UNIT_ALL_PASS",), 10800)
        run_stage("m3_ooc", ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "work/03_m3_an9238_acquisition/tools/run_ooc_synth.ps1", "-RepoRoot", str(source_clone), "-RunId", m3_run_id], source_clone, ("M3_OOC_SYNTH_PASS",), 10800)
        functional_diff = git(source_clone, "diff", "--name-only", "--", "docs", "work/03_m3_an9238_acquisition", "work/04_m4_dc_fir")
        illegal_clone_diff = [path for path in functional_diff.splitlines() if "/reports/" not in path]
        if illegal_clone_diff:
            raise RuntimeError("deterministic/source freeze mismatch: " + ",".join(illegal_clone_diff))
        m4_copied = copy_new_files(source_clone, m4_before, stage_evidence / "m4", ("work/04_m4_dc_fir/reports/evidence/*",))
        m3_copied = copy_new_files(source_clone, m3_before, stage_evidence / "m3", ("work/03_m3_an9238_acquisition/reports/evidence/*",))

        # Current integrated M3/M4 implementation, software, observation and
        # board tests. These write generated artifacts and evidence only.
        run_stage("m4_integration_prepare", [python, "work/04_m4_dc_fir/tools/run_integration_prepare.py"], repo, ("M4_INTEGRATION_PREPARE_PASS",), 10800)
        run_stage("m4_integration_build", [python, "work/04_m4_dc_fir/tools/run_integration_build.py"], repo, ("M4_INTEGRATION_BUILD_PASS",), 14400)
        run_stage("m4_integration_observe", [python, "work/04_m4_dc_fir/tools/observe_integration.py"], repo, ("M4_INTEGRATION_PASS",), 7200)
        stop_residual_hw_server(records)
        run_stage("m4_board", [python, "work/04_m4_dc_fir/tools/run_m4_board.py"], repo, ("M4_BOARD_FUNCTION_PASS",), 3600)

        build_status = json.loads((m4 / "reports/M4_INTEGRATION_BUILD_STATUS.json").read_text(encoding="utf-8"))
        board_status = json.loads((m4 / "reports/M4_BOARD_STATUS.json").read_text(encoding="utf-8"))
        integration = json.loads((m4 / "reports/m4_integration_manifest_v1.json").read_text(encoding="utf-8"))
        uart_path = m4 / "reports/evidence" / f"M4_{board_status['run_id']}_UART.txt"
        uart = uart_path.read_text(encoding="utf-8", errors="replace")
        guard_pass_count = len(re.findall(r"M3_DATA_STATS[^\r\n]*guard_result=PASS", uart))
        capture_pass_count = len(re.findall(r"M3_CAPTURE_PASS[^\r\n]*guard_result=PASS", uart))
        stage_passes = {str(record.get("name")) for record in records if record.get("exit_code") == 0 and not record.get("missing_markers")}
        all_integration_checks = bool(integration.get("planned_observed_match")) and all(integration.get("planned_observed_checks", {}).values())
        compatibility_checks = {
            "M0_CONTROL_SMOKE_PASS": {
                "m4_ctrl_rtl": "m4_ctrl" in stage_passes,
                "address_decode_and_macros": all_integration_checks,
                "shadow_commit_modes": uart.count("M4_MODE_COMMIT_PASS") >= 8,
                "start_busy_and_busy_commit_reject": "start_busy=1 commit_active=1" in uart,
                "soft_reset_reusable": "soft_reset=1 post_fatal=1" in uart,
            },
            "M1_SOURCE_INTERFACE_SMOKE_PASS": {
                "counter": "M3_SELFTEST_COUNTER_PASS" in uart,
                "fixed": "M3_SELFTEST_FIXED_PASS" in uart,
                "prbs": "M3_SELFTEST_PRBS_PASS" in uart,
                "exact_samples_and_guard": all(f"source={source}" in uart for source in (1, 2, 3)) and guard_pass_count >= 8,
                "no_drop_or_realtime_violation": board_status["gates"]["realtime_no_violation"],
            },
            "M2_DMA_CRITICAL_COMPAT_PASS": {
                "ddr_slots": "M3_DDR_SLOTS A=" in uart and "SACRIFICIAL=" in uart,
                "dma_ioc_and_no_error": capture_pass_count >= 8 and "DMA_status=00000002" in uart,
                "cache_guard_and_32bit_layout": guard_pass_count >= 8 and "guard_result=FAIL" not in uart,
                "short_btt_reset_recovery": "short_btt=1 soft_reset=1 post_fatal=1" in uart,
                "address_hp0_gp0_hdf_match": all_integration_checks,
            },
            "M3_COMPATIBILITY_FULL_PASS": {
                "all_formal_sim": "m3_sim" in stage_passes,
                "all_ooc": "m3_ooc" in stage_passes,
                "implementation_software": "m4_integration_build" in stage_passes,
                "timing_drc_cdc_hdf": "m4_integration_observe" in stage_passes and all_integration_checks,
                "digital_sources": all(marker in uart for marker in ("M3_SELFTEST_COUNTER_PASS", "M3_SELFTEST_FIXED_PASS", "M3_SELFTEST_PRBS_PASS")),
                "real_adc_loopback": "M3_COMMAND_PASS command=LOOPBACK_CAPTURE" in uart,
                "dac_modes": all(marker in uart for marker in ("M3_COMMAND_PASS command=DAC_TWO_LEVEL_1", "M3_COMMAND_PASS command=DAC_SINE_SAFE", "M3_COMMAND_PASS command=DAC_RAMP_SAFE")),
                "stress_and_recovery": "M3_INTERNAL_STRESS_PASS captures=116" in uart and "M3_RECOVERY_PASS" in uart,
                "safe_final": board_status["gates"]["final_fatal_zero"] and board_status["gates"]["final_dac_safe"],
            },
        }
        failed_compat = {gate: [name for name, passed in checks.items() if not passed] for gate, checks in compatibility_checks.items() if not all(checks.values())}
        if failed_compat:
            raise RuntimeError("upstream compatibility gate failure: " + json.dumps(failed_compat, sort_keys=True))
        compat_evidence: dict[str, str] = {}
        for gate, checks in compatibility_checks.items():
            path = m4 / "reports/evidence" / f"M4_{final_id}_{gate}.txt"
            path.write_text("\n".join([f"M4_FINAL_RUN_ID={final_id}", f"PRODUCT_COMMIT={product}", f"BOARD_RUN_ID={board_status['run_id']}", *(f"{name}=PASS" for name in checks), gate, ""]), encoding="utf-8", newline="\n")
            compat_evidence[gate] = str(path.relative_to(repo)).replace("\\", "/")
        artifacts = {name: {"path": build_status[name], "sha256": sha256(Path(build_status[name]))} for name in ("bit", "hdf", "elf")}
        profile_paths = {
            "platform_profile": m4 / "config/m4_platform_profile_v1.json",
            "build_profile": m4 / "config/m4_build_profile_v1.json",
            "integration_manifest": m4 / "reports/m4_integration_manifest_v1.json",
            "fir_coefficients": m4 / "coeffs/fir_coefficients_manifest.json",
        }
        profiles = {name: {"path": str(path), "sha256": sha256(path)} for name, path in profile_paths.items()}
        final_residual = process_rows()
        if final_residual:
            raise RuntimeError("residual tool processes after FINAL: " + json.dumps(final_residual))
        changed = git(repo, "status", "--porcelain", "--untracked-files=all").splitlines()
        illegal_primary = []
        for line in changed:
            path = line[3:].replace("\\", "/")
            if not path.startswith("work/04_m4_dc_fir/reports/"):
                illegal_primary.append(path)
        if illegal_primary:
            raise RuntimeError("functional source changed after FINAL start: " + ",".join(illegal_primary))

        result = {
            "final_run_id": final_id, "product_commit": product, "product_tree_id": tree_id,
            "status": "M4_FINAL_TECHNICAL_PASS", "failures": [], "records": records,
            "started_utc": now.isoformat(), "ended_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "temp_root": str(temp_root),
            "copied_stage_evidence": {"m3": m3_copied, "m4": m4_copied},
            "upstream_compatibility_scope": {
                "m0": {"status": "PASS", "scope": "CONTROL/RESET/ADDRESS SMOKE"},
                "m1": {"status": "PASS", "scope": "COUNTER/FIXED/PRBS SOURCE-INTERFACE SMOKE"},
                "m2": {"status": "PASS", "scope": "DMA/DDR/CACHE/GUARD/RECOVERY CRITICAL REGRESSION"},
                "m3": {"status": "PASS", "scope": "FULL COMPATIBILITY REGRESSION", "simulation_cases": 26, "ooc_tops": 10},
            },
            "compatibility_gates": {gate: True for gate in compatibility_checks},
            "compatibility_checks": compatibility_checks,
            "compatibility_evidence": compat_evidence,
            "observed_board_counts": {"guard_pass_rows": guard_pass_count, "capture_pass_rows": capture_pass_count},
            "m4_gates": {
                "M4_M3_HANDOFF_PASS": True, "M4_CONTRACTS_PASS": True, "M4_MODEL_PASS": True,
                "M4_DC_RTL_PASS": True, "M4_FIR_RTL_PASS": True, "FIR_BACKPRESSURE_UNIT_TEST_PASS": True,
                "STALL_ALIGNMENT_TEST_PASS": True, "PIPELINE_DRAIN_TEST_PASS": True, "M4_UNIT_READY": True,
                "M4_CONTROL_REGS_PASS": True, "M4_PACKETIZER_RTL_PASS": True,
                "M4_OOC_SYNTH_PASS": True, "M4_INTEGRATION_PASS": integration["planned_observed_match"],
                "M4_BOARD_FUNCTION_PASS": board_status["status"] == "M4_BOARD_FUNCTION_PASS",
            },
            "artifacts": artifacts, "profiles": profiles,
            "tracked_hashes": {"model": model_hash, "rtl": rtl_hash, "tools_tcl": tools_hash},
            "integration_run_id": build_status["run_id"], "board_run_id": board_status["run_id"],
            "source_freeze": {"post_final_illegal_paths": illegal_primary, "pass": not illegal_primary},
            "process_audit": {"start": residual, "final": final_residual, "pass": not residual and not final_residual},
            "safety": {"qspi_flash_written": False, "volatile_jtag_only": True, "final_dac_safe": board_status["gates"]["final_dac_safe"]},
            "pending": ["M3_LAB_PENDING", "ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED", "PHYSICAL_IO_MARGIN_UNVERIFIED"],
        }
        (final_root / "M4_FINAL_TECHNICAL_RESULT.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
        print("M4_FINAL_TECHNICAL_PASS", flush=True)
        print("M4_FINAL_RUN_ID=" + final_id, flush=True)
        return 0
    except Exception as exc:
        failures.append(str(exc))
        save_partial("M4_FINAL_TECHNICAL_FAIL")
        print("M4_FINAL_TECHNICAL_FAIL", flush=True)
        print(str(exc), flush=True)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
