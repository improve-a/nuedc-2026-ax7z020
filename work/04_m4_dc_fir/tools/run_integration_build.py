"""Build the integrated M3/M4 bitstream/HDF and compile the bare-metal application."""
from __future__ import annotations
import argparse, datetime as dt, hashlib, json, os, shutil, subprocess
from pathlib import Path

def run(command: list[str], root: Path, env: dict[str,str]) -> dict[str,object]:
    result=subprocess.run(command,cwd=root,env=env,text=True,encoding="utf-8",errors="replace",stdout=subprocess.PIPE,stderr=subprocess.STDOUT,check=False)
    return {"command":command,"exit_code":result.returncode,"output":result.stdout}

def source_hash(repo: Path) -> str:
    paths=[]
    for rel in ("work/03_m3_an9238_acquisition","work/04_m4_dc_fir"):
        for p in (repo/rel).rglob("*"):
            if p.is_file() and "generated" not in p.parts and "reports" not in p.parts and "__pycache__" not in p.parts:
                paths.append(p)
    h=hashlib.sha256()
    for p in sorted(paths,key=lambda x:x.as_posix()):
        h.update(p.relative_to(repo).as_posix().encode()+b"\0"+hashlib.sha256(p.read_bytes()).digest())
    return h.hexdigest().upper()

def main() -> int:
    repo=Path(__file__).resolve().parents[3];m3=repo/"work/03_m3_an9238_acquisition";m4=repo/"work/04_m4_dc_fir"
    p=argparse.ArgumentParser();p.add_argument("--vivado",default="E:/vivado/Vivado/2019.1/bin/vivado.bat");p.add_argument("--xsct",default="E:/vivado/SDK/2019.1/bin/xsct.bat");a=p.parse_args()
    run_id="m4_integration_"+dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    prepare_status=m4/"reports/M4_INTEGRATION_PREPARE_STATUS.json"
    if not prepare_status.exists(): print("M4_INTEGRATION_BUILD_FAIL prepare status missing");return 1
    build=Path(json.loads(prepare_status.read_text(encoding="utf-8"))["build_root"]);marker=build/".m3_generated_full"
    if not marker.exists() or not (build/"vivado_project/m3_an9238_acquisition.xpr").exists():
        print("M4_INTEGRATION_BUILD_FAIL prepare project missing");return 1
    env=os.environ.copy();env["M3_BUILD_ROOT"]=str(build)
    records=[run([a.vivado,"-mode","batch","-nojournal","-nolog","-notrace","-source",str(m3/"tcl/build_m3_full.tcl")],repo,env)]
    # Vivado 2019.1 write_sysdef emits ps7_summary.html through a literal
    # repository-relative ``NA`` directory on Windows. Keep that generated
    # artifact inside this run and reject any unexpected leak contents.
    leak=repo/"NA"
    if leak.exists():
        leaked=list(leak.iterdir())
        if len(leaked)!=1 or leaked[0].name!="ps7_summary.html":
            print("M4_INTEGRATION_BUILD_FAIL unexpected Vivado NA leak")
            return 1
        hardware=build/"hardware";hardware.mkdir(parents=True,exist_ok=True)
        shutil.move(str(leaked[0]),str(hardware/"ps7_summary.html"))
        leak.rmdir()
    hdf=build/"hardware/m3_system.hdf";sdk=build/("sdk_"+run_id);sdk.mkdir(parents=True,exist_ok=True)
    (sdk/".m3_generated_directory").write_text(run_id+"\n",encoding="ascii",newline="\n")
    if records[0]["exit_code"]==0 and hdf.exists():
        git=subprocess.run(["git","rev-parse","HEAD"],cwd=repo,text=True,encoding="ascii",stdout=subprocess.PIPE,check=True).stdout.strip()
        env.update({"M3_RUN_ID":run_id,"M3_HDF":str(hdf),"M3_SDK_ROOT":str(sdk),"M3_GENERATED_ROOT":str(build),"M3_GIT_HEAD":git,"M3_SOURCE_MANIFEST_HASH":source_hash(repo)})
        records.append(run([a.xsct,str(m3/"sw/create_m3_workspace.tcl")],repo,env))
    log=m4/"reports/integration_build_commands.json";log.write_text(json.dumps({"run_id":run_id,"records":records},indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    combined="\n".join(str(x["output"]) for x in records)
    required=("M3_IMPLEMENTATION_PASS","M3_TIMING_PASS","M3_DRC_PASS","M3_CDC_PASS","M3_BITSTREAM_HDF_PASS","M3_SOFTWARE_BUILD_PASS")
    elf=sdk/"m3_app/Debug/m3_app.elf"
    passed=len(records)==2 and all(x["exit_code"]==0 for x in records) and all(x in combined for x in required) and hdf.exists() and elf.exists()
    status={"run_id":run_id,"status":"M4_INTEGRATION_BUILD_PASS" if passed else "M4_INTEGRATION_BUILD_FAIL","build_root":str(build),"hdf":str(hdf),"elf":str(elf),"bit":str(build/"vivado_project/m3_an9238_acquisition.runs/impl_1/m3_system_wrapper.bit")}
    (m4/"reports/M4_INTEGRATION_BUILD_STATUS.json").write_text(json.dumps(status,indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    if not passed:
        print("M4_INTEGRATION_BUILD_FAIL");print(combined[-16000:].encode("ascii","backslashreplace").decode("ascii"));return 1
    print("M4_INTEGRATION_BUILD_PASS");print("RUN_ID="+run_id);return 0

if __name__=="__main__": raise SystemExit(main())
