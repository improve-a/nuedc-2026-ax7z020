"""Generate and synthesize the frozen Vivado 2019.1 FFT IP in a temporary project."""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path


def main() -> int:
    repo = Path(__file__).resolve().parents[3]
    m57 = repo / "work/05_m5_m7_combined"
    run_id = "m5m7_fft_ip_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    with tempfile.TemporaryDirectory(prefix=run_id + "_", dir="C:/tmp") as temp:
        env = os.environ.copy()
        env["M5M7_FFT_IP_ROOT"] = temp
        command = ["E:/vivado/Vivado/2019.1/bin/vivado.bat", "-mode", "batch", "-nojournal", "-nolog", "-notrace", "-source", str(m57 / "tcl/generate_fft_ip.tcl")]
        result = subprocess.run(command, cwd=repo, env=env, text=True, encoding="utf-8", errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
        xci_match = re.search(r"(?m)^M5M7_FFT_XCI=(.+)$", result.stdout)
        xci_path = Path(xci_match.group(1).strip()) if xci_match else None
        xci_sha256 = hashlib.sha256(xci_path.read_bytes()).hexdigest().upper() if xci_path and xci_path.exists() else None
        port_widths = {name: int(width) for name, width in re.findall(r"(?m)^M5M7_FFT_PORT\s+(\S+)\s+(\d+)$", result.stdout)}
        config_match = re.search(r"M5M7_FFT_CONFIG_BEGIN\s*(.*?)\s*M5M7_FFT_CONFIG_END", result.stdout, re.S)
        config = config_match.group(1).strip().splitlines() if config_match else []
    expected_ports = {"s_axis_config_tdata": 8, "s_axis_data_tdata": 48, "m_axis_data_tdata": 48, "m_axis_data_tuser": 8}
    passed = result.returncode == 0 and "M5M7_FFT_IP_GENERATION_PASS" in result.stdout and xci_sha256 is not None and port_widths == expected_ports
    git_commit = subprocess.run(["git", "rev-parse", "HEAD"], cwd=repo, text=True, capture_output=True, check=True).stdout.strip()
    report = {"run_id": run_id, "status": "M5_M7_FFT_IP_PASS" if passed else "M5_M7_FFT_IP_FAIL", "git_commit": git_commit, "part": "xc7z020clg400-2", "vivado": "2019.1", "command": command, "exit_code": result.returncode, "xci_sha256": xci_sha256, "port_widths": port_widths, "expected_ports": expected_ports, "config": config, "console": result.stdout}
    reports = m57 / "reports"; evidence = m57 / "evidence"
    reports.mkdir(parents=True, exist_ok=True); evidence.mkdir(parents=True, exist_ok=True)
    (reports / "M5_M7_FFT_IP_STATUS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    (evidence / f"{run_id}_FFT_IP_COMMANDS.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    if passed:
        (evidence / f"{run_id}_FFT_IP_PASS.txt").write_text(f"RUN_ID={run_id}\nXCI_SHA256={xci_sha256}\nM5_M7_FFT_IP_PASS\n", encoding="ascii")
    print(f"RUN_ID={run_id}")
    print(f"PORT_WIDTHS={port_widths}")
    print(report["status"])
    if not passed: print(result.stdout[-12000:])
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
