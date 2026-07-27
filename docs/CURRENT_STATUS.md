# AX7Z020 项目当前状态

## 当前结论

- 当前正式开发分支为 `feat/m3-an9238-acquisition`。
- M0 控制面、M1 AXI-Stream 测试源和 M2 DMA/DDR 抓取链路均已完成验收，现作为冻结依赖。
- M2 于 2026-07-27 在独立 FINAL RUN `m2_final_20260727_013956_248_0d3b7800` 完成 M2-A～M2-H，并取得 `M2_OFFLINE_ALL_PASS`、`M2_BOARD_PASS`、`M2_ALL_PASS`。
- M3 的 AN9238 数字采集子系统已在提交 `83aa8c8699c063ac78196f9de8ecb8a96164f11d` 完成离线实现；其旧 bit/HDF/ELF 仅是 AN9238 子系统历史证据，不是纠正后完整 M3 证据。
- Revision V1.1 曾错误采用 AD9361 激励路线；当前唯一正式路线是 `docs/M3_ROUTE_FREEZE_V1.2.md`，旧 `docs/M3_ROUTE_FREEZE_V1.0.md` 只保留为历史审计记录。

## M0–M2 已验证范围

- M0：AX7Z020 PS7 preset、50 MHz FCLK0、复位、GP0 AXI-Lite、OCM 裸机和 UART 板级控制面通过。
- M1：32-bit AXI-Stream 四模式测试源、背压、包长、TLAST、配置提交和错误语义通过 75/75 xsim 与 OOC 综合门禁。
- M2：AXI DMA 7.1 Simple S2MM、HP0 DDR 写入、cache、IOC/ERR IRQ、A/B ping-pong、guard、timeout/reset recovery 通过离线和板上验收。
- M2 只证明可背压 M1 源的有界抓取，不证明真实 ADC、不可背压连续输入、无间隙 DMA、DSP 或 DAC 输出。

## M3 V1.2 正式状态

```text
STIMULUS_SOURCE = AN9767_DAC1
DAC_CONNECTOR = J20
ACTIVE_ADC_INPUT = AN9238_AD1
ADC_CONNECTOR = J21

AX7Z020 FPGA
-> J20 -> AN9767 DAC1
-> 模拟同轴线
-> AN9238 AD1 -> J21
-> adc_input_capture
-> adc_async_fifo
-> sample_format
-> adc_debug_packetizer
-> m3_dma_source_mux
-> M2 Simple S2MM -> HP0 -> DDR
```

- 用户已确认 AN9767@J20/DAC1、AN9238@J21/AD1、同轴连接、两模块供电、JTAG 和 UART 可用；这些事实状态为 `USER_CONFIRMED`，不是测量或实验室证据。
- 当前系统不存在也不使用 AD9361。
- AN9767 只作为独立外部模拟激励，不进入数字 `source_mux`。
- M3 只增加安全中点、受限 TWO_LEVEL/RAMP/SINE_LUT、控制 CDC、J20 XDC 和状态观测，不实现 MM2S/SG/DDR 波形回放、DAC FIFO、双缓冲、DUC 或双通道动态输出。
- M7 仍负责完整正式 DAC 子系统；M3 的最小测试源不取代 M7。
- 当前没有独立仪器。必须持续保留 `M3_LAB_PENDING`、`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` 和 `PHYSICAL_IO_MARGIN_UNVERIFIED`。

## 当前门禁

离线纠偏必须先完成全量仿真、OOC、完整实现、CDC/DRC/IO/时序审计和新 SDK ELF，且使用新 RUN_ID 与新证据。旧提交 `83aa8c8` 的离线 PASS 不得复制为纠正后 PASS。

在用户明确回复 `ALLOW_M3_AN9767_FIXED_MID_0X2000` 前，不得下载新 bitstream、运行新 ELF、驱动 J20 时钟、执行 DAC 动态模式或正式板级采集。

进入 M4 仍需要 `M3_HARDWARE_READY_PASS`、`M3_DIGITAL_PASS`、`M3_RAW_CAPTURE_PASS`、`M3_AN9767_STIMULUS_CAPTURE_PASS` 和 `M3_STABILITY_PASS`。`M3_LAB_PENDING` 不阻止其他门禁满足后进入 M4，但不能被环回结果清除或隐藏。
