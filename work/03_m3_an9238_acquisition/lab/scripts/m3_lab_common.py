#!/usr/bin/env python3
"""Shared safety, VISA, UART and evidence helpers for M3-LAB."""

from __future__ import annotations

import hashlib
import json
import math
import os
import re
import subprocess
import time
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pyvisa
from pyvisa import constants
from pyvisa.errors import VisaIOError


M3_EVIDENCE_SHA = "036f896e0ddc9231d8d84299cae80edc4e972e6a"
M3_ARTIFACT_SHA = "87df871fc972f174f4e4065060ecc0bb4677c124"
M3_BUILD_RUN_ID = "m3_final_20260728_1138_87df871"
M3_SOURCE_MANIFEST = "D0F1B087B2FAFFFAB9F69816200FEB971034E8E0322D54D2142DDB8EC17C3FB3"
FS_HZ = 50_000_000.0
CAPTURE_SAMPLES = 8192


@dataclass(frozen=True)
class Artifact:
    label: str
    path: Path
    sha256: str


class LabError(RuntimeError):
    pass


class HardBlock(LabError):
    pass


class ArtifactIdentityBlock(LabError):
    pass


class AmplitudeRangeInsufficient(LabError):
    pass


def timestamp() -> str:
    return datetime.now(timezone.utc).astimezone().isoformat(timespec="milliseconds")


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest().upper()


