#!/usr/bin/env python3
"""G 题第 1、2 问标定与数值验收。

默认路径不会连接仪器。只有 ``--run-real``、完整配置和逐字人工确认三项
同时满足时，才会打开 VISA/UART 资源。``--discover`` 仅枚举资源，不打开
资源，也不发送任何 SCPI 命令。
"""
from __future__ import annotations

import argparse
import contextlib
import csv
import hashlib
import json
import math
import re
import statistics
import time
import zlib
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterable


TOPIC_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = TOPIC_ROOT.parents[1]
MATRIX_PATH = TOPIC_ROOT / "config" / "G_ACCEPTANCE_MATRIX.csv"
CAL_FREQUENCIES_HZ = (10_000, 20_000, 50_000, 100_000, 200_000, 300_000, 400_000, 500_000)
CAL_UPP_MV = (50, 100, 150, 200, 250)
ZERO_SAMPLES = 5
SCOPE_SAMPLES = 5
THRESHOLDS = {
    "upp_abs_error_mv_max": 5.0,
    "urms_abs_error_mv_max": 5.0,
    "component_peak_abs_error_mv_max": 5.0,
    "f1_abs_error_hz_max": 1_000.0,
    "response_time_ms_strict_max": 2_000.0,
}
HUMAN_CONFIRMATION = "接线已完成，可以开始标定和第1、2问自动数值验收"
CAL_SCHEMA = "g-calibration-v1"
RESULT_REQUIRED = {
    "capture_id", "frame_id", "config_version", "calibrated", "f1_hz", "upp",
    "urms_sample", "urms_model", "components", "elapsed_ms", "status", "dc_code",
}
CASE_CSV_FIELDS = (
    "case_id", "requirement", "f1_reference_hz", "f1_measured_hz", "f1_abs_error_hz",
    "upp_reference_mv", "upp_measured_mv", "upp_abs_error_mv", "urms_reference_mv",
    "urms_measured_mv", "urms_abs_error_mv", "dut_elapsed_ms", "host_response_ms",
    "response_time_ms", "component_count", "component_results_json", "calibration_version",
    "calibration_crc32", "load_ohm", "generator_id", "oscilloscope_id", "verdict",
    "failure_reasons",
)
COMPONENT_CSV_FIELDS = (
    "case_id", "requirement", "harmonic", "frequency_reference_hz",
    "frequency_measured_hz", "peak_reference_mv", "peak_measured_mv",
    "peak_abs_error_mv", "phase_programmed_deg", "phase_measured_rad", "verdict",
)


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def canonical_bytes(value: Any) -> bytes:
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def write_json(path: Path, value: Any) -> None:
    path.write_text(json.dumps(value, indent=2, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")


def write_csv(path: Path, rows: list[dict[str, Any]], fields: Iterable[str]) -> None:
    with path.open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(fields), extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


class EvidenceLog:
    def __init__(self, directory: Path):
        directory.mkdir(parents=True, exist_ok=True)
        self.directory = directory
        self._events = (directory / "events.jsonl").open("a", encoding="utf-8", buffering=1)
        self._scpi = (directory / "scpi.jsonl").open("a", encoding="utf-8", buffering=1)
        self._uart = (directory / "uart.log").open("a", encoding="utf-8", buffering=1)

    def event(self, kind: str, **payload: Any) -> None:
        self._events.write(json.dumps({"utc": utc_now(), "kind": kind, **payload}, sort_keys=True) + "\n")

    def scpi(self, instrument: str, direction: str, text: str, **payload: Any) -> None:
        self._scpi.write(json.dumps({"utc": utc_now(), "instrument": instrument,
                                     "direction": direction, "text": text, **payload},
                                    sort_keys=True) + "\n")

    def uart(self, direction: str, text: str) -> None:
        self._uart.write(f"{utc_now()} {direction} {text}\n")

    def close(self) -> None:
        self._events.close()
        self._scpi.close()
        self._uart.close()


@dataclass(frozen=True)
class ComponentSpec:
    harmonic: int
    frequency_hz: float
    peak_mv: float
    phase_deg: float


@dataclass(frozen=True)
class SignalSpec:
    case_id: str
    f1_hz: float
    upp_mv: float
    components: tuple[ComponentSpec, ...]


@dataclass(frozen=True)
class ScopeReference:
    vpp_v: float
    vrms_v: float
    frequency_hz: float
    vpp_samples_v: tuple[float, ...]
    vrms_samples_v: tuple[float, ...]
    frequency_samples_hz: tuple[float, ...]


def waveform_pp(components: Iterable[ComponentSpec], points: int = 65_536) -> float:
    values = []
    for n in range(points):
        phase = 2.0 * math.pi * n / points
        values.append(sum(c.peak_mv * math.sin(c.harmonic * phase + math.radians(c.phase_deg))
                          for c in components))
    return max(values) - min(values)


def make_signal(case_id: str, f1_hz: float, upp_mv: float, harmonics: Iterable[int]) -> SignalSpec:
    hs = tuple(int(h) for h in harmonics)
    if not 1 <= len(hs) <= 3 or hs[0] != 1 or len(set(hs)) != len(hs):
        raise ValueError(f"invalid harmonic set for {case_id}: {hs}")
    weights = {1: (1.0,), 2: (0.70, 0.30), 3: (0.55, 0.27, 0.18)}[len(hs)]
    digest = hashlib.sha256(case_id.encode("ascii")).digest()
    phases = tuple(((digest[i] << 8 | digest[i + 1]) % 36000) / 100.0 for i in range(0, 2 * len(hs), 2))
    provisional = tuple(ComponentSpec(h, f1_hz * h, weights[i], phases[i]) for i, h in enumerate(hs))
    scale = upp_mv / waveform_pp(provisional)
    components = tuple(ComponentSpec(c.harmonic, c.frequency_hz, c.peak_mv * scale, c.phase_deg)
                       for c in provisional)
    return SignalSpec(case_id, float(f1_hz), float(upp_mv), components)


def sine_signal(case_id: str, frequency_hz: float, upp_mv: float) -> SignalSpec:
    return SignalSpec(case_id, float(frequency_hz), float(upp_mv),
                      (ComponentSpec(1, float(frequency_hz), float(upp_mv) / 2.0, 0.0),))


def parse_harmonics(text: str) -> tuple[int, ...]:
    return tuple(int(token[1:]) for token in text.split("+") if token.startswith("H"))


def arb_dac_values(spec: SignalSpec, points: int = 4096) -> list[int]:
    raw = []
    for n in range(points):
        phase = 2.0 * math.pi * n / points
        raw.append(sum(c.peak_mv * math.sin(c.harmonic * phase + math.radians(c.phase_deg))
                       for c in spec.components))
    low, high = min(raw), max(raw)
    if not high > low:
        raise ValueError("arbitrary waveform has no range")
    center, half_range = (high + low) / 2.0, (high - low) / 2.0
    return [max(0, min(16383, round(((value - center) / half_range + 1.0) * 8191.5)))
            for value in raw]


class VisaTransport:
    def __init__(self, resource: Any):
        self.resource = resource

    def write(self, command: str) -> None:
        self.resource.write(command)

    def query(self, command: str) -> str:
        return str(self.resource.query(command)).strip()

    def close(self) -> None:
        self.resource.close()


class VirtualDGTransport:
    def __init__(self):
        self.commands: list[str] = []
        self.output_enabled = False
        self.load_ohm = 50.0

    def write(self, command: str) -> None:
        self.commands.append(command)
        upper = command.upper().strip()
        if upper.startswith(":OUTP1:LOAD "):
            self.load_ohm = float(command.split()[-1])
        elif upper == ":OUTP1 ON":
            self.output_enabled = True
        elif upper == ":OUTP1 OFF":
            self.output_enabled = False

    def query(self, command: str) -> str:
        self.commands.append(command)
        upper = command.upper().strip()
        if upper == "*IDN?":
            return "RIGOL TECHNOLOGIES,DG4162,VIRTUAL0001,00.01.14"
        if upper == ":OUTP1:LOAD?":
            return f"{self.load_ohm:.6E}"
        if upper == ":OUTP1?":
            return "1" if self.output_enabled else "0"
        if upper == ":SYST:ERR?":
            return '0,"No error"'
        raise RuntimeError(f"unsupported virtual DG4162 query: {command}")

    def close(self) -> None:
        pass


class DG4162:
    """DG4162 CH1 driver. Composite signals use volatile arbitrary memory."""

    def __init__(self, transport: Any, evidence: EvidenceLog):
        self.transport = transport
        self.evidence = evidence
        self.current_signal: SignalSpec | None = None
        self.idn = self._query("*IDN?")
        if "DG4162" not in self.idn.upper():
            raise RuntimeError(f"DG4162 identity mismatch: {self.idn}")

    def _write(self, command: str, *, summary: str | None = None, payload: bytes | None = None) -> None:
        entry = summary or command
        extra = ({"payload_sha256": sha256_bytes(payload), "payload_bytes": len(payload)}
                 if payload is not None else {})
        self.evidence.scpi("DG4162", "TX", entry, **extra)
        self.transport.write(command)

    def _query(self, command: str) -> str:
        self.evidence.scpi("DG4162", "TX_QUERY", command)
        response = self.transport.query(command).strip()
        self.evidence.scpi("DG4162", "RX", response, query=command)
        return response

    def output_off(self) -> None:
        self._write(":OUTP1 OFF")
        if self._query(":OUTP1?").strip().upper() not in {"0", "OFF"}:
            raise RuntimeError("DG4162 CH1 did not enter OUTPUT OFF")

    def output_on(self) -> None:
        self._write(":OUTP1 ON")
        if self._query(":OUTP1?").strip().upper() not in {"1", "ON"}:
            raise RuntimeError("DG4162 CH1 did not enter OUTPUT ON")

    def configure(self, spec: SignalSpec) -> None:
        self.output_off()
        self._write(":OUTP1:LOAD 50")
        load = float(self._query(":OUTP1:LOAD?"))
        if abs(load - 50.0) > 0.01:
            raise RuntimeError(f"DG4162 load semantics are not 50 ohm: {load}")
        self._write(":SOUR1:VOLT:UNIT VPP")
        if len(spec.components) == 1:
            component = spec.components[0]
            self._write(":SOUR1:FUNC SIN")
            self._write(f":SOUR1:FREQ {component.frequency_hz:.9f}")
            self._write(f":SOUR1:PHAS {component.phase_deg:.6f}")
        else:
            values = arb_dac_values(spec)
            text = ":TRACE:DATA:DAC VOLATILE," + ",".join(str(value) for value in values)
            payload = text.encode("ascii")
            self._write(":SOUR1:FUNC ARB")
            self._write(text, summary=f":TRACE:DATA:DAC VOLATILE,<points={len(values)}>", payload=payload)
            self._write(":TRACE:DATA:POINTS:INTERPOLATE LINEAR")
            self._write(f":SOUR1:FREQ {spec.f1_hz:.9f}")
            self._write(":SOUR1:PHAS 0")
        self._write(f":SOUR1:VOLT {spec.upp_mv / 1000.0:.9f}")
        self._write(":SOUR1:VOLT:OFFS 0")
        error = self._query(":SYST:ERR?")
        if not error.lstrip().startswith("0"):
            raise RuntimeError(f"DG4162 SCPI error: {error}")
        self.current_signal = spec
        self.evidence.event("generator_configured", load_ohm=50, signal=asdict(spec),
                            storage="VOLATILE" if len(spec.components) > 1 else "BUILTIN_SINE")

    @contextlib.contextmanager
    def energized(self, spec: SignalSpec):
        self.configure(spec)
        self.output_on()
        try:
            yield
        finally:
            self.output_off()

    def close(self) -> None:
        try:
            self.output_off()
        finally:
            self.transport.close()


def valid_measurement(value: str, quantity: str) -> float:
    try:
        number = float(value.strip())
    except ValueError as exc:
        raise RuntimeError(f"DS1102E invalid {quantity} response: {value!r}") from exc
    if not math.isfinite(number) or abs(number) >= 1.0e30:
        raise RuntimeError(f"DS1102E {quantity} overrange/invalid: {number}")
    if quantity in {"VPP", "VRMS", "FREQUENCY"} and number <= 0.0:
        raise RuntimeError(f"DS1102E non-positive {quantity}: {number}")
    return number


class DS1102E:
    def __init__(self, transport: Any, evidence: EvidenceLog, settle_s: float = 1.0,
                 interval_s: float = 0.10, sleep_fn=time.sleep):
        self.transport = transport
        self.evidence = evidence
        self.settle_s = settle_s
        self.interval_s = interval_s
        self.sleep = sleep_fn
        self.idn = self._query("*IDN?")
        if "DS1102E" not in self.idn.upper():
            raise RuntimeError(f"DS1102E identity mismatch: {self.idn}")

    def _write(self, command: str) -> None:
        self.evidence.scpi("DS1102E", "TX", command)
        self.transport.write(command)

    def _query(self, command: str) -> str:
        self.evidence.scpi("DS1102E", "TX_QUERY", command)
        try:
            response = self.transport.query(command).strip()
        except Exception as exc:
            self.evidence.event("scope_query_failure", command=command, error=repr(exc))
            raise RuntimeError(f"DS1102E query failed: {command}: {exc}") from exc
        self.evidence.scpi("DS1102E", "RX", response, query=command)
        return response

    def reference(self, samples: int = SCOPE_SAMPLES) -> ScopeReference:
        if samples < 3:
            raise ValueError("scope averaging requires at least three samples")
        self._write(":MEASure:CLEar")
        self.sleep(self.settle_s)
        vpp: list[float] = []
        vrms: list[float] = []
        frequency: list[float] = []
        for index in range(samples):
            vpp.append(valid_measurement(self._query(":MEASure:VPP? CHANnel1"), "VPP"))
            vrms.append(valid_measurement(self._query(":MEASure:VRMS? CHANnel1"), "VRMS"))
            frequency.append(valid_measurement(self._query(":MEASure:FREQuency? CHANnel1"), "FREQUENCY"))
            if index + 1 < samples:
                self.sleep(self.interval_s)
        return ScopeReference(statistics.mean(vpp), statistics.mean(vrms), statistics.mean(frequency),
                              tuple(vpp), tuple(vrms), tuple(frequency))

    def close(self) -> None:
        self.transport.close()


class VirtualScopeTransport:
    def __init__(self, generator: DG4162):
        self.generator = generator
        self.query_index = 0

    def write(self, command: str) -> None:
        if command.upper().strip() != ":MEASURE:CLEAR":
            raise RuntimeError(f"unsupported virtual DS1102E write: {command}")

    @staticmethod
    def signal_factor(spec: SignalSpec) -> float:
        raw = int.from_bytes(hashlib.sha256(spec.case_id.encode("ascii")).digest()[:2], "big")
        return 1.0 + ((raw % 9) - 4) * 0.00005

    def query(self, command: str) -> str:
        if command.upper().strip() == "*IDN?":
            return "RIGOL TECHNOLOGIES,DS1102E,VIRTUAL0002,00.04.02"
        spec = self.generator.current_signal
        transport = self.generator.transport
        if spec is None or not getattr(transport, "output_enabled", False):
            return "9.9E+37"
        factor = self.signal_factor(spec)
        physical_peaks = [c.peak_mv * factor for c in spec.components]
        noise = ((self.query_index % 5) - 2) * 0.00001
        self.query_index += 1
        upper = command.upper()
        if ":MEASURE:VPP?" in upper:
            return f"{spec.upp_mv * factor / 1000.0 * (1.0 + noise):.12E}"
        if ":MEASURE:VRMS?" in upper:
            rms_v = math.sqrt(sum(value * value / 2.0 for value in physical_peaks)) / 1000.0
            return f"{rms_v * (1.0 + noise):.12E}"
        if ":MEASURE:FREQUENCY?" in upper:
            return f"{spec.f1_hz * (1.0 + noise * 0.1):.12E}"
        raise RuntimeError(f"unsupported virtual DS1102E query: {command}")

    def close(self) -> None:
        pass


def parse_kv_line(line: str) -> dict[str, str]:
    return {key: value for key, value in re.findall(r"([A-Za-z0-9_]+)=([^\s]+)", line)}


def numeric_result(values: dict[str, str]) -> dict[str, Any]:
    missing = RESULT_REQUIRED - values.keys()
    if missing:
        raise RuntimeError(f"G_RESULT missing fields: {sorted(missing)}")
    result: dict[str, Any] = dict(values)
    for key in ("capture_id", "frame_id", "config_version", "calibrated", "components"):
        result[key] = int(result[key])
    for key in ("f1_hz", "upp", "urms_sample", "urms_model", "elapsed_ms", "dc_code"):
        result[key] = float(result[key])
        if not math.isfinite(result[key]):
            raise RuntimeError(f"G_RESULT invalid {key}")
    return result


class SerialUart:
    def __init__(self, serial_resource: Any, evidence: EvidenceLog):
        self.serial = serial_resource
        self.evidence = evidence

    def _lines(self, command: str, timeout_s: float) -> Iterable[str]:
        self.serial.reset_input_buffer()
        payload = (command + "\r\n").encode("ascii")
        self.evidence.uart("TX", command)
        self.serial.write(payload)
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            line = self.serial.readline().decode("ascii", "replace").strip()
            if line:
                self.evidence.uart("RX", line)
                yield line

    def zero(self, timeout_s: float = 3.0) -> dict[str, Any]:
        row: dict[str, Any] | None = None
        passed = False
        for line in self._lines("CAL ZERO", timeout_s):
            if line.startswith("G_CAL_ZERO "):
                row = parse_kv_line(line)
            if "G_CAL_ZERO_FAIL" in line or "G_COMMAND_FAIL" in line:
                raise RuntimeError(f"CAL ZERO failed: {line}")
            if line.startswith("G_COMMAND_PASS command=CAL_ZERO"):
                passed = True
                break
        if row is None or not passed:
            raise TimeoutError("UART CAL ZERO did not return complete evidence")
        result = {"offset_code": float(row["offset_code"]), "samples": int(row["samples"]),
                  "elapsed_ms": float(row["elapsed_ms"])}
        if not all(math.isfinite(value) for value in (result["offset_code"], result["elapsed_ms"])):
            raise RuntimeError("invalid CAL ZERO result")
        return result

    def measure(self, timeout_s: float = 3.0) -> dict[str, Any]:
        started = time.monotonic()
        result: dict[str, Any] | None = None
        components: list[dict[str, Any]] = []
        passed = False
        for line in self._lines("MEASURE", timeout_s):
            if line.startswith("G_CAPTURE_FAIL") or line.startswith("G_ALGORITHM_FAIL"):
                raise RuntimeError(f"measurement failed: {line}")
            if line.startswith("G_RESULT "):
                result = numeric_result(parse_kv_line(line))
            elif line.startswith("G_COMPONENT "):
                item = parse_kv_line(line)
                components.append({"capture_id": int(item["capture_id"]), "harmonic": int(item["h"]),
                                   "frequency_hz": float(item["frequency_hz"]), "peak": float(item["peak"]),
                                   "phase_rad": float(item["phase_rad"]), "unit": item["unit"]})
            elif line.startswith("G_COMMAND_FAIL command=MEASURE"):
                raise RuntimeError("UART returned G_COMMAND_FAIL command=MEASURE")
            elif line.startswith("G_COMMAND_PASS command=MEASURE"):
                passed = True
                break
        if result is None or not passed or len(components) != result["components"]:
            raise TimeoutError("UART MEASURE did not return G_RESULT + all G_COMPONENT + PASS")
        result["component_rows"] = components
        result["host_response_ms"] = (time.monotonic() - started) * 1000.0
        return result

    def close(self) -> None:
        self.serial.close()


class VisaUart(SerialUart):
    """ASRL VISA fallback when pyserial is not installed."""

    def _lines(self, command: str, timeout_s: float) -> Iterable[str]:
        while True:
            try:
                self.serial.read()
            except Exception:
                break
        self.evidence.uart("TX", command)
        self.serial.write_raw((command + "\r\n").encode("ascii"))
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            try:
                line = str(self.serial.read()).strip()
            except Exception:
                continue
            if line:
                self.evidence.uart("RX", line)
                yield line


class VirtualUart:
    MV_PER_CODE = 0.25
    OFFSET_CODE = 7.25

    def __init__(self, generator: DG4162, evidence: EvidenceLog, bias_case: str | None = None):
        self.generator = generator
        self.evidence = evidence
        self.capture_id = 0x47001000
        self.frame_id = 100
        self.bias_case = bias_case

    @staticmethod
    def response_gain(frequency_hz: float) -> float:
        return 1.0 - 0.08 * (frequency_hz / 500_000.0) ** 1.5

    def zero(self, timeout_s: float = 3.0) -> dict[str, Any]:
        del timeout_s
        if getattr(self.generator.transport, "output_enabled", False):
            raise RuntimeError("zero calibration attempted while DG4162 output is ON")
        self.capture_id += 1
        self.frame_id += 1
        variation = ((self.capture_id % 5) - 2) * 0.0002
        result = {"offset_code": self.OFFSET_CODE + variation, "samples": 8192, "elapsed_ms": 61.0}
        self.evidence.uart("TX", "CAL ZERO")
        self.evidence.uart("RX", "G_CAL_ZERO " + " ".join(f"{key}={value}" for key, value in result.items()))
        self.evidence.uart("RX", "G_COMMAND_PASS command=CAL_ZERO")
        return result

    def measure(self, timeout_s: float = 3.0) -> dict[str, Any]:
        del timeout_s
        spec = self.generator.current_signal
        if spec is None or not getattr(self.generator.transport, "output_enabled", False):
            raise RuntimeError("virtual MEASURE requires energized signal")
        self.capture_id += 1
        self.frame_id += 1
        factor = VirtualScopeTransport.signal_factor(spec)
        components = []
        for item in spec.components:
            physical_mv = item.peak_mv * factor
            if spec.case_id == self.bias_case and item.harmonic == 1:
                physical_mv += 10.0
            peak_code = physical_mv / self.MV_PER_CODE * self.response_gain(item.frequency_hz)
            components.append({"capture_id": self.capture_id, "harmonic": item.harmonic,
                               "frequency_hz": item.frequency_hz + 80.0 * item.harmonic,
                               "peak": peak_code, "phase_rad": math.radians(item.phase_deg), "unit": "codepk"})
        code_specs = tuple(ComponentSpec(c["harmonic"], c["frequency_hz"], c["peak"],
                                         math.degrees(c["phase_rad"])) for c in components)
        result = {
            "capture_id": self.capture_id, "frame_id": self.frame_id, "config_version": 2,
            "calibrated": 0, "f1_hz": spec.f1_hz + 80.0, "upp": waveform_pp(code_specs, 4096),
            "urms_sample": math.sqrt(self.OFFSET_CODE ** 2 + sum(c["peak"] ** 2 / 2.0 for c in components)),
            "urms_model": math.sqrt(self.OFFSET_CODE ** 2 + sum(c["peak"] ** 2 / 2.0 for c in components)),
            "components": len(components), "elapsed_ms": 62.0 + self.frame_id % 7,
            "status": "UNCALIBRATED", "dc_code": self.OFFSET_CODE,
            "component_rows": components, "host_response_ms": 74.0 + self.frame_id % 5,
        }
        self.evidence.uart("TX", "MEASURE")
        head = {key: value for key, value in result.items() if key not in {"component_rows", "host_response_ms"}}
        self.evidence.uart("RX", "G_RESULT " + " ".join(f"{key}={value}" for key, value in head.items()))
        for component in components:
            self.evidence.uart("RX", "G_COMPONENT " + " ".join(f"{key}={value}" for key, value in component.items()))
        self.evidence.uart("RX", "G_COMMAND_PASS command=MEASURE")
        return result

    def close(self) -> None:
        pass


def gain_at(calibration: dict[str, Any], frequency_hz: float) -> float:
    frequencies = calibration["frequency_hz"]
    corrections = calibration["gain_correction"]
    if frequency_hz <= frequencies[0]:
        return corrections[0]
    for index in range(1, len(frequencies)):
        if frequency_hz <= frequencies[index]:
            alpha = ((frequency_hz - frequencies[index - 1]) /
                     (frequencies[index] - frequencies[index - 1]))
            return corrections[index - 1] + alpha * (corrections[index] - corrections[index - 1])
    return corrections[-1]


def calibration_payload(calibration: dict[str, Any]) -> dict[str, Any]:
    return {key: calibration[key] for key in (
        "schema", "complete", "created_utc", "offset_code", "mv_per_code", "frequency_hz",
        "gain_correction", "zero_sample_count", "points_per_frequency", "load_ohm",
        "generator_id", "oscilloscope_id",
    )}


def verify_calibration(calibration: dict[str, Any]) -> None:
    required = {"schema", "complete", "created_utc", "offset_code", "mv_per_code", "frequency_hz",
                "gain_correction", "zero_sample_count", "points_per_frequency", "load_ohm",
                "generator_id", "oscilloscope_id", "calibration_version", "crc32"}
    missing = required - calibration.keys()
    if missing or calibration.get("schema") != CAL_SCHEMA or calibration.get("complete") is not True:
        raise RuntimeError(f"calibration incomplete/malformed: missing={sorted(missing)}")
    if tuple(calibration["frequency_hz"]) != CAL_FREQUENCIES_HZ:
        raise RuntimeError("calibration frequency grid is incomplete")
    if calibration["zero_sample_count"] < ZERO_SAMPLES or calibration["points_per_frequency"] != len(CAL_UPP_MV):
        raise RuntimeError("calibration acquisition count is incomplete")
    if calibration["load_ohm"] != 50 or not calibration["mv_per_code"] > 0:
        raise RuntimeError("calibration scale/load is invalid")
    expected = zlib.crc32(canonical_bytes(calibration_payload(calibration))) & 0xFFFFFFFF
    actual = int(str(calibration["crc32"]), 16)
    if expected != actual or not calibration["calibration_version"].endswith(f"{expected:08X}"):
        raise RuntimeError("calibration CRC/version mismatch")


def run_calibration(generator: DG4162, scope: DS1102E, uart: Any, directory: Path,
                    created_utc: str | None = None) -> dict[str, Any]:
    generator.output_off()
    zero_rows = [uart.zero() for _ in range(ZERO_SAMPLES)]
    rows: list[dict[str, Any]] = []
    for frequency in CAL_FREQUENCIES_HZ:
        for upp_mv in CAL_UPP_MV:
            spec = sine_signal(f"CAL_{frequency}_{upp_mv}", frequency, upp_mv)
            with generator.energized(spec):
                reference = scope.reference()
                measured = uart.measure()
            component = measured["component_rows"][0]
            if component["harmonic"] != 1 or component["unit"] != "codepk":
                raise RuntimeError("calibration requires one uncalibrated H1 code-domain component")
            ratio = reference.vpp_v * 1000.0 / (2.0 * component["peak"])
            rows.append({
                "frequency_hz": frequency, "set_upp_mv": upp_mv,
                "scope_vpp_mv": reference.vpp_v * 1000.0, "scope_vrms_mv": reference.vrms_v * 1000.0,
                "scope_frequency_hz": reference.frequency_hz, "dut_peak_code": component["peak"],
                "dut_upp_code": measured["upp"], "dut_dc_code": measured["dc_code"],
                "mv_per_code_times_response_inverse": ratio, "dut_elapsed_ms": measured["elapsed_ms"],
                "host_response_ms": measured["host_response_ms"], "load_ohm": 50,
            })
    generator.output_off()
    anchor = [row["mv_per_code_times_response_inverse"] for row in rows if row["frequency_hz"] == 100_000]
    mv_per_code = statistics.median(anchor)
    corrections = []
    for frequency in CAL_FREQUENCIES_HZ:
        ratios = [row["mv_per_code_times_response_inverse"] for row in rows
                  if row["frequency_hz"] == frequency]
        corrections.append(statistics.median(ratios) / mv_per_code)
    calibration = {
        "schema": CAL_SCHEMA, "complete": True, "created_utc": created_utc or utc_now(),
        "offset_code": statistics.mean(row["offset_code"] for row in zero_rows),
        "mv_per_code": mv_per_code, "frequency_hz": list(CAL_FREQUENCIES_HZ),
        "gain_correction": corrections, "zero_sample_count": len(zero_rows),
        "points_per_frequency": len(CAL_UPP_MV), "load_ohm": 50,
        "generator_id": generator.idn, "oscilloscope_id": scope.idn,
    }
    crc = zlib.crc32(canonical_bytes(calibration_payload(calibration))) & 0xFFFFFFFF
    calibration["crc32"] = f"0x{crc:08X}"
    calibration["calibration_version"] = f"G-CAL-V1-{crc:08X}"
    verify_calibration(calibration)
    write_csv(directory / "calibration_raw.csv", rows, rows[0].keys())
    write_csv(directory / "calibration_zero.csv", zero_rows, zero_rows[0].keys())
    write_json(directory / "calibration.json", calibration)
    c_text = (
        "/* Generated only after a complete, reviewed physical calibration. */\n"
        f"/* calibration_version={calibration['calibration_version']} crc32={calibration['crc32']} */\n"
        f".valid=1U,.crc32={calibration['crc32']}U,.version=\"{calibration['calibration_version']}\",\n"
        f".timestamp=\"{calibration['created_utc'][:31]}\",.offset_code={calibration['offset_code']:.12g},"
        f".mv_per_code={calibration['mv_per_code']:.12g},\n"
        ".frequency_hz={" + ",".join(f"{value:.1f}" for value in calibration["frequency_hz"]) + "},\n"
        ".gain_correction={" + ",".join(f"{value:.12g}" for value in corrections) + "}\n"
    )
    (directory / "calibration_table.c.inc").write_text(c_text, encoding="ascii")
    return calibration


def corrected_measurement(raw: dict[str, Any], calibration: dict[str, Any]) -> dict[str, Any]:
    verify_calibration(calibration)
    if raw["calibrated"] != 0:
        raise RuntimeError("acceptance runner expects code-domain G_RESULT; refusing double calibration")
    components = []
    specs = []
    for component in raw["component_rows"]:
        peak_mv = (component["peak"] * calibration["mv_per_code"] *
                   gain_at(calibration, component["frequency_hz"]))
        corrected = {**component, "peak_mv": peak_mv}
        components.append(corrected)
        specs.append(ComponentSpec(component["harmonic"], component["frequency_hz"], peak_mv,
                                   math.degrees(component["phase_rad"])))
    dc_mv = (raw["dc_code"] - calibration["offset_code"]) * calibration["mv_per_code"]
    return {
        "f1_hz": raw["f1_hz"], "upp_mv": waveform_pp(specs, 4096),
        "urms_mv": math.sqrt(dc_mv * dc_mv + sum(item["peak_mv"] ** 2 / 2.0 for item in components)),
        "dc_mv": dc_mv, "components": components, "dut_elapsed_ms": raw["elapsed_ms"],
        "host_response_ms": raw["host_response_ms"],
        "response_time_ms": max(raw["elapsed_ms"], raw["host_response_ms"]),
    }


def load_matrix() -> list[dict[str, str]]:
    with MATRIX_PATH.open(newline="", encoding="utf-8-sig") as stream:
        rows = [row for row in csv.DictReader(stream) if row["requirement"] in {"1", "2"}]
    counts = {requirement: sum(row["requirement"] == requirement for row in rows) for requirement in ("1", "2")}
    if counts != {"1": 12, "2": 15}:
        raise RuntimeError(f"acceptance matrix count mismatch: {counts}")
    return rows


def run_acceptance(generator: DG4162, scope: DS1102E, uart: Any, calibration: dict[str, Any],
                   directory: Path, mode: str) -> dict[str, Any]:
    verify_calibration(calibration)
    case_rows: list[dict[str, Any]] = []
    component_rows: list[dict[str, Any]] = []
    for matrix_row in load_matrix():
        spec = make_signal(matrix_row["case_id"], float(matrix_row["f1_hz"]),
                           float(matrix_row["upp_mv"]), parse_harmonics(matrix_row["harmonics"]))
        with generator.energized(spec):
            reference = scope.reference()
            raw = uart.measure()
        measured = corrected_measurement(raw, calibration)
        ref_scale = reference.vpp_v * 1000.0 / spec.upp_mv
        failures = []
        measured_by_h = {item["harmonic"]: item for item in measured["components"]}
        per_case_components = []
        for expected in spec.components:
            actual = measured_by_h.get(expected.harmonic)
            if actual is None:
                failures.append(f"missing_H{expected.harmonic}")
                continue
            reference_peak = expected.peak_mv * ref_scale
            peak_error = abs(actual["peak_mv"] - reference_peak)
            verdict = "PASS" if peak_error <= THRESHOLDS["component_peak_abs_error_mv_max"] else "FAIL"
            if verdict == "FAIL":
                failures.append(f"H{expected.harmonic}_peak_error={peak_error:.6f}mV")
            component = {
                "case_id": spec.case_id, "requirement": matrix_row["requirement"],
                "harmonic": expected.harmonic, "frequency_reference_hz": expected.frequency_hz,
                "frequency_measured_hz": actual["frequency_hz"], "peak_reference_mv": reference_peak,
                "peak_measured_mv": actual["peak_mv"], "peak_abs_error_mv": peak_error,
                "phase_programmed_deg": expected.phase_deg, "phase_measured_rad": actual["phase_rad"],
                "verdict": verdict,
            }
            component_rows.append(component)
            per_case_components.append(component)
        f1_error = abs(measured["f1_hz"] - spec.f1_hz)
        upp_reference = reference.vpp_v * 1000.0
        upp_error = abs(measured["upp_mv"] - upp_reference)
        urms_reference = reference.vrms_v * 1000.0
        urms_error = abs(measured["urms_mv"] - urms_reference)
        if f1_error > THRESHOLDS["f1_abs_error_hz_max"]:
            failures.append(f"f1_error={f1_error:.6f}Hz")
        if upp_error > THRESHOLDS["upp_abs_error_mv_max"]:
            failures.append(f"upp_error={upp_error:.6f}mV")
        if urms_error > THRESHOLDS["urms_abs_error_mv_max"]:
            failures.append(f"urms_error={urms_error:.6f}mV")
        if not measured["response_time_ms"] < THRESHOLDS["response_time_ms_strict_max"]:
            failures.append(f"response_time={measured['response_time_ms']:.6f}ms")
        case_rows.append({
            "case_id": spec.case_id, "requirement": matrix_row["requirement"],
            "f1_reference_hz": spec.f1_hz, "f1_measured_hz": measured["f1_hz"],
            "f1_abs_error_hz": f1_error, "upp_reference_mv": upp_reference,
            "upp_measured_mv": measured["upp_mv"], "upp_abs_error_mv": upp_error,
            "urms_reference_mv": urms_reference, "urms_measured_mv": measured["urms_mv"],
            "urms_abs_error_mv": urms_error, "dut_elapsed_ms": measured["dut_elapsed_ms"],
            "host_response_ms": measured["host_response_ms"],
            "response_time_ms": measured["response_time_ms"], "component_count": len(per_case_components),
            "component_results_json": json.dumps(per_case_components, sort_keys=True, separators=(",", ":")),
            "calibration_version": calibration["calibration_version"],
            "calibration_crc32": calibration["crc32"], "load_ohm": 50,
            "generator_id": generator.idn, "oscilloscope_id": scope.idn,
            "verdict": "PASS" if not failures else "FAIL",
            "failure_reasons": ";".join(failures) if failures else "NONE",
        })
    generator.output_off()
    write_csv(directory / "test_results.csv", case_rows, CASE_CSV_FIELDS)
    write_csv(directory / "component_results.csv", component_rows, COMPONENT_CSV_FIELDS)
    summary = {
        "schema": "g-acceptance-results-v1", "mode": mode, "created_utc": utc_now(),
        "thresholds": THRESHOLDS, "calibration_version": calibration["calibration_version"],
        "calibration_crc32": calibration["crc32"], "case_count": len(case_rows),
        "requirement_1_case_count": sum(row["requirement"] == "1" for row in case_rows),
        "requirement_2_case_count": sum(row["requirement"] == "2" for row in case_rows),
        "pass_count": sum(row["verdict"] == "PASS" for row in case_rows),
        "fail_count": sum(row["verdict"] == "FAIL" for row in case_rows),
        "overall_verdict": ("SIMULATED_PASS" if mode == "DRY_RUN" else "ACQUISITION_PASS")
                           if all(row["verdict"] == "PASS" for row in case_rows)
                           else ("SIMULATED_FAIL" if mode == "DRY_RUN" else "ACQUISITION_FAIL"),
        "cases": case_rows,
    }
    write_json(directory / "acceptance.json", summary)
    return summary


def virtual_rig(directory: Path, bias_case: str | None = None):
    evidence = EvidenceLog(directory)
    transport = VirtualDGTransport()
    generator = DG4162(transport, evidence)
    scope = DS1102E(VirtualScopeTransport(generator), evidence, settle_s=0.0, interval_s=0.0,
                    sleep_fn=lambda _: None)
    uart = VirtualUart(generator, evidence, bias_case=bias_case)
    return evidence, transport, generator, scope, uart


def close_rig(evidence: EvidenceLog, generator: DG4162, scope: DS1102E, uart: Any) -> None:
    errors = []
    for closer in (generator.close, scope.close, uart.close, evidence.close):
        try:
            closer()
        except Exception as exc:  # preserve every close attempt, especially OUTPUT OFF
            errors.append(exc)
    if errors:
        raise RuntimeError(f"rig close failures: {errors}")


def run_dry(directory: Path, bias_case: str | None = None) -> dict[str, Any]:
    evidence, transport, generator, scope, uart = virtual_rig(directory, bias_case=bias_case)
    try:
        calibration = run_calibration(generator, scope, uart, directory,
                                      created_utc="2026-01-01T00:00:00+00:00")
        summary = run_acceptance(generator, scope, uart, calibration, directory, "DRY_RUN")
    finally:
        close_rig(evidence, generator, scope, uart)
    if transport.output_enabled:
        raise AssertionError("virtual DG4162 remained ON")
    return summary


def check_csv_fields(path: Path, required: Iterable[str], expected_rows: int) -> None:
    with path.open(newline="", encoding="utf-8") as stream:
        reader = csv.DictReader(stream)
        if set(required) - set(reader.fieldnames or []):
            raise AssertionError(f"{path.name} missing fields")
        rows = list(reader)
    if len(rows) != expected_rows or any(any(value == "" for value in row.values()) for row in rows):
        raise AssertionError(f"{path.name} row count/field completeness failure")


def dry_self_test(directory: Path) -> dict[str, Any]:
    directory.mkdir(parents=True, exist_ok=True)
    happy = run_dry(directory / "happy")
    if happy["case_count"] != 27 or happy["overall_verdict"] != "SIMULATED_PASS":
        raise AssertionError("happy dry-run did not pass 27 cases")
    check_csv_fields(directory / "happy" / "test_results.csv", CASE_CSV_FIELDS, 27)
    check_csv_fields(directory / "happy" / "component_results.csv", COMPONENT_CSV_FIELDS,
                     sum(len(parse_harmonics(row["harmonics"])) for row in load_matrix()))
    happy_json = json.loads((directory / "happy" / "acceptance.json").read_text(encoding="utf-8"))
    if ({"thresholds", "calibration_version", "calibration_crc32", "cases", "overall_verdict"}
            - happy_json.keys()):
        raise AssertionError("acceptance JSON fields incomplete")

    incomplete = json.loads((directory / "happy" / "calibration.json").read_text(encoding="utf-8"))
    incomplete["complete"] = False
    incomplete_blocked = False
    try:
        verify_calibration(incomplete)
    except RuntimeError:
        incomplete_blocked = True
    if not incomplete_blocked:
        raise AssertionError("incomplete calibration was not blocked")

    failure = run_dry(directory / "threshold_failure", bias_case="R1_005")
    if failure["overall_verdict"] != "SIMULATED_FAIL" or failure["fail_count"] < 1:
        raise AssertionError("threshold failure injection was not retained")
    if not (directory / "threshold_failure" / "acceptance.json").is_file():
        raise AssertionError("failure JSON evidence missing")

    exception_directory = directory / "exception_off"
    evidence, transport, generator, scope, uart = virtual_rig(exception_directory)
    injected = False
    try:
        try:
            with generator.energized(sine_signal("EXCEPTION_OFF", 100_000, 100)):
                raise RuntimeError("deterministic injected exception")
        except RuntimeError as exc:
            injected = str(exc) == "deterministic injected exception"
            write_json(exception_directory / "failure.json", {"retained": True, "error": str(exc)})
    finally:
        close_rig(evidence, generator, scope, uart)
    off_after_on = any(command.upper().strip() == ":OUTP1 OFF"
                       for command in transport.commands[transport.commands.index(":OUTP1 ON") + 1:])
    if not injected or transport.output_enabled or not off_after_on:
        raise AssertionError("exception path did not force OUTPUT OFF")

    invalid_scope_rejected = False
    for invalid in ("not-a-number", "9.9E+37", "0"):
        try:
            valid_measurement(invalid, "VPP")
        except RuntimeError:
            invalid_scope_rejected = True
        else:
            raise AssertionError(f"invalid scope response accepted: {invalid}")

    class FailingScopeTransport:
        def write(self, command: str) -> None:
            del command

        def query(self, command: str) -> str:
            if command == "*IDN?":
                return "RIGOL TECHNOLOGIES,DS1102E,VIRTUAL_FAIL,00.04.02"
            raise OSError("deterministic VISA query failure")

        def close(self) -> None:
            pass

    query_failure_directory = directory / "scope_query_failure"
    query_evidence = EvidenceLog(query_failure_directory)
    failing_scope = DS1102E(FailingScopeTransport(), query_evidence, settle_s=0.0, interval_s=0.0,
                            sleep_fn=lambda _: None)
    scope_query_failure_rejected = False
    try:
        try:
            failing_scope.reference()
        except RuntimeError:
            scope_query_failure_rejected = True
            write_json(query_failure_directory / "failure.json",
                       {"retained": True, "error": "deterministic VISA query failure"})
    finally:
        failing_scope.close()
        query_evidence.close()
    if not scope_query_failure_rejected:
        raise AssertionError("scope query failure was not rejected")

    audit = {
        "status": "G_ACCEPTANCE_AUTOMATION_READY",
        "tool_sha256": sha256_file(Path(__file__).resolve()),
        "matrix_sha256": sha256_file(MATRIX_PATH),
        "firmware_main_sha256": sha256_file(TOPIC_ROOT / "sw" / "src" / "main.c"),
        "dry_run_happy_27_cases": True,
        "calibration_zero_output_off": True,
        "calibration_frequency_points": list(CAL_FREQUENCIES_HZ),
        "calibration_amplitudes_mv": list(CAL_UPP_MV),
        "fixed_thresholds": THRESHOLDS,
        "threshold_failure_evidence_retained": True,
        "exception_output_off_verified": True,
        "scope_invalid_overrange_rejected": invalid_scope_rejected,
        "scope_query_failure_rejected": scope_query_failure_rejected,
        "incomplete_calibration_blocked": incomplete_blocked,
        "csv_json_fields_complete": True,
        "physical_calibration_or_cases_executed": False,
        "requirement_1_or_2_pass_claimed": False,
    }
    write_json(directory / "automation_readiness.json", audit)
    return audit


def discover_read_only() -> dict[str, Any]:
    result: dict[str, Any] = {"mode": "READ_ONLY_RESOURCE_ENUMERATION", "scpi_commands_sent": 0}
    try:
        import pyvisa  # type: ignore
        manager = pyvisa.ResourceManager()
        try:
            result["visa_resources"] = list(manager.list_resources())
        finally:
            manager.close()
    except Exception as exc:
        result["visa_error"] = repr(exc)
    try:
        from serial.tools import list_ports  # type: ignore
        result["serial_ports"] = [{"device": port.device, "description": port.description,
                                   "hwid": port.hwid} for port in list_ports.comports()]
    except Exception as exc:
        result["serial_error"] = repr(exc)
    print(json.dumps(result, indent=2, ensure_ascii=False, sort_keys=True))
    return result


def load_real_config(path: Path, confirmation: str) -> dict[str, Any]:
    config = json.loads(path.read_text(encoding="utf-8"))
    required = {"generator_visa_resource", "oscilloscope_visa_resource", "serial_port", "baud",
                "load_ohm", "source_commit", "bitstream", "elf", "human_wiring_confirmed"}
    missing = required - config.keys()
    if missing:
        raise RuntimeError(f"real config missing: {sorted(missing)}")
    if confirmation != HUMAN_CONFIRMATION or config["human_wiring_confirmed"] is not True:
        raise RuntimeError("human wiring confirmation gate is closed")
    if int(config["load_ohm"]) != 50:
        raise RuntimeError("real acceptance requires exact 50 ohm load semantics")
    import subprocess
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=REPO_ROOT, text=True).strip()
    if config["source_commit"] != head:
        raise RuntimeError(f"source commit mismatch: config={config['source_commit']} head={head}")
    status = subprocess.check_output(
        ["git", "status", "--porcelain=v1", "--untracked-files=all"], cwd=REPO_ROOT, text=True)
    if status.strip():
        raise RuntimeError("real acceptance requires a clean source worktree")
    for key in ("bitstream", "elf"):
        artifact = Path(config[key])
        if not artifact.is_file():
            raise RuntimeError(f"missing {key}: {artifact}")
        config[f"{key}_sha256"] = sha256_file(artifact)
    return config


def run_real(config_path: Path, confirmation: str, directory: Path) -> dict[str, Any]:
    config = load_real_config(config_path, confirmation)
    import pyvisa  # type: ignore
    with contextlib.ExitStack() as stack:
        manager = pyvisa.ResourceManager()
        stack.callback(manager.close)
        evidence = EvidenceLog(directory)
        stack.callback(evidence.close)
        generator_resource = manager.open_resource(config["generator_visa_resource"])
        generator_resource.timeout = 5000
        try:
            generator = DG4162(VisaTransport(generator_resource), evidence)
        except Exception:
            generator_resource.close()
            raise
        stack.callback(generator.close)
        # Establish the safe state before opening any other instrument or UART resource.
        generator.output_off()
        scope_resource = manager.open_resource(config["oscilloscope_visa_resource"])
        scope_resource.timeout = 5000
        try:
            scope = DS1102E(VisaTransport(scope_resource), evidence)
        except Exception:
            scope_resource.close()
            raise
        stack.callback(scope.close)
        try:
            import serial  # type: ignore
            uart: Any = SerialUart(
                serial.Serial(config["serial_port"], int(config["baud"]), timeout=0.10), evidence)
        except ModuleNotFoundError:
            from pyvisa.constants import Parity, StopBits  # type: ignore
            match = re.fullmatch(r"COM(\d+)", str(config["serial_port"]), re.IGNORECASE)
            uart_resource_name = config.get("uart_visa_resource") or (
                f"ASRL{match.group(1)}::INSTR" if match else str(config["serial_port"]))
            uart_resource = manager.open_resource(uart_resource_name)
            uart_resource.baud_rate = int(config["baud"])
            uart_resource.data_bits = 8
            uart_resource.parity = Parity.none
            uart_resource.stop_bits = StopBits.one
            uart_resource.timeout = 100
            uart_resource.read_termination = "\n"
            uart_resource.write_termination = ""
            uart = VisaUart(uart_resource, evidence)
        stack.callback(uart.close)
        write_json(directory / "manifest.json", {"mode": "REAL_AFTER_HUMAN_CONFIRMATION", **config})
        calibration = run_calibration(generator, scope, uart, directory)
        summary = run_acceptance(generator, scope, uart, calibration, directory, "REAL")
    return summary


def main() -> None:
    parser = argparse.ArgumentParser()
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--discover", action="store_true", help="enumerate VISA/serial resources only")
    modes.add_argument("--dry-run", action="store_true", help="deterministic complete simulated flow")
    modes.add_argument("--dry-run-self-test", action="store_true", help="dry flow plus failure/off tests")
    modes.add_argument("--run-real", action="store_true", help="physical flow; requires human gate")
    parser.add_argument("--config", type=Path)
    parser.add_argument("--human-confirmation", default="")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    if args.discover:
        discovery = discover_read_only()
        if args.output is not None:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            write_json(args.output, discovery)
        return
    output = args.output or (TOPIC_ROOT / "evidence" / "acceptance_automation" /
                             datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S_utc"))
    if output.exists():
        raise SystemExit(f"output already exists: {output}")
    if args.dry_run:
        summary = run_dry(output)
        print("G_DRY_RUN_COMPLETE", summary["overall_verdict"], output)
    elif args.dry_run_self_test:
        dry_self_test(output)
        print("G_ACCEPTANCE_AUTOMATION_READY", output)
    else:
        if args.config is None:
            raise SystemExit("--config is required with --run-real")
        summary = run_real(args.config, args.human_confirmation, output)
        print("G_REAL_ACQUISITION_COMPLETE", summary["overall_verdict"], output)


if __name__ == "__main__":
    main()
