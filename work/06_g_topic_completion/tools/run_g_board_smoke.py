#!/usr/bin/env python3
"""Volatile JTAG load and UART control-plane smoke; never writes QSPI/Flash."""
from __future__ import annotations

import ctypes
import datetime as dt
import hashlib
import json
import os
import socket
import subprocess
import threading
import time
from ctypes import wintypes
from pathlib import Path

INVALID_HANDLE_VALUE=ctypes.c_void_p(-1).value
GENERIC_READ=0x80000000;GENERIC_WRITE=0x40000000;OPEN_EXISTING=3
PURGE_RXCLEAR=0x0008;PURGE_TXCLEAR=0x0004

class DCB(ctypes.Structure):
    _fields_=[("DCBlength",wintypes.DWORD),("BaudRate",wintypes.DWORD),("flags",wintypes.DWORD),
              ("wReserved",wintypes.WORD),("XonLim",wintypes.WORD),("XoffLim",wintypes.WORD),
              ("ByteSize",ctypes.c_ubyte),("Parity",ctypes.c_ubyte),("StopBits",ctypes.c_ubyte),
              ("XonChar",ctypes.c_char),("XoffChar",ctypes.c_char),("ErrorChar",ctypes.c_char),
              ("EofChar",ctypes.c_char),("EvtChar",ctypes.c_char),("wReserved1",wintypes.WORD)]

class COMMTIMEOUTS(ctypes.Structure):
    _fields_=[("ReadIntervalTimeout",wintypes.DWORD),("ReadTotalTimeoutMultiplier",wintypes.DWORD),
              ("ReadTotalTimeoutConstant",wintypes.DWORD),("WriteTotalTimeoutMultiplier",wintypes.DWORD),
              ("WriteTotalTimeoutConstant",wintypes.DWORD)]

class WinSerial:
    def __init__(self,port:str):
        self.k=ctypes.WinDLL("kernel32",use_last_error=True);self.k.CreateFileW.restype=wintypes.HANDLE
        self.h=self.k.CreateFileW("\\\\.\\"+port,GENERIC_READ|GENERIC_WRITE,0,None,OPEN_EXISTING,0,None)
        if self.h==INVALID_HANDLE_VALUE:raise ctypes.WinError(ctypes.get_last_error())
        d=DCB();d.DCBlength=ctypes.sizeof(DCB)
        if not self.k.GetCommState(self.h,ctypes.byref(d)):raise ctypes.WinError(ctypes.get_last_error())
        d.BaudRate=115200;d.flags=1;d.ByteSize=8;d.Parity=0;d.StopBits=0
        if not self.k.SetCommState(self.h,ctypes.byref(d)):raise ctypes.WinError(ctypes.get_last_error())
        t=COMMTIMEOUTS(20,0,40,0,1000)
        if not self.k.SetCommTimeouts(self.h,ctypes.byref(t)):raise ctypes.WinError(ctypes.get_last_error())
        self.k.PurgeComm(self.h,PURGE_RXCLEAR|PURGE_TXCLEAR)
    def read(self,n:int=512)->bytes:
        b=ctypes.create_string_buffer(n);got=wintypes.DWORD()
        if not self.k.ReadFile(self.h,b,n,ctypes.byref(got),None):raise ctypes.WinError(ctypes.get_last_error())
        return b.raw[:got.value]
    def write(self,data:bytes)->None:
        sent=wintypes.DWORD()
        if not self.k.WriteFile(self.h,data,len(data),ctypes.byref(sent),None) or sent.value!=len(data):
            raise ctypes.WinError(ctypes.get_last_error())
    def close(self)->None:self.k.CloseHandle(self.h)

def sha(path:Path)->str:
    h=hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1<<20),b""):h.update(chunk)
    return h.hexdigest()

def port_open()->bool:
    try:
        with socket.create_connection(("127.0.0.1",3121),timeout=.5):return True
    except OSError:return False

def wait_port(timeout:float=20.0)->None:
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        if port_open():return
        time.sleep(.2)
    raise TimeoutError("hw_server port 3121 not ready")