def write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(value, indent=2, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")
    temporary.replace(path)


class EventLog:
    def __init__(self, path: Path):
        self.path = path
        path.parent.mkdir(parents=True, exist_ok=True)

    def emit(self, event: str, **fields: Any) -> None:
        record = {"timestamp": timestamp(), "event": event, **fields}
        line = json.dumps(record, sort_keys=True, ensure_ascii=False)
        with self.path.open("a", encoding="utf-8", newline="\n") as handle:
            handle.write(line + "\n")
        print(line, flush=True)


def verify_artifacts(artifact_root: Path) -> list[Artifact]:
    artifacts = [
        Artifact(
            "BIT",
            artifact_root / "work/03_m3_an9238_acquisition/generated/full/vivado_project/m3_an9238_acquisition.runs/impl_1/m3_system_wrapper.bit",
            "E7A8295A3B2C334630257C9A56DB40864A7E32DBE513226CB6D33C4077DA2A24",
        ),
        Artifact(
            "HDF",
            artifact_root / "work/03_m3_an9238_acquisition/generated/full/hardware/m3_system.hdf",
            "0A6972FB7EBCACA9D51C67E5A74E7073CD05FDC5C2F8578A916387F8BFA34404",
        ),
        Artifact(
            "ELF",
            artifact_root / "work/03_m3_an9238_acquisition/generated/sdk/m3_final_20260728_1138_87df871/m3_app/Debug/m3_app.elf",
            "A3D0F14CEFD5B8C5F9C71B947C2F7824569B88A7E8724D1DD8553FA2158E23E0",
        ),
    ]
    for artifact in artifacts:
        if not artifact.path.is_file():
            raise ArtifactIdentityBlock(f"missing {artifact.label}: {artifact.path}")
        actual = sha256_file(artifact.path)
        if actual != artifact.sha256:
            raise ArtifactIdentityBlock(f"{artifact.label} SHA-256 mismatch: {actual}")
    return artifacts


def query_text(resource: Any, command: str) -> str:
    return str(resource.query(command)).strip()


def query_float(resource: Any, command: str) -> float:
    value = float(query_text(resource, command))
    return math.nan if abs(value) > 1e30 else value


def drain_scpi_errors(resource: Any, limit: int = 16) -> list[str]:
    responses: list[str] = []
    for _ in range(limit):
        try:
            response = query_text(resource, ":SYST:ERR?")
        except Exception as exc:  # Some DS1000E firmware does not expose an error queue.
            responses.append(f"UNSUPPORTED_OR_TIMEOUT:{type(exc).__name__}:{exc}")
            break
        responses.append(response)
        if re.match(r"^\s*[+]?0(?:\D|$)", response):
            break
    return responses


def discover_visa(resource_manager: pyvisa.ResourceManager, log: EventLog) -> tuple[dict[str, Any], str, str, str]:
    resources = list(resource_manager.list_resources())
    manifest: dict[str, Any] = {"backend": str(resource_manager.visalib), "resources": []}
    generator_resource = ""
    scope_resource = ""
    uart_resource = ""
    for name in resources:
        entry: dict[str, Any] = {"resource": name, "interface": name.split("::", 1)[0]}
        if name.upper().startswith("ASRL"):
            entry["role"] = "UART_CANDIDATE"
            uart_resource = name if name.upper().startswith("ASRL4::") else uart_resource
            manifest["resources"].append(entry)
            continue
        try:
            device = resource_manager.open_resource(name)
            device.timeout = 5000
            # Discovery performs one IDN query and then closes the session.
            # The DG4162 operational session below separately uses USBTMC EOM
            # to avoid leaving an extra LF terminator between queries.
            device.read_termination = "\n"
            device.write_termination = "\n"
            identity = query_text(device, "*IDN?")
            entry.update(
                {
                    "idn": identity,
                    "discovery_timeout_ms": device.timeout,
                    "discovery_read_termination": "LF",
                    "discovery_write_termination": "LF",
                }
            )
            if "DG4162" in identity:
                generator_resource = name
                entry.update(
                    {
                        "role": "DG4162",
                        "timeout_ms": 5000,
                        "read_termination": "USBTMC_EOM",
                        "write_termination": "LF",
                    }
                )
            elif "DS1102E" in identity:
                scope_resource = name
                entry.update(
                    {
                        "role": "DS1102E",
                        "timeout_ms": 10000,
                        "read_termination": "LF",
                        "write_termination": "LF",
                    }
                )
            else:
                entry["role"] = "UNUSED_INSTRUMENT"
            device.close()
        except Exception as exc:
            entry["error"] = f"{type(exc).__name__}:{exc}"
        manifest["resources"].append(entry)
    if not generator_resource or not scope_resource or not uart_resource:
        raise HardBlock(
            f"required VISA resources missing: DG={generator_resource!r} DS={scope_resource!r} UART={uart_resource!r}"
        )
    log.emit("visa_discovery_pass", generator=generator_resource, scope=scope_resource, uart=uart_resource)
    return manifest, generator_resource, scope_resource, uart_resource


class DG4162:
    def __init__(self, resource_manager: pyvisa.ResourceManager, resource_name: str, log: EventLog):
        self.resource_name = resource_name
        self.log = log
        self.session = resource_manager.open_resource(resource_name)
        self.session.timeout = 5000
        # DG4162 USBTMC responses are delimited by USB EOM.  Forcing LF leaves
        # a second terminator unread after OUTP?, so the next query can return
        # empty and a retry raises -410 Query INTERRUPTED on this firmware.
        self.session.read_termination = None
        self.session.write_termination = "\n"
        self.session.query_delay = 0.05
        self.identity = query_text(self.session, "*IDN?")

    def write(self, command: str) -> None:
        self.session.write(command)
        time.sleep(0.03)
        self.log.emit("dg4162_write", command=command)

    def query(self, command: str) -> str:
        result = query_text(self.session, command)
        if not result:
            time.sleep(0.05)
            result = query_text(self.session, command)
        self.log.emit("dg4162_query", command=command, response=result)
        return result

    def safe_off(self) -> None:
        self.write(":OUTP1 OFF")
        self.write(":SOUR1:VOLT:OFFS 0")
        state = self.query(":OUTP1?")
        offset = float(self.query(":SOUR1:VOLT:OFFS?"))
        if state.strip().upper() not in {"0", "OFF"} or abs(offset) > 1e-9:
            raise HardBlock(f"DG4162 safe-off verification failed: output={state} offset={offset}")

    def initialize(self) -> None:
        self.safe_off()
        self.write(":SOUR1:FUNC SIN")
        self.write(":SOUR1:VOLT:OFFS 0")
        self.write(":SOUR1:PHAS 0")
        self.write(":OUTP1:LOAD INF")
        self.safe_off()

    def configure_sine(self, frequency_hz: float, amplitude_vpp: float) -> dict[str, Any]:
        if amplitude_vpp <= 0.0 or amplitude_vpp > 0.2000001:
            raise HardBlock(f"DG4162 requested amplitude outside M3-LAB cap: {amplitude_vpp}")
        self.safe_off()
        self.write(":SOUR1:FUNC SIN")
        self.write(f":SOUR1:FREQ {frequency_hz:.12g}")
        self.write(f":SOUR1:VOLT {amplitude_vpp:.12g}")
        self.write(":SOUR1:VOLT:OFFS 0")
        self.write(":SOUR1:PHAS 0")
        self.write(":OUTP1:LOAD INF")
        errors = drain_scpi_errors(self.session)
        if not errors or not re.match(r"^\s*[+]?0(?:\D|$)", errors[-1]):
            raise HardBlock(f"DG4162 SCPI error before output: {errors}")
        return self.settings(errors)

    def output_on(self) -> None:
        self.write(":OUTP1 ON")
        state = self.query(":OUTP1?")
        if state.strip().upper() not in {"1", "ON"}:
            raise HardBlock(f"DG4162 failed to enable output: {state}")

    def settings(self, errors: list[str] | None = None) -> dict[str, Any]:
        return {
            "resource": self.resource_name,
            "idn": self.identity,
            "waveform": self.query(":SOUR1:FUNC?"),
            "frequency_hz": float(self.query(":SOUR1:FREQ?")),
            "amplitude_vpp": float(self.query(":SOUR1:VOLT?")),
            "offset_v": float(self.query(":SOUR1:VOLT:OFFS?")),
            "load": self.query(":OUTP1:LOAD?"),
            "phase_deg": float(self.query(":SOUR1:PHAS?")),
            "output": self.query(":OUTP1?"),
            "scpi_errors": errors if errors is not None else drain_scpi_errors(self.session),
            "timestamp": timestamp(),
        }

    def close(self) -> None:
        self.session.close()


class DS1102E:
    VERTICAL_SCALES = (0.002, 0.005, 0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0)

    def __init__(self, resource_manager: pyvisa.ResourceManager, resource_name: str, log: EventLog):
        self.resource_name = resource_name
        self.log = log
        self.session = resource_manager.open_resource(resource_name)
        self.session.timeout = 10000
        self.session.read_termination = "\n"
        self.session.write_termination = "\n"
        self.session.query_delay = 0.03
        self.identity = query_text(self.session, "*IDN?")

    def write(self, command: str) -> None:
        self.session.write(command)
        time.sleep(0.05)
        self.log.emit("ds1102e_write", command=command)

    def query(self, command: str) -> str:
        result = query_text(self.session, command)
        self.log.emit("ds1102e_query", command=command, response=result)
        return result

    def configure(
        self,
        time_scale_s: float,
        vertical_scale_v: float,
        trigger_level_v: float = 0.0,
        coupling: str = "DC",
        bandwidth_limit: bool = False,
    ) -> None:
        scale = min(self.VERTICAL_SCALES, key=lambda item: abs(math.log(item / vertical_scale_v)))
        commands = (
            ":CHAN1:DISP ON",
            f":CHAN1:COUP {coupling}",
            f":CHAN1:BWL {'ON' if bandwidth_limit else 'OFF'}",
            ":CHAN1:PROB 1",
            f":CHAN1:SCAL {scale:.12f}",
            ":CHAN1:OFFS 0",
            ":TIM:MODE MAIN",
            f":TIM:SCAL {time_scale_s:.12f}",
            ":TRIG:MODE EDGE",
            ":TRIG:EDGE:SOUR CHAN1",
            ":TRIG:EDGE:SLOP POS",
            f":TRIG:EDGE:LEV {trigger_level_v:.12f}",
            ":TRIG:EDGE:SWE AUTO",
            ":ACQ:TYPE NORM",
            ":ACQ:MODE RTIM",
            ":WAV:POIN:MODE NORM",
            ":RUN",
        )
        for command in commands:
            self.write(command)
        actual_time_scale = float(self.query(":TIM:SCAL?"))
        actual_vertical_scale = float(self.query(":CHAN1:SCAL?"))
        if abs(actual_time_scale - time_scale_s) > max(1e-15, 1e-6 * time_scale_s):
            raise HardBlock(f"DS1102E rejected time scale {time_scale_s}: actual {actual_time_scale}")
        if abs(actual_vertical_scale - scale) > max(1e-15, 1e-6 * scale):
            raise HardBlock(f"DS1102E rejected vertical scale {scale}: actual {actual_vertical_scale}")

    def settings(self) -> dict[str, Any]:
        queries = {
            "ch1_display": ":CHAN1:DISP?",
            "ch1_coupling": ":CHAN1:COUP?",
            "ch1_bandwidth_limit": ":CHAN1:BWL?",
            "ch1_probe": ":CHAN1:PROB?",
            "ch1_scale_v_per_div": ":CHAN1:SCAL?",
            "ch1_offset_v": ":CHAN1:OFFS?",
            "time_scale_s_per_div": ":TIM:SCAL?",
            "trigger_source": ":TRIG:EDGE:SOUR?",
            "trigger_mode": ":TRIG:MODE?",
            "trigger_sweep": ":TRIG:EDGE:SWE?",
            "sample_rate_hz": ":ACQ:SAMP? CHAN1",
            "acquisition_type": ":ACQ:TYPE?",
            "average_count": ":ACQ:AVER?",
            "memory_depth": ":CHAN1:MEMD?",
            "waveform_points_mode": ":WAV:POIN:MODE?",
        }
        values: dict[str, Any] = {"resource": self.resource_name, "idn": self.identity, "timestamp": timestamp()}
        for key, command in queries.items():
            try:
                values[key] = self.query(command)
            except Exception as exc:
                values[key] = f"UNSUPPORTED_OR_TIMEOUT:{type(exc).__name__}:{exc}"
                try:
                    self.session.clear()
                except Exception:
                    pass
        values["scpi_errors"] = ["UNSUPPORTED_BY_DS1000E_COMMAND_SET"]
        return values

    def measurements(self) -> dict[str, float]:
        commands = {
            "frequency_hz": ":MEASure:FREQuency? CHANnel1",
            "vpp_v": ":MEASure:VPP? CHANnel1",
            "mean_v": ":MEASure:VAVerage? CHANnel1",
            "maximum_v": ":MEASure:VMAX? CHANnel1",
            "minimum_v": ":MEASure:VMIN? CHANnel1",
            "period_s": ":MEASure:PERiod? CHANnel1",
        }
        result: dict[str, float] = {}
        for key, command in commands.items():
            try:
                result[key] = query_float(self.session, command)
            except Exception:
                result[key] = math.nan
        result["timestamp"] = timestamp()  # type: ignore[assignment]
        self.log.emit("ds1102e_measurements", **result)
        return result

    def one_controlled_autorange(self, measured_vpp: float) -> float:
        if not math.isfinite(measured_vpp) or measured_vpp <= 0.0:
            return float(self.query(":CHAN1:SCAL?"))
        target = max(0.002, measured_vpp / 5.0)
        scale = next((item for item in self.VERTICAL_SCALES if item >= target), self.VERTICAL_SCALES[-1])
        self.write(f":CHAN1:SCAL {scale:.12f}")
        return scale

    def set_trigger_level(self, level_v: float) -> None:
        self.write(f":TRIG:EDGE:LEV {level_v:.12f}")

    def set_averaging(self, count: int | None) -> None:
        if count is None:
            self.write(":ACQ:TYPE NORM")
            return
        self.write(":ACQ:TYPE AVER")
        self.write(f":ACQ:AVER {count}")

    @staticmethod
    def _strip_binary_block(raw: bytes) -> bytes:
        if raw.startswith(b"#") and len(raw) >= 2 and raw[1:2].isdigit():
            digits = int(raw[1:2])
            if len(raw) >= 2 + digits:
                count = int(raw[2 : 2 + digits] or b"0")
                return raw[2 + digits : 2 + digits + count]
        return raw.rstrip(b"\r\n")

    def acquire_waveform(
        self,
        raw_path: Path,
        csv_path: Path,
        plot_path: Path,
        measurements: dict[str, float],
        expected_frequency_hz: float | None = None,
    ) -> dict[str, Any]:
        self.write(":WAV:POIN:MODE NORM")
        self.session.write(":WAV:DATA? CHAN1")
        raw_response = self.session.read_raw()
        raw_path.parent.mkdir(parents=True, exist_ok=True)
        raw_path.write_bytes(raw_response)
        payload = self._strip_binary_block(raw_response)
        if len(payload) < 100:
            raise HardBlock(f"DS1102E returned too few waveform points: {len(payload)}")
        codes = np.frombuffer(payload, dtype=np.uint8).astype(np.float64)
        time_scale = float(self.query(":TIM:SCAL?"))
        vertical_scale = float(self.query(":CHAN1:SCAL?"))
        time_axis = np.linspace(-6.0 * time_scale, 6.0 * time_scale, len(codes), endpoint=False)
        vpp = float(measurements.get("vpp_v", math.nan))
        mean = float(measurements.get("mean_v", 0.0))
        code_span = float(np.ptp(codes))
        if math.isfinite(vpp) and vpp > 0.0 and code_span > 0.0:
            voltage = mean - (codes - float(np.mean(codes))) * (vpp / code_span)
            calibration = "scope_measurement_affine_projection"
        else:
            voltage = mean - (codes - float(np.mean(codes))) * (vertical_scale / 25.0)
            calibration = "DS1000E_screen_scale_projection"
        csv_path.parent.mkdir(parents=True, exist_ok=True)
        np.savetxt(csv_path, np.column_stack((time_axis, voltage, codes)), delimiter=",", header="time_s,voltage_v,raw_screen_code", comments="")
        figure, axis = plt.subplots(figsize=(10, 4.8))
        axis.plot(time_axis, voltage, linewidth=1.0)
        axis.set_xlabel("Time (s)")
        axis.set_ylabel("Voltage (V)")
        axis.grid(True, alpha=0.3)
        axis.set_title("DS1102E CH1")
        figure.tight_layout()
        plot_path.parent.mkdir(parents=True, exist_ok=True)
        figure.savefig(plot_path, dpi=160)
        plt.close(figure)
        estimated = estimate_scope_frequency(codes, time_axis)
        spectral_ratio = math.nan
        frequency_method = "rising_zero_crossing"
        if expected_frequency_hz is not None:
            signal = codes - float(np.mean(codes))
            window = np.hanning(len(signal))
            spectrum = np.abs(np.fft.rfft(signal * window))
            frequencies = np.fft.rfftfreq(len(signal), float(np.median(np.diff(time_axis))))
            candidates = np.flatnonzero(
                (frequencies >= 0.5 * expected_frequency_hz)
                & (frequencies <= 1.5 * expected_frequency_hz)
            )
            if len(candidates) >= 3:
                peak = int(candidates[int(np.argmax(spectrum[candidates]))])
                estimated = float(frequencies[peak])
                if 0 < peak < len(spectrum) - 1:
                    local = np.log(np.maximum(spectrum[peak - 1 : peak + 2], 1e-30))
                    denominator = float(local[0] - 2.0 * local[1] + local[2])
                    delta = 0.0 if denominator == 0.0 else 0.5 * float(local[0] - local[2]) / denominator
                    estimated = float((peak + max(-0.5, min(0.5, delta))) * frequencies[1])
                spectral_ratio = float(spectrum[peak] / max(float(np.median(spectrum[candidates])), 1e-30))
                frequency_method = "hann_rfft_local_peak_parabolic"
        return {
            "points": int(len(codes)),
            "raw_code_minimum": int(np.min(codes)),
            "raw_code_maximum": int(np.max(codes)),
            "time_scale_s_per_div": time_scale,
            "vertical_scale_v_per_div": vertical_scale,
            "frequency_from_screen_waveform_hz": estimated,
            "frequency_from_screen_waveform_method": frequency_method,
            "frequency_spectral_peak_to_median": spectral_ratio,
            "voltage_axis_calibration": calibration,
            "raw_response_sha256": sha256_file(raw_path),
            "csv_sha256": sha256_file(csv_path),
            "plot_sha256": sha256_file(plot_path),
        }

    def close(self) -> None:
        self.session.close()


def estimate_scope_frequency(codes: np.ndarray, time_axis: np.ndarray) -> float:
    signal = -(codes.astype(np.float64) - float(np.mean(codes)))
    indices = np.flatnonzero((signal[:-1] <= 0.0) & (signal[1:] > 0.0))
    crossings: list[float] = []
    for index in indices:
        left = float(signal[index])
        right = float(signal[index + 1])
        fraction = 0.0 if right == left else -left / (right - left)
        crossings.append(float(time_axis[index] + fraction * (time_axis[index + 1] - time_axis[index])))
    if len(crossings) < 3:
        return math.nan
    return float(1.0 / np.median(np.diff(np.asarray(crossings))))


class M3Uart:
    FAILURE_MARKERS = ("M3_COMMAND_FAIL", "M3_CAPTURE_FAIL", "DAC_FORCE_MID_FAIL", "M3_STATUS_FAIL")

    def __init__(self, resource_manager: pyvisa.ResourceManager, resource_name: str, transcript: Path, log: EventLog):
        self.resource_name = resource_name
        self.transcript = transcript
        self.log = log
        transcript.parent.mkdir(parents=True, exist_ok=True)
        self.session = resource_manager.open_resource(resource_name)
        self.session.timeout = 200
        self.session.baud_rate = 115200
        self.session.data_bits = 8
        self.session.stop_bits = constants.StopBits.one
        self.session.parity = constants.Parity.none
        self.session.flow_control = constants.ControlFlow.none
        self.session.read_termination = None
        self.session.write_termination = None
        self.discard_input()

    def discard_input(self) -> None:
        try:
            available = int(self.session.bytes_in_buffer)
            if available:
                self.session.read_bytes(available, break_on_termchar=False)
        except Exception:
            pass

    def _append(self, data: bytes) -> None:
        with self.transcript.open("ab") as handle:
            handle.write(data)

    def read_until(self, token: bytes = b"M3> ", timeout_s: float = 30.0) -> bytes:
        deadline = time.monotonic() + timeout_s
        data = bytearray()
        while time.monotonic() < deadline:
            try:
                available = int(self.session.bytes_in_buffer)
                if available > 0:
                    chunk = bytes(self.session.read_bytes(available, break_on_termchar=False))
                    data.extend(chunk)
                    self._append(chunk)
                    if token in data:
                        return bytes(data)
                else:
                    time.sleep(0.01)
            except VisaIOError:
                time.sleep(0.01)
        raise HardBlock(f"UART timeout waiting for {token!r}")

    def command(self, command: str, timeout_s: float = 40.0, allow_failure: bool = False) -> str:
        marker = f"\r\nHOST_COMMAND={command}\r\n".encode("ascii")
        self._append(marker)
        self.session.write_raw((command + "\r\n").encode("ascii"))
        response = self.read_until(timeout_s=timeout_s).decode("ascii", errors="replace")
        self.log.emit("uart_command", command=command, response_length=len(response))
        if not allow_failure and any(item in response for item in self.FAILURE_MARKERS):
            raise HardBlock(f"M3 UART command failed: {command}")
        return response

    def emergency_force_mid(self) -> str:
        try:
            return self.command("DAC_FORCE_MID", timeout_s=5.0)
        except Exception as exc:
            self.log.emit("emergency_force_mid_failed", error=f"{type(exc).__name__}:{exc}")
            return ""

    def close(self) -> None:
        self.session.close()


def assert_safe_mid(text: str, context: str) -> dict[str, int]:
    fatal_match = re.search(r"fatal=([0-9A-Fa-f]{8})", text)
    status_match = re.search(
        r"DAC_STATUS=([0-9A-Fa-f]{8}).*?DAC_MODE=(\d+).*?DAC_ACTIVE_CODE=([0-9A-Fa-f]{4}).*?DAC_ERROR_STATUS=([0-9A-Fa-f]{8})",
        text,
        re.DOTALL,
    )
    if not status_match:
        raise HardBlock(f"{context}: unparseable DAC status")
    fatal = int(fatal_match.group(1), 16) if fatal_match else 0
    dac_status = int(status_match.group(1), 16)
    active_code = int(status_match.group(3), 16)
    dac_error = int(status_match.group(4), 16)
    if fatal != 0 or dac_error != 0 or active_code != 0x2000 or (dac_status & 0x3) != 0x3:
        raise HardBlock(
            f"{context}: unsafe status fatal=0x{fatal:X} dac_error=0x{dac_error:X} code=0x{active_code:04X} status=0x{dac_status:X}"
        )
    return {"fatal": fatal, "dac_status": dac_status, "active_code": active_code, "dac_error": dac_error}


def assert_active_dac(text: str, expected_mode: int, context: str) -> dict[str, int]:
    fatal_match = re.search(r"fatal=([0-9A-Fa-f]{8})", text)
    match = re.search(
        r"DAC_STATUS=([0-9A-Fa-f]{8}).*?DAC_MODE=(\d+).*?DAC_ACTIVE_CODE=([0-9A-Fa-f]{4}).*?DAC_ERROR_STATUS=([0-9A-Fa-f]{8})",
        text,
        re.DOTALL,
    )
    if not match:
        raise HardBlock(f"{context}: unparseable active DAC status")
    values = {
        "dac_status": int(match.group(1), 16),
        "mode": int(match.group(2)),
        "active_code": int(match.group(3), 16),
        "dac_error": int(match.group(4), 16),
        "fatal": int(fatal_match.group(1), 16) if fatal_match else 0,
    }
    if (
        values["fatal"] != 0
        or values["dac_error"] != 0
        or values["mode"] != expected_mode
        or (values["dac_status"] & 0xD) != 0xD
        or not 0x1F00 <= values["active_code"] <= 0x2100
    ):
        raise HardBlock(f"{context}: unexpected active DAC state {values}")
    return values


def parse_capture_integrity(text: str, samples: int) -> dict[str, int | str]:
    capture = re.search(
        r"M3_CAPTURE_PASS[^\r\n]*samples=(\d+)[^\r\n]*seq=(\d+)[^\r\n]*samples_seen=(\d+)[^\r\n]*samples_enqueued=(\d+)[^\r\n]*samples_sent=(\d+)[^\r\n]*samples_dropped=(\d+)[^\r\n]*OTR_count=(\d+)[^\r\n]*DMA_status=([0-9A-Fa-f]{8})[^\r\n]*guard_result=(\w+)",
        text,
    )
    stats = re.search(
        r"M3_DATA_STATS[^\r\n]*samples=(\d+)[^\r\n]*min=(-?\d+)[^\r\n]*max=(-?\d+)[^\r\n]*mean_x1000=(-?\d+)[^\r\n]*RMS_code=(\d+)[^\r\n]*peak_to_peak=(\d+)[^\r\n]*guard_result=(\w+)",
        text,
    )
    if not capture or not stats:
        raise HardBlock("capture output is missing integrity or statistics records")
    result: dict[str, int | str] = {
        "samples": int(capture.group(1)),
        "packet_sequence": int(capture.group(2)),
        "seen": int(capture.group(3)),
        "enqueued": int(capture.group(4)),
        "sent": int(capture.group(5)),
        "samples_dropped": int(capture.group(6)),
        "otr": int(capture.group(7)),
        "dma_status": int(capture.group(8), 16),
        "guard": capture.group(9),
        "minimum": int(stats.group(2)),
        "maximum": int(stats.group(3)),
        "mean_x1000": int(stats.group(4)),
        "rms_code": int(stats.group(5)),
        "peak_to_peak": int(stats.group(6)),
    }
    dma_error_bits = int(result["dma_status"]) & 0x00000770
    if (
        result["samples"] != samples
        or result["seen"] != samples
        or result["enqueued"] != samples
        or result["sent"] != samples
        or result["samples_dropped"] != 0
        or result["otr"] != 0
        or result["guard"] != "PASS"
        or dma_error_bits != 0
    ):
        raise HardBlock(f"RX digital integrity failure: {result}")
    return result


def parse_dump_samples(text: str, expected: int) -> np.ndarray:
    found = re.findall(r"^SAMPLE,(\d+),([0-9A-Fa-f]{1,4})\s*$", text, re.MULTILINE)
    if len(found) != expected:
        raise HardBlock(f"sample dump count mismatch: {len(found)} != {expected}")
    indices = [int(item[0]) for item in found]
    if indices != list(range(expected)):
        raise HardBlock("sample indices are missing, duplicated or out of order")
    samples = np.asarray([int(item[1], 16) for item in found], dtype=np.uint16)
    if np.any(samples > 0x0FFF):
        raise HardBlock("sample dump contains values outside 12-bit RAW format")
    return samples


def run_process(command: list[str], output_path: Path, error_path: Path, timeout_s: float, env: dict[str, str] | None = None) -> str:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("wb") as stdout, error_path.open("wb") as stderr:
        process = subprocess.run(command, stdout=stdout, stderr=stderr, timeout=timeout_s, env=env, check=False)
    output = output_path.read_text(encoding="utf-8", errors="replace")
    error = error_path.read_text(encoding="utf-8", errors="replace")
    if process.returncode != 0:
        raise HardBlock(f"process failed ({process.returncode}): {' '.join(command)}\n{error[-2000:]}")
    return output


def powershell(command: str, timeout_s: float = 30.0) -> str:
    completed = subprocess.run(
        ["powershell.exe", "-NoProfile", "-Command", command],
        capture_output=True,
        text=True,
        timeout=timeout_s,
        check=False,
    )
    if completed.returncode != 0:
        raise LabError(completed.stderr.strip() or completed.stdout.strip())
    return completed.stdout.strip()
