# AX7Z020 项目当前状态

## 当前结论

- 当前正式开发分支为 `feat/m3-an9238-acquisition`。
- M0 控制面、M1 AXI-Stream 测试源和 M2 DMA/DDR 抓取链路均已完成验收，现作为冻结依赖。
- M2 于 2026-07-27 在独立 FINAL RUN `m2_final_20260727_013956_248_0d3b7800` 完成 M2-A～M2-H，并取得 `M2_OFFLINE_ALL_PASS`、`M2_BOARD_PASS`、`M2_ALL_PASS`。
- M2 结果绑定冻结源码快照 `966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`，FINAL 开始/结束 manifest 一致；M2 源码仍未提交。本次文档修订不改变 M2 源码、配置或证据。
- M3 尚未开始实施。M3 上位路线、M3-0～M3-4 顺序和门禁已修订为 V1.1，主依据为 `docs/M3_ROUTE_FREEZE_V1.0.md`。

## M0–M2 已验证范围

- M0：AX7Z020 PS7 preset、50 MHz FCLK0、复位、GP0 AXI-Lite、OCM 裸机和 UART 板级控制面通过。
- M1：32-bit AXI-Stream 四模式测试源、背压、包长、TLAST、配置提交和错误语义通过 75/75 xsim 与 OOC 综合门禁。
- M2：AXI DMA 7.1 Simple S2MM、HP0 DDR 写入、cache、IOC/ERR IRQ、A/B ping-pong、guard、timeout/reset recovery 通过离线和板上验收。
- M2 只证明可背压 M1 源的有界抓取，不证明真实 ADC、不可背压连续输入、无间隙 DMA、DSP 或 DAC 输出。

## M3 V1.1 计划状态

计划拓扑为：

```text
PROPOSED / UNVERIFIED_AS_ANALOG_REFERENCE

AD9361 TX / DAC1
-> 模拟同轴线
-> AN9238 AD1
-> adc_interface
-> adc_async_fifo
-> sample_format
-> 非阻塞 debug FIFO
-> packetizer
-> M2 Simple S2MM
-> HP0
-> DDR
-> PS/PC 分析
```

- AD9361 TX 仅作为受控模拟激励源，不进入数字 `source_mux`，M3 不重新开发或重构其发射链路。
- AD9361 TX 当前必须保持关闭或最大可用衰减；AN9238 数字接口、raw 观察出口、DMA 武装和状态清理完成后，才能最后开启 TX。
- AN9767 是项目目标 DAC 模块，但 M3 不实施其数字接口、J20 XDC 或单板闭环；统一状态为 `OPTIONAL / DEFERRED_TO_M7`。
- 当前没有独立仪器。外部激励采集不能授予 `LAB_PASS`；必须持续保留 `M3_LAB_PENDING` 和 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`。
- `M3_LAB_PENDING` 不阻止其他 M3 入口条件满足后进入 M4，但不能被 `M3_EXTERNAL_STIMULUS_CAPTURE_PASS` 清除或隐藏。

## 下一步

下一步是另行制定正式 M3 实施任务，冻结具体任务范围、RTL/接口边界、ADC 时钟与相位候选、XDC 证据、寄存器、测试向量、AD9361 激励工况、RUN_ID 和 PASS 规则。

本次 V1.1 文档基线修订不形成任何新的 FPGA、ADC、AD9361 或模拟性能验证结论。
