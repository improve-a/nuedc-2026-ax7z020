"""Volatile JTAG program plus COM4 command/response board regression (never writes flash)."""
from __future__ import annotations
import ctypes, datetime as dt, hashlib, json, os, re, socket, subprocess, threading, time
from ctypes import wintypes
from pathlib import Path

INVALID_HANDLE_VALUE=ctypes.c_void_p(-1).value;GENERIC_READ=0x80000000;GENERIC_WRITE=0x40000000;OPEN_EXISTING=3
PURGE_RXCLEAR=0x0008;PURGE_TXCLEAR=0x0004
class DCB(ctypes.Structure):
    _fields_=[("DCBlength",wintypes.DWORD),("BaudRate",wintypes.DWORD),("flags",wintypes.DWORD),("wReserved",wintypes.WORD),("XonLim",wintypes.WORD),("XoffLim",wintypes.WORD),("ByteSize",ctypes.c_ubyte),("Parity",ctypes.c_ubyte),("StopBits",ctypes.c_ubyte),("XonChar",ctypes.c_char),("XoffChar",ctypes.c_char),("ErrorChar",ctypes.c_char),("EofChar",ctypes.c_char),("EvtChar",ctypes.c_char),("wReserved1",wintypes.WORD)]
class COMMTIMEOUTS(ctypes.Structure):
    _fields_=[("ReadIntervalTimeout",wintypes.DWORD),("ReadTotalTimeoutMultiplier",wintypes.DWORD),("ReadTotalTimeoutConstant",wintypes.DWORD),("WriteTotalTimeoutMultiplier",wintypes.DWORD),("WriteTotalTimeoutConstant",wintypes.DWORD)]

class WinSerial:
    def __init__(self,port: str):
        k=ctypes.WinDLL("kernel32",use_last_error=True);self.k=k
        k.CreateFileW.restype=wintypes.HANDLE
        self.h=k.CreateFileW("\\\\.\\"+port,GENERIC_READ|GENERIC_WRITE,0,None,OPEN_EXISTING,0,None)
        if self.h==INVALID_HANDLE_VALUE: raise ctypes.WinError(ctypes.get_last_error())
        d=DCB();d.DCBlength=ctypes.sizeof(DCB)
        if not k.GetCommState(self.h,ctypes.byref(d)): raise ctypes.WinError(ctypes.get_last_error())
        d.BaudRate=115200;d.flags=1;d.ByteSize=8;d.Parity=0;d.StopBits=0
        if not k.SetCommState(self.h,ctypes.byref(d)): raise ctypes.WinError(ctypes.get_last_error())
        t=COMMTIMEOUTS(20,0,40,0,1000)
        if not k.SetCommTimeouts(self.h,ctypes.byref(t)): raise ctypes.WinError(ctypes.get_last_error())
        k.PurgeComm(self.h,PURGE_RXCLEAR|PURGE_TXCLEAR)
    def read(self,n=512)->bytes:
        b=ctypes.create_string_buffer(n);got=wintypes.DWORD()
        if not self.k.ReadFile(self.h,b,n,ctypes.byref(got),None): raise ctypes.WinError(ctypes.get_last_error())
        return b.raw[:got.value]
    def write(self,data: bytes):
        sent=wintypes.DWORD()
        if not self.k.WriteFile(self.h,data,len(data),ctypes.byref(sent),None) or sent.value!=len(data): raise ctypes.WinError(ctypes.get_last_error())
    def close(self): self.k.CloseHandle(self.h)

def wait_port(timeout=20.0):
    end=time.time()+timeout
    while time.time()<end:
        try:
            with socket.create_connection(("127.0.0.1",3121),timeout=.5): return
        except OSError: time.sleep(.2)
    raise TimeoutError("hw_server port 3121 not ready")

def sha(path: Path)->str:return hashlib.sha256(path.read_bytes()).hexdigest().upper()

