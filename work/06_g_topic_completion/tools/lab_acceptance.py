#!/usr/bin/env python3
"""Traceable G-topic UART/instrument runner; never fabricates missing references."""
from __future__ import annotations
import argparse,csv,hashlib,json,re,statistics,subprocess,time
from datetime import datetime,timezone
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
CAL_FREQ=[10_000,20_000,50_000,100_000,200_000,300_000,400_000,500_000]
CAL_UPP=[50,100,150,200,250]
RESULT_RE=re.compile(r"G_RESULT capture_id=(\d+) frame_id=(\d+) config_version=(\d+) calibrated=(\d+) f1_hz=([-+0-9.]+) upp=([-+0-9.]+) urms_sample=([-+0-9.]+) urms_model=([-+0-9.]+) components=(\d+) elapsed_ms=([-+0-9.]+) status=(\S+)")

def sha(path:Path)->str:
    h=hashlib.sha256();
    with path.open('rb') as f:
        for chunk in iter(lambda:f.read(1<<20),b''):h.update(chunk)
    return h.hexdigest()

def load_config(path:Path)->dict:
    c=json.loads(path.read_text(encoding='utf-8'))
    required=['serial_port','visa_resource','connection','load_ohm','source_commit','bitstream','elf']
    missing=[k for k in required if not c.get(k)]
    if missing:raise SystemExit('LAB_CONFIG_MISSING '+','.join(missing))
    if int(c['load_ohm'])!=50:raise SystemExit('LAB_LOAD_MUST_BE_50_OHM')
    for k in ('bitstream','elf'):
        p=Path(c[k]);
        if not p.is_file():raise SystemExit(f'LAB_ARTIFACT_MISSING {k}={p}')
    head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT.parents[1],text=True).strip()
    if c['source_commit']!=head:raise SystemExit(f'LAB_SOURCE_COMMIT_MISMATCH config={c["source_commit"]} head={head}')
    return c

def discover()->None:
    try:
        import pyvisa
        rm=pyvisa.ResourceManager();print('VISA',list(rm.list_resources()))
    except Exception as e:print('VISA_UNAVAILABLE',repr(e))
    try:
        from serial.tools import list_ports
        print('SERIAL',[(p.device,p.description,p.hwid) for p in list_ports.comports()])
    except Exception as e:print('SERIAL_PYSERIAL_UNAVAILABLE',repr(e),'VISA ASRL fallback remains available')

class Rig:
    def __init__(self,c:dict,run:Path):
        import pyvisa
        self.rm=pyvisa.ResourceManager();self.gen=self.rm.open_resource(c['visa_resource']);self.gen.timeout=5000
        self.uart_is_visa=False
        try:
            import serial
            self.uart=serial.Serial(c['serial_port'],int(c.get('baud',115200)),timeout=0.1)
        except ModuleNotFoundError:
            from pyvisa.constants import Parity,StopBits
            m=re.fullmatch(r'COM(\d+)',str(c['serial_port']),re.IGNORECASE)
            resource=c.get('uart_visa_resource') or (f'ASRL{m.group(1)}::INSTR' if m else str(c['serial_port']))
            self.uart=self.rm.open_resource(resource)
            self.uart.baud_rate=int(c.get('baud',115200));self.uart.data_bits=8
            self.uart.parity=Parity.none;self.uart.stop_bits=StopBits.one;self.uart.timeout=100
            self.uart.read_termination='\n';self.uart.write_termination='';self.uart_is_visa=True
        self.run=run;self.transcript=(run/'uart.log').open('a',encoding='utf-8',buffering=1)
        self.generator_id=self.gen.query('*IDN?').strip();self.gen.write('*CLS');self.gen.write(':OUTP1:LOAD 50')
    def close(self):
        try:self.gen.write(':OUTP1 OFF')
        finally:self.transcript.close();self.uart.close();self.gen.close();self.rm.close()
    def sine(self,freq:float,upp_mv:float):
        self.gen.write(':SOUR1:FUNC SIN');self.gen.write(f':SOUR1:FREQ {freq}');self.gen.write(':SOUR1:VOLT:UNIT VPP');self.gen.write(f':SOUR1:VOLT {upp_mv/1000.0}');self.gen.write(':SOUR1:VOLT:OFFS 0');self.gen.write(':OUTP1 ON');time.sleep(0.15)
    def measure(self,timeout:float=3.0)->dict:
        if self.uart_is_visa:
            while True:
                try:self.uart.read()
                except Exception:break
            self.uart.write_raw(b'MEASURE\r\n')
        else:
            self.uart.reset_input_buffer();self.uart.write(b'MEASURE\r\n')
        deadline=time.monotonic()+timeout
        while time.monotonic()<deadline:
            if self.uart_is_visa:
                try:line=self.uart.read().strip()
                except Exception:continue
            else:line=self.uart.readline().decode('ascii','replace').strip()
            if not line:continue
            self.transcript.write(line+'\n');m=RESULT_RE.search(line)
            if m:
                keys=['capture_id','frame_id','config_version','calibrated','f1_hz','upp','urms_sample','urms_model','components','elapsed_ms','status']
                vals=list(m.groups());d=dict(zip(keys,vals))
                for k in keys[:4]+['components']:d[k]=int(d[k])
                for k in ('f1_hz','upp','urms_sample','urms_model','elapsed_ms'):d[k]=float(d[k])
                return d
        raise TimeoutError('no G_RESULT within 3 s')

