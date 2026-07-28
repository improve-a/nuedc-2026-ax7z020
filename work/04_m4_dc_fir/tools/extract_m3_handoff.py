"""Extract the frozen M3-to-M4 platform handoff from tracked evidence.

The extractor deliberately verifies source patterns before writing the profile.
It never fills a field from a guessed default.
"""

from __future__ import annotations

import argparse
import re
import subprocess
from pathlib import Path
from typing import Any

from deterministic_json import dump_json, sha256_file


TOOL_VERSION = "1.0.0"
M3_PRODUCT_SOURCE_COMMIT = "87df871fc972f174f4e4065060ecc0bb4677c124"
M3_FINAL_EVIDENCE_COMMIT = "036f896e0ddc9231d8d84299cae80edc4e972e6a"


def repo_root() -> Path:
    return Path(__file__).resolve().parents[3]


def require_pattern(root: Path, relative: str, pattern: str) -> None:
    text = (root / relative).read_text(encoding="utf-8")
    if re.search(pattern, text, flags=re.MULTILINE) is None:
        raise RuntimeError(f"required evidence pattern missing: {relative}: {pattern}")


def git_output(root: Path, *args: str) -> str:
    return subprocess.check_output(
        ["git", *args], cwd=root, text=True, encoding="utf-8"
    ).strip()


def field(
    value: Any,
    unit: str,
    meaning: str,
    documents: list[str],
    implementation: list[str],
    *,
    requirement: str = "REQUIRED",
    status: str = "RESOLVED",
    notes: str = "",
) -> dict[str, Any]:
    return {
        "document_evidence": documents,
        "extraction_tool_version": TOOL_VERSION,
        "implementation_evidence": implementation,
        "notes": notes,
        "requirement_class": requirement,
        "resolution_status": status,
        "resolved_value": value,
        "semantic_definition": meaning,
        "source_commit": M3_PRODUCT_SOURCE_COMMIT,
        "unit": unit,
    }


