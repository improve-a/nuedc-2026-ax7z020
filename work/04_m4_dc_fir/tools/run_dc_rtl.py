"""Run the M4-C generated-vector XSim regression and emit evidence."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import subprocess
import sys
from pathlib import Path


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    m4 = root / "work/04_m4_dc_fir"
    parser = argparse.ArgumentParser()
    parser.add_argument("--vivado", default="E:/vivado/Vivado/2019.1/bin/vivado.bat")
    args = parser.parse_args()
    vector = m4 / "vectors/dc_rtl_vectors.txt"
    report = m4 / "reports/dc_rtl_observed.txt"
    generate = subprocess.run(
        [sys.executable, str(m4 / "tools/gen_dc_rtl_vectors.py"), "--output", str(vector)],
        cwd=root, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    env = os.environ.copy()
    env["M4_DC_PROJECT"] = str(m4 / "generated/dc_rtl_sim")
    env["M4_DC_VECTOR"] = str(vector)
    env["M4_DC_REPORT"] = str(report)
    vivado = subprocess.run(
        [args.vivado, "-mode", "batch", "-nojournal", "-nolog", "-notrace", "-source", str(m4 / "tcl/run_dc_rtl_sim.tcl")],
        cwd=root, env=env, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    ) if generate.returncode == 0 else None
    observed = report.read_text(encoding="utf-8") if report.exists() else ""
    passed = generate.returncode == 0 and vivado is not None and vivado.returncode == 0 and "M4_DC_RTL_PASS=1" in observed
    run_id = "m4_dc_rtl_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    log = {
        "run_id": run_id,
        "status": "M4_DC_RTL_PASS" if passed else "M4_DC_RTL_FAIL",
        "vector_generation": {"exit_code": generate.returncode, "output": generate.stdout},
        "vivado": {"exit_code": None if vivado is None else vivado.returncode, "output": "" if vivado is None else vivado.stdout},
        "observed": observed,
    }
    evidence_dir = m4 / "reports/evidence"
    evidence_dir.mkdir(parents=True, exist_ok=True)
    (evidence_dir / f"M4_{run_id}_DC_RTL_COMMANDS.json").write_text(json.dumps(log, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    (m4 / "reports/M4_DC_RTL_STATUS.md").write_text(
        f"# M4 DC RTL Status\n\n- Status: **{log['status']}**\n- RUN_ID: `{run_id}`\n\n```text\n{observed}```\n",
        encoding="utf-8", newline="\n",
    )
    if not passed:
        print("M4_DC_RTL_FAIL")
        if vivado is not None:
            print(vivado.stdout[-6000:])
        return 1
    (evidence_dir / f"M4_{run_id}_DC_RTL_PASS.txt").write_text(
        f"RUN_ID={run_id}\nDC_PYTHON_INTEGER_EXACT_MATCH\nDC_STALL_STABILITY_PASS\nM4_DC_RTL_PASS\n",
        encoding="utf-8", newline="\n",
    )
    print("M4_DC_RTL_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
