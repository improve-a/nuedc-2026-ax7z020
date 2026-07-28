"""Observe the built M4 integration and compare every planned gate with hardware/HDF/software facts."""
from __future__ import annotations
import hashlib, json, os, re, subprocess, xml.etree.ElementTree as ET
from pathlib import Path

def sha(path: Path) -> str: return hashlib.sha256(path.read_bytes()).hexdigest().upper()
def kv(path: Path) -> dict[str,str]:
    return {line.split("=",1)[0]:line.split("=",1)[1] for line in path.read_text(encoding="utf-8").splitlines() if "=" in line}
def xci_values(path: Path) -> dict[str,str]:
    root=ET.parse(path).getroot();values={}
    for element in root.iter():
        ref=element.attrib.get("{http://www.spiritconsortium.org/XMLSchema/SPIRIT/1685-2009}referenceId")
        if ref: values[ref]=element.text or ""
    return values

def main() -> int:
    repo=Path(__file__).resolve().parents[3];m4=repo/"work/04_m4_dc_fir"
    build_status=json.loads((m4/"reports/M4_INTEGRATION_BUILD_STATUS.json").read_text(encoding="utf-8"));build=Path(build_status["build_root"])
    project=build/"vivado_project/m3_an9238_acquisition.xpr";raw=m4/"reports/m4_integration_observed_raw.txt"
    env=os.environ.copy();env["M4_OBS_PROJECT"]=str(project);env["M4_OBS_REPORT"]=str(raw)
    command=["E:/vivado/Vivado/2019.1/bin/vivado.bat","-mode","batch","-nojournal","-nolog","-notrace","-source",str(m4/"tcl/observe_m4_integration.tcl")]
    result=subprocess.run(command,cwd=repo,env=env,text=True,encoding="utf-8",errors="replace",stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    if result.returncode or "M4_INTEGRATION_OBSERVATION_TCL_PASS" not in result.stdout or not raw.exists():
        print("M4_INTEGRATION_FAIL");print(result.stdout[-10000:]);return 1
    bd=kv(raw);profile=json.loads((m4/"config/m4_build_profile_v1.json").read_text(encoding="utf-8"))
    xci=build/"ip_repo/m4_stream_subsystem_1.0/src/m4_fir_core/m4_fir_core.xci";xv=xci_values(xci)
    sdk=Path(build_status["elf"]).parents[2];xp=sdk/"m3_app_bsp/ps7_cortexa9_0/include/xparameters.h";xpt=xp.read_text(encoding="utf-8")
    macro=re.search(r"#define XPAR_M4_STREAM_SUBSYSTEM_0_BASEADDR (0x[0-9A-Fa-f]+)",xpt)
    high=re.search(r"#define XPAR_M4_STREAM_SUBSYSTEM_0_HIGHADDR (0x[0-9A-Fa-f]+)",xpt)
    formal=kv(m4/"reports/fir_rtl_observed.txt");metrics=kv(build/"reports/build_metrics.txt")
    coeff=xv.get("PARAM_VALUE.CoefficientVector","");coeffs=[int(x) for x in coeff.split(",") if x]
    software_header=(m4/"sw/m4_regs.h").read_text(encoding="utf-8")
    checks={
        "bd_validate":bd.get("BD_VALIDATE")=="PASS",
        "m4_vlnv":bd.get("M4_VLNV")=="user.org:user:m4_stream_subsystem:1.0",
        "hardware_address":bd.get("M4_ADDRESS","").lower()==profile["address_plan"]["m4_control_base_addr"].lower(),
        "hardware_range":int(bd.get("M4_RANGE","0"),0)==profile["address_plan"]["m4_control_addr_range"],
        "hdf_software_address":bool(macro) and macro.group(1).lower()==profile["address_plan"]["m4_control_base_addr"].lower(),
        "hdf_software_range":bool(macro and high) and int(high.group(1),0)-int(macro.group(1),0)+1==profile["address_plan"]["m4_control_addr_range"],
        "software_uses_generated_macro":"XPAR_M4_STREAM_SUBSYSTEM_0_BASEADDR" in software_header and "0x43C20000" not in software_header,
        "m3_external_packetizer":bd.get("M3_EXTERNAL_ENABLE")=="1",
        "irq_connected":bd.get("IRQ_CONCAT_PORTS")=="3" and "INVALID" not in bd.get("M4_IRQ_NET",""),
        "clock_connected":"FCLK_CLK0" in bd.get("M4_CLOCK_NET",""),
        "reset_connected":"peripheral_aresetn" in bd.get("M4_RESET_NET",""),
        "control_connected":"INVALID" not in bd.get("CONTROL_INTF_NET",""),
        "canonical_connected":"INVALID" not in bd.get("CANONICAL_INTF_NET",""),
        "packet_connected":"INVALID" not in bd.get("PACKET_INTF_NET",""),
        "lifecycle_all_connected":all("INVALID" not in bd.get(k,"") for k in bd if k.endswith("_NET") and k not in {"M4_CLOCK_NET","M4_RESET_NET","M4_IRQ_NET","CONTROL_INTF_NET","CANONICAL_INTF_NET","PACKET_INTF_NET"}),
        "fir_data_width":int(xv.get("PARAM_VALUE.Data_Width","0"))==profile["backpressure"]["fir_input_width"],
        "fir_output_width":int(xv.get("PARAM_VALUE.Output_Width","0"))==profile["backpressure"]["fir_output_width"],
        "fir_tready":xv.get("PARAM_VALUE.M_DATA_Has_TREADY")=="true" and xv.get("BUSIFPARAM_VALUE.S_AXIS_DATA.HAS_TREADY")=="1",
        "fir_taps":int(xv.get("MODELPARAM_VALUE.C_NUM_TAPS","0"))==profile["algorithm_profiles"]["fir"]["fir_taps"],
        "fir_coefficients":coeffs==profile["algorithm_profiles"]["quantized_coefficients"]["coefficients_int"],
        "fir_measured_latency":int(formal.get("FORMAL_FIR_PIPELINE_LATENCY","0"))==profile["backpressure"]["fir_pipeline_latency_cycles"],
        "fir_measured_capacity":int(formal.get("FORMAL_FIR_INFLIGHT_CAPACITY","0"))==profile["backpressure"]["fir_inflight_capacity"],
        "implementation_complete":metrics.get("IMPL_STATUS")=="write_bitstream Complete!",
        "timing_pass":float(metrics.get("WNS","-1"))>=0 and float(metrics.get("WHS","-1"))>=0,
        "drc_pass":metrics.get("DRC_ERROR_COUNT")=="0",
        "cdc_pass":metrics.get("CDC_SAFE")=="1",
        "artifacts_present":all(Path(build_status[k]).exists() for k in ("bit","hdf","elf")),
    }
    observed={
        "manifest_name":"m4_integration_manifest_v1","manifest_version":1,"run_id":build_status["run_id"],
        "build_root_evidence":str(build),"planned_profile_sha256":sha(m4/"config/m4_build_profile_v1.json"),
        "bd_observation":bd,"hardware_address":bd.get("M4_ADDRESS"),"hdf_software_macro":None if not macro else macro.group(1),
        "fir":{"ip_vlnv":"xilinx.com:ip:fir_compiler:7.2 revision 12","xci_sha256":sha(xci),"xci_model_latency":int(xv.get("MODELPARAM_VALUE.C_LATENCY","0")),"measured_axis_latency":int(formal["FORMAL_FIR_PIPELINE_LATENCY"]),"measured_inflight_capacity":int(formal["FORMAL_FIR_INFLIGHT_CAPACITY"]),"data_width":int(xv["PARAM_VALUE.Data_Width"]),"output_width":int(xv["PARAM_VALUE.Output_Width"]),"coefficients_sha256":hashlib.sha256((coeff+"\n").encode()).hexdigest().upper()},
        "clock_reset":{"clock_net":bd.get("M4_CLOCK_NET"),"reset_net":bd.get("M4_RESET_NET")},
        "debug_dma_ownership_observed":{"m4_to_m3_packet_interface":bd.get("PACKET_INTF_NET"),"m3_to_m4_canonical_interface":bd.get("CANONICAL_INTF_NET"),"dma_path":"M4_PACKET_TO_M3_MUX_TO_AXI_DMA_0_S2MM","concurrent_capture_supported":False},
        "artifacts":{k:{"path":build_status[k],"sha256":sha(Path(build_status[k]))} for k in ("bit","hdf","elf")},
        "planned_observed_checks":checks,"planned_observed_match":all(checks.values()),
    }
    out=m4/"reports/m4_integration_manifest_v1.json";out.write_text(json.dumps(observed,indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    log=m4/"reports/integration_observation_command.json";log.write_text(json.dumps({"command":command,"exit_code":result.returncode,"output":result.stdout},indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    if not observed["planned_observed_match"]:
        print("M4_INTEGRATION_FAIL");print(json.dumps({k:v for k,v in checks.items() if not v},indent=2));return 1
    ed=m4/"reports/evidence";sentinel=ed/f"M4_{build_status['run_id']}_INTEGRATION_PASS.txt"
    sentinel.write_text("RUN_ID="+build_status["run_id"]+"\nPLANNED_OBSERVED_MATCH=1\nHARDWARE_HDF_SOFTWARE_ADDRESS_MATCH=1\nM4_INTEGRATION_PASS\n",encoding="utf-8",newline="\n")
    print("M4_INTEGRATION_PASS");return 0

if __name__=="__main__": raise SystemExit(main())
