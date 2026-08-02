#!/usr/bin/env python3
"""Deterministic G-topic digital algorithm and resolution gates."""

from __future__ import annotations

import json
import time
from dataclasses import asdict
from pathlib import Path

import numpy as np

from g_measurement import FS_IN, INPUT_SAMPLES, FrameIdentity, filter_decimate, measure

SEED = 0x47012026


def synth(f1: float, components: list[tuple[int, float, float]], interferer: tuple[float, float] | None = None) -> np.ndarray:
    n = np.arange(INPUT_SAMPLES, dtype=np.float64)
    t = n / FS_IN
    x = np.zeros(INPUT_SAMPLES, dtype=np.float64)
    for harmonic, peak_mv, phase in components:
        x += peak_mv * np.sin(2.0 * np.pi * harmonic * f1 * t + phase)
    if interferer:
        freq, peak_mv = interferer
        x += peak_mv * np.sin(2.0 * np.pi * freq * t + 0.37)
    return x


def expected_upp(components: list[tuple[int, float, float]]) -> float:
    phase = np.linspace(0.0, 2.0 * np.pi, 262_144, endpoint=False)
    x = np.zeros_like(phase)
    for harmonic, peak, phi in components:
        x += peak * np.sin(harmonic * phase + phi)
    return float(np.max(x) - np.min(x))


def run_case(index: int, f1: float, components: list[tuple[int, float, float]], interferer=None) -> dict:
    raw = synth(f1, components, interferer)
    filtered = filter_decimate(raw)
    identity = FrameIdentity(capture_id=0x47000000 + index, frame_id=index, config_version=1)
    result = measure(filtered, identity)
    expected = expected_upp(components)
    by_h = {c.harmonic: c for c in result.components}
    amplitude_errors = []
    for harmonic, peak, _ in components:
        if harmonic not in by_h:
            amplitude_errors.append(float("inf"))
        else:
            amplitude_errors.append(abs(by_h[harmonic].peak_mv - peak))
    return {
        "index": index,
        "f1_expected_hz": f1,
        "f1_measured_hz": result.f1_hz,
        "frequency_error_hz": abs(result.f1_hz - f1),
        "upp_expected_mv": expected,
        "upp_measured_mv": result.upp_mv,
        "upp_error_mv": abs(result.upp_mv - expected),
        "max_component_amplitude_error_mv": max(amplitude_errors),
        "interferer": interferer,
        "measurement": asdict(result),
    }


def main() -> None:
    root = Path(__file__).resolve().parents[1]
    report_dir = root / "reports"
    report_dir.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED)

    cases: list[tuple[float, list[tuple[int, float, float]], tuple[float, float] | None]] = []
    # Requirements 1 and 2, including a stronger harmonic and non-consecutive 3rd/4th harmonics.
    for f1 in (10_000.0, 50_000.0, 100_000.0, 125_000.0, 200_000.0):
        harmonics = [(1, 34.0, float(rng.uniform(-np.pi, np.pi)))]
        if 3 * f1 <= 500_000:
            harmonics.append((3, 46.0, float(rng.uniform(-np.pi, np.pi))))
        if 4 * f1 <= 500_000:
            harmonics.append((4, 18.0, float(rng.uniform(-np.pi, np.pi))))
        cases.append((f1, harmonics, None))
    # Lower/upper band-edge regression: a 250 mVpp 50th harmonic must not
    # replace its weaker 50 mVpp, 10 kHz fundamental.
    cases.append((10_000.0, [(1, 25.0, 0.2), (50, 125.0, -0.7)], None))
    for f1 in (10_000.0, 100_000.0, 250_000.0, 400_000.0, 500_000.0):
        cases.append((f1, [(1, 25.0 if f1 == 500_000 else 55.0, float(rng.uniform(-np.pi, np.pi)))], None))
    # Requirement 3 interference frequencies, including the hardest 50 mVpp wanted signal.
    for fj in (1_000_000.0, 1_200_000.0, 2_000_000.0, 5_000_000.0):
        cases.append((100_000.0, [(1, 25.0, 0.21), (3, 10.0, -0.63)], (fj, 100.0)))
    # Explicit 500 Hz step evidence at low, medium and high frequencies.
    for base in (20_000.0, 200_000.0, 450_000.0):
        for delta in (0.0, 500.0, 1000.0):
            cases.append((base + delta, [(1, 50.0, 0.43)], None))

    started = time.perf_counter()
    results = [run_case(i + 1, *case) for i, case in enumerate(cases)]
    elapsed = time.perf_counter() - started
    max_freq = max(r["frequency_error_hz"] for r in results)
    max_upp = max(r["upp_error_mv"] for r in results)
    max_amp = max(r["max_component_amplitude_error_mv"] for r in results)
    resolution_groups = []
    for base in (20_000.0, 200_000.0, 450_000.0):
        rows = [r for r in results if base <= r["f1_expected_hz"] <= base + 1000.0]
        # Other coverage cases can share the base frequency.  Collapse by
        # expected frequency so the resolution gate evaluates the explicit
        # 0/500/1000 Hz triplet rather than treating duplicates as a step.
        by_expected = {r["f1_expected_hz"]: r["f1_measured_hz"] for r in rows}
        measured = [by_expected[f] for f in sorted(by_expected)]
        resolution_groups.append({"base_hz": base, "measured_hz": measured, "strictly_monotonic": all(b > a for a, b in zip(measured, measured[1:]))})

    gates = {
        "case_count": len(results),
        "frequency_error_le_1khz": max_freq <= 1000.0,
        "upp_error_le_5mv": max_upp <= 5.0,
        "component_amplitude_error_le_5mv": max_amp <= 5.0,
        "resolution_500hz_monotonic": all(g["strictly_monotonic"] for g in resolution_groups),
        "identity_exact": all(r["measurement"]["identity"]["capture_id"] == 0x47000000 + r["index"] for r in results),
    }
    report = {
        "seed": SEED,
        "elapsed_host_seconds": elapsed,
        "max_frequency_error_hz": max_freq,
        "max_upp_error_mv": max_upp,
        "max_component_amplitude_error_mv": max_amp,
        "resolution_groups": resolution_groups,
        "gates": gates,
        "results": results,
    }
    (report_dir / "G_MODEL_TEST_RESULT.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    failed = [name for name, value in gates.items() if name != "case_count" and not value]
    if failed:
        raise SystemExit("G_MODEL_TEST_FAIL " + ",".join(failed))
    print(f"G_MODEL_TEST_PASS cases={len(results)} max_f_err_hz={max_freq:.6f} max_upp_err_mv={max_upp:.6f} max_amp_err_mv={max_amp:.6f}")


if __name__ == "__main__":
    main()
