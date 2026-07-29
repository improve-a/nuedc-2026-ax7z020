#!/usr/bin/env python3
"""Design and characterize the frozen G-topic R20 FIR."""

from __future__ import annotations

import csv
import hashlib
import json
from pathlib import Path

import numpy as np
from scipy.signal import freqz, remez

FS_IN = 50_000_000.0
FS_OUT = 2_500_000.0
DECIMATION = 20
NUM_TAPS = 321
PASS_HZ = 500_000.0
STOP_HZ = 1_000_000.0
COEFF_FRAC = 17


def design() -> tuple[np.ndarray, np.ndarray]:
    coeff = remez(
        NUM_TAPS,
        [0.0, PASS_HZ, STOP_HZ, FS_IN / 2.0],
        [1.0, 0.0],
        weight=[1.0, 3.0],
        fs=FS_IN,
        maxiter=200,
    )
    q_int = np.rint(coeff * (1 << COEFF_FRAC)).astype(np.int64)
    if np.max(np.abs(q_int)) >= (1 << 17):
        raise RuntimeError("Q1.17 coefficient overflow")
    return coeff, q_int


def metrics(coeff: np.ndarray) -> dict[str, float]:
    f, h = freqz(coeff, worN=1_048_576, fs=FS_IN)
    mag = np.abs(h)
    pb = mag[f <= PASS_HZ]
    sb = mag[f >= STOP_HZ]
    at_1m = mag[np.argmin(np.abs(f - STOP_HZ))]
    at_5m = mag[np.argmin(np.abs(f - 5_000_000.0))]
    return {
        "passband_ripple_db": float(20.0 * np.log10(pb.max() / pb.min())),
        "stopband_attenuation_db": float(-20.0 * np.log10(sb.max())),
        "attenuation_at_1mhz_db": float(-20.0 * np.log10(max(at_1m, 1e-300))),
        "attenuation_at_5mhz_db": float(-20.0 * np.log10(max(at_5m, 1e-300))),
        "dc_gain_db": float(20.0 * np.log10(mag[0])),
    }


def main() -> None:
    root = Path(__file__).resolve().parents[1]
    coeff_dir = root / "coeffs"
    report_dir = root / "reports"
    coeff_dir.mkdir(parents=True, exist_ok=True)
    report_dir.mkdir(parents=True, exist_ok=True)

    floating, q_int = design()
    quantized = q_int.astype(np.float64) / (1 << COEFF_FRAC)
    float_metrics = metrics(floating)
    quant_metrics = metrics(quantized)

    txt = coeff_dir / "g_r20_q17.txt"
    txt.write_text("\n".join(str(int(v)) for v in q_int) + "\n", encoding="ascii")
    (coeff_dir / "g_r20_q17.coe").write_text(
        "radix=10;\ncoefdata=\n" + ",\n".join(str(int(v)) for v in q_int) + ";\n",
        encoding="ascii",
    )
    vector = ",".join(str(int(v)) for v in q_int)
    (coeff_dir / "g_r20_q17_vector.tcl").write_text(
        "set g_r20_coeff_vector {" + vector + "}\n", encoding="ascii"
    )

    f, h = freqz(quantized, worN=131_072, fs=FS_IN)
    with (report_dir / "G_FILTER_RESPONSE_Q17.csv").open("w", newline="", encoding="ascii") as fp:
        writer = csv.writer(fp)
        writer.writerow(["frequency_hz", "magnitude_db"])
        for freq, value in zip(f, h):
            writer.writerow([f"{freq:.6f}", f"{20*np.log10(max(abs(value),1e-300)):.9f}"])

    manifest = {
        "profile": "G_MEASURE_PROFILE",
        "fs_input_hz": int(FS_IN),
        "decimation": DECIMATION,
        "fs_effective_hz": int(FS_OUT),
        "fft_n": 8192,
        "fft_bin_spacing_hz": FS_OUT / 8192.0,
        "num_taps": NUM_TAPS,
        "coefficient_format": "signed Q1.17",
        "group_delay_input_samples": (NUM_TAPS - 1) // 2,
        "group_delay_us": ((NUM_TAPS - 1) / 2) / FS_IN * 1e6,
        "warmup_output_samples_discarded": 16,
        "input_samples_per_capture": 164160,
        "fir_outputs_per_capture": 8208,
        "analysis_samples": 8192,
        "float": float_metrics,
        "quantized": quant_metrics,
        "coeff_sha256": hashlib.sha256(txt.read_bytes()).hexdigest(),
        "requirements": {
            "passband_ripple_db_max": 0.05,
            "stopband_start_hz": 1_000_000,
            "stopband_attenuation_db_min": 60.0,
        },
    }
    if quant_metrics["passband_ripple_db"] > 0.05:
        raise RuntimeError("quantized passband ripple gate failed")
    if quant_metrics["stopband_attenuation_db"] < 60.0:
        raise RuntimeError("quantized stopband attenuation gate failed")
    (report_dir / "G_FILTER_DESIGN_RESULT.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )
    print("G_FILTER_DESIGN_PASS")
    print(json.dumps(manifest["quantized"], sort_keys=True))


if __name__ == "__main__":
    main()

