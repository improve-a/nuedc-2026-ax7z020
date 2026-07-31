"""Run M4-A1 through A4 and emit M4_CONTRACTS_PASS evidence."""

from __future__ import annotations

import datetime as dt
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from deterministic_json import load_json, sha256_file


def run(root: Path, name: str, command: list[str], records: list[dict[str, object]], env: dict[str, str] | None = None) -> bool:
    result = subprocess.run(
        command,
        cwd=root,
        env=env,
        text=True,
        encoding="utf-8",
        errors="replace",
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )
    records.append({"command": command, "exit_code": result.returncode, "name": name, "output": result.stdout.strip()})
    return result.returncode == 0


def same_bytes(a: Path, b: Path) -> bool:
    return a.read_bytes() == b.read_bytes()


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    python = str(Path(sys.executable))
    m4 = root / "work/04_m4_dc_fir"
    evidence_dir = m4 / "reports/evidence"
    evidence_dir.mkdir(parents=True, exist_ok=True)
    run_id = "m4_contracts_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    records: list[dict[str, object]] = []
    failures: list[str] = []

    commands = [
        ("extract_m3_handoff", [python, str(m4 / "tools/extract_m3_handoff.py")]),
        ("validate_platform_profile", [python, str(m4 / "tools/validate_platform_profile.py"), str(m4 / "config/m4_platform_profile_v1.json")]),
        ("generate_coefficients", [python, str(m4 / "tools/gen_coeffs.py")]),
        ("check_quantized_response", [python, str(m4 / "tools/check_response.py")]),
        ("calculate_fixed_widths", [python, str(m4 / "tools/calc_fixed_widths.py")]),
        ("generate_fir_ip_tcl", [python, str(m4 / "tools/gen_fir_ip_tcl.py")]),
    ]
    for name, command in commands:
        if not run(root, name, command, records):
            failures.append(name)
            break

    if not failures:
        char_env = os.environ.copy()
        char_env["M4_FIR_CHAR_ROOT"] = str(m4 / "generated/fir_characterization3")
        char_env["M4_FIR_CHAR_REPORT"] = str(m4 / "reports/fir_characterization_observed.txt")
        if not run(
            root,
            "vivado_fir_characterization",
            ["E:/vivado/Vivado/2019.1/bin/vivado.bat", "-mode", "batch", "-nojournal", "-nolog", "-notrace", "-source", str(m4 / "tcl/characterize_fir_ip.tcl")],
            records,
            char_env,
        ):
            failures.append("vivado_fir_characterization")

    post_commands = [
        ("parse_fir_characterization", [python, str(m4 / "tools/parse_fir_characterization.py")]),
        ("validate_address_map", [python, str(m4 / "tools/validate_address_map.py"), str(m4 / "config/m4_platform_profile_v1.json"), str(m4 / "config/m4_stream_plan_v1.json")]),
        ("generate_build_profile", [python, str(m4 / "tools/gen_build_profile.py")]),
        ("validate_file_scope", [python, str(m4 / "tools/validate_file_scope.py")]),
    ]
    if not failures:
        for name, command in post_commands:
            if not run(root, name, command, records):
                failures.append(name)
                break

    deterministic_files: list[tuple[Path, Path]] = []
    if not failures:
        with tempfile.TemporaryDirectory(prefix="m4_contracts_") as temp_name:
            temp = Path(temp_name)
            temp_config = temp / "config"
            temp_coeffs = temp / "coeffs"
            temp_reports = temp / "reports"
            temp_generated = temp / "generated"
            regen_commands = [
                ("regen_handoff", [python, str(m4 / "tools/extract_m3_handoff.py"), "--output-dir", str(temp_config)]),
                ("regen_coeffs", [python, str(m4 / "tools/gen_coeffs.py"), "--output-dir", str(temp_coeffs)]),
                ("regen_response", [python, str(m4 / "tools/check_response.py"), "--coeff-manifest", str(temp_coeffs / "fir_coefficients_manifest.json"), "--output", str(temp_reports / "M4_FIR_RESPONSE.json")]),
                ("regen_widths", [python, str(m4 / "tools/calc_fixed_widths.py"), "--coeff", str(temp_coeffs / "fir_coefficients_manifest.json"), "--output", str(temp_config / "m4_fixed_point_v1.json"), "--report", str(temp_reports / "M4_FIXED_POINT_REPORT.md")]),
                ("regen_fir_tcl", [python, str(m4 / "tools/gen_fir_ip_tcl.py"), "--coeff", str(temp_coeffs / "fir_coefficients_manifest.json"), "--fixed", str(temp_config / "m4_fixed_point_v1.json"), "--output", str(temp_generated / "fir_ip_config.tcl")]),
                ("regen_characterization_manifest", [python, str(m4 / "tools/parse_fir_characterization.py"), "--output", str(temp_config / "m4_fir_characterization_v1.json")]),
                ("regen_build_profile", [python, str(m4 / "tools/gen_build_profile.py"), "--platform", str(temp_config / "m4_platform_profile_v1.json"), "--coeff", str(temp_coeffs / "fir_coefficients_manifest.json"), "--fixed", str(temp_config / "m4_fixed_point_v1.json"), "--characterization", str(temp_config / "m4_fir_characterization_v1.json"), "--output", str(temp_config / "m4_build_profile_v1.json")]),
            ]
            for name, command in regen_commands:
                if not run(root, name, command, records):
                    failures.append(name)
                    break
            deterministic_files = [
                (m4 / "config/m4_platform_profile_v1.json", temp_config / "m4_platform_profile_v1.json"),
                (m4 / "config/m4_m3_handoff_manifest.json", temp_config / "m4_m3_handoff_manifest.json"),
                (m4 / "coeffs/fir_coefficients.txt", temp_coeffs / "fir_coefficients.txt"),
                (m4 / "coeffs/fir_coefficients.coe", temp_coeffs / "fir_coefficients.coe"),
                (m4 / "coeffs/fir_coefficients_float.txt", temp_coeffs / "fir_coefficients_float.txt"),
                (m4 / "coeffs/fir_coefficients_manifest.json", temp_coeffs / "fir_coefficients_manifest.json"),
                (m4 / "reports/M4_FIR_RESPONSE.json", temp_reports / "M4_FIR_RESPONSE.json"),
                (m4 / "config/m4_fixed_point_v1.json", temp_config / "m4_fixed_point_v1.json"),
                (m4 / "reports/M4_FIXED_POINT_REPORT.md", temp_reports / "M4_FIXED_POINT_REPORT.md"),
                (m4 / "generated/fir_ip_config.tcl", temp_generated / "fir_ip_config.tcl"),
                (m4 / "config/m4_fir_characterization_v1.json", temp_config / "m4_fir_characterization_v1.json"),
                (m4 / "config/m4_build_profile_v1.json", temp_config / "m4_build_profile_v1.json"),
            ]
            mismatches = [str(a.relative_to(root)) for a, b in deterministic_files if not b.exists() or not same_bytes(a, b)]
            if mismatches:
                failures.extend(f"deterministic_mismatch:{item}" for item in mismatches)

    build = load_json(m4 / "config/m4_build_profile_v1.json") if (m4 / "config/m4_build_profile_v1.json").exists() else {}
    char = load_json(m4 / "config/m4_fir_characterization_v1.json") if (m4 / "config/m4_fir_characterization_v1.json").exists() else {}
    log_path = evidence_dir / f"M4_{run_id}_CONTRACT_COMMANDS.json"
    log_path.write_text(json.dumps(records, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    status = "M4_CONTRACTS_PASS" if not failures else "M4_CONTRACTS_FAIL"
    report_lines = [
        "# M4 A1-A4 Contract Status",
        "",
        f"- Status: **{status}**",
        f"- RUN_ID: `{run_id}`",
        f"- `M4_OUT_W`: `{build.get('fixed_point', {}).get('m4_out_w', 'UNAVAILABLE')}`",
        f"- FIR latency: `{char.get('fir_pipeline_latency_cycles', 'UNAVAILABLE')}` cycles",
        f"- FIR in-flight capacity: `{char.get('fir_inflight_capacity', 'UNAVAILABLE')}` samples",
        f"- Backpressure: `{char.get('backpressure_architecture', 'UNAVAILABLE')}`",
        f"- Deterministic byte comparisons: `{len(deterministic_files) if not failures else 0}`",
        f"- Build profile SHA-256: `{sha256_file(m4 / 'config/m4_build_profile_v1.json') if build else 'UNAVAILABLE'}`",
        f"- Command log: `work/04_m4_dc_fir/reports/evidence/{log_path.name}`",
        "",
        "## Failures",
        "",
        *(f"- {item}" for item in failures),
        *(["- none"] if not failures else []),
        "",
        "`STALL_ALIGNMENT_TEST_PASS` and `PIPELINE_DRAIN_TEST_PASS` are not asserted by A4.",
        "",
    ]
    (m4 / "reports/M4_CONTRACTS_STATUS.md").write_text("\n".join(report_lines), encoding="utf-8", newline="\n")
    if failures:
        print(status)
        print("\n".join(failures))
        return 1
    sentinel = "\n".join(
        [
            f"RUN_ID={run_id}",
            "BACKPRESSURE_ARCHITECTURE_SELECTED",
            "BACKPRESSURE_CAPACITY_BOUND_PROVED",
            "FIR_IP_FLOW_CONTROL_CHARACTERIZED",
            "M4_ADDRESS_MAP_PASS",
            "M4_DETERMINISTIC_GENERATION_PASS",
            "M4_CONTRACTS_PASS",
            "",
        ]
    )
    (evidence_dir / f"M4_{run_id}_CONTRACTS_PASS.txt").write_text(sentinel, encoding="utf-8", newline="\n")
    print("M4_CONTRACTS_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
