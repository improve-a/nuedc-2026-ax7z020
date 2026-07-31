"""Generate deterministic ROMs and representative RTL vectors."""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np

from dac_formatter import format_sample
from ddc import mix_fixed
from decimator import quantized_coefficients
from fixed_point import signed_to_bits
from nco import phase_increment, q15_lut


SEED = 0x57A57


def main() -> int:
    base = Path(__file__).resolve().parents[1]
    vectors = base / "vectors"
    vectors.mkdir(parents=True, exist_ok=True)
    lut = q15_lut(8)
    (vectors / "nco_sin_q15_256.hex").write_text("".join(f"{signed_to_bits(value, 16):04X}\n" for value in lut), encoding="ascii")
    coeffs = quantized_coefficients()
    (vectors / "decim4_lpf_q17.hex").write_text("".join(f"{signed_to_bits(value, 18):05X}\n" for value in coeffs), encoding="ascii")
    hann = np.hanning(1024)
    hann_q15 = [min(32767, max(-32768, int(round(value * (1 << 15))))) for value in hann]
    (vectors / "hann_q15_1024.hex").write_text("".join(f"{signed_to_bits(value, 16):04X}\n" for value in hann_q15), encoding="ascii")

    rng = np.random.default_rng(SEED)
    samples = rng.integers(-2048, 2048, size=128, endpoint=False).astype(int).tolist()
    inc = phase_increment(3_125_000.0, 50_000_000.0)
    i_values, q_values, overflow = mix_fixed(samples, inc)
    ddc_rows = [f"{sample} {i_value} {q_value} {int(flag)}" for sample, i_value, q_value, flag in zip(samples, i_values, q_values, overflow)]
    (vectors / "ddc_vectors.txt").write_text("\n".join(ddc_rows) + "\n", encoding="ascii")
    dac_inputs = [-20000, -8192, -1, 0, 1, 8191, 20000]
    dac_rows = [f"{value} {format_sample(value).code:04X} {int(format_sample(value).overflow)}" for value in dac_inputs]
    (vectors / "dac_vectors.txt").write_text("\n".join(dac_rows) + "\n", encoding="ascii")
    metadata = {
        "seed": SEED,
        "phase_increment": inc,
        "sample_rate_hz": 50_000_000,
        "nco_lut_sha_input": "Q1.15 round-nearest ties-away; 256 uniform phase entries",
        "decimator": {"profile_id": 1, "ratio": 4, "taps": 31, "coefficient_frac": 17, "coefficient_sum": sum(coeffs)},
        "hann": {"length": 1024, "coefficient_width": 16, "coefficient_frac": 15},
    }
    (vectors / "vector_manifest.json").write_text(json.dumps(metadata, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print("M5M7_VECTOR_GENERATION_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

