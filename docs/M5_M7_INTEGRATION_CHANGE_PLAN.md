# M5-M7 Integration Change Plan

本轮采用新文件集成，不改写冻结 M0-M4 文件。

| 路径 | 原因/模块 | 触碰 M0-M4 | 测试 | 回滚 |
|---|---|---|---|---|
| `work/05_m5_m7_combined/rtl/m4_to_m5_adapter.sv` | M4 18-bit stream 到 M5 frame/metadata | 否 | io XSim | 删除新文件 |
| `work/05_m5_m7_combined/integration/m5_ddc_chain.sv` | NCO/mixer/R4 联合链 | 否 | ddc XSim/OOC | 删除新文件 |
| `work/05_m5_m7_combined/rtl/m7_source_mux.sv` | 算法 DAC 源选择 | 否 | io XSim | 删除新文件 |
| `work/05_m5_m7_combined/rtl/m7_dac_formatter.sv` | 适配既有 14-bit DAC code | 否 | io XSim | 删除新文件 |
| `work/05_m5_m7_combined/**` | 模型、RTL、TB、IP Tcl、证据 | 否 | model/XSim/OOC | 删除目录 |
| `docs/M5_M7_*.md` | 契约和审计 | 否 | scope audit | 删除文档 |

未批准修改：M0-M4 RTL/TB、BD、XDC、PS、AXI/DMA、DDR/cache ownership、AN9238/AN9767 物理驱动。
若未来正式顶层接线需要修改公共文件，必须先在本表增加精确路径、回归和回滚方案。

