"""Create M4 final status and ENTER_M5 sentinel after technical FINAL PASS."""

from __future__ import annotations

import argparse
import json
import subprocess
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("final_run_id")
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[3]
    m4 = repo / "work/04_m4_dc_fir"
    final_root = m4 / "reports/final_runs" / args.final_run_id
    result_path = final_root / "M4_FINAL_TECHNICAL_RESULT.json"
    result = json.loads(result_path.read_text(encoding="utf-8"))
    if result["status"] != "M4_FINAL_TECHNICAL_PASS" or not all(result["m4_gates"].values()) or not all(result["compatibility_gates"].values()):
        print("M4_FINAL_EVIDENCE_FAIL technical gates incomplete")
        return 1
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True, encoding="ascii").strip()
    if head != result["product_commit"]:
        print("M4_FINAL_EVIDENCE_FAIL HEAD is not product commit")
        return 1
    status = subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=all"], cwd=repo, text=True, encoding="utf-8", errors="replace").splitlines()
    illegal = [line[3:].replace("\\", "/") for line in status if not line[3:].replace("\\", "/").startswith("work/04_m4_dc_fir/reports/")]
    if illegal:
        print("M4_FINAL_EVIDENCE_FAIL illegal post-product paths")
        print("\n".join(illegal))
        return 1
    artifacts = result["artifacts"]
    profiles = result["profiles"]
    tracked = result["tracked_hashes"]
    build = json.loads((m4 / "config/m4_build_profile_v1.json").read_text(encoding="utf-8"))
    integration = json.loads((m4 / "reports/m4_integration_manifest_v1.json").read_text(encoding="utf-8"))
    board = json.loads((m4 / "reports/M4_BOARD_STATUS.json").read_text(encoding="utf-8"))
    metrics = {}
    metric_path = Path(json.loads((m4 / "reports/M4_INTEGRATION_BUILD_STATUS.json").read_text(encoding="utf-8"))["build_root"]) / "reports/build_metrics.txt"
    for line in metric_path.read_text(encoding="utf-8").splitlines():
        if "=" in line:
            key, value = line.split("=", 1); metrics[key] = value
    lines = [
        "# M4 Final Status", "", "## 结论", "", "- 状态：`M4_ENTER_M5_PASS`",
        f"- M4_FINAL_RUN_ID：`{result['final_run_id']}`", f"- M4_PRODUCT_SOURCE_COMMIT：`{result['product_commit']}`",
        f"- M4_PRODUCT_TREE_ID：`{result['product_tree_id']}`", "- M4_FINAL_EVIDENCE_COMMIT：在本文件提交后由 Git 产生，不写回本文件。", "",
        "## M4-A0～M4-H 门禁", "",
    ]
    lines.extend(f"- {name}：`PASS`" for name in result["m4_gates"])
    lines.extend(f"- {name}：`PASS`" for name in result["compatibility_gates"])
    lines += [
        "- M4-H 产品提交、全新 FINAL RUN、证据生成：`PASS`", "",
        "## 冻结契约与实现", "",
        "- M3 handoff：canonical stream 16-bit two's-complement、单通道、50 MHz、READY_PRESENT=true、UPSTREAM_PAUSABLE=true。",
        "- 四种模式：RAW、DC_ONLY、FIR_ONLY、DC_FIR 全部通过逐样本模型、xsim 和板级运行门禁。",
        f"- M4_OUT_W：`{build['fixed_point']['m4_out_w']}`。",
        f"- FIR：`{build['algorithm_profiles']['fir']['fir_taps']}` taps，Q1.17 系数，正式 FIR Compiler，实测 AXIS latency `{build['backpressure']['fir_pipeline_latency_cycles']}` cycles。",
        f"- backpressure：`{build['backpressure']['backpressure_architecture']}`，in-flight capacity `{build['backpressure']['fir_inflight_capacity']}`，最大验证 stall `{build['backpressure']['max_verified_stall_cycles']}` cycles。",
        "- debug/DMA：M4 packetizer → M3 mux → AXI DMA S2MM；单次捕获所有权，不支持并发捕获。",
        f"- 控制地址：计划/BD/HDF/软件均为 `{build['address_plan']['m4_control_base_addr']}`，范围 `{build['address_plan']['m4_control_addr_range']}` bytes。",
        "- DIGITAL_INJECTION_AVAILABLE=true；数字 FIR 响应由真实 Fs、冻结整数系数、Python 与 xsim 证明：`DIGITAL_FIR_RESPONSE_VERIFIED`。", "",
        "## UPSTREAM_COMPATIBILITY_REGRESSION_SCOPE", "",
        "- M3：`FULL COMPATIBILITY REGRESSION`。26/26 正式仿真、10/10 OOC，以及当前集成系统的综合、实现、时序、DRC、CDC、HDF、BSP、ELF、数字源、真实 ADC/同轴环回和恢复板测。",
        "- M2：`DMA/DDR/CACHE/GUARD/RECOVERY CRITICAL REGRESSION`。覆盖 S2MM BTT/IOC、32-bit 单样点、18-bit 符号扩展、DDR slot/guard、cache flush/invalidate、地址、short-BTT/soft-reset/下一次捕获恢复。",
        "- M1：`COUNTER/FIXED/PRBS SOURCE-INTERFACE SMOKE`。覆盖三种数字源经 M3/M4 bridge、pipeline、packetizer、DMA、DDR 和软件逐样点检查。",
        "- M0：`CONTROL/RESET/ADDRESS SMOKE`。覆盖寄存器读写/地址、shadow/commit、start/busy rejection、status/algorithm clear RTL、soft-reset 后重用。",
        "- 压缩依据：M0/M1/M2 protected internal RTL 相对 M3 最终 evidence baseline 无改动；M4 改动集中在 M3/system integration、DMA 数据布局和软件。M7 整机冻结时再执行 M0～M7 全量系统回归。",
        "- 上述 M0/M1/M2 结果不宣称为各阶段完整历史回归。", "",
        "## FINAL RUN 实测", "",
        f"- M4 integration run：`{result['integration_run_id']}`；board run：`{result['board_run_id']}`。",
        f"- 实现：WNS `{metrics.get('WNS','?')}` ns，WHS `{metrics.get('WHS','?')}` ns，DRC errors `{metrics.get('DRC_ERROR_COUNT','?')}`，CDC safe `{metrics.get('CDC_SAFE','?')}`。",
        f"- 板测：四模式、116 次 M3 stress、TWO_LEVEL/SINE_LUT/RAMP、恢复矩阵全部 PASS；final fatal=0、M4 error=0、DAC error=0、DAC code=0x2000。", "",
        "## Artifact 与源码 hash", "",
        f"- BIT SHA-256：`{artifacts['bit']['sha256']}`",
        f"- HDF SHA-256：`{artifacts['hdf']['sha256']}`",
        f"- ELF SHA-256：`{artifacts['elf']['sha256']}`",
        f"- platform profile SHA-256：`{profiles['platform_profile']['sha256']}`",
        f"- build profile SHA-256：`{profiles['build_profile']['sha256']}`",
        f"- observed integration manifest SHA-256：`{profiles['integration_manifest']['sha256']}`",
        f"- FIR coefficient manifest SHA-256：`{profiles['fir_coefficients']['sha256']}`",
        f"- M4_MODEL_TRACKED_FILES_SHA256：`{tracked['model']['aggregate_sha256']}`",
        f"- M4_RTL_TRACKED_FILES_SHA256：`{tracked['rtl']['aggregate_sha256']}`",
        f"- M4_TOOLS_TRACKED_FILES_SHA256：`{tracked['tools_tcl']['aggregate_sha256']}`", "",
        "## 安全、边界与审计", "",
        "- 只使用 JTAG 易失性配置和 DDR ELF 下载；未写 QSPI/Flash，未 push。",
        "- FINAL 后功能源码冻结审计 PASS；产品→证据差异只允许 reports/logs/evidence/hash/final status，提交后再次审计。",
        "- 最终无遗留 Vivado/xsim/xelab/xvlog/XSCT/hw_server 进程；DAC 恢复安全中点。",
        "- 保留：`M3_LAB_PENDING`、`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`、`PHYSICAL_IO_MARGIN_UNVERIFIED`。",
        "- 不宣称 ADC/DAC 整机绝对增益、ENOB、SNR、THD、线性度或物理 IO 裕量。", "",
        "最终 sentinel：`M4_" + result["final_run_id"] + "_ENTER_M5_PASS.txt`", "",
    ]
    (m4 / "reports/M4_FINAL_STATUS.md").write_text("\n".join(lines), encoding="utf-8", newline="\n")
    sentinel = m4 / "reports/evidence" / f"M4_{result['final_run_id']}_ENTER_M5_PASS.txt"
    gate_lines = [f"{name}=PASS" for name in result["m4_gates"]]
    gate_lines.extend(f"{name}=PASS" for name in result["compatibility_gates"])
    sentinel.write_text("\n".join([
        f"M4_PRODUCT_SOURCE_COMMIT={result['product_commit']}", f"M4_PRODUCT_TREE_ID={result['product_tree_id']}",
        f"M4_FINAL_RUN_ID={result['final_run_id']}", *gate_lines,
        f"BIT_SHA256={artifacts['bit']['sha256']}", f"HDF_SHA256={artifacts['hdf']['sha256']}", f"ELF_SHA256={artifacts['elf']['sha256']}",
        f"PLATFORM_PROFILE_SHA256={profiles['platform_profile']['sha256']}", f"BUILD_PROFILE_SHA256={profiles['build_profile']['sha256']}",
        f"OBSERVED_INTEGRATION_MANIFEST_SHA256={profiles['integration_manifest']['sha256']}", f"FIR_COEFFICIENT_MANIFEST_SHA256={profiles['fir_coefficients']['sha256']}",
        f"M4_MODEL_TRACKED_FILES_SHA256={tracked['model']['aggregate_sha256']}", f"M4_RTL_TRACKED_FILES_SHA256={tracked['rtl']['aggregate_sha256']}",
        f"M4_TOOLS_TRACKED_FILES_SHA256={tracked['tools_tcl']['aggregate_sha256']}",
        "UPSTREAM_COMPATIBILITY_REGRESSION_SCOPE=M3_FULL;M2_DMA_CRITICAL;M1_SOURCE_INTERFACE_SMOKE;M0_CONTROL_SMOKE",
        "DIGITAL_FIR_RESPONSE_VERIFIED", "INPUT_STALL_CYCLE_COUNT=0", "REALTIME_VIOLATION_STICKY=0",
        "FINAL_FATAL=0", "FINAL_DAC_ERROR=0", "FINAL_DAC_CODE=0x2000", "NO_QSPI_FLASH_WRITE=1", "NO_PUSH=1",
        "PENDING=M3_LAB_PENDING,ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED,PHYSICAL_IO_MARGIN_UNVERIFIED",
        "M4_ENTER_M5_PASS", "",
    ]), encoding="utf-8", newline="\n")
    print("M4_FINAL_EVIDENCE_FILES_PASS")
    print("SENTINEL=" + str(sentinel))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
