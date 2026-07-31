"""Run the M4 AXI-Lite shadow/commit and status semantics regression."""
from __future__ import annotations
import argparse, datetime as dt, json, os, subprocess
from pathlib import Path

def main() -> int:
    root=Path(__file__).resolve().parents[3];m4=root/"work/04_m4_dc_fir"
    p=argparse.ArgumentParser();p.add_argument("--vivado",default="E:/vivado/Vivado/2019.1/bin/vivado.bat");a=p.parse_args()
    run_id="m4_ctrl_"+dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    report=m4/"reports/m4_ctrl_regs_observed.txt";env=os.environ.copy()
    env["M4_CTRL_PROJECT"]=str(m4/"generated"/run_id);env["M4_CTRL_REPORT"]=str(report)
    r=subprocess.run([a.vivado,"-mode","batch","-nojournal","-nolog","-notrace","-source",str(m4/"tcl/run_m4_ctrl_regs_sim.tcl")],cwd=root,env=env,text=True,encoding="utf-8",errors="replace",stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    observed=report.read_text(encoding="utf-8") if report.exists() else ""
    passed=r.returncode==0 and "M4_CONTROL_SHADOW_COMMIT_PASS=1" in observed and "M4_CONTROL_BUSY_REJECT_PASS=1" in observed and "M4_CONTROL_STATUS_CLEAR_PASS=1" in observed
    ed=m4/"reports/evidence";ed.mkdir(parents=True,exist_ok=True)
    (ed/f"M4_{run_id}_CONTROL_COMMANDS.json").write_text(json.dumps({"run_id":run_id,"status":"PASS" if passed else "FAIL","exit_code":r.returncode,"output":r.stdout,"observed":observed},indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    if not passed: print("M4_CONTROL_REGS_FAIL");print(r.stdout[-6000:]);return 1
    print("M4_CONTROL_REGS_PASS");return 0

if __name__=="__main__": raise SystemExit(main())
