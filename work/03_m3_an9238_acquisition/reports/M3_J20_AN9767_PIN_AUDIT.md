# M3 J20 / AN9767 管脚审计

## 结论

```text
DAC_CONNECTOR = J20
FPGA_BANK = 34
VCCO_DESIGN = 3.3 V
IOSTANDARD = LVCMOS33
DIRECTION = FPGA output -> AN9767 input
PIN_CONFLICT = NONE_FOUND
PHYSICAL_IO_MARGIN_UNVERIFIED
```

J20 Pin 1 是 GND、Pin 2 是 +5 V。开发板原理图 PDF 第 2 页把全部 `IO1_*` 网络连接到 `IO34_*`，并通过 R68（0 Ω）把 `VCC3V3` 接到 `VCCIO_34`；PDF 第 13 页给出 J20 网络顺序。AN9767 手册 PDF 第 8–9 页和模块原理图 PDF 第 1 页确认 DAC1 占模块 Pin 3–18，DAC2 占 Pin 19–34，Pin 35/36 为 NC。

以下 PACKAGE_PIN 均独立来自 AX7Z020 J20 表（开发板手册 PDF 第 46–47 页），没有复制原厂 16 例程的 J21 XDC。

## DAC1（M3 动态使用）

| AN9767 信号 | J20 Pin | 开发板网络 | FPGA PACKAGE_PIN | Bank | VCCO | IOSTANDARD | 方向 | 证据 | 状态 |
|---|---:|---|---|---:|---|---|---|---|---|
| P1_DATA13 / `dac1_data_o[13]` | 3 | IO1_1N | R14 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 板手册 p46；模块手册 p8 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA12 / `dac1_data_o[12]` | 4 | IO1_1P | P14 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA11 / `dac1_data_o[11]` | 5 | IO1_2N | U12 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA10 / `dac1_data_o[10]` | 6 | IO1_2P | T12 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA9 / `dac1_data_o[9]` | 7 | IO1_3N | T15 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA8 / `dac1_data_o[8]` | 8 | IO1_3P | T14 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA7 / `dac1_data_o[7]` | 9 | IO1_4N | T11 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA6 / `dac1_data_o[6]` | 10 | IO1_4P | T10 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA5 / `dac1_data_o[5]` | 11 | IO1_5N | U15 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA4 / `dac1_data_o[4]` | 12 | IO1_5P | U14 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA3 / `dac1_data_o[3]` | 13 | IO1_6N | P19 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA2 / `dac1_data_o[2]` | 14 | IO1_6P | N18 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA1 / `dac1_data_o[1]` | 15 | IO1_7N | R17 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_DATA0 / `dac1_data_o[0]` | 16 | IO1_7P | R16 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P1_WRT / `dac1_wrt_o` | 17 | IO1_8N | P15 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 板手册 p46；模块手册 p8；AD9767 datasheet p11–13 | CONFIRMED_CROSS_REFERENCE |
| P1_CLK / `dac1_clk_o` | 18 | IO1_8P | P16 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |

## DAC2（M3 静态安全驱动）

| AN9767 信号 | J20 Pin | 开发板网络 | FPGA PACKAGE_PIN | Bank | VCCO | IOSTANDARD | 方向 | 证据 | 状态 |
|---|---:|---|---|---:|---|---|---|---|---|
| P2_CLK / `dac2_clk_o` | 19 | IO1_9N | N17 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 板手册 p46；模块手册 p8 | CONFIRMED_CROSS_REFERENCE |
| P2_WRT / `dac2_wrt_o` | 20 | IO1_9P | P18 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA13 / `dac2_data_o[13]` | 21 | IO1_10N | V16 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA12 / `dac2_data_o[12]` | 22 | IO1_10P | W16 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA11 / `dac2_data_o[11]` | 23 | IO1_11N | R18 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA10 / `dac2_data_o[10]` | 24 | IO1_11P | T17 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA9 / `dac2_data_o[9]` | 25 | IO1_12N | W19 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 板手册 p47；模块手册 p9 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA8 / `dac2_data_o[8]` | 26 | IO1_12P | W18 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA7 / `dac2_data_o[7]` | 27 | IO1_13N | W20 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA6 / `dac2_data_o[6]` | 28 | IO1_13P | V20 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA5 / `dac2_data_o[5]` | 29 | IO1_14N | P20 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA4 / `dac2_data_o[4]` | 30 | IO1_14P | N20 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA3 / `dac2_data_o[3]` | 31 | IO1_15N | U17 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA2 / `dac2_data_o[2]` | 32 | IO1_15P | T16 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA1 / `dac2_data_o[1]` | 33 | IO1_16N | U20 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |
| P2_DATA0 / `dac2_data_o[0]` | 34 | IO1_16P | T20 | 34 | 3.3 V | LVCMOS33 | FPGA→DAC | 同上 | CONFIRMED_CROSS_REFERENCE |

DAC2 处理方式：`dac2_data_o` 始终为 `14'h2000`；`dac2_clk_o` 与 `dac2_wrt_o` 使用和 DAC1 相同的连续 50 MHz、同相 ODDR 结构，保证 AD9767 通道 2 的输入锁存器被确定性装载为中点。M3 不提供 DAC2 动态模式。

## 冲突与边界

- J20/Bank 34 与现有 J21/Bank 35 AN9238 端口、PS、JTAG、UART 无 PACKAGE_PIN 冲突。
- J20 Pin 35/36 对 AN9767 为 NC；Pin 37/38 为 GND，Pin 39/40 在 AN9767 为 NC，不创建 FPGA 端口。
- 原理图证实设计电压，但当前实物 VCCO、板级偏斜和最终 setup/hold 裕量尚未测量：`PHYSICAL_IO_MARGIN_UNVERIFIED`。
- 用户确认模块安装、连接和供电为 `USER_CONFIRMED`，不升级为本表的原理图/手册状态或实验室 PASS。
