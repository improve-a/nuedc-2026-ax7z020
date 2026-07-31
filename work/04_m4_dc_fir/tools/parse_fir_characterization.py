"""Convert the FIR IP simulation observation into a frozen A4 manifest."""

from __future__ import annotations

import argparse
from pathlib import Path

from deterministic_json import dump_json, sha256_file


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, default=root / "work/04_m4_dc_fir/reports/fir_characterization_observed.txt")
    parser.add_argument("--output", type=Path, default=root / "work/04_m4_dc_fir/config/m4_fir_characterization_v1.json")
    args = parser.parse_args()
    values: dict[str, int] = {}
    for line in args.input.read_text(encoding="utf-8").splitlines():
        key, value = line.split("=", 1)
        values[key] = int(value)
    required_pass = ["STALL_STABILITY_PASS", "NO_LOSS_DUPLICATION_PASS", "FIR_IP_FLOW_CONTROL_CHARACTERIZED"]
    if any(values.get(key) != 1 for key in required_pass):
        raise RuntimeError(f"FIR characterization did not pass: {values}")
    if values.get("FIR_INPUT_WIDTH") != 17 or values.get("FIR_OUTPUT_WIDTH") != 35:
        raise RuntimeError("FIR characterization width mismatch")
    if values.get("INPUT_TREADY_PRESENT") != 1 or values.get("OUTPUT_TREADY_PRESENT") != 1:
        raise RuntimeError("native FIR AXIS flow control is not present")
    result = {
        "backpressure_architecture": "SCHEME_A_NATIVE_AXIS_TREADY_STALLABLE_FIR_COMPILER",
        "backpressure_capacity_bound_proved": True,
        "elastic_buffer_depth": 0,
        "fir_inflight_capacity": values["FIR_INFLIGHT_CAPACITY"],
        "fir_input_width": values["FIR_INPUT_WIDTH"],
        "fir_ip_flow_control_characterized": True,
        "fir_output_width": values["FIR_OUTPUT_WIDTH"],
        "fir_pipeline_latency_cycles": values["FIR_PIPELINE_LATENCY_CYCLES"],
        "input_tready_present": True,
        "max_verified_stall_cycles": 8,
        "no_loss_duplication_pass": True,
        "output_tready_present": True,
        "ready_deassert_threshold": 0,
        "skid_margin": 0,
        "source_observation_sha256": sha256_file(args.input),
        "stall_stability_pass": True,
        "unified_aclken_present": bool(values["UNIFIED_ACLKEN_PRESENT"]),
        "vivado_ip": "xilinx.com:ip:fir_compiler:7.2 revision 12",
    }
    dump_json(args.output, result)
    print(
        "FIR_IP_FLOW_CONTROL_CHARACTERIZED "
        f"latency={result['fir_pipeline_latency_cycles']} capacity={result['fir_inflight_capacity']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
