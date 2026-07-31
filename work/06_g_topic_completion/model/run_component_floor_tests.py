#!/usr/bin/env python3
"""Host-vector tests for the calibrated 4.5 mVpk component floor."""
from __future__ import annotations

import re
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from scipy.signal import lfilter

from g_measurement import FFT_N, FS, FS_IN, INPUT_SAMPLES


ROOT = Path(__file__).resolve().parents[1]


def pack24(values: np.ndarray) -> np.ndarray:
    return (values.astype(np.int64) & 0xFFFFFF).astype(np.uint64)


def build_host() -> Path:
    exe = ROOT / "generated" / "host_test" / "g_component_floor_host.exe"
    exe.parent.mkdir(parents=True, exist_ok=True)
    command = [
        "gcc", "-O2", "-std=c99", "-Wall", "-Wextra",
        f"-I{ROOT / 'tests' / 'host'}", f"-I{ROOT / 'sw' / 'src'}",
        str(ROOT / "tests" / "host" / "test_g_measurement.c"),
        str(ROOT / "sw" / "src" / "g_measurement.c"),
        str(ROOT / "sw" / "src" / "g_calibration.c"),
        "-lm", "-o", str(exe),
    ]
    subprocess.run(command, check=True)
    return exe


def run_vector(exe: Path, directory: Path, name: str,
               tones: list[tuple[float, float, float]]) -> tuple[int, str]:
    n = np.arange(INPUT_SAMPLES)
    raw = np.zeros(INPUT_SAMPLES, dtype=np.float64)
    for frequency_hz, peak_code, phase_rad in tones:
        raw += peak_code * np.sin(2.0 * np.pi * frequency_hz * n / FS_IN + phase_rad)
    raw_i = np.rint(raw).astype(np.int32)
    coeff = np.loadtxt(ROOT / "coeffs" / "g_r20_q17.txt", dtype=np.int64)
    accumulated = lfilter(coeff.astype(np.float64), [1.0], raw_i.astype(np.float64))
    decimated = accumulated[19::20]
    filtered = np.floor((decimated + 65536.0) / 131072.0).astype(np.int32)[16:]
    spectrum = np.fft.fft(filtered.astype(np.float64))
    maximum = max(np.max(np.abs(spectrum.real)), np.max(np.abs(spectrum.imag)), 1.0)
    scale = (2**22 - 1) / maximum
    real_q = np.rint(spectrum.real * scale).astype(np.int64)
    imag_q = np.rint(spectrum.imag * scale).astype(np.int64)
    words = pack24(real_q) | (pack24(imag_q) << 24)
    raw_path = directory / f"{name}_raw.bin"
    filtered_path = directory / f"{name}_filtered.bin"
    fft_path = directory / f"{name}_fft.bin"
    raw_i.tofile(raw_path)
    filtered.tofile(filtered_path)
    words.tofile(fft_path)
    result = subprocess.run(
        [str(exe), str(raw_path), str(filtered_path), str(fft_path)],
        text=True, capture_output=True, check=False,
    )
    return result.returncode, result.stdout.strip()


def run_upper_edge_bin_injection(exe: Path, directory: Path) -> tuple[int, str]:
    """Put all coarse FFT energy in bin 1639 while the time record is 500 kHz."""
    n = np.arange(FFT_N)
    raw = np.zeros(INPUT_SAMPLES, dtype=np.int32)
    filtered = np.rint(
        30.0 * np.sin(2.0 * np.pi * 500_000.0 * n / FS + 0.2)
    ).astype(np.int32)
    words = np.zeros(FFT_N, dtype=np.uint64)
    words[1639] = np.uint64((1 << 22) - 1)
    raw_path = directory / "upper_edge_bin_raw.bin"
    filtered_path = directory / "upper_edge_bin_filtered.bin"
    fft_path = directory / "upper_edge_bin_fft.bin"
    raw.tofile(raw_path)
    filtered.tofile(filtered_path)
    words.tofile(fft_path)
    result = subprocess.run(
        [str(exe), str(raw_path), str(filtered_path), str(fft_path)],
        text=True, capture_output=True, check=False,
    )
    return result.returncode, result.stdout.strip()


