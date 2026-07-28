"""Check the quantized FIR response in F_OVER_FS and derived Hz units."""

from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
from scipy import signal

from deterministic_json import dump_json, load_json, sha256_file


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    parser = argparse.ArgumentParser()
    parser.add_argument("--profile", type=Path, default=root / "work/04_m4_dc_fir/config/reference_lpf_63_v1.json")
    parser.add_argument("--coeff-manifest", type=Path, default=root / "work/04_m4_dc_fir/coeffs/fir_coefficients_manifest.json")
    parser.add_argument("--platform", type=Path, default=root / "work/04_m4_dc_fir/config/m4_platform_profile_v1.json")
    parser.add_argument("--output", type=Path, default=root / "work/04_m4_dc_fir/reports/M4_FIR_RESPONSE.json")
    args = parser.parse_args()
    profile = load_json(args.profile)
    coeff = load_json(args.coeff_manifest)
    platform = load_json(args.platform)
    fs_hz = platform["fields"]["CANONICAL_EFFECTIVE_SAMPLE_RATE_HZ"]["resolved_value"]
    scale = 1 << int(coeff["coef_frac_w"])
    taps = np.asarray(coeff["coefficients_int"], dtype=np.float64) / scale
    frequency, response = signal.freqz(taps, worN=262144, fs=1.0)
    magnitude = np.abs(response)
    db = 20.0 * np.log10(np.maximum(magnitude, np.finfo(float).tiny))
    pass_mask = frequency <= float(profile["passband_edge_norm_fs"])
    stop_mask = frequency >= float(profile["stopband_edge_norm_fs"])
    pass_db = db[pass_mask]
    stop_db = db[stop_mask]
    ripple = float(np.max(pass_db) - np.min(pass_db))
    stop_atten = float(-np.max(stop_db))
    symmetry = coeff["coefficients_int"] == list(reversed(coeff["coefficients_int"]))
    passed = (
        ripple <= float(profile["passband_ripple_max_db"])
        and stop_atten >= float(profile["stopband_attenuation_min_db"])
        and symmetry
        and math.isclose(float(coeff["actual_quantized_gain"]), float(profile["target_gain"]), abs_tol=1.0 / scale)
    )
    report = {
        "actual_quantized_gain": coeff["actual_quantized_gain"],
        "coefficient_manifest_sha256": sha256_file(args.coeff_manifest),
        "frequency_normalization": "F_OVER_FS",
        "pass": passed,
        "passband_edge_hz": float(profile["passband_edge_norm_fs"]) * fs_hz,
        "passband_edge_norm_fs": profile["passband_edge_norm_fs"],
        "passband_ripple_db": ripple,
        "passband_ripple_limit_db": profile["passband_ripple_max_db"],
        "sample_rate_hz": fs_hz,
        "stopband_attenuation_db": stop_atten,
        "stopband_attenuation_min_db": profile["stopband_attenuation_min_db"],
        "stopband_edge_hz": float(profile["stopband_edge_norm_fs"]) * fs_hz,
        "stopband_edge_norm_fs": profile["stopband_edge_norm_fs"],
        "type_i_symmetry_pass": symmetry,
    }
    dump_json(args.output, report)
    print(
        f"{'M4_FIR_RESPONSE_PASS' if passed else 'M4_FIR_RESPONSE_FAIL'} "
        f"ripple_db={ripple:.9f} stop_atten_db={stop_atten:.9f}"
    )
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