def run_dir(c:dict,prefix:str)->Path:
    rid=f'{prefix}_{datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S_utc")}'
    p=ROOT/'evidence'/'lab'/rid;p.mkdir(parents=True,exist_ok=False)
    manifest={'run_id':rid,'utc':datetime.now(timezone.utc).isoformat(),'config':c,'bitstream_sha256':sha(Path(c['bitstream'])),'elf_sha256':sha(Path(c['elf']))}
    (p/'manifest.json').write_text(json.dumps(manifest,indent=2,sort_keys=True)+'\n',encoding='utf-8');return p

def calibration(c:dict)->None:
    run=run_dir(c,'g_calibration');rig=Rig(c,run);rows=[]
    try:
        (run/'instrument_id.txt').write_text(rig.generator_id+'\n',encoding='utf-8')
        for f in CAL_FREQ:
            for upp in CAL_UPP:
                rig.sine(f,upp);r=rig.measure();rows.append({'frequency_hz':f,'set_upp_mv':upp,'reference_upp_mv':'','reference_instrument':'UNMEASURED','connection':c['connection'],**r})
    finally:rig.close()
    fields=list(rows[0]);
    with (run/'calibration_raw.csv').open('w',newline='',encoding='utf-8') as fp:w=csv.DictWriter(fp,fields);w.writeheader();w.writerows(rows)
    (run/'CALIBRATION_INCOMPLETE.md').write_text('Calibration acquisition completed, but reference_upp_mv is intentionally blank. Fill it from a traceable oscilloscope reading, then review and generate the table; this run is not G_CALIBRATION_PASS.\n',encoding='utf-8')
    print('G_CALIBRATION_ACQUISITION_ONLY',run)

def response(c:dict,count:int)->None:
    if count<30:raise SystemExit('response gate requires at least 30 runs')
    run=run_dir(c,'g_response');rig=Rig(c,run);rows=[]
    try:
        rig.sine(float(c.get('response_frequency_hz',100000)),float(c.get('response_upp_mv',150)))
        for i in range(count):r=rig.measure();r['ordinal']=i+1;rows.append(r)
    finally:rig.close()
    times=[r['elapsed_ms'] for r in rows];ordered=sorted(times);summary={'count':len(times),'min_ms':min(times),'mean_ms':statistics.mean(times),'p95_ms':ordered[int(.95*(len(ordered)-1))],'max_ms':max(times),'all_lt_2000ms':max(times)<2000.0}
    (run/'response.json').write_text(json.dumps({'summary':summary,'rows':rows},indent=2,sort_keys=True)+'\n',encoding='utf-8')
    print(('G_RESPONSE_TIME_PASS' if summary['all_lt_2000ms'] else 'G_RESPONSE_TIME_FAIL'),json.dumps(summary),run)

def main()->None:
    ap=argparse.ArgumentParser();ap.add_argument('--discover',action='store_true');ap.add_argument('--config',type=Path);ap.add_argument('--calibration',action='store_true');ap.add_argument('--response',type=int);a=ap.parse_args()
    if a.discover:discover();return
    if not a.config:raise SystemExit('--config required')
    c=load_config(a.config)
    if a.calibration:calibration(c)
    elif a.response:response(c,a.response)
    else:raise SystemExit('select --calibration or --response N')
if __name__=='__main__':main()
