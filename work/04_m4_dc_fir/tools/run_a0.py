"""Run the complete M4-A0 audit and emit evidence only after all checks pass."""

from __future__ import annotations

import datetime as dt
import json
import platform
import subprocess
import sys
from pathlib import Path

import numpy
import scipy

from deterministic_json import load_json, sha256_file


PRODUCT = "87df871fc972f174f4e4065060ecc0bb4677c124"
EVIDENCE = "036f896e0ddc9231d8d84299cae80edc4e972e6a"


def run(root: Path, command: list[str]) -> tuple[int, str]:
    result = subprocess.run(
        command,
        cwd=root,
        text=True,
        encoding="utf-8",
        errors="replace",
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        check=False,
    )
    return result.returncode, result.stdout.strip()


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    python = Path(sys.executable)
    m4 = root / "work/04_m4_dc_fir"
    evidence_dir = m4 / "reports/evidence"
    evidence_dir.mkdir(parents=True, exist_ok=True)
    run_id = "m4_a0_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    command_log: list[dict[str, object]] = []
    failures: list[str] = []

    def check(name: str, command: list[str]) -> str:
        code, output = run(root, command)
        command_log.append({"command": command, "exit_code": code, "name": name, "output": output})
        if code != 0:
            failures.append(name)
        return output

    head = check("git_head", ["git", "rev-parse", "HEAD"])
    check("product_commit_exists", ["git", "cat-file", "-e", f"{PRODUCT}^{{commit}}"])
    check("evidence_commit_exists", ["git", "cat-file", "-e", f"{EVIDENCE}^{{commit}}"])
    check("product_is_evidence_ancestor", ["git", "merge-base", "--is-ancestor", PRODUCT, EVIDENCE])
    check("evidence_is_head_ancestor", ["git", "merge-base", "--is-ancestor", EVIDENCE, "HEAD"])
    diff = check("product_evidence_diff", ["git", "diff", "--name-only", f"{PRODUCT}..{EVIDENCE}"])
    illegal_diff = [
        path
        for path in diff.splitlines()
        if path
        and path != "docs/CURRENT_STATUS.md"
        and not path.startswith("work/03_m3_an9238_acquisition/reports/")
    ]
    if illegal_diff:
        failures.append("M3_PRODUCT_EVIDENCE_DIFF_VIOLATION")

    vivado = "E:/vivado/Vivado/2019.1/bin/vivado.bat"
    xsct = "E:/vivado/SDK/2019.1/bin/xsct.bat"
    vivado_output = check("vivado_version", [vivado, "-version"])
    xsct_output = check("xsct_version", [xsct, str(m4 / "tcl/query_xsct_version.tcl")])
    check("extract_m3_handoff", [str(python), str(m4 / "tools/extract_m3_handoff.py")])
    check(
        "validate_platform_profile",
        [str(python), str(m4 / "tools/validate_platform_profile.py"), str(m4 / "config/m4_platform_profile_v1.json")],
    )
    check("validate_file_scope", [str(python), str(m4 / "tools/validate_file_scope.py")])

    toolchain = load_json(m4 / "config/m4_toolchain_manifest.json")
    expected = {
        "python_version": platform.python_version(),
        "numpy": numpy.__version__,
        "scipy": scipy.__version__,
    }
    if toolchain["python_version"] != expected["python_version"]:
        failures.append("python_version_manifest_mismatch")
    if toolchain["python_package_versions"]["numpy"] != expected["numpy"]:
        failures.append("numpy_manifest_mismatch")
    if toolchain["python_package_versions"]["scipy"] != expected["scipy"]:
        failures.append("scipy_manifest_mismatch")
    if "Vivado v2019.1" not in vivado_output:
        failures.append("vivado_2019_1_not_observed")
    if "XSCT_VERSION=xsct 2019.1" not in xsct_output:
        failures.append("xsct_2019_1_not_observed")

    handoff = load_json(m4 / "config/m4_m3_handoff_manifest.json")
    if handoff["status"] != "M4_M3_HANDOFF_PASS" or handoff["required_gap_count"] != 0:
        failures.append("required_handoff_gap")

    log_path = evidence_dir / f"M4_{run_id}_A0_COMMANDS.json"
    log_path.write_text(
        json.dumps(command_log, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    status = "M4_M3_HANDOFF_PASS" if not failures else "M4_A0_FAIL"
    report = "\n".join(
        [
            "# M4-A0 Status",
            "",
            f"- Status: **{status}**",
            f"- RUN_ID: `{run_id}`",
            f"- Input HEAD: `{head}`",
            f"- M3 product: `{PRODUCT}`",
            f"- M3 evidence: `{EVIDENCE}`",
            f"- Product/evidence diff: `{'EVIDENCE_ONLY' if not illegal_diff else 'VIOLATION'}`",
            f"- REQUIRED gaps: `{handoff['required_gap_count']}`",
            f"- Platform profile SHA-256: `{sha256_file(m4 / 'config/m4_platform_profile_v1.json')}`",
            f"- Toolchain manifest SHA-256: `{sha256_file(m4 / 'config/m4_toolchain_manifest.json')}`",
            f"- Command log: `work/04_m4_dc_fir/reports/evidence/{log_path.name}`",
            "",
            "## Failures",
            "",
            *(f"- {item}" for item in failures),
            *( ["- none"] if not failures else [] ),
            "",
            "`M4 RTL IMPLEMENTATION READY` is not asserted by A0.",
            "",
        ]
    )
    (m4 / "reports/M4_A0_STATUS.md").parent.mkdir(parents=True, exist_ok=True)
    (m4 / "reports/M4_A0_STATUS.md").write_text(report, encoding="utf-8", newline="\n")
    if failures:
        print(status)
        print("\n".join(failures))
        return 1
    sentinel = "\n".join(
        [
            f"RUN_ID={run_id}",
            f"INPUT_HEAD={head}",
            f"M3_PRODUCT_SOURCE_COMMIT={PRODUCT}",
            f"M3_FINAL_EVIDENCE_COMMIT={EVIDENCE}",
            "M3_PRODUCT_EVIDENCE_DIFF_AUDIT_PASS",
            "M3_BASELINE_ANCESTOR_AUDIT_PASS",
            "M4_PLATFORM_PROFILE_PASS",
            "M4_FILE_SCOPE_PASS",
            "M4_M3_HANDOFF_PASS",
            "",
        ]
    )
    (evidence_dir / f"M4_{run_id}_M3_HANDOFF_PASS.txt").write_text(
        sentinel, encoding="utf-8", newline="\n"
    )
    print("M4_M3_HANDOFF_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
