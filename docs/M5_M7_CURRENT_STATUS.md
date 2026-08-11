# M5-M7 Combined Final Status

1. 独立 worktree：`D:/FPGA/AX7Z020_m5_m7_combined`
2. 分支：`feat/m5-m7-combined`
3. M4 产品提交：`c7544770051f6262123e689548f7a7dcf5d17dd3`
4. M4 产品 Tree：`5143247b3afad79e5ee110fce66419d4b12395dc`
5. M4 FINAL ID：`m4_final_20260728_105201_utc_c754477_744af6a8`
6. M4 证据提交：`59859e90393feb19e5545e910379adf47e76a070`
7. 基线核验：两个 commit 存在、Tree 严格匹配、原 M4 worktree clean，`M57-A PASS`。
8. 产品→证据：54 个变化路径，全部位于 `work/04_m4_dc_fir/reports/**`。
9. 文件：59 个源码路径（9 份契约文档 + `work/05_m5_m7_combined/**` 源码）；证据仅在
   `docs/M5_M7_CURRENT_STATUS.md` 和 `work/05_m5_m7_combined/{reports,evidence}/**`。
10. P0/P1/P2：P0 完成；`P1_NOT_IMPLEMENTED`；`P2_MODEL_ONLY`；
    `HARDWARE_OFFLOAD_NOT_IMPLEMENTED`（精确相关/相位/THD 最终数学在 Python/后续 PS）。
11. Python 浮点：28/28 PASS，RUN `m5m7_model_20260728_170637_utc`。
12. Python 定点：46/46 PASS，同一 RUN、seed `0x57A57`。
13. RTL 仿真：5/5 XSim suites PASS；真实 FFT IP 数学仿真 1/1 PASS，总计 6/6。
14. OOC：12/12 P0 RTL tops PASS；真实 `xfft` IP `synth_ip` 1/1 PASS，总计 13/13 synthesis units。
15. 吞吐/延迟/资源：50 MHz 1 sample/clock；真实 FFT 连续输入跨度 1024 cycles、首入到首出
    2177 cycles；最小 WNS 6.978 ns、WHS 0.212 ns。DDC+FFT+DAC 并发粗估约 127/220 DSP48。
16. M4_TO_M5：signed 18-bit/FRAC0、sample/source/M3+M4 config/capture identity、frame/profile/new config
    对齐 PASS；M4 输出分类为 bounded+buffered+backpressure-capable，物理 ADC 仍由 M3 async FIFO 解耦。
17. 保护路径：源码提交相对 M4 product 有 59 个路径，白名单外 0、M0-M4/XDC/BD/PS/DMA/
    AN9238/AN9767 受保护差异 0，`PROTECTED_PATH_DIFF_PASS`。
18. 实际 smoke：M4 adapter/interface、bypass E2E、DDC E2E、DAC formatter safe-code 数字 smoke PASS。
    未新增公共寄存器、未实例化 M1 正式注入、未部署 PS 精修/新 DMA result channel、未改 M3 物理顶层，
    因此 M0/M1/M2/M3 新 smoke 均 `NOT_RUN_NOT_APPLICABLE_TO_UNCHANGED_PATH`；M2/M3 只引用 M4 FINAL 证据。
19. 明确未执行：M0/M1/M2/M3/M4 full regression、M3 26/26、M3 10/10、128/128 board、116 stress、
    M4 FINAL rebuild 均未重跑。
20. bypass E2E：adapter→bypass→Hann→FFT shell→magnitude→peak→record PASS；真实 FFT 数学另以
    1024-point impulse IP XSim PASS 补齐，未把 mock 冒充 IP 数学证明。
21. DDC E2E：NCO→I/Q mixer→R1/R4 FIR，含 backpressure、TLAST、warm-up、I/Q sign/scaling，PASS。
22. DAC 安全：reset/disable/safe/underrun 均输出 `0x2000`，正负饱和逐码 PASS；仅为数字契约，
    未声明物理 DAC/模拟性能 PASS。
23. 限制：`M3_LAB_PENDING`、`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`、
    `PHYSICAL_IO_MARGIN_UNVERIFIED`；未完成 P1 ASK/FSK/DUC/CIC；未做新 bitstream/board smoke。
24. M5M7_SOURCE_COMMIT：`5e701cd2ef2e4be7d9383324dd8257b4bcab48d0`
25. M5M7_EVIDENCE_COMMIT：由提交本文件及 `reports/evidence` 后的 Git commit 标识；不回写避免循环 hash。
26. 工作区：证据提交后必须核验 clean；FINAL 回复报告实际结果。
27. `PREP_RESULT = M5_M7_PREP_PASS`
28. `KEY_COMPAT_RESULT = M5_M7_KEY_COMPAT_PASS`
29. `FINAL_RESULT = M5_M7_COMBINED_PASS`
30. `NEXT_GATE = READY_FOR_SELECTED_P1`

## FINAL RUN binding

| 门禁 | RUN_ID | 结果 | source commit |
|---|---|---|---|
| model | `m5m7_model_20260728_170637_utc` | 28/28 float + 46/46 fixed PASS | `5e701cd...` |
| RTL suites | `m5m7_rtl_20260728_170651_utc` | 5/5 PASS | `5e701cd...` |
| FFT IP synth | `m5m7_fft_ip_20260728_170850_utc` | DCP ports 8/48/48/8 PASS | `5e701cd...` |
| FFT actual XSim | `m5m7_fft_actual_20260728_171255_utc` | 1024/1024 bins PASS，latency 2177 | `5e701cd...` |
| OOC | `m5m7_ooc_20260728_172132_utc` | 12/12 PASS | `5e701cd...` |

