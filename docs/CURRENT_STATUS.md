# AX7Z020 项目当前状态

## 当前结论

- M0 控制面、M1 AXI-Stream 测试源和 M2 DMA/DDR 抓取链路均已完成验收，现作为冻结依赖。
- M2 于 2026-07-27 在独立 FINAL RUN `m2_final_20260727_013956_248_0d3b7800` 完成 M2-A～M2-H，并取得 `M2_OFFLINE_ALL_PASS`、`M2_BOARD_PASS`、`M2_ALL_PASS`。
- M2 结果绑定冻结源码快照 `966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`，FINAL 开始/结束 manifest 一致；M2 源码仍未提交。
- M3 尚未开始实施。M3 上位路线、M3-0～M3-5 顺序和门禁已冻结为 V1.0，主依据为 `docs/M3_ROUTE_FREEZE_V1.0.md`。

## M0–M2 已验证范围

- M0：AX7Z020 PS7 preset、50 MHz FCLK0、复位、GP0 AXI-Lite、OCM 裸机和 UART 板级控制面通过。
- M1：32-bit AXI-Stream 四模式测试源、背压、包长、TLAST、配置提交和错误语义通过 75/75 xsim 与 OOC 综合门禁。
- M2：AXI DMA 7.1 Simple S2MM、HP0 DDR 写入、cache、IOC/ERR IRQ、A/B ping-pong、guard、timeout/reset recovery 通过离线和板上验收。
- M2 只证明可背压 M1 源的有界抓取，不证明真实 ADC、不可背压连续输入、无间隙 DMA、DSP 或 DAC 输出。

## M3 V1.0 计划状态

计划拓扑为：

```text
PROPOSED / UNVERIFIED_ON_HARDWARE

AN9238 -> J21
AN9767 -> J20
AN9767 模拟输出 -> 同轴线 -> AN9238 模拟输入
```

- AN9767@J20 的完整 XDC 尚未建立；机械方向、J20/J21 管脚、Bank、Bank VCCO、模块 5 V 供电和双模块同时上电尚未验证。
- 当前没有示波器和信号发生器。这不阻止建立独立 `DIGITAL_PASS` 证据，也不阻止硬件准备完成后的声明工况单板 `LOOPBACK_PASS` 基建。
- 单板环回不能授予 `LAB_PASS`。在独立仪器验收前始终保留 `M3_LAB_PENDING` 和 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`。
- `M3_LAB_PENDING` 不阻止其他 M3 入口条件满足后进入 M4，但不能被环回结果清除或隐藏。

## 下一步

下一步不是立即开发 M3，而是另行制定正式 M3 执行提示词，在其中冻结具体任务范围、RTL/接口边界、时钟与相位候选、XDC 证据、寄存器、测试向量、RUN_ID 和 PASS 规则。

本次路线文档更新不改变当前 Git 提交状态，也不形成任何新的 FPGA 功能验证结论。
