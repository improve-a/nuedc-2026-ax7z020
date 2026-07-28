"""Run the real generated FFT IP in XSim and measure stream latency."""
from __future__ import annotations
import datetime as dt,json,os,re,subprocess,tempfile
from pathlib import Path

def main()->int:
    repo=Path(__file__).resolve().parents[3];m57=repo/'work/05_m5_m7_combined'
    run_id='m5m7_fft_actual_'+dt.datetime.now(dt.timezone.utc).strftime('%Y%m%d_%H%M%S_utc')
    with tempfile.TemporaryDirectory(prefix=run_id+'_',dir='C:/tmp') as temp:
        env=os.environ.copy();env.update({'M5M7_REPO_ROOT':str(repo),'M5M7_FFT_SIM_ROOT':temp})
        command=['E:/vivado/Vivado/2019.1/bin/vivado.bat','-mode','batch','-nojournal','-nolog','-notrace','-source',str(m57/'tcl/run_fft_actual_sim.tcl')]
        result=subprocess.run(command,cwd=repo,env=env,text=True,encoding='utf-8',errors='replace',stdout=subprocess.PIPE,stderr=subprocess.STDOUT,check=False)
    match=re.search(r'(?m)^FFT_LATENCY_CYCLES=(\d+)$',result.stdout);latency=None if not match else int(match.group(1))
    span_match=re.search(r'(?m)^FFT_INPUT_SPAN_CYCLES=(\d+)$',result.stdout);input_span=None if not span_match else int(span_match.group(1))
    passed=result.returncode==0 and 'M5M7_FFT_ACTUAL_SIM_PASS' in result.stdout and 'M5M7_FFT_ACTUAL_SIM_TCL_PASS' in result.stdout and latency is not None and input_span==1024
    commit=subprocess.run(['git','rev-parse','HEAD'],cwd=repo,text=True,capture_output=True,check=True).stdout.strip()
    report={'run_id':run_id,'status':'M5_M7_FFT_ACTUAL_SIM_PASS' if passed else 'M5_M7_FFT_ACTUAL_SIM_FAIL','git_commit':commit,'latency_cycles_first_input_to_first_output':latency,'input_span_cycles':input_span,'continuous_input':input_span==1024,'fft_n':1024,'command':command,'exit_code':result.returncode,'console':result.stdout}
    reports=m57/'reports';evidence=m57/'evidence';reports.mkdir(parents=True,exist_ok=True);evidence.mkdir(parents=True,exist_ok=True)
    (reports/'M5_M7_FFT_ACTUAL_SIM_STATUS.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n',encoding='utf-8')
    (evidence/f'{run_id}_FFT_ACTUAL_COMMANDS.json').write_text(json.dumps(report,indent=2,sort_keys=True)+'\n',encoding='utf-8')
    if passed:(evidence/f'{run_id}_FFT_ACTUAL_PASS.txt').write_text(f'RUN_ID={run_id}\nFFT_LATENCY_CYCLES={latency}\nM5_M7_FFT_ACTUAL_SIM_PASS\n',encoding='ascii')
    print(f'RUN_ID={run_id}');print(f'FFT_LATENCY_CYCLES={latency}');print(report['status'])
    if not passed:print(result.stdout[-15000:])
    return 0 if passed else 1
if __name__=='__main__':raise SystemExit(main())
