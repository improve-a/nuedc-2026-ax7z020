from __future__ import annotations
import datetime as dt,json,os,subprocess
from pathlib import Path
def main()->int:
    repo=Path(__file__).resolve().parents[3];m4=repo/"work/04_m4_dc_fir";run_id="m4_packetizer_"+dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    report=m4/"reports/m4_debug_packetizer_observed.txt";env=os.environ.copy();env["M4_PACKETIZER_PROJECT"]=str(m4/"generated"/run_id);env["M4_PACKETIZER_REPORT"]=str(report)
    cmd=["E:/vivado/Vivado/2019.1/bin/vivado.bat","-mode","batch","-nojournal","-nolog","-notrace","-source",str(m4/"tcl/run_m4_packetizer_sim.tcl")]
    r=subprocess.run(cmd,cwd=repo,env=env,text=True,encoding="utf-8",errors="replace",stdout=subprocess.PIPE,stderr=subprocess.STDOUT);observed=report.read_text(encoding="utf-8") if report.exists() else ""
    passed=r.returncode==0 and "PACKETIZER_ONE_SAMPLE_PER_CLOCK_PASS=1" in observed and "PACKETIZER_BACKPRESSURE_TLAST_PASS=1" in observed
    ed=m4/"reports/evidence";(ed/f"M4_{run_id}_PACKETIZER_COMMANDS.json").write_text(json.dumps({"run_id":run_id,"exit_code":r.returncode,"output":r.stdout,"observed":observed},indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    if not passed:print("M4_PACKETIZER_RTL_FAIL");print(r.stdout[-8000:]);return 1
    print("M4_PACKETIZER_RTL_PASS");return 0
if __name__=="__main__":raise SystemExit(main())
