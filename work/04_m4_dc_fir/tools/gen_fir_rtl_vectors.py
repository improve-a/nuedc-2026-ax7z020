"""Generate independent full-precision and quantized FIR RTL expectations."""

from __future__ import annotations

import argparse
import json
import random
import sys
from pathlib import Path

MODEL_DIR = Path(__file__).resolve().parents[1] / "model"
sys.path.insert(0, str(MODEL_DIR))
from fixed_point import round_shift, saturate  # noqa: E402


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    m4 = root / "work/04_m4_dc_fir"
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=m4 / "vectors/fir_rtl_vectors.txt")
    args = parser.parse_args()
    coeff = json.loads((m4 / "coeffs/fir_coefficients_manifest.json").read_text(encoding="utf-8"))["coefficients_int"]
    fixed = json.loads((m4 / "config/m4_fixed_point_v1.json").read_text(encoding="utf-8"))
    rng = random.Random(0xF17A4)
    samples = [65535, -65536, 1, -1, 32768, -32768, 0]
    samples += [rng.randint(-65536, 65535) for _ in range(505)]
    history = [0] * len(coeff)
    rows = []
    for index, sample in enumerate(samples):
        history = [sample, *history[:-1]]
        accumulator = sum(c * x for c, x in zip(coeff, history, strict=True))
        rounded = round_shift(accumulator, int(fixed["coef_frac_w"]))
        output, sat_pos, sat_neg = saturate(rounded, int(fixed["m4_out_w"]))
        rows.append(f"{sample} {accumulator} {output} {int(index < 62)} {int(sat_pos)} {int(sat_neg)}")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("\n".join(rows) + "\n", encoding="ascii", newline="\n")
    print(f"M4_FIR_VECTOR_PASS samples={len(rows)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