def run_upper_edge_divisor_pressure(exe: Path, directory: Path) -> tuple[int, str]:
    """Rank twelve false subharmonics ahead of the true 500 kHz candidate."""
    n = np.arange(FFT_N)
    raw = np.zeros(INPUT_SAMPLES, dtype=np.int32)
    filtered = np.rint(
        30.0 * np.sin(2.0 * np.pi * 500_000.0 * n / FS + 0.2)
    ).astype(np.int32)
    words = np.zeros(FFT_N, dtype=np.uint64)
    edge_value = (1 << 22) - 1
    words[1639] = np.uint64(edge_value)
    for divisor in range(2, 14):
        frequency_hz = 500_000.0 / divisor
        bin_index = int(round(frequency_hz * FFT_N / FS))
        words[bin_index] = np.uint64(round(edge_value * 0.012))
    raw_path = directory / "upper_edge_divisor_pressure_raw.bin"
    filtered_path = directory / "upper_edge_divisor_pressure_filtered.bin"
    fft_path = directory / "upper_edge_divisor_pressure_fft.bin"
    raw.tofile(raw_path)
    filtered.tofile(filtered_path)
    words.tofile(fft_path)
    result = subprocess.run(
        [str(exe), str(raw_path), str(filtered_path), str(fft_path)],
        text=True, capture_output=True, check=False,
    )
    return result.returncode, result.stdout.strip()


def parse(output: str) -> tuple[float, dict[int, float]]:
    f1_match = re.search(r"f1=([-+0-9.eE]+)", output)
    if not f1_match:
        raise AssertionError(f"missing f1: {output}")
    components = {
        int(harmonic): float(value)
        for harmonic, value in re.findall(r"mvh(\d+)=([-+0-9.eE]+)", output)
    }
    return float(f1_match.group(1)), components


def main() -> None:
    exe = build_host()
    rows: list[str] = []
    with tempfile.TemporaryDirectory() as temp:
        directory = Path(temp)

        rc, output = run_vector(exe, directory, "lower_spur", [
            (10_000.0, 3.0, 0.1),
            (50_000.0, 30.0, -0.4),
            (150_000.0, 20.0, 0.8),
        ])
        if rc != 0:
            raise AssertionError(output)
        f1, components = parse(output)
        if abs(f1 - 50_000.0) > 1_000.0:
            raise AssertionError(f"sub-4.5mV lower spur became fundamental: {output}")
        if not components or min(components.values()) < 4.5:
            raise AssertionError(f"sub-threshold component leaked: {output}")
        rows.append("LOWER_SPUR_REJECT_PASS " + output)

        rc, output = run_vector(exe, directory, "weak_harmonic", [
            (50_000.0, 30.0, -0.2),
            (100_000.0, 3.0, 0.7),
        ])
        if rc != 0:
            raise AssertionError(output)
        f1, components = parse(output)
        if abs(f1 - 50_000.0) > 1_000.0 or set(components) != {1}:
            raise AssertionError(f"weak harmonic not removed: {output}")
        rows.append("WEAK_HARMONIC_REJECT_PASS " + output)

        rc, output = run_vector(exe, directory, "above_floor", [(10_000.0, 5.0, 0.3)])
        if rc != 0:
            raise AssertionError(output)
        _, components = parse(output)
        if 1 not in components or components[1] < 5.0:
            raise AssertionError(f"above-floor signal rejected: {output}")
        rows.append("ABOVE_FLOOR_ACCEPT_PASS " + output)

        rc, output = run_vector(exe, directory, "below_floor_only", [(10_000.0, 3.0, 0.3)])
        if rc == 0 or "FAIL rc=-4" not in output:
            raise AssertionError(f"below-floor-only signal not classified as noise: rc={rc} {output}")
        rows.append("BELOW_FLOOR_NO_SIGNAL_PASS " + output)

        rc, output = run_upper_edge_bin_injection(exe, directory)
        if rc != 0:
            raise AssertionError(f"500kHz guard-bin candidate rejected: rc={rc} {output}")
        f1, components = parse(output)
        if abs(f1 - 500_000.0) > 1.0 or f1 > 500_000.0 or 1 not in components:
            raise AssertionError(f"500kHz bounded refinement failed: {output}")
        rows.append("UPPER_EDGE_GUARD_BIN_ACCEPT_PASS " + output)

        rc, output = run_upper_edge_divisor_pressure(exe, directory)
        if rc != 0:
            raise AssertionError(f"500kHz candidate exhausted by false divisors: rc={rc} {output}")
        f1, components = parse(output)
        if abs(f1 - 500_000.0) > 1.0 or 1 not in components:
            raise AssertionError(f"500kHz divisor-pressure recovery failed: {output}")
        rows.append("UPPER_EDGE_DIVISOR_PRESSURE_PASS " + output)

    rows.append("G_COMPONENT_FLOOR_VECTOR_PASS cases=6 threshold_mvpk=4.500")
    report = ROOT / "reports" / "G_COMPONENT_FLOOR_TESTS.txt"
    report.write_text("\n".join(rows) + "\n", encoding="utf-8")
    print(rows[-1])


if __name__ == "__main__":
    main()
