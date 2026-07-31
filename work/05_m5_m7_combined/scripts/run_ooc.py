"""Synthesize all mandatory P0 RTL units out of context."""

from __future__ import annotations

import datetime as dt
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path


TOPS = [
    "m5m7_nco", "m5_iq_mixer", "m5_stream_bypass", "m5_decimator_wrapper",
    "m6_window_wrapper", "m6_fft_wrapper", "m6_magnitude_squared", "m6_peak_neighbor_capture",
    "m7_result_record", "m7_dac_formatter", "m7_source_mux", "m4_to_m5_adapter",
]


def parse_utilization(text: str) -> dict[str, float | int | None]:
    aliases = {"slice_luts": "Slice LUTs", "slice_registers": "Slice Registers", "bram_tile": "Block RAM Tile", "dsps": "DSPs"}
    values: dict[str, float | int | None] = {}
    for key, label in aliases.items():
        match = re.search(rf"(?m)^\|\s*{re.escape(label)}\*?\s*\|\s*([0-9.]+)", text)
        values[key] = None if not match else (float(match.group(1)) if "." in match.group(1) else int(match.group(1)))
    return values


def main() -> int:
    repo = Path(__file__).resolve().parents[3]
    m57 = repo / "work/05_m5_m7_combined"
    run_id = "m5m7_ooc_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    results = []
    for top in TOPS:
        with tempfile.TemporaryDirectory(prefix=f"{run_id}_{top}_", dir="C:/tmp") as temp:
            env = os.environ.copy(); env.update({"M5M7_REPO_ROOT": str(repo), "M5M7_OOC_ROOT": temp, "M5M7_OOC_TOP": top})
            command = ["E:/vivado/Vivado/2019.1/bin/vivado.bat", "-mode", "batch", "-nojournal", "-nolog", "-notrace", "-source", str(m57 / "tcl/run_ooc_one.tcl")]
            process = subprocess.run(command, cwd=repo, env=env, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
            utilization_path = Path(temp) / "reports/utilization.rpt"
            utilization_text = utilization_path.read_text(encoding="utf-8", errors="replace") if utilization_path.exists() else ""
        values = {key: value for key, value in re.findall(r"(?m)^(M5M7_OOC_[A-Z_]+)=(.+)$", process.stdout)}
        wns = values.get("M5M7_OOC_WNS", "NA"); whs = values.get("M5M7_OOC_WHS", "NA")
        timing_pass = (wns == "NA" or float(wns) >= 0.0) and (whs == "NA" or float(whs) >= 0.0)
        blackboxes = int(values.get("M5M7_OOC_BLACKBOXES", "-1"))
        expected_blackboxes = 1 if top == "m6_fft_wrapper" else 0
        passed = process.returncode == 0 and "M5M7_OOC_TOP_PASS" in process.stdout and values.get("M5M7_OOC_DRC_ERRORS") == "0" and timing_pass and blackboxes == expected_blackboxes
        results.append({"top": top, "pass": passed, "exit_code": process.returncode, "wns_ns": wns, "whs_ns": whs, "drc_errors": values.get("M5M7_OOC_DRC_ERRORS"), "blackboxes": blackboxes, "blackbox_contract": "xfft shell only; separately synthesized real IP" if top == "m6_fft_wrapper" else "none", "utilization": parse_utilization(utilization_text), "command": command, "console": process.stdout})
        print(f"{top}: {'PASS' if passed else 'FAIL'} WNS={wns} WHS={whs} BB={blackboxes}")
        if not passed:
            print(process.stdout[-12000:])
            break
    passed_count = sum(item["pass"] for item in results)
    status = "M5_M7_OOC_PASS" if passed_count == len(TOPS) else "M5_M7_OOC_FAIL"
    git_commit = subprocess.run(["git", "rev-parse", "HEAD"], cwd=repo, text=True, capture_output=True, check=True).stdout.strip()
    report = {"run_id": run_id, "status": status, "git_commit": git_commit, "part": "xc7z020clg400-2", "clock_period_ns": 20.0, "vivado": "2019.1", "passed": passed_count, "total": len(TOPS), "results": results}
    reports = m57 / "reports"; evidence = m57 / "evidence"
    reports.mkdir(parents=True, exist_ok=True); evidence.mkdir(parents=True, exist_ok=True)
    (reports / "M5_M7_OOC_STATUS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    (evidence / f"{run_id}_OOC_COMMANDS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    if status == "M5_M7_OOC_PASS":
        (evidence / f"{run_id}_OOC_PASS.txt").write_text(f"RUN_ID={run_id}\nOOC_TOPS={passed_count}/{len(TOPS)}\n{status}\n", encoding="ascii")
    print(f"RUN_ID={run_id}"); print(f"OOC_TOPS={passed_count}/{len(TOPS)}"); print(status)
    return 0 if status == "M5_M7_OOC_PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
