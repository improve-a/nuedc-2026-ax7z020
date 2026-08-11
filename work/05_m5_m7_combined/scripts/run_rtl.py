"""Run deterministic M5-M7 XSim suites and preserve command evidence."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path


SENTINELS = {
    "core": "M5M7_CORE_RTL_PASS",
    "fft": "M5M7_FFT_RTL_PASS",
    "io": "M5M7_IO_RTL_PASS",
    "ddc": "M5M7_DDC_RTL_PASS",
    "bypass": "M5M7_BYPASS_RTL_PASS",
}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--suite", choices=[*SENTINELS, "all"], default="all")
    parser.add_argument("--vivado", default="E:/vivado/Vivado/2019.1/bin/vivado.bat")
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[3]
    m57 = repo / "work/05_m5_m7_combined"
    run_id = "m5m7_rtl_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    suites = list(SENTINELS) if args.suite == "all" else [args.suite]
    results = []
    for suite in suites:
        with tempfile.TemporaryDirectory(prefix=f"{run_id}_{suite}_", dir="C:/tmp") as temp:
            env = os.environ.copy()
            env.update({"M5M7_REPO_ROOT": str(repo), "M5M7_SIM_ROOT": temp, "M5M7_SUITE": suite})
            command = [args.vivado, "-mode", "batch", "-nojournal", "-nolog", "-notrace", "-source", str(m57 / "tcl/run_rtl_suite.tcl")]
            process = subprocess.run(command, cwd=repo, env=env, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
        pass_line = re.search(rf"(?m)^{re.escape(SENTINELS[suite])}\s*$", process.stdout) is not None
        fail_line = re.search(rf"(?m)^M5M7_{suite.upper()}_RTL_FAIL(?:\s|$)", process.stdout) is not None
        tcl_complete = f"M5M7_RTL_SUITE_TCL_COMPLETE suite={suite}" in process.stdout
        passed = process.returncode == 0 and pass_line and not fail_line and tcl_complete
        results.append({"suite": suite, "sentinel": SENTINELS[suite], "pass": passed, "exit_code": process.returncode, "command": command, "console": process.stdout})
        print(f"{suite}: {'PASS' if passed else 'FAIL'}")
        if not passed:
            print(process.stdout[-12000:])
            break
    passed_count = sum(item["pass"] for item in results)
    status = "M5_M7_RTL_PASS" if passed_count == len(suites) else "M5_M7_RTL_FAIL"
    git_commit = subprocess.run(["git", "rev-parse", "HEAD"], cwd=repo, text=True, capture_output=True, check=True).stdout.strip()
    report = {"run_id": run_id, "status": status, "git_commit": git_commit, "vivado": args.vivado, "part": "xc7z020clg400-2", "passed": passed_count, "total": len(suites), "results": results}
    reports = m57 / "reports"
    evidence = m57 / "evidence"
    reports.mkdir(parents=True, exist_ok=True)
    evidence.mkdir(parents=True, exist_ok=True)
    (reports / "M5_M7_RTL_STATUS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    (evidence / f"{run_id}_RTL_COMMANDS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    if status == "M5_M7_RTL_PASS":
        (evidence / f"{run_id}_RTL_PASS.txt").write_text(f"RUN_ID={run_id}\nRTL_SUITES={passed_count}/{len(suites)}\n{status}\n", encoding="ascii")
    print(f"RUN_ID={run_id}")
    print(f"RTL_SUITES={passed_count}/{len(suites)}")
    print(status)
    return 0 if status == "M5_M7_RTL_PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
