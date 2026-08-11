#!/usr/bin/env python3
"""Compile and execute the exact PS estimator on deterministic host vectors."""
from __future__ import annotations
import re, subprocess, tempfile
from pathlib import Path
import numpy as np
from scipy.signal import lfilter
from g_measurement import FS_IN, INPUT_SAMPLES, FFT_N

ROOT=Path(__file__).resolve().parents[1]
CASES=[
    (10_000.0,[(1,120.0,0.2),(3,180.0,-0.7),(4,70.0,1.1)]),
    (10_000.0,[(1,25.0,0.2),(50,125.0,-0.7)]),
    (10_000.0,[(1,25.0,-2.4),(50,125.0,2.1)]),
    (10_000.0,[(1,25.0,1.3),(50,125.0,-2.7)]),
    (50_000.0,[(1,150.0,-0.4),(3,80.0,0.9)]),
    (100_000.0,[(1,200.0,0.8),(3,60.0,-1.2)]),
    (250_000.0,[(1,180.0,-0.3),(2,50.0,1.3)]),
    (400_000.0,[(1,160.0,0.5)]),
    (500_000.0,[(1,140.0,-0.9)]),
]

def pack24(values:np.ndarray)->np.ndarray:
    return (values.astype(np.int64)&0xffffff).astype(np.uint64)

def main()->None:
    exe=ROOT/'generated'/'host_test'/'g_measurement_host.exe';exe.parent.mkdir(parents=True,exist_ok=True)
    cmd=['gcc','-O2','-std=c99',f'-I{ROOT / "tests" / "host"}',f'-I{ROOT / "sw" / "src"}',
         str(ROOT/'tests'/'host'/'test_g_measurement.c'),str(ROOT/'sw'/'src'/'g_measurement.c'),str(ROOT/'sw'/'src'/'g_calibration.c'),'-lm','-o',str(exe)]
    subprocess.run(cmd,check=True)
    coeff=np.loadtxt(ROOT/'coeffs'/'g_r20_q17.txt',dtype=np.int64)
    worst_f=worst_amp=0.0; rows=[]
    with tempfile.TemporaryDirectory() as td:
        tdp=Path(td)
        for idx,(f1,components) in enumerate(CASES):
            n=np.arange(INPUT_SAMPLES);raw=np.zeros(INPUT_SAMPLES,dtype=np.float64)
            for h,a,p in components:raw+=a*np.sin(2*np.pi*h*f1*n/FS_IN+p)
            raw_i=np.rint(raw).astype(np.int32)
            acc=lfilter(coeff.astype(np.float64),[1.0],raw_i.astype(np.float64))
            dec=acc[19::20]
            filt=np.floor((dec+65536.0)/131072.0).astype(np.int32)[16:]
            spec=np.fft.fft(filt.astype(np.float64));mx=max(np.max(np.abs(spec.real)),np.max(np.abs(spec.imag)),1.0)
            sf=(2**22-1)/mx;real_q=np.rint(spec.real*sf).astype(np.int64);imag_q=np.rint(spec.imag*sf).astype(np.int64)
            words=pack24(real_q)|(pack24(imag_q)<<24)
            rp,fp,xp=(tdp/f'r{idx}.bin',tdp/f'f{idx}.bin',tdp/f'x{idx}.bin');raw_i.tofile(rp);filt.tofile(fp);words.tofile(xp)
            out=subprocess.run([str(exe),str(rp),str(fp),str(xp)],check=True,text=True,capture_output=True).stdout.strip()
            vals={k:float(v) for k,v in re.findall(r'(?:^|\s)(f1|upp|urms_sample|urms_model|h\d+)=([-+0-9.eE]+)',out)}
            ferr=abs(vals['f1']-f1);worst_f=max(worst_f,ferr)
            by_h={int(k[1:]):v for k,v in vals.items() if k.startswith('h')}
            amp=max(abs(by_h.get(h,float('inf'))-a) for h,a,_ in components);worst_amp=max(worst_amp,amp)
            rows.append((f1,ferr,amp,out))
    if worst_f>1000.0 or worst_amp>5.0:raise SystemExit(f'G_PS_C_CONSISTENCY_FAIL max_f={worst_f:.6f} max_amp={worst_amp:.6f} rows={rows}')
    report=ROOT/'reports'/'G_PS_C_CONSISTENCY.txt';report.write_text('\n'.join(r[3] for r in rows)+f'\nG_PS_C_CONSISTENCY_PASS cases={len(rows)} max_f_err_hz={worst_f:.6f} max_amp_err_code={worst_amp:.6f}\n',encoding='utf-8')
    print(f'G_PS_C_CONSISTENCY_PASS cases={len(rows)} max_f_err_hz={worst_f:.6f} max_amp_err_code={worst_amp:.6f}')

if __name__=='__main__':main()
