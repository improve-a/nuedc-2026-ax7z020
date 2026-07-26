# M0 Build Status

> 冻结里程碑摘要：记录 2026-07-25 已验收 M0。后续 `run_m0.ps1` 不覆盖本文件；每次运行状态写入对应 RUN_ID 的 generated 日志目录。

- Git branch: `feat/m0-base`
- Initial git status: `?? work/`（用户已有未跟踪目录，增量修改，未覆盖/回退）
- M0_RUN_ID: `m0_20260725_225621`
- Build directory: `D:\FPGA\AX7Z020\work\00_m0_base\build\runs\m0_20260725_225621`
- SDK workspace: `D:\FPGA\AX7Z020\work\00_m0_base\sdk_workspace\runs\m0_20260725_225621`
- Log directory: `D:\FPGA\AX7Z020\work\00_m0_base\reports\logs\generated\m0_20260725_225621`
- Vivado/SDK/XSCT: 2019.1
- Part: `xc7z020clg400-2`
- Current phase: Phase F complete
- PS config: PASS；唯一来源 `course_s1/course_s1/07_ps_axi_gpio`
- RTL simulation: PASS；定向、地址镜像、250 笔随机事务、四字节 WSTRB、watchdog 全通过
- IP package: PASS；integrity 无 ERROR，catalog 可识别
- BD: PASS；地址 `0x43C00000/64 KiB`，时钟/复位逐端口连接，validate 无 ERROR
- Synthesis: PASS；0 ERROR、0 Critical Warning、0 latch、0 multi-driven
- Implementation: PASS
- WNS/TNS: `13.920 ns / 0.000 ns`
- DRC: PASS，0 violation；bitstream 前置 DRC 0 ERROR
- Constraint: PASS；0 无时钟寄存器，0 未约束内部 endpoint，未使用宽泛 false path
- CDC: PASS（仅适用于当前三个逻辑域同源同相的 FCLK_CLK0）
- Bitstream: PASS
- HDF: PASS（含最终 bitstream）
- SDK/BSP/ELF: PASS
- ELF link location: PS OCM `0x00000000..0x0000DCEF`；`.mmu_tbl=0x00004000`（16 KiB 对齐）
- Board status: BOARD_TEST_PASS
- COM4 raw log: PASS

## Executed phases and final evidence

| Phase | 实际调用/命令 | 最终状态 | 关键证据 |
|---|---|---|---|
| A | `run_m0.ps1::Export-PsConfiguration` | PASS | `config/AX7Z020_PS_SOURCE.md` |
| B | `vivado.bat -mode batch -source sim/run_sim.tcl`（三个独立 case） | PASS | `phase_b_*_final.log`、`phase_b_ctrl_regs_retry2.log` |
| C | `package_ip.tcl`；`create_project.tcl`/`create_bd.tcl` | PASS | `phase_c_package_ip.log`、`phase_c_create_project_reset_complete.log` |
| D | `vivado.bat -mode batch -source tcl/build_all.tcl` | PASS | `phase_d_build_reset_complete.log`、`build/runs/.../reports/` |
| E | `export_hardware.tcl`；`xsct.bat sw/create_workspace.tcl` | PASS | `phase_e_export_hardware_final.log`、`phase_e_sdk_retry2.log` |
| F | `capture_com4.ps1` 与 `xsct.bat tcl/program_and_run.tcl` | PASS | `phase_f_program_and_run_final_pass_attempt.log`、`phase_f_com4_raw.log` |

## 有效错误与修复

1. Phase B 初次脚本重复执行 `run all` 导致挂起；改为每个 test case 独立 Vivado 进程和 PASS 哨兵，最终通过。
2. SDK 初次 OCM 链接缺少异常栈/`.sbss` 符号，随后发现 `.mmu_tbl` 未作 16 KiB 对齐；补齐 Xilinx standalone 所需段和符号后 ELF 通过并可运行。
3. 首次板测停在 VERSION：`proc_sys_reset` 的 EXT/AUX 默认均为低有效，而连接语义要求高有效，造成 AXI 长期复位。使用带 ACTIVE_HIGH reset 元数据的反相模块并设 `C_AUX_RESET_HIGH=1`，最终板测通过。

下一步：进入 M1 前保留本 M0 bitstream/HDF/ELF 与原始日志作为回归基线。
