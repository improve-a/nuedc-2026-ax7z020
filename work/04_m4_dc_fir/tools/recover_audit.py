"""Read-only recovery audit for interrupted M4 tool runs."""

from __future__ import annotations

import argparse
import ctypes
import json
import os
from ctypes import wintypes
from pathlib import Path


TARGET_NAMES = {"vivado.exe", "xsim.exe", "xsct.exe", "python.exe", "hw_server.exe"}


def matching_processes() -> list[tuple[int, str, str]]:
    try:
        import psutil  # type: ignore[import-not-found]
    except ImportError:
        psutil = None

    if psutil is not None:
        matches: list[tuple[int, str, str]] = []
        for process in psutil.process_iter(["pid", "name", "cmdline"]):
            try:
                name = str(process.info.get("name") or "").lower()
                if name in TARGET_NAMES and int(process.info["pid"]) != os.getpid():
                    command = " ".join(process.info.get("cmdline") or [])
                    matches.append((int(process.info["pid"]), name, command))
            except (psutil.AccessDenied, psutil.NoSuchProcess):
                continue
        return sorted(matches)

    class ProcessEntry32W(ctypes.Structure):
        _fields_ = [
            ("dwSize", wintypes.DWORD),
            ("cntUsage", wintypes.DWORD),
            ("th32ProcessID", wintypes.DWORD),
            ("th32DefaultHeapID", ctypes.c_size_t),
            ("th32ModuleID", wintypes.DWORD),
            ("cntThreads", wintypes.DWORD),
            ("th32ParentProcessID", wintypes.DWORD),
            ("pcPriClassBase", wintypes.LONG),
            ("dwFlags", wintypes.DWORD),
            ("szExeFile", wintypes.WCHAR * 260),
        ]

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.CreateToolhelp32Snapshot.argtypes = [wintypes.DWORD, wintypes.DWORD]
    kernel32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    kernel32.Process32FirstW.argtypes = [wintypes.HANDLE, ctypes.POINTER(ProcessEntry32W)]
    kernel32.Process32FirstW.restype = wintypes.BOOL
    kernel32.Process32NextW.argtypes = [wintypes.HANDLE, ctypes.POINTER(ProcessEntry32W)]
    kernel32.Process32NextW.restype = wintypes.BOOL
    kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel32.CloseHandle.restype = wintypes.BOOL

    snapshot = kernel32.CreateToolhelp32Snapshot(0x00000002, 0)
    if snapshot == wintypes.HANDLE(-1).value:
        raise ctypes.WinError(ctypes.get_last_error())
    matches = []
    try:
        entry = ProcessEntry32W()
        entry.dwSize = ctypes.sizeof(entry)
        present = bool(kernel32.Process32FirstW(snapshot, ctypes.byref(entry)))
        while present:
            name = entry.szExeFile.lower()
            if name in TARGET_NAMES and int(entry.th32ProcessID) != os.getpid():
                matches.append((int(entry.th32ProcessID), name, "COMMAND_LINE_UNAVAILABLE"))
            present = bool(kernel32.Process32NextW(snapshot, ctypes.byref(entry)))
    finally:
        kernel32.CloseHandle(snapshot)
    return sorted(matches)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("command_log", type=Path)
    args = parser.parse_args()

    processes = matching_processes()
    print("PROCESS_AUDIT")
    if processes:
        for pid, name, command in processes:
            print(f"PID={pid} NAME={name} COMMAND={command}")
    else:
        print("NO_TARGET_PROCESSES")

    records = json.loads(args.command_log.read_text(encoding="utf-8"))
    print("COMMAND_LOG_AUDIT")
    for record in records:
        print(f"NAME={record['name']} EXIT_CODE={record['exit_code']}")
    if any(int(record["exit_code"]) != 0 for record in records):
        print("COMMAND_LOG_HAS_FAILURE")
        return 1
    print("COMMAND_LOG_ALL_ZERO_BUT_INTERRUPTED_RUN_IS_NOT_REUSABLE")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
