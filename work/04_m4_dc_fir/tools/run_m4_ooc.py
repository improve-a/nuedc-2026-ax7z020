"""Synthesize the complete M4 stream subsystem out of context."""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest().upper()


def main() -> int:
    repo = Path(__file__).resolve().parents[3]
    m4 = repo / "work/04_m4_dc_fir"
    run_id = "m4_ooc_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    out = m4 / "generated" / run_id
    out.mkdir(parents=True, exist_ok=False)
    (out / ".m4_generated_ooc").write_text(run_id + "\n", encoding="ascii", newline="\n")
    env = os.environ.copy()
    env.update({"M4_REPO_ROOT": str(repo), "M4_OOC_ROOT": str(out)})
    command = [
        "E:/vivado/Vivado/2019.1/bin/vivado.bat", "-mode", "batch", "-nojournal", "-nolog", "-notrace",
        "-source", str(m4 / "tcl/run_m4_ooc_synth.tcl"),
    ]
    result = subprocess.run(command, cwd=repo, env=env, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
    console = out / "ooc_console.txt"
    console.write_text(result.stdout, encoding="utf-8", newline="\n")
    values = {match.group(1): match.group(2) for match in re.finditer(r"(?m)^(M4_OOC_[A-Z_]+)=(.+)$", result.stdout)}
    passed = (
        result.returncode == 0
        and "M4_OOC_TOP_PASS top=m4_stream_subsystem" in result.stdout
        and "M4_OOC_SYNTH_PASS" in result.stdout
        and float(values.get("M4_OOC_WNS", "-1")) >= 0.0
        and float(values.get("M4_OOC_WHS", "-1")) >= 0.0
        and values.get("M4_OOC_DRC_ERROR_COUNT") == "0"
        and (out / "m4_stream_subsystem_ooc.dcp").exists()
    )
    generated_xci = next(out.glob("project/**/*.xci"), None)
    passed = passed and generated_xci is not None
    status = {
        "run_id": run_id,
        "status": "M4_OOC_SYNTH_PASS" if passed else "M4_OOC_FAIL",
        "top": "m4_stream_subsystem",
        "part": "xc7z020clg400-2",
        "fir_xci": None if generated_xci is None else str(generated_xci),
        "fir_xci_sha256": None if generated_xci is None else sha256(generated_xci),
        "observed": values,
        "command": command,
        "exit_code": result.returncode,
        "output_root": str(out),
    }
    report = m4 / "reports/M4_OOC_STATUS.json"
    report.write_text(json.dumps(status, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    if not passed:
        print("M4_OOC_FAIL")
        print(result.stdout[-12000:].encode("ascii", "backslashreplace").decode("ascii"))
        return 1
    evidence = m4 / "reports/evidence" / f"M4_{run_id}_OOC_PASS.txt"
    evidence.write_text(
        "\n".join([
            f"RUN_ID={run_id}", "TOP=m4_stream_subsystem", "PART=xc7z020clg400-2",
            f"FIR_XCI_SHA256={sha256(generated_xci)}", f"WNS={values['M4_OOC_WNS']}",
            f"WHS={values['M4_OOC_WHS']}", "DRC_ERROR_COUNT=0", "M4_OOC_SYNTH_PASS", "",
        ]), encoding="utf-8", newline="\n",
    )
    print("M4_OOC_SYNTH_PASS")
    print("RUN_ID=" + run_id)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
