"""Deterministically design and quantize REFERENCE_LPF_63_V1."""

from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
import scipy
from scipy import signal

from deterministic_json import dump_json, load_json, sha256_file


TOOL_VERSION = "1.0.0"


def round_ties_away(value: float) -> int:
    return int(math.copysign(math.floor(abs(value) + 0.5), value)) if value else 0


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    parser = argparse.ArgumentParser()
    parser.add_argument("--profile", type=Path, default=root / "work/04_m4_dc_fir/config/reference_lpf_63_v1.json")
    parser.add_argument("--output-dir", type=Path, default=root / "work/04_m4_dc_fir/coeffs")
    args = parser.parse_args()
    profile = load_json(args.profile)
    design = profile["design"]
    if profile["fir_taps"] % 2 != 1 or profile["symmetry_type"] != "TYPE_I":
        raise RuntimeError("REFERENCE_LPF_63_V1 must be odd-tap Type-I")
    if profile["quantization_rounding"] != "ROUND_TO_NEAREST_TIES_AWAY_FROM_ZERO":
        raise RuntimeError("unsupported quantization rule")
    np.random.seed(int(design["random_seed"]))
    coeff_float = signal.remez(
        int(profile["fir_taps"]),
        design["bands_norm_f_over_fs"],
        design["desired"],
        weight=design["weights"],
        fs=1.0,
        maxiter=int(design["max_iterations"]),
        grid_density=int(design["grid_density"]),
    )
    scale = 1 << int(profile["coef_frac_w"])
    coeff_int = [round_ties_away(float(value) * scale) for value in coeff_float]
    center = (len(coeff_int) - 1) // 2
    coeff_int[center] += scale - sum(coeff_int)
    limit_lo = -(1 << (int(profile["coef_w"]) - 1))
    limit_hi = (1 << (int(profile["coef_w"]) - 1)) - 1
    if any(value < limit_lo or value > limit_hi for value in coeff_int):
        raise RuntimeError("coefficient width overflow")
    if coeff_int != list(reversed(coeff_int)):
        raise RuntimeError("quantized coefficients lost Type-I symmetry")

    args.output_dir.mkdir(parents=True, exist_ok=True)
    txt_path = args.output_dir / "fir_coefficients.txt"
    txt_path.write_text("\n".join(str(value) for value in coeff_int) + "\n", encoding="utf-8", newline="\n")
    coe_path = args.output_dir / "fir_coefficients.coe"
    coe_path.write_text(
        "memory_initialization_radix=10;\n"
        + "memory_initialization_vector=\n"
        + ",\n".join(str(value) for value in coeff_int)
        + ";\n",
        encoding="utf-8",
        newline="\n",
    )
    float_path = args.output_dir / "fir_coefficients_float.txt"
    float_path.write_text(
        "\n".join(format(float(value), ".17g") for value in coeff_float) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    x_max_abs_placeholder = 1 << 16
    l1 = sum(abs(value) for value in coeff_int)
    manifest = {
        "actual_quantized_gain": sum(coeff_int) / scale,
        "center_tap_index": center,
        "coef_frac_w": int(profile["coef_frac_w"]),
        "coef_l1_norm_int": l1,
        "coef_sum_int": sum(coeff_int),
        "coef_w": int(profile["coef_w"]),
        "coefficients_int": coeff_int,
        "design_library": "scipy",
        "design_library_version": scipy.__version__,
        "design_method": design["method"],
        "fir_taps": len(coeff_int),
        "float_coefficients_sha256": sha256_file(float_path),
        "integer_coefficients_sha256": sha256_file(txt_path),
        "profile_name": profile["profile_name"],
        "quantization_rounding": profile["quantization_rounding"],
        "random_seed": int(design["random_seed"]),
        "source_profile_sha256": sha256_file(args.profile),
        "symmetry_type": profile["symmetry_type"],
        "tool_version": TOOL_VERSION,
        "width_bound_note": "ACC_ABS_BOUND is finalized by calc_fixed_widths.py using FIR_IN_W; placeholder input absolute bound is not used as a frozen result.",
        "x_max_abs_placeholder": x_max_abs_placeholder,
    }
    dump_json(args.output_dir / "fir_coefficients_manifest.json", manifest)
    print(f"M4_COEFFICIENT_GENERATION_PASS taps={len(coeff_int)} sha256={manifest['integer_coefficients_sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
