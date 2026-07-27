# AX7Z020 项目当前状态

## 当前结论

- M0 控制面和 M1 AXI-Stream 测试源保持已提交基线，均未被 M2 修改。
- M2 已于 2026-07-27 在独立 FINAL RUN
  `m2_final_20260727_013956_248_0d3b7800` 完成 M2-A～M2-H，并取得
  `M2_OFFLINE_ALL_PASS`、`M2_BOARD_PASS`、`M2_ALL_PASS`。
- 结果绑定同一冻结源码快照
  `966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`，
  FINAL 开始/结束 manifest 一致；M2 源码仍未提交。

## 已验证范围

- Vivado 2019.1：AXI DMA 7.1 Simple S2MM、SG/MM2S 关闭、32-bit、DRE
  关闭、BTT width 23；GP0 下 M2/DMA 两个并联控制 slave，HP0 写 DDR，
  单一 50 MHz FCLK0 及 DMA IRQ 到 GIC。
- RTL：AXI-Lite 定向与随机回归、AXI-Stream 四模式/12 长度/背压矩阵和
  OOC 综合通过。
- 实现：WNS 12.250 ns、TNS 0.0 ns、DRC error 0；bit/HDF、独立 BSP、
  OCM ELF/map 与 DDR 区间审计通过。
- 板上：DDR 三个完整 slot 五模式 CPU 预检；polling 48/48、36068 words；
  IOC IRQ 16/16、17484 words；PRBS ping-pong 100/100、25700 words；最大包
  16/16、65536 words；cache、guard、stop/restart、timeout/reset recovery
  全部通过，mismatch/guard corruption 为 0。
- 真实 DMA ERR IRQ 已在合法 sacrificial DDR slot 的短 BTT 测试中观察：
  IRQ status `0x00005000`、DMASR `0x00000011`，GIC/ISR/ack、DMA reset、
  source soft reset、slot/ownership 清理及后续正常逐字传输均通过。

## 边界与下一目标

M2 只证明可背压的 M1 测试源可通过 Simple S2MM 重复搬运完整包。尚未
验证真实 ADC、ADC 异步 CDC、不可背压输入、无间隙 DMA、SG、MM2S 或 DSP
算法。下一阶段应在不改变 M2 基线语义的前提下，依据实际 AN9238 模块和
板级时钟/管脚证据建立 ADC 接口、CDC FIFO 与可观测丢样/溢出门禁。

M2 sources are uncommitted.
Validated source snapshot SHA-256: `966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`.
