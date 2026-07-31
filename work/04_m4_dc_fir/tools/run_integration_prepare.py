"""Package M3/M4 IP and recreate the integrated Vivado project."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import subprocess
from pathlib import Path


def run(command: list[str], root: Path, env: dict[str, str]) -> dict[str, object]:
    result = subprocess.run(
        command, cwd=root, env=env, text=True, encoding="utf-8", errors="replace",
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False,
    )
    return {"command": command, "exit_code": result.returncode, "output": result.stdout}


def main() -> int:
    repo = Path(__file__).resolve().parents[3]
    m3 = repo / "work/03_m3_an9238_acquisition"
    m4 = repo / "work/04_m4_dc_fir"
    parser = argparse.ArgumentParser()
    parser.add_argument("--vivado", default="E:/vivado/Vivado/2019.1/bin/vivado.bat")
    args = parser.parse_args()
    run_id = "m4_integration_prepare_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    build_root = m4 / "generated" / run_id
    build_root.mkdir(parents=True, exist_ok=True)
    (build_root / ".m3_generated_full").write_text("M4 integration build root\n", encoding="ascii", newline="\n")
    env = os.environ.copy()
    env["M3_BUILD_ROOT"] = str(build_root)
    records = []
    for script in (m3 / "tcl/package_m3_ips.tcl", m3 / "tcl/create_m3_project.tcl"):
        record = run([args.vivado, "-mode", "batch", "-nojournal", "-nolog", "-notrace", "-source", str(script)], repo, env)
        records.append(record)
        if record["exit_code"] != 0:
            break
    log_path = m4 / "reports/integration_prepare_commands.json"
    log_path.parent.mkdir(parents=True, exist_ok=True)
    log_path.write_text(json.dumps(records, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    combined = "\n".join(str(record["output"]) for record in records)
    required = ["M3_PACKAGE_ACQUISITION_IP_PASS", "M4_PACKAGE_STREAM_SUBSYSTEM_PASS", "M3_PROJECT_REBUILD_PASS", "M3_BD_VALIDATE_PASS", "M3_ADDRESS_MAP_PASS"]
    passed = len(records) == 2 and all(record["exit_code"] == 0 for record in records) and all(marker in combined for marker in required)
    if not passed:
        print("M4_INTEGRATION_PREPARE_FAIL")
        print(combined[-12000:])
        return 1
    (m4 / "reports/M4_INTEGRATION_PREPARE_STATUS.json").write_text(
        json.dumps({"run_id": run_id, "build_root": str(build_root), "status": "M4_INTEGRATION_PREPARE_PASS"}, indent=2, sort_keys=True) + "\n",
        encoding="utf-8", newline="\n",
    )
    print("M4_INTEGRATION_PREPARE_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