def main()->int:
    repo=Path(__file__).resolve().parents[3];g=repo/"work/06_g_topic_completion"
    full=g/"generated/full";sdk=full/"sdk_workspace"
    bit=full/"vivado_project/g_topic_completion.runs/impl_1/g_system_wrapper.bit"
    elf=sdk/"g_app/Debug/g_app.elf";ps7=sdk/"g_hw/ps7_init.tcl"
    for p in (bit,elf,ps7):
        if not p.is_file():raise SystemExit(f"G_SMOKE_ARTIFACT_MISSING {p}")
    run_id="g_board_smoke_"+dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    run=g/"evidence/lab"/run_id;run.mkdir(parents=True,exist_ok=False)
    chunks:list[bytes]=[];lock=threading.Lock();stop=False;server=None;failure="";xsct={}
    uart=WinSerial(os.environ.get("G_SERIAL_PORT","COM4"))
    def reader()->None:
        nonlocal stop
        while not stop:
            try:data=uart.read()
            except OSError:break
            if data:
                with lock:chunks.append(data)
    thread=threading.Thread(target=reader,daemon=True);thread.start()
    def current()->str:
        with lock:return b"".join(chunks).decode("utf-8","replace")
    def wait_for(token:str,offset:int,timeout:float)->str:
        end=time.monotonic()+timeout
        while time.monotonic()<end:
            text=current()
            if token in text[offset:]:return text[offset:]
            time.sleep(.05)
        raise TimeoutError("UART token timeout: "+token)
    try:
        if not port_open():
            server=subprocess.Popen(["E:/vivado/SDK/2019.1/bin/unwrapped/win64.o/hw_server.exe","-s","tcp::3121"],
                                    cwd=repo,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,creationflags=0x08000000)
            wait_port()
        env=os.environ.copy();env.update({"G_BIT":str(bit),"G_ELF":str(elf),"G_PS7_INIT":str(ps7)})
        result=subprocess.run(["E:/vivado/SDK/2019.1/bin/xsct.bat",str(g/"tcl/program_g_board.tcl")],
                              cwd=repo,env=env,text=True,encoding="utf-8",errors="replace",
                              stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=120)
        xsct={"exit_code":result.returncode,"output":result.stdout,"operation":"VOLATILE_FPGA_AND_ELF_ONLY"}
        if result.returncode or "G_JTAG_VOLATILE_PROGRAM_PASS" not in result.stdout:
            raise RuntimeError("XSCT volatile programming failed")
        wait_for("G_READY",0,60)
        commands=[("STATUS","G_STATUS",10),("PAGE TIME","G_COMMAND_PASS command=PAGE_TIME",10),
                  ("PERIOD 1","G_COMMAND_PASS command=PERIOD_1",10),
                  ("PERIOD 3","G_COMMAND_PASS command=PERIOD_3",10),
                  ("PAGE SPECTRUM","G_COMMAND_PASS command=PAGE_SPECTRUM",10)]
        for command,token,timeout in commands:
            offset=len(current());uart.write((command+"\r").encode("ascii"));wait_for(token,offset,timeout)
        # A measurement is attempted and recorded, but is not a calibrated ADC
        # acceptance test because this smoke does not control or verify the input.
        offset=len(current());uart.write(b"MEASURE\r")
        try:wait_for("G_COMMAND_",offset,30)
        except TimeoutError:pass
    except Exception as exc:failure=str(exc)
    finally:
        time.sleep(.5);stop=True;uart.close();thread.join(timeout=2)
        if server is not None:
            server.terminate()
            try:server.wait(timeout=5)
            except subprocess.TimeoutExpired:server.kill();server.wait(timeout=5)
    transcript=current();uart_path=run/"uart.txt";uart_path.write_text(transcript,encoding="utf-8",newline="\n")
    gates={"xsct_volatile_program":xsct.get("exit_code")==0,
           "boot":"G_BOOT" in transcript,"hdmi_digital_init":"G_HDMI_INIT_PASS" in transcript,
           "ready":"G_READY" in transcript,"status":"G_STATUS" in transcript,
           "time_page":"G_COMMAND_PASS command=PAGE_TIME" in transcript,
           "spectrum_page":"G_COMMAND_PASS command=PAGE_SPECTRUM" in transcript,
           "period_1":"G_COMMAND_PASS command=PERIOD_1" in transcript,
           "period_3":"G_COMMAND_PASS command=PERIOD_3" in transcript,
           "no_init_failure":not any(x in transcript for x in ("G_PLATFORM_INIT_FAIL","G_KEY_INIT_FAIL","G_HDMI_INIT_FAIL")),
           "runner_failure_empty":not failure}
    manifest={"run_id":run_id,"utc":dt.datetime.now(dt.timezone.utc).isoformat(),
              "source_commit":subprocess.check_output(["git","rev-parse","HEAD"],cwd=repo,text=True).strip(),
              "bitstream":str(bit),"bitstream_sha256":sha(bit),"elf":str(elf),"elf_sha256":sha(elf),
              "uart_sha256":sha(uart_path),"xsct":xsct,"gates":gates,"failure":failure,
              "measurement_attempted":True,"measurement_command_pass":"G_COMMAND_PASS command=MEASURE" in transcript,
              "claims":{"volatile_jtag_only":True,"qspi_or_flash_written":False,
                        "physical_hdmi_verified":False,"adc_accuracy_verified":False}}
    (run/"manifest.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    passed=all(gates.values())
    print(("G_BOARD_DIGITAL_SMOKE_PASS" if passed else "G_BOARD_DIGITAL_SMOKE_FAIL"),run)
    if failure:print(failure)
    return 0 if passed else 1

if __name__=="__main__":raise SystemExit(main())
