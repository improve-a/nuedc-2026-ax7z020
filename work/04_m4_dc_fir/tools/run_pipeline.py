"""Run M4-E full-pipeline XSim and emit unit-ready evidence."""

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
    vector = m4 / "vectors/pipeline_vectors.txt"
    report = m4 / "reports/pipeline_observed.txt"
    generate = subprocess.run(
        [sys.executable, str(m4 / "tools/gen_pipeline_vectors.py"), "--output", str(vector)],
        cwd=root, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    env = os.environ.copy()
    env["M4_PIPELINE_PROJECT"] = str(m4 / "generated/fir_rtl_sim")
    env["M4_PIPELINE_VECTOR"] = str(vector)
    env["M4_PIPELINE_REPORT"] = str(report)
    vivado = subprocess.run(
        [args.vivado, "-mode", "batch", "-nojournal", "-nolog", "-notrace", "-source", str(m4 / "tcl/run_pipeline_sim.tcl")],
        cwd=root, env=env, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    ) if generate.returncode == 0 else None
    observed = report.read_text(encoding="utf-8") if report.exists() else ""
    required = [
        "RAW_LATENCY=44", "DC_ONLY_LATENCY=44", "FIR_ONLY_LATENCY=44", "DC_FIR_LATENCY=44",
        "BIT_ACCURATE_FOUR_MODE_PASS=1", "M1_CANONICAL_SOURCE_PASS=1",
        "DEBUG_NONBLOCKING_PASS=1", "UNPAUSABLE_NEGATIVE_TEST_PASS=1",
        "STALL_ALIGNMENT_TEST_PASS=1", "PIPELINE_DRAIN_TEST_PASS=1", "M4_UNIT_READY=1",
    ]
    passed = generate.returncode == 0 and vivado is not None and vivado.returncode == 0 and all(item in observed for item in required)
    run_id = "m4_pipeline_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    log = {
        "run_id": run_id, "status": "M4_UNIT_READY" if passed else "M4_PIPELINE_FAIL",
        "vector_generation": {"exit_code": generate.returncode, "output": generate.stdout},
        "vivado": {"exit_code": None if vivado is None else vivado.returncode, "output": "" if vivado is None else vivado.stdout},
        "observed": observed, "required_markers": required,
    }
    evidence_dir = m4 / "reports/evidence"
    evidence_dir.mkdir(parents=True, exist_ok=True)
    (evidence_dir / f"M4_{run_id}_PIPELINE_COMMANDS.json").write_text(json.dumps(log, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    (m4 / "reports/M4_PIPELINE_STATUS.md").write_text(
        f"# M4 Pipeline Status\n\n- Status: **{log['status']}**\n- RUN_ID: `{run_id}`\n\n```text\n{observed}```\n",
        encoding="utf-8", newline="\n",
    )
    if not passed:
        print("M4_PIPELINE_FAIL")
        if vivado is not None:
            print(vivado.stdout[-10000:])
        return 1
    (evidence_dir / f"M4_{run_id}_UNIT_READY.txt").write_text(
        f"RUN_ID={run_id}\nSTALL_ALIGNMENT_TEST_PASS\nPIPELINE_DRAIN_TEST_PASS\nM4_UNIT_READY\n",
        encoding="utf-8", newline="\n",
    )
    print("STALL_ALIGNMENT_TEST_PASS")
    print("PIPELINE_DRAIN_TEST_PASS")
    print("M4_UNIT_READY")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
