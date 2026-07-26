# M0 PS7 Property Comparison

## 可复现比较

`tcl/compare_ps7_properties.ps1` 由 `tcl/run_m0.ps1` 在同一 `M0_RUN_ID` 的 BD 创建完成后自动调用。

- 源输入：`config/ax7z020_ps7_properties.tcl`
- 新实例输入：`build/runs/<RUN_ID>/reports/m0_ps7_final_properties.txt`
- 原始结果：`build/runs/<RUN_ID>/reports/ps7_property_diff_raw.txt`

脚本逐项精确比较全部显式 `CONFIG.PCW_*` 属性，并检查源/最终数量、重复项、缺失项、额外项、值差异、Part、PS7 VLNV 及九项关键白名单。任何不一致都会退出失败；只有原始结果包含 `RESULT=PASS` 时才输出 `PS7_PROPERTY_COMPARE_PASS`。

关键白名单包括 DDR 类型/宽度/器件、UART1、FCLK0、FCLK_RESET0_N 和 M_AXI_GP0。每次运行的实际数量与差异必须以对应 RUN_ID 的原始结果为准，不再依赖人工表格声明。

## DDR 验证边界

- 板卡手册记录 DDR：`MT41K256M16TW-107`。
- 指定官方 `07_ps_axi_gpio` PS7 preset：`MT41J256M16 RE-125`。
- M0 不替换 preset，比较通过表示 `PS7_SOURCE_FIDELITY_PASS`，不是 DDR 器件或数据通路实测通过。
- M0 裸机程序链接在 OCM；上板脚本执行过 `ps7_init` 和 `ps7_post_config`，状态为 `PS7_DDR_INIT_SEQUENCE_EXECUTED`。
- `DDR_READ_WRITE_INTEGRITY_NOT_VERIFIED`。
- `DDR_SUSTAINED_ACCESS_NOT_VERIFIED`。

该边界不阻塞 M0 控制面合并。在接入 DMA/DDR 数据路径前，必须设置独立 DDR 读写完整性、地址范围、压力和吞吐门禁。
