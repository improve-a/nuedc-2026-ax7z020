"""Derive A1/A3 DC and FIR widths without hand-maintained derived fields."""

from __future__ import annotations

import argparse
import math
from pathlib import Path

from deterministic_json import dump_json, load_json, sha256_file


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    parser = argparse.ArgumentParser()
    parser.add_argument("--platform", type=Path, default=root / "work/04_m4_dc_fir/config/m4_platform_profile_v1.json")
    parser.add_argument("--dc", type=Path, default=root / "work/04_m4_dc_fir/config/reference_dc_v1.json")
    parser.add_argument("--fir", type=Path, default=root / "work/04_m4_dc_fir/config/reference_lpf_63_v1.json")
    parser.add_argument("--coeff", type=Path, default=root / "work/04_m4_dc_fir/coeffs/fir_coefficients_manifest.json")
    parser.add_argument("--output", type=Path, default=root / "work/04_m4_dc_fir/config/m4_fixed_point_v1.json")
    parser.add_argument("--report", type=Path, default=root / "work/04_m4_dc_fir/reports/M4_FIXED_POINT_REPORT.md")
    args = parser.parse_args()
    platform = load_json(args.platform)
    dc = load_json(args.dc)
    fir = load_json(args.fir)
    coeff = load_json(args.coeff)
    in_w = int(platform["fields"]["CANONICAL_DATA_W"]["resolved_value"])
    fs = int(platform["fields"]["CANONICAL_EFFECTIVE_SAMPLE_RATE_HZ"]["resolved_value"])
    k = int(dc["dc_shift_k"])
    frac = int(dc["dc_frac_w"])
    guard = int(dc["dc_guard_w"])
    if k < 1 or frac < k or guard < 1:
        raise RuntimeError("DC width constraints violated")
    state_w = in_w + frac + guard
    error_w = state_w + 1
    delta_w = error_w
    update_w = state_w + 2
    dc_out_w = in_w + 1
    epsilon = float(dc["dc_warmup_residual_ppm"]) / 1_000_000.0
    warmup = math.ceil(math.log(epsilon) / math.log(1.0 - 2.0 ** (-k)))
    residual_bound_codes = 2.0 ** (k - 1 - frac)
    fc_hz = fs / (2.0 * math.pi * (2**k))

    fir_in_w = dc_out_w
    x_max_abs = 1 << (fir_in_w - 1)
    l1 = int(coeff["coef_l1_norm_int"])
    acc_abs_bound = x_max_abs * l1
    acc_w_min = 1 + acc_abs_bound.bit_length()
    # FIR Compiler 7.2 integer-coefficient Full_Precision fixes its output
    # to the mathematical minimum width. A separate guard bit cannot be
    # requested without leaving Full_Precision mode.
    fir_acc_guard_w = 0
    acc_w = acc_w_min + fir_acc_guard_w
    m4_out_w = 18
    if m4_out_w < fir_in_w:
        raise RuntimeError("M4_OUT_W violates RAW/DC_ONLY lossless rule")
    result = {
        "acc_abs_bound": acc_abs_bound,
        "acc_frac_w": int(fir["coef_frac_w"]),
        "acc_w": acc_w,
        "acc_w_min": acc_w_min,
        "canonical_data_w": in_w,
        "coef_frac_w": int(fir["coef_frac_w"]),
        "coef_l1_norm_int": l1,
        "coef_sum_int": int(coeff["coef_sum_int"]),
        "coef_w": int(fir["coef_w"]),
        "dc_cutoff_reference_hz": fc_hz,
        "dc_delta_w": delta_w,
        "dc_error_w": error_w,
        "dc_frac_w": frac,
        "dc_out_w": dc_out_w,
        "dc_residual_bound_adc_codes": residual_bound_codes,
        "dc_state_w": state_w,
        "dc_update_w": update_w,
        "dc_warmup_samples": warmup,
        "fir_acc_guard_w": fir_acc_guard_w,
        "fir_in_w": fir_in_w,
        "fir_output_shift": int(fir["fir_output_shift"]),
        "m4_out_w": m4_out_w,
        "rounding": "ROUND_TO_NEAREST_TIES_AWAY_FROM_ZERO",
        "saturation": "SIGNED_TWOS_COMPLEMENT_SATURATION",
        "source_hashes": {
            "coefficients": sha256_file(args.coeff),
            "dc_profile": sha256_file(args.dc),
            "fir_profile": sha256_file(args.fir),
            "platform_profile": sha256_file(args.platform),
        },
        "x_max_abs": x_max_abs,
    }
    dump_json(args.output, result)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(
        "\n".join(
            [
                "# M4 Fixed-Point Report",
                "",
                f"- `CANONICAL_DATA_W={in_w}`; `INPUT_FRAC_W=0`.",
                f"- DC: `STATE_W={state_w}`, `ERROR_W={error_w}`, `DELTA_W={delta_w}`, `DC_UPDATE_W={update_w}`, `DC_OUT_W={dc_out_w}`.",
                f"- Reference DC cutoff: `{fc_hz:.9f} Hz` at `Fs={fs} Hz`.",
                f"- DC warmup: `{warmup}` accepted enabled samples for `{dc['dc_warmup_residual_ppm']} ppm` residual target.",
                f"- DC fixed residual bound: `< {residual_bound_codes:.9f} ADC code`.",
                f"- FIR: `FIR_IN_W={fir_in_w}`, `COEF_W={fir['coef_w']}`, `COEF_FRAC_W={fir['coef_frac_w']}`.",
                f"- `COEF_L1_NORM_INT={l1}`, `ACC_ABS_BOUND={acc_abs_bound}`, `ACC_W_MIN={acc_w_min}`, `ACC_W={acc_w}` (Vivado FIR Compiler full precision).",
                f"- Frozen `M4_OUT_W={m4_out_w}`; RAW and DC_ONLY are lossless sign extensions.",
                "- All discarded fractional bits use nearest/ties-away-from-zero; all narrowing uses signed two's-complement saturation.",
                "",
            ]
        ),
        encoding="utf-8",
        newline="\n",
    )
    print(f"M4_FIXED_WIDTHS_PASS M4_OUT_W={m4_out_w} ACC_W={acc_w}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
