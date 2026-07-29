# G 题当前最终状态

当前判定：`G_TOPIC_PARTIAL_PASS`

## 已通过

- 基线审计通过：源码提交 `5e701cd2ef2e4be7d9383324dd8257b4bcab48d0` 的树严格为 `b1cb75ac6e4e2b1a80f1cd4eeef6983735b9180d`；源码到证据提交的差异为预期 44 个路径，且仅含文档、报告和证据。
- 最终源码冻结为 `916b025922ccd3daae03bc8748e4d69bf2a58d3b`，树为 `46a6eb7176184a35d871752347534a379728dff4`。
- R20、2.5 MS/s、8192 点 FFT 数字方案完成；321-tap Q1.17 FIR 的量化后 1 MHz 衰减为 62.824 dB。
- Python 模型 23 例通过；正式 PS C 与模型一致性 6 例通过；最终选定 RTL 回归 7/7 通过。
- 完整 Vivado 构建 `g_final_916b025_20260729` 通过：`WNS=+1.045 ns`、`WHS=+0.051 ns`、DRC error=0，并生成 bitstream 和 HDF。
- 严格软件构建 `g_sw_20260729_122304` 通过，生成与最终源码和 HDF 身份绑定的 ELF。
- 易失性 JTAG 数字板测 `g_board_smoke_20260729_042407_utc` 通过：未写 QSPI/Flash；HDMI 数字初始化及 TIME/SPECTRUM、1/3 周期 UART 控制通过；两次 `MEASURE` 均通过，耗时分别为 60.404 ms 和 60.503 ms。
- 最终板测中 M3/M4 每帧均处理 164160 点，drop/overflow 为 0；7052 个 stall cycle 已按精确计数验证为无损 AXI 背压。结果以 `capture_id + frame_id + config_version` 关联。
- 自动数字验收 `g_auto_digital_20260729_053955_utc` 通过：冻结源码重新构建 bit/HDF/ELF 后仅以易失性 JTAG 加载，连续 30 次 `MEASURE` 为 30/30，DMA error/timeout/fatal/capture fail 均为 0；min/mean/P95/max 为 60.167/60.444767/60.674/60.702 ms。

## 最终构建证据

- 资源：LUT 14701/53200（27.63%），FF 26603/106400（25.00%），BRAM Tile 32/140（22.86%），DSP 60/220（27.27%），BUFG 4/32，MMCM 2/4，IOB 55/125。
- CDC：CDC-3 Info 55，CDC-6 Warning 1；唯一 warning 位于 Xilinx VTC AXI-Lite IP 的多位同步路径。
- DRC：0 error；43 warning（Xilinx AXI/VDMA/FIFO RAM 异步控制及无可路由负载）和 8 advisory（IP 乘法/BRAM WRITE_FIRST）。
- bitstream：`generated/full/vivado_project/g_topic_completion.runs/impl_1/g_system_wrapper.bit`，SHA-256 `ce10d81c481eb806b1df7ee4b532b7c2bce564c5e35bd39ea1eed55be0a6a336`。
- ELF：`generated/full/sdk_workspace/g_app/Debug/g_app.elf`，SHA-256 `a8c8f918fdff2874eaea24d019d727ab350b8b560fead78788a9fc95fee9d4e5`。
- 归档：`work/06_g_topic_completion/evidence/final_916b025922cc/manifest.json`。

## 未关闭且阻止 FINAL PASS 的项目

- 标定数据无效，正式状态强制为 `UNCALIBRATED`；本次 UART 的频率和 codepk 幅值只证明数字链运行，不构成模拟精度证据。
- 要求 1、2、3 的实物测试分别为 0/12、0/15、0/12，均为 `NOT_RUN`；物理 Upp、Urms、基频和分量幅值最大误差均为 N/A。
- 已取得 30 次无正式模拟输入的数字响应时间证据；尚未在有效标定输入和物理显示刷新条件下执行正式响应时间验收。
- 1280x720 HDMI 已数字初始化，但未确认物理屏幕、屏幕尺寸、闪屏/撕裂、按键实物动作和重连恢复。
- 单路 5 V 总供电、电流和裕量未测；BNC 机械连接与 50 ohm 端接未确认；ADC 满量程、偏置、模拟抗混叠和物理 I/O 裕量未验收。

持续限制：

- `M3_LAB_PENDING`
- `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`
- `PHYSICAL_IO_MARGIN_UNVERIFIED`
- `ANALOG_FRONTEND_BLOCKER`
- `G_CALIBRATION_PENDING`
- `G_REQUIREMENT_1_PENDING`
- `G_REQUIREMENT_2_PENDING`
- `G_REQUIREMENT_3_PENDING`
- `G_RESPONSE_TIME_PENDING`
- `G_DISPLAY_PHYSICAL_PENDING`
- `G_KEY_PHYSICAL_PENDING`
- `G_BNC_50OHM_PENDING`
- `G_POWER_BUDGET_PENDING`

在上述物理验收项关闭前，禁止发布 `G_TOPIC_FINAL_PASS`。
