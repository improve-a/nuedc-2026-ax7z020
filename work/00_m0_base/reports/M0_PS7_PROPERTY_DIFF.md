# M0 PS7 Property Difference Review

| 白名单项 | 官方 design_1 | 新 m0_system | 结论 |
|---|---|---|---|
| Part | xc7z020clg400-2 | xc7z020clg400-2 | 相同 |
| PS7 IP | processing_system7:5.5 | processing_system7:5.5 | 相同 |
| DDR 类型/宽度 | DDR 3 / 32 Bit | DDR 3 / 32 Bit | 相同，不影响 |
| DDR 器件 | MT41J256M16 RE-125 | MT41J256M16 RE-125 | 相同，不影响 |
| DDR 频率/关键时序 | 533.333333 MHz；显式 PCW_UIPARAM_DDR_* | 533.333333 MHz；同一显式属性集 | 相同，不影响 |
| MIO 分配 | 官方显式 MIO 配置 | 同一显式 MIO 配置 | 相同，不影响 |
| MIO Bank | Bank0 3.3 V；Bank1 1.8 V | Bank0 3.3 V；Bank1 1.8 V | 相同，不影响 |
| UART | UART1, MIO 48..49, 115200 | UART1, MIO 48..49, 115200 | 相同，不影响 |
| FCLK0 | enabled, 50 MHz | enabled, 50 MHz | 相同，不影响 |
| FCLK_RESET0_N | enabled | enabled | 相同，不影响 |
| M_AXI_GP0 | enabled，PS GP0 32-bit，FCLK0 | enabled，32-bit，FCLK0 | 相同，不影响 |
| FIXED_IO / DDR 接口 | 外部接口 | 外部接口 | 相同；BD 验证通过 |

完整源属性位于 `config/ax7z020_ps7_properties.tcl`；当前 RUN_ID 的实际新实例属性位于 `build/runs/m0_20260725_225621/reports/m0_ps7_final_properties.txt`。自动比较 803 个显式 `CONFIG.PCW_*` 属性：缺失 0、值差异 0；因此板级白名单无差异。Vivado 2017.4→2019.1 的 PS7 VLNV 仍为 5.5，本次没有用其他工程或默认值补充板级配置。
