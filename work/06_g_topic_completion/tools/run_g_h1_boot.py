#!/usr/bin/env python3
"""Load the frozen G-topic image over JTAG and capture boot UART only.

This helper intentionally sends no UART command and contains no instrument I/O.
It never writes QSPI or Flash.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import importlib.util
import json
import os
import re
import socket
import subprocess
import threading
import time
from pathlib import Path


DMA_ERROR_MASK = 0x770
CAPTURE_FAIL_RE = re.compile(
    r"G_CAPTURE_FAIL.*?fatal=([0-9A-Fa-f]+).*?raw_sr=([0-9A-Fa-f]+) "
    r"filter_sr=([0-9A-Fa-f]+) fft_sr=([0-9A-Fa-f]+)"
)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def port_open() -> bool:
    try:
        with socket.create_connection(("127.0.0.1", 3121), timeout=0.5):
            return True
    except OSError:
        return False


def wait_port(timeout: float = 20.0) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if port_open():
            return
        time.sleep(0.2)
    raise TimeoutError("hw_server port 3121 not ready")


def load_win_serial(smoke_path: Path):
    spec = importlib.util.spec_from_file_location("g_board_smoke_serial", smoke_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot import WinSerial from {smoke_path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.WinSerial


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--artifact-root", type=Path, required=True)
    parser.add_argument("--program-tcl", type=Path, required=True)
    parser.add_argument("--serial-helper", type=Path, required=True)
    parser.add_argument("--evidence-root", type=Path, required=True)
    parser.add_argument("--expected-commit", required=True)
    parser.add_argument("--port", default="COM4")
    args = parser.parse_args()

    full = args.artifact_root.resolve()
    bit = full / "vivado_project/g_topic_completion.runs/impl_1/g_system_wrapper.bit"
    hdf = full / "hardware/g_system.hdf"
    elf = full / "sdk_workspace/g_app/Debug/g_app.elf"
    ps7 = full / "sdk_workspace/g_hw/ps7_init.tcl"
    identity = full / "software_identity.json"
    for path in (bit, hdf, elf, ps7, identity, args.program_tcl, args.serial_helper):
        if not path.is_file():
            raise SystemExit(f"G_H1_ARTIFACT_MISSING {path}")

    software_identity = json.loads(identity.read_text(encoding="utf-8-sig"))
    identity_commit = software_identity.get("source_commit") or software_identity.get("git_head")
    if identity_commit != args.expected_commit:
        raise SystemExit(
            f"G_H1_IDENTITY_MISMATCH expected={args.expected_commit} actual={identity_commit}"
        )

    run_id = "h1_boot_" + dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S_utc")
    run_dir = args.evidence_root.resolve() / run_id
    run_dir.mkdir(parents=True, exist_ok=False)

    WinSerial = load_win_serial(args.serial_helper.resolve())
    chunks: list[bytes] = []
    lock = threading.Lock()
    stop = False
    server = None
    uart = None
    xsct_result: dict[str, object] = {}
    failure = ""

    def reader() -> None:
        nonlocal stop
        while not stop:
            try:
                data = uart.read()
            except OSError:
                break
            if data:
                with lock:
                    chunks.append(data)

    def transcript() -> str:
        with lock:
            return b"".join(chunks).decode("utf-8", "replace")

    thread = None
    try:
        uart = WinSerial(args.port)
        thread = threading.Thread(target=reader, daemon=True)
        thread.start()

        if not port_open():
            server = subprocess.Popen(
                ["E:/vivado/SDK/2019.1/bin/unwrapped/win64.o/hw_server.exe", "-s", "tcp::3121"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.STDOUT,
                creationflags=0x08000000,
            )
            wait_port()

        env = os.environ.copy()
        env.update({"G_BIT": str(bit), "G_ELF": str(elf), "G_PS7_INIT": str(ps7)})
        result = subprocess.run(
            ["E:/vivado/SDK/2019.1/bin/xsct.bat", str(args.program_tcl.resolve())],
            env=env,
            text=True,
            encoding="utf-8",
            errors="replace",
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=120,
        )
        xsct_result = {
            "exit_code": result.returncode,
            "output": result.stdout,
            "operation": "VOLATILE_FPGA_AND_ELF_ONLY",
        }
        if result.returncode or "G_JTAG_VOLATILE_PROGRAM_PASS" not in result.stdout:
            raise RuntimeError("XSCT volatile programming failed")

        deadline = time.monotonic() + 90.0
        while time.monotonic() < deadline:
            if "G_READY" in transcript():
                break
            time.sleep(0.05)
        else:
            raise TimeoutError("UART token timeout: G_READY")
        time.sleep(0.5)
    except Exception as exc:  # Evidence is preserved for every failure path.
        failure = f"{type(exc).__name__}: {exc}"
    finally:
        stop = True
        if uart is not None:
            uart.close()
        if thread is not None:
            thread.join(timeout=2)
        if server is not None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait(timeout=5)

    text = transcript()
    uart_path = run_dir / "uart_boot.txt"
    xsct_path = run_dir / "xsct_program.txt"
    uart_path.write_text(text, encoding="utf-8", newline="\n")
    xsct_path.write_text(str(xsct_result.get("output", "")), encoding="utf-8", newline="\n")

    captures = CAPTURE_FAIL_RE.findall(text)
    fatal_values = [int(item[0], 16) for item in captures]
    dma_status_values = [int(value, 16) for item in captures for value in item[1:]]
    gates = {
        "xsct_volatile_program": xsct_result.get("exit_code") == 0
        and "G_JTAG_VOLATILE_PROGRAM_PASS" in str(xsct_result.get("output", "")),
        "source_identity": f"git={args.expected_commit}" in text,
        "boot": "G_BOOT" in text,
        "hdmi_digital_init": "G_HDMI_INIT_PASS mode=1280x720 buffers=2" in text,
        "ready": "G_READY" in text,
        "no_init_failure": not any(
            token in text for token in ("G_PLATFORM_INIT_FAIL", "G_KEY_INIT_FAIL", "G_HDMI_INIT_FAIL")
        ),
        "fatal_zero": all(value == 0 for value in fatal_values),
        "dma_startup_no_error_bits": all((value & DMA_ERROR_MASK) == 0 for value in dma_status_values),
        "runner_failure_empty": not failure,
    }
    manifest = {
        "run_id": run_id,
        "utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "expected_source_commit": args.expected_commit,
        "software_identity": software_identity,
        "artifacts": {
            "bit": {"path": str(bit), "sha256": sha256(bit)},
            "hdf": {"path": str(hdf), "sha256": sha256(hdf)},
            "elf": {"path": str(elf), "sha256": sha256(elf)},
            "ps7_init": {"path": str(ps7), "sha256": sha256(ps7)},
        },
        "uart": {"port": args.port, "sha256": sha256(uart_path), "commands_sent": []},
        "xsct": {key: value for key, value in xsct_result.items() if key != "output"},
        "startup_capture_fail_count": len(captures),
        "startup_fatal_values": fatal_values,
        "startup_dma_status_values": dma_status_values,
        "gates": gates,
        "failure": failure,
        "claims": {
            "volatile_jtag_only": True,
            "qspi_or_flash_written": False,
            "uart_commands_sent": False,
            "instrument_io_performed": False,
            "physical_hdmi_verified": False,
        },
    }
    manifest_path = run_dir / "manifest.json"
    manifest_path.write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n"
    )
    passed = all(gates.values())
    print(("G_H1_BOOT_AUTOMATIC_PASS" if passed else "G_H1_BOOT_AUTOMATIC_FAIL"), run_dir)
    print(json.dumps(gates, sort_keys=True))
    if failure:
        print(failure)
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