def main()->int:
    repo=Path(__file__).resolve().parents[3];m4=repo/"work/04_m4_dc_fir"
    status=json.loads((m4/"reports/M4_INTEGRATION_BUILD_STATUS.json").read_text(encoding="utf-8"));build=Path(status["build_root"])
    bit=Path(status["bit"]);elf=Path(status["elf"]);sdk=elf.parents[2];ps7=sdk/"m3_hw/ps7_init.tcl"
    run_id="m4_board_"+dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    uart=WinSerial("COM4");chunks=[];lock=threading.Lock();stop=False
    def reader():
        nonlocal stop
        while not stop:
            try:
                data=uart.read()
                if data:
                    with lock: chunks.append(data)
            except OSError: break
    thread=threading.Thread(target=reader,daemon=True);thread.start();server=None;xsct_record={}
    def text_now()->str:
        with lock:return b"".join(chunks).decode("utf-8","replace")
    def wait_for(token: str,offset: int,timeout: float)->str:
        end=time.time()+timeout
        while time.time()<end:
            current=text_now()
            if token in current[offset:]:return current[offset:]
            time.sleep(.05)
        raise TimeoutError("UART token timeout: "+token)
    try:
        server=subprocess.Popen(["E:/vivado/SDK/2019.1/bin/unwrapped/win64.o/hw_server.exe","-s","tcp::3121"],cwd=repo,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,creationflags=0x08000000)
        wait_port();env=os.environ.copy();env.update({"M4_BIT":str(bit),"M4_ELF":str(elf),"M4_PS7_INIT":str(ps7)})
        xr=subprocess.run(["E:/vivado/SDK/2019.1/bin/xsct.bat",str(m4/"tcl/program_m4_board.tcl")],cwd=repo,env=env,text=True,encoding="utf-8",errors="replace",stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=120)
        xsct_record={"command":"VOLATILE_FPGA_PLUS_DOW_ELF","exit_code":xr.returncode,"output":xr.stdout}
        if xr.returncode or "M4_JTAG_VOLATILE_PROGRAM_PASS" not in xr.stdout: raise RuntimeError("XSCT programming failed")
        wait_for("M3> ",0,30)
        commands=[
            ("STATUS",20),("M4_BOARD_DIGITAL",120),
            ("SELFTEST_COUNTER",90),("SELFTEST_FIXED",90),("SELFTEST_PRBS",90),
            ("RECOVERY",180),("STRESS",600),
            ("DAC_TWO_LEVEL_1",20),("DAC_STOP",20),
            ("DAC_SINE_SAFE",20),("DAC_STOP",20),
            ("DAC_RAMP_SAFE",20),("DAC_STOP",20),
            ("LOOPBACK_CAPTURE 4096",90),("STATUS",20),
            ("DAC_FORCE_MID",20),("STATUS",20),
        ]
        for command,timeout in commands:
            offset=len(text_now());uart.write((command+"\r").encode("ascii"));segment=wait_for("M3> ",offset,timeout)
            if "_COMMAND_FAIL" in segment or "M3_COMMAND_FAIL" in segment: raise RuntimeError("board command failed: "+command)
    except Exception as exc:
        failure=str(exc)
        try: uart.write(b"DAC_FORCE_MID\r")
        except Exception: pass
    else: failure=""
    finally:
        time.sleep(.5);stop=True;uart.close();thread.join(timeout=2)
        if server is not None:
            server.terminate()
            try: server.wait(timeout=5)
            except subprocess.TimeoutExpired: server.kill();server.wait(timeout=5)
    transcript=text_now();ed=m4/"reports/evidence";ed.mkdir(parents=True,exist_ok=True)
    uart_path=ed/f"M4_{run_id}_UART.txt";uart_path.write_text(transcript,encoding="utf-8",newline="\n")
    digital_lines=re.findall(r"M4_CAPTURE_PASS mode=(\S+) source=(\d+) samples=(\d+) in=(\d+) out=(\d+) stalls=(\d+) max_stall=(\d+) sat_pos=(\d+) sat_neg=(\d+) errors=([0-9a-fA-F]+)",transcript)
    final_m3=re.findall(r"M3_STATUS .*?fatal=([0-9a-fA-F]+)",transcript)
    final_m4=re.findall(r"M4_STATUS .*?errors=([0-9a-fA-F]+).*?in=(\d+) out=(\d+).*?stalls=(\d+).*?debug_drop=(\d+)",transcript)
    final_dac=re.findall(r"DAC_STATUS=.*?DAC_ACTIVE_CODE=([0-9a-fA-F]+).*?DAC_ERROR_STATUS=([0-9a-fA-F]+)",transcript)
    modes={x[0] for x in digital_lines};realtime_ok=len(digital_lines)>=4 and all(int(x[3])==int(x[4])==int(x[2]) and int(x[5])==0 and int(x[9],16)==0 for x in digital_lines[:4])
    gates={
        "xsct_volatile_program":xsct_record.get("exit_code")==0,
        "boot":"M3_PLATFORM_INIT_PASS" in transcript,
        "digital_modes":modes.issuperset({"RAW","DC_ONLY","FIR_ONLY","DC_FIR"}) and "M4_BOARD_DIGITAL_PASS" in transcript,
        "realtime_no_violation":realtime_ok,
        "counter":"M3_SELFTEST_COUNTER_PASS" in transcript,
        "fixed":"M3_SELFTEST_FIXED_PASS" in transcript,
        "prbs":"M3_SELFTEST_PRBS_PASS" in transcript,
        "recovery":"M3_RECOVERY_PASS" in transcript,
        "stress":"M3_INTERNAL_STRESS_PASS captures=116" in transcript,
        "dac_two_level":"M3_COMMAND_PASS command=DAC_TWO_LEVEL_1" in transcript,
        "dac_sine":"M3_COMMAND_PASS command=DAC_SINE_SAFE" in transcript,
        "dac_ramp":"M3_COMMAND_PASS command=DAC_RAMP_SAFE" in transcript,
        "dac_stop":transcript.count("M3_COMMAND_PASS command=DAC_STOP")>=3,
        "analog_loopback":"M3_COMMAND_PASS command=LOOPBACK_CAPTURE" in transcript,
        "final_fatal_zero":bool(final_m3) and int(final_m3[-1],16)==0,
        "final_m4_error_zero":bool(final_m4) and int(final_m4[-1][0],16)==0,
        "final_dac_safe":bool(final_dac) and int(final_dac[-1][0],16)==0x2000 and int(final_dac[-1][1],16)==0,
        "failure_empty":not failure,
    }
    summary={"run_id":run_id,"status":"M4_BOARD_FUNCTION_PASS" if all(gates.values()) else "M4_BOARD_FUNCTION_FAIL","gates":gates,"failure":failure,"bit_sha256":sha(bit),"elf_sha256":sha(elf),"uart_sha256":sha(uart_path),"digital_capture_rows":digital_lines,"xsct":xsct_record,"safety":{"qspi_flash_written":False,"volatile_jtag_only":True}}
    (m4/"reports/M4_BOARD_STATUS.json").write_text(json.dumps(summary,indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    if not all(gates.values()):print("M4_BOARD_FUNCTION_FAIL");print(json.dumps({k:v for k,v in gates.items() if not v},indent=2));print(failure);return 1
    (ed/f"M4_{run_id}_BOARD_FUNCTION_PASS.txt").write_text(f"RUN_ID={run_id}\nBIT_SHA256={sha(bit)}\nELF_SHA256={sha(elf)}\nUART_SHA256={sha(uart_path)}\nDIGITAL_MODES=RAW,DC_ONLY,FIR_ONLY,DC_FIR\nM3_STRESS_CAPTURES=116\nM3_DAC_MODES=TWO_LEVEL,SINE_LUT,RAMP\nINPUT_STALL_CYCLES=0\nREALTIME_VIOLATION_STICKY=0\nFINAL_FATAL=0\nFINAL_DAC_ERROR=0\nFINAL_DAC_CODE=0x2000\nNO_QSPI_FLASH_WRITE=1\nM4_BOARD_FUNCTION_PASS\n",encoding="utf-8",newline="\n")
    print("M4_BOARD_FUNCTION_PASS");print("RUN_ID="+run_id);return 0

if __name__=="__main__":raise SystemExit(main())