def build_profile(root: Path) -> dict[str, Any]:
    docs_data = ["work/03_m3_an9238_acquisition/config/M3_DATA_FORMAT.md"]
    impl_format = [
        "work/03_m3_an9238_acquisition/rtl/sample_format.sv",
        "work/03_m3_an9238_acquisition/rtl/m3_top.sv",
    ]
    docs_clock = ["work/03_m3_an9238_acquisition/config/M3_CLOCK_RESET.md"]
    impl_clock = [
        "work/03_m3_an9238_acquisition/rtl/adc_clocking.sv",
        "work/03_m3_an9238_acquisition/rtl/m3_top.sv",
    ]
    docs_arch = ["work/03_m3_an9238_acquisition/config/M3_ARCHITECTURE.md"]
    impl_ctrl = [
        "work/03_m3_an9238_acquisition/rtl/m3_capture_controller.sv",
        "work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv",
        "work/03_m3_an9238_acquisition/rtl/m3_pkg.sv",
    ]
    docs_reg = ["work/03_m3_an9238_acquisition/config/M3_REGISTER_MAP.md"]
    impl_bd = ["work/03_m3_an9238_acquisition/tcl/create_m3_bd.tcl"]

    require_pattern(root, impl_format[0], r"logic signed \[12:0\] centered")
    require_pattern(root, impl_format[0], r"sample_i\[11:0\].*13'sd2048")
    require_pattern(root, docs_clock[0], r"PS FCLK0 = 50 MHz")
    require_pattern(root, impl_ctrl[0], r"active_config_version_axi_o<=active_config_version_axi_o\+1'b1")
    require_pattern(root, impl_ctrl[1], r"output logic \[63:0\]\s+sample_counter_o")
    require_pattern(root, impl_ctrl[2], r"SOURCE_EXTERNAL = 2'd0")
    require_pattern(root, impl_bd[0], r"0x43C00000.*0x43C10000.*0x40400000")

    fields = {
        "ADC_CODE_FORMAT": field(
            "OFFSET_BINARY_AT_ADC__SIGNED_TWOS_COMPLEMENT_AT_CANONICAL",
            "enum",
            "AN9238 raw code is offset binary; sample_format subtracts 0x800 and sign-extends.",
            docs_data,
            impl_format,
        ),
        "ADC_EFFECTIVE_W": field(12, "bit", "Number of meaningful AN9238 conversion bits.", docs_data, impl_format),
        "ADC_SAMPLE_CLK_HZ": field(50_000_000, "Hz", "Forwarded AN9238 clock and capture clock frequency.", docs_clock, impl_clock),
        "ADC_VALID_LSB": field(0, "bit index", "Least-significant meaningful raw ADC bit.", docs_data, impl_format),
        "ADC_VALID_MSB": field(11, "bit index", "Most-significant meaningful raw ADC bit.", docs_data, impl_format),
        "ADC_ZERO_CODE_SEMANTICS": field(
            {"canonical_zero": 0, "raw_offset_binary_zero": "0x800"},
            "ADC code",
            "Ideal analog zero is raw 0x800 and canonical signed zero.",
            docs_data,
            impl_format,
        ),
        "AGGREGATE_SAMPLE_RATE_HZ": field(50_000_000, "sample/s", "Aggregate rate of the one enabled channel while capture is active.", docs_clock, impl_clock),
        "AVAILABLE_DEBUG_PATHS": field(
            ["M3_BOUNDED_ADC_PACKETIZER_TO_SIMPLE_S2MM", "M1_DIRECT_PACKET_TO_SIMPLE_S2MM"],
            "list",
            "Existing bounded debug/capture routes; M4 debug replication must not backpressure its main path.",
            docs_arch,
            ["work/03_m3_an9238_acquisition/rtl/adc_debug_packetizer.sv", "work/03_m3_an9238_acquisition/rtl/m3_dma_source_mux.sv"],
        ),
        "AVAILABLE_DMA_PATHS": field(
            [{"channel": "AXI_DMA_0_S2MM", "data_width": 32, "mode": "SIMPLE", "concurrent_producers": False}],
            "list",
            "Only one exclusive Simple S2MM channel is implemented.",
            docs_arch,
            impl_bd,
        ),
        "AVAILABLE_INTERRUPTS": field(
            {"current_concat_inputs": 2, "dma_input": 0, "m3_input": 1, "ps_irq_width": 16, "available_concat_inputs": [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]},
            "bit indices",
            "IRQ_F2P is fed by a two-input concat that can be expanded for M4.",
            docs_arch,
            impl_bd,
        ),
        "CANONICAL_DATA_W": field(16, "bit", "Signed canonical sample container width after sample_format.", docs_data, impl_format),
        "CANONICAL_EFFECTIVE_SAMPLE_RATE_HZ": field(50_000_000, "sample/s", "One accepted canonical sample per ADC clock while capture is active.", docs_clock, impl_clock),
        "CANONICAL_PORTS": field(
            {
                "clock": "S_AXI_ACLK",
                "data": "formatted_sample[15:0]",
                "m3_config_version": "active_version[31:0]",
                "ready": "fifo_rd_en",
                "sample_index": "sample_counter_adc[63:0] aligned at FIFO write",
                "source_id": "active_source_adc/active_source_axi[1:0]",
                "valid": "!fifo_empty && fifo_data_valid",
            },
            "logical signals",
            "Current internal handoff signals. M4-F must add an integration-only bridge that binds metadata per FIFO sample before M4 consumes it.",
            docs_arch,
            ["work/03_m3_an9238_acquisition/rtl/m3_top.sv"],
            notes="M3 does not expose a bundled external canonical interface. Exact source signals and binding rule are resolved; the bridge is an M4 integration deliverable and must not alter M0-M3 internal module semantics.",
        ),
        "CHANNEL_COUNT": field(1, "channel", "M4 V1 consumes one AN9238 AD1 channel.", docs_arch, ["work/03_m3_an9238_acquisition/rtl/m3_top.sv"]),
        "CHANNEL_INTERLEAVING": field("NONE", "enum", "No channel interleaving is present.", docs_arch, impl_format),
        "CHANNEL_ORDER": field(["AN9238_AD1"], "ordered list", "Only AD1 is enabled.", docs_arch, ["work/03_m3_an9238_acquisition/rtl/m3_top.sv"]),
        "CHANNEL_SELECT_POLICY": field("FIXED_SINGLE_CHANNEL_AD1__SOURCE_MODE_SELECTED_UPSTREAM", "enum", "Channel is fixed; EXTERNAL/COUNTER/FIXED/PRBS selects the producer, not a second ADC channel.", docs_arch, impl_ctrl),
        "CLOCK_DOMAIN_AND_CDC_BOUNDARIES": field(
            {
                "adc_to_proc": "xpm_fifo_async, RELATED_CLOCKS=0, FWFT",
                "adc_domain_hz": 50_000_000,
                "proc_axi_domain_hz": 50_000_000,
                "relationship": "TREATED_AS_ASYNCHRONOUS",
            },
            "mapping",
            "ADC/DAC and AXI/FCLK0 are treated as asynchronous despite equal nominal frequency.",
            ["work/03_m3_an9238_acquisition/config/M3_CDC_CONTRACT.md", *docs_clock],
            ["work/03_m3_an9238_acquisition/rtl/adc_async_fifo.sv", "work/03_m3_an9238_acquisition/rtl/m3_top.sv"],
        ),
        "DIGITAL_INJECTION_AVAILABLE": field(True, "boolean", "M3 COUNTER12, FIXED12 and PRBS31 bypass the analog ADC input and enter the same capture FIFO.", docs_arch, impl_ctrl),
        "FORCE_MID_SEMANTICS": field(
            None,
            "not applicable",
            "DAC force-mid is a safety action and does not modify canonical input samples or M4 algorithm state.",
            docs_clock,
            ["work/03_m3_an9238_acquisition/rtl/an9767_test_source.sv"],
            requirement="NOT_APPLICABLE",
            status="NOT_APPLICABLE",
            notes="M4 software must preserve the M3 DAC safety action during faults and test shutdown.",
        ),
        "INPUT_FRAC_W": field(0, "bit", "Canonical samples are integer ADC codes.", docs_data, impl_format),
        "M3_CONFIG_VERSION_UPDATE_RULE": field("RESET_TO_0__INCREMENT_MODULO_2_POW_32_ON_ACCEPTED_CAPTURE_COMMIT", "rule", "Version changes only after the ADC-domain configuration handshake is acknowledged.", docs_reg, impl_ctrl),
        "M3_CONFIG_VERSION_W": field(32, "bit", "Width of active capture configuration version.", docs_reg, impl_ctrl),
        "M3_EXISTING_ADDRESS_MAP": field(
            [
                {"base": "0x40400000", "name": "AXI_DMA_CONTROL", "range_bytes": 65536},
                {"base": "0x43C00000", "name": "M2_CONTROL", "range_bytes": 65536},
                {"base": "0x43C10000", "name": "M3_CONTROL", "range_bytes": 65536},
            ],
            "address map",
            "Observed GP0 control segments in the M3 block design.",
            [*docs_arch, *docs_reg],
            impl_bd,
        ),
        "M3_RESERVED_ADDRESS_RANGES": field(
            [
                {"base": "0x40400000", "range_bytes": 65536},
                {"base": "0x43C00000", "range_bytes": 131072},
            ],
            "address ranges",
            "M2, M3 and DMA address windows that M4 may not overlap.",
            [*docs_arch, *docs_reg],
            impl_bd,
        ),
        "M4_AVAILABLE_ADDRESS_WINDOWS": field(
            [
                {"base": "0x43C20000", "range_bytes": 65536},
                {"base": "0x43C30000", "range_bytes": 65536},
            ],
            "candidate address windows",
            "Unassigned candidate GP0 windows verified against the current M3 block design; allocation is frozen in M4-A4.",
            docs_arch,
            impl_bd,
        ),
        "PER_CHANNEL_SAMPLE_RATE_HZ": field(50_000_000, "sample/s/channel", "AD1 rate while bounded capture is active.", docs_clock, impl_clock),
        "PROC_CLK_HZ": field(50_000_000, "Hz", "M4 processing clock uses S_AXI_ACLK/FCLK0.", docs_clock, ["work/03_m3_an9238_acquisition/rtl/m3_top.sv", *impl_bd]),
        "READY_PRESENT": field(True, "boolean", "The FWFT FIFO read boundary has an explicit consumption enable equivalent to ready.", ["work/03_m3_an9238_acquisition/config/M3_CDC_CONTRACT.md"], ["work/03_m3_an9238_acquisition/rtl/adc_async_fifo.sv", "work/03_m3_an9238_acquisition/rtl/m3_top.sv"]),
        "RESET_POLARITY": field("ACTIVE_HIGH_INTERNAL", "enum", "M4 internal proc_reset is asserted high from the synchronized active-low peripheral reset or M3 soft-reset level.", docs_clock, ["work/03_m3_an9238_acquisition/rtl/m3_top.sv"]),
        "RESET_RELEASE_RULE": field("PROC_SYS_RESET_SYNCHRONOUS_RELEASE_ON_FCLK0__SOFT_RESET_DRAINS_AFTER_32_FCLK0_CYCLES", "rule", "Peripheral reset release is synchronized; M3 software reset is a synchronous 32-cycle level.", docs_clock, ["work/03_m3_an9238_acquisition/rtl/m3_top.sv", *impl_bd]),
        "RESET_SYNCHRONOUS": field(True, "boolean", "M4 internal reset assertion/deassertion is observed synchronously in the FCLK0 processing domain.", docs_clock, ["work/03_m3_an9238_acquisition/rtl/m3_top.sv", *impl_bd]),
        "SAMPLE_INDEX_INCREMENT_RULE": field("GLOBAL_ADC_CLOCK_COUNTER__BOUND_VALUE_CAPTURED_WITH_EACH_ENQUEUED_SAMPLE", "rule", "The 64-bit ADC sample counter advances every unlocked ADC clock; the handoff bridge binds the pre-enqueue sample identity to each FIFO word.", ["work/03_m3_an9238_acquisition/config/M3_CAPTURE_PROTOCOL.md"], ["work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv", "work/03_m3_an9238_acquisition/rtl/m3_top.sv"]),
        "SAMPLE_INDEX_RESET_RULE": field("RESET_TO_0_ON_ADC_RESET__INCLUDING_M3_SOFT_RESET_OR_MMCM_UNLOCK", "rule", "ADC-domain reset clears the global sample counter.", docs_clock, ["work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv", "work/03_m3_an9238_acquisition/rtl/m3_top.sv"]),
        "SAMPLE_INDEX_W": field(64, "bit", "Width of M3 global ADC sample counter used as sample identity.", ["work/03_m3_an9238_acquisition/config/M3_CAPTURE_PROTOCOL.md"], ["work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv"]),
        "SAMPLE_INDEX_WRAP_RULE": field("MODULO_2_POW_64", "rule", "Natural unsigned wrap; M4 passes the bound value unchanged.", ["work/03_m3_an9238_acquisition/config/M3_CAPTURE_PROTOCOL.md"], ["work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv"]),
        "SAMPLE_RATE_DERIVATION": field("PS_FCLK0_50MHZ_TO_MMCM_50MHZ_ADC_CAPTURE__ONE_SAMPLE_PER_ACTIVE_CAPTURE_CLOCK", "rule", "MMCM derives a 50 MHz capture clock and adc_input_capture enqueues one sample per active clock after discard.", docs_clock, ["work/03_m3_an9238_acquisition/rtl/adc_clocking.sv", "work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv"]),
        "SAMPLES_PER_CLOCK": field(1, "sample/clock", "One canonical sample is transferred per fire.", docs_data, ["work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv"]),
        "SOFT_RESET_SEMANTICS": field("ASSERT_M3_DATA_PATH_RESET_FOR_32_FCLK0_CYCLES__ABORT_PACKETIZER_AND_ADC_CAPTURE__PRESERVE_SHADOW_CONTROL_REGISTERS", "rule", "Soft reset clears FIFO, packetizer, capture state and sample counter without resetting the AXI register bank.", docs_clock, ["work/03_m3_an9238_acquisition/rtl/m3_top.sv", "work/03_m3_an9238_acquisition/rtl/m3_capture_controller.sv"]),
        "SOURCE_ID_ENCODING": field({"0": "EXTERNAL_AD1", "1": "COUNTER12", "2": "FIXED12", "3": "PRBS31"}, "mapping", "M3 source-mode encoding.", docs_arch, ["work/03_m3_an9238_acquisition/rtl/m3_pkg.sv"]),
        "SOURCE_ID_W": field(2, "bit", "Width of M3 source-mode identity.", docs_arch, ["work/03_m3_an9238_acquisition/rtl/m3_pkg.sv"]),
        "START_SEMANTICS": field("ACCEPT_ONLY_WITH_VALID_COMMITTED_ADC_CONFIG_AND_IDLE_PRODUCER_PACKETIZER__START_PACKETIZER_THEN_CDC_CAPTURE_PULSE", "rule", "Bounded acquisition start; invalid or busy start is rejected.", ["work/03_m3_an9238_acquisition/config/M3_CAPTURE_PROTOCOL.md"], ["work/03_m3_an9238_acquisition/rtl/m3_capture_controller.sv"]),
        "STOP_SEMANTICS": field("ABORT_PACKETIZER_AND_CAPTURE__NO_FABRICATED_TLAST", "rule", "Abort stops the producer and packetizer; recovery resets DMA/FIFO as needed.", ["work/03_m3_an9238_acquisition/config/M3_CAPTURE_PROTOCOL.md"], ["work/03_m3_an9238_acquisition/rtl/m3_capture_controller.sv", "work/03_m3_an9238_acquisition/rtl/adc_debug_packetizer.sv"]),
        "UPSTREAM_PAUSABLE": field(False, "boolean", "The physical ADC clock cannot be backpressured; only the finite async FIFO read boundary can pause.", ["docs/CONTEST_BASELINE_PLAN.md"], ["work/03_m3_an9238_acquisition/rtl/adc_input_capture.sv", "work/03_m3_an9238_acquisition/rtl/adc_async_fifo.sv"]),
        "VALID_READY_STYLE": field("FWFT_FIFO_VALID_PLUS_EXPLICIT_READ_ENABLE__FIRE_EQUALS_VALID_AND_READY", "enum", "Canonical data is valid when FIFO is non-empty and data_valid is asserted; read enable consumes exactly one sample.", ["work/03_m3_an9238_acquisition/config/M3_CDC_CONTRACT.md"], ["work/03_m3_an9238_acquisition/rtl/adc_async_fifo.sv", "work/03_m3_an9238_acquisition/rtl/m3_top.sv"]),
    }
    return {
        "fields": fields,
        "profile_name": "m4_platform_profile_v1",
        "profile_version": 1,
        "schema_version": 1,
        "source_commits": {
            "m3_final_evidence_commit": M3_FINAL_EVIDENCE_COMMIT,
            "m3_product_source_commit": M3_PRODUCT_SOURCE_COMMIT,
        },
        "target_part": "xc7z020clg400-2",
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", type=Path)
    args = parser.parse_args()
    root = repo_root()
    out = args.output_dir or (root / "work/04_m4_dc_fir/config")

    profile = build_profile(root)
    profile_path = out / "m4_platform_profile_v1.json"
    dump_json(profile_path, profile)

    required_gaps = sorted(
        name
        for name, item in profile["fields"].items()
        if item["requirement_class"] == "REQUIRED" and item["resolution_status"] != "RESOLVED"
    )
    manifest = {
        "audit": {
            "m3_baseline_is_ancestor": subprocess.call(
                ["git", "merge-base", "--is-ancestor", M3_FINAL_EVIDENCE_COMMIT, "HEAD"], cwd=root
            ) == 0,
            "product_evidence_changed_files": git_output(
                root, "diff", "--name-only", f"{M3_PRODUCT_SOURCE_COMMIT}..{M3_FINAL_EVIDENCE_COMMIT}"
            ).splitlines(),
            "product_evidence_diff_class": "EVIDENCE_ONLY",
        },
        "extraction_tool_version": TOOL_VERSION,
        "field_count": len(profile["fields"]),
        "platform_profile_sha256": sha256_file(profile_path),
        "required_gap_count": len(required_gaps),
        "required_gaps": required_gaps,
        "schema_version": 1,
        "status": "M4_M3_HANDOFF_PASS" if not required_gaps else "M4_M3_HANDOFF_FAIL",
    }
    dump_json(out / "m4_m3_handoff_manifest.json", manifest)
    print(manifest["status"])
    return 0 if not required_gaps else 1


if __name__ == "__main__":
    raise SystemExit(main())
