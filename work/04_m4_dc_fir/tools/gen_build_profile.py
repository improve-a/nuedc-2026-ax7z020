"""Generate the unique planned M4 build profile from A0-A4 inputs."""

from __future__ import annotations

import argparse
from pathlib import Path

from deterministic_json import dump_json, load_json, sha256_file


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    parser = argparse.ArgumentParser()
    parser.add_argument("--platform", type=Path, default=root / "work/04_m4_dc_fir/config/m4_platform_profile_v1.json")
    parser.add_argument("--dc", type=Path, default=root / "work/04_m4_dc_fir/config/reference_dc_v1.json")
    parser.add_argument("--fir", type=Path, default=root / "work/04_m4_dc_fir/config/reference_lpf_63_v1.json")
    parser.add_argument("--coeff", type=Path, default=root / "work/04_m4_dc_fir/coeffs/fir_coefficients_manifest.json")
    parser.add_argument("--fixed", type=Path, default=root / "work/04_m4_dc_fir/config/m4_fixed_point_v1.json")
    parser.add_argument("--characterization", type=Path, default=root / "work/04_m4_dc_fir/config/m4_fir_characterization_v1.json")
    parser.add_argument("--stream", type=Path, default=root / "work/04_m4_dc_fir/config/m4_stream_plan_v1.json")
    parser.add_argument("--output", type=Path, default=root / "work/04_m4_dc_fir/config/m4_build_profile_v1.json")
    args = parser.parse_args()
    platform = load_json(args.platform)
    dc = load_json(args.dc)
    fir = load_json(args.fir)
    coeff = load_json(args.coeff)
    fixed = load_json(args.fixed)
    char = load_json(args.characterization)
    stream = load_json(args.stream)
    if char["backpressure_architecture"] != stream["backpressure_architecture"]:
        raise RuntimeError("planned backpressure architecture does not match characterization")
    if char["fir_output_width"] != fixed["acc_w"]:
        raise RuntimeError("FIR actual output width does not match ACC_W")
    if char["fir_input_width"] != fixed["fir_in_w"]:
        raise RuntimeError("FIR actual input width does not match FIR_IN_W")
    format_latency = 1
    dc_latency = 1
    quantizer_latency = 1
    nominal_latency = format_latency + dc_latency + char["fir_pipeline_latency_cycles"] + quantizer_latency
    result = {
        "address_plan": stream["address_plan"],
        "algorithm_profiles": {
            "dc": dc,
            "fir": fir,
            "quantized_coefficients": coeff,
        },
        "backpressure": char,
        "build_profile_name": "m4_build_profile_v1",
        "build_profile_version": 1,
        "debug_dma_ownership": stream["debug_dma_ownership"],
        "fixed_point": fixed,
        "latency_plan": {
            "bypass_compensation_depth_cycles": char["fir_pipeline_latency_cycles"],
            "dc_stage_latency_cycles": dc_latency,
            "fir_group_delay_samples": (int(fir["fir_taps"]) - 1) // 2,
            "fir_pipeline_latency_cycles": char["fir_pipeline_latency_cycles"],
            "format_adapter_latency_cycles": format_latency,
            "m4_nominal_latency_cycles": nominal_latency,
            "post_scale_quantizer_latency_cycles": quantizer_latency,
        },
        "platform": {
            "canonical_data_w": platform["fields"]["CANONICAL_DATA_W"]["resolved_value"],
            "digital_injection_available": platform["fields"]["DIGITAL_INJECTION_AVAILABLE"]["resolved_value"],
            "m3_config_version_w": platform["fields"]["M3_CONFIG_VERSION_W"]["resolved_value"],
            "proc_clk_hz": platform["fields"]["PROC_CLK_HZ"]["resolved_value"],
            "ready_present": platform["fields"]["READY_PRESENT"]["resolved_value"],
            "sample_index_w": platform["fields"]["SAMPLE_INDEX_W"]["resolved_value"],
            "sample_rate_hz": platform["fields"]["CANONICAL_EFFECTIVE_SAMPLE_RATE_HZ"]["resolved_value"],
            "source_id_w": platform["fields"]["SOURCE_ID_W"]["resolved_value"],
            "target_part": platform["target_part"],
            "upstream_pausable": platform["fields"]["UPSTREAM_PAUSABLE"]["resolved_value"],
        },
        "register_plan": stream["register_plan"],
        "runtime_contract": {
            "algorithm_state_clear": stream["algorithm_state_clear_semantics"],
            "counter_saturation_rule": stream["counter_saturation_rule"],
            "counter_width": stream["counter_width"],
            "m4_config_version_update_rule": stream["m4_config_version_update_rule"],
            "m4_config_version_w": stream["m4_config_version_w"],
            "same_cycle_priority": stream["same_cycle_priority"],
            "status_clear": stream["status_clear_semantics"],
        },
        "source_hashes": {
            "characterization": sha256_file(args.characterization),
            "coefficients": sha256_file(args.coeff),
            "dc_profile": sha256_file(args.dc),
            "fir_ip_tcl": sha256_file(root / "work/04_m4_dc_fir/generated/fir_ip_config.tcl"),
            "fir_profile": sha256_file(args.fir),
            "fixed_point": sha256_file(args.fixed),
            "platform": sha256_file(args.platform),
            "stream_plan": sha256_file(args.stream),
        },
    }
    dump_json(args.output, result)
    print(
        "M4_BUILD_PROFILE_PASS "
        f"M4_OUT_W={fixed['m4_out_w']} nominal_latency={nominal_latency}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
