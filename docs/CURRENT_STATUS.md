# AX7Z020 项目当前状态

## 当前结论

- 当前正式开发分支为 `feat/m3-an9238-acquisition`。
- M3 最终构建 RUN_ID 为 `m3_final_20260728_1138_87df871`，产物绑定提交 `87df871fc972f174f4e4065060ecc0bb4677c124`。
- M3 已完成离线、板级、稳定性/恢复和 M0-M2 新 RUN_ID 回归门禁，状态为 `M3_ENTER_M4_PASS`。
- 当前唯一正式拓扑仍是 `docs/M3_ROUTE_FREEZE_V1.2.md`：AN9767 DAC1@J20 经模拟同轴线激励 AN9238 AD1@J21；系统不使用 AD9361。

## 冻结的 M0-M2 基线

- M0 新回归 `m0_20260728_100405`：A-F 全阶段通过，UART 输出 `M0 RESULT : PASS`。
- M1 新回归 `m1_20260728_101523_502_f9c89bd4`：75/75 仿真用例与正式顶层 OOC 综合通过。
- M2 新回归 `m2_final_20260728_105506_764_08314559`：`M2D_OFFLINE_PASS`、`M2_BOARD_PASS`、`M2_ALL_PASS`。
- M2 仍只证明可背压 M1 源的有界抓取，不证明真实 ADC 的长期无间隙 DMA、DSP 或完整 DAC 子系统。

## M3 正式拓扑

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

- AN9767 只作为独立外部模拟激励，不进入数字 `source_mux`。
- M3 只实现安全中点、受限 TWO_LEVEL/RAMP/SINE_LUT、控制 CDC、J20 XDC 和状态观测，不实现 MM2S/SG/DDR 波形回放、DAC FIFO、双缓冲、DUC 或 DAC2 动态输出。
- DAC2 数字数据固定为 `0x2000`，CLK/WRT 为确定的连续同相 ODDR 转发；M3 不验证 DAC2 模拟输出。
- M7 仍负责完整正式 DAC 子系统；M3 的最小测试源不取代 M7。

## M3 最终证据

- 26/26 仿真、10 个 OOC 顶层、完整实现和 SDK/OCM 审计通过。
- 实现结果：WNS 3.884 ns、TNS 0、WHS 0.050 ns、THS 0；DRC error 0，无未约束或无时钟路径，CDC 门禁通过。
- 固定中点三次采样通过；TWO_LEVEL 三级码差中位峰峰值为 15、21、51；安全 SINE_LUT 和 RAMP 通过。
- 10 次 start/stop、force-mid 优先级、COUNTER/FIXED/PRBS、116 次内部压力采样、控制/DMA 错误恢复、soft-reset 和恢复后三次外部采样通过。
- 全部接受的外部采样均为 OTR=0、samples_dropped=0、FIFO overflow=0、DMA error=0、guard PASS。
- 最终板卡状态为 DAC1 `0x2000`、fatal=0、DAC error=0。

## 当前门禁

```text
M3_HARDWARE_READY_PASS
M3_DIGITAL_PASS
M3_RAW_CAPTURE_PASS
M3_AN9767_STIMULUS_CAPTURE_PASS
M3_STABILITY_PASS
M3_M0_M2_REGRESSION_PASS
M3_ENTER_M4_PASS
```

板上环回证明的是受限安全码范围内的数字控制、采样和恢复链路，不是实验室级模拟指标或跨 PVT 的物理时序裕量验证。以下状态必须继续保留：

```text
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```
