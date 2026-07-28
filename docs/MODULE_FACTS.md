# AN9238 / AN9767 模块事实

## 1. 状态定义与证据边界

- `CONFIRMED_MANUAL`：模块用户手册直接支持。
- `CONFIRMED_SCHEMATIC`：模块原理图直接支持。
- `CONFIRMED_DATASHEET`：AD9238/AD9767 datasheet 直接支持。
- `CONFIRMED_SOURCE`：商家例程或 AX7Z020 原厂例程源码/XDC 直接支持。
- `USER_CONFIRMED`：用户明确确认当前实物安装、连接或供电状态，但没有工具或测量证据。
- `INFERRED`：由多项直接证据组合推导，但资料没有逐字写出该结论。
- `CONFLICT`：资料之间存在矛盾或易误读表述；本文件保留冲突及处理依据。
- `UNVERIFIED_ON_HARDWARE`：尚未对手中实物、跳帽、电压、波形或上板行为验证。

本文只记录 AN9238、AN9767 与当前 AX7Z020 的关系。外部资料目录保持只读；“源码存在”不等于已运行或上板通过。

## 2. AN9238 双通道 ADC 模块

### 2.1 核心事实

| 状态 | 事实 | 证据 |
|---|---|---|
| `CONFIRMED_MANUAL` `CONFIRMED_SCHEMATIC` | 模块型号 AN9238，用户手册 REV1.0；原理图 Rev1.0。板载转换器为 1 片 AD9238。 | `AN9238用户手册REV1.0.pdf`，PDF 第 1、3-5 页；`原理图/an9238-2019-9-8.pdf`，PDF 第 1 页 |
| `CONFIRMED_MANUAL` `CONFIRMED_DATASHEET` | 双通道、每通道 12 bit；所配 AD9238-65 等级最高转换率为 65 MSPS。 | 用户手册 PDF 第 4-5 页；`芯片手册/AD9238.pdf`，PDF 第 1、6 页 |
| `CONFIRMED_MANUAL` `CONFIRMED_SCHEMATIC` | 模块 SMA 单端输入标称范围为 -5 V～+5 V。AD8065 先按约 `1/5.02` 缩放到约 -1 V～+1 V，AD8138 再转换为差分输入；VREF=1 V，对应 2 V p-p 差分跨度。 | 用户手册 PDF 第 6-8 页；原理图 PDF 第 1-2 页；AD9238 datasheet PDF 第 19 页 |
| `CONFIRMED_SCHEMATIC` `CONFIRMED_DATASHEET` | AD9238 数字输出驱动电源为模块 D3V3，模块输出为 3.3 V CMOS/LVCMOS 级。 | 原理图 PDF 第 1 页；用户手册 PDF 第 5、8 页；datasheet PDF 第 18 页 |
| `CONFIRMED_SCHEMATIC` `CONFIRMED_DATASHEET` | DFS 被下拉为 0，因此实际硬件输出为 offset binary；DCS 被下拉为 0，时钟占空比稳定器未使能；两个 OEB/PDWN 均为低电平有效工作状态；MUX_SELECT 为高，双通道分别输出；SHARED_REF 为高。 | 原理图 PDF 第 1 页；datasheet PDF 第 9、19 页 |
| `CONFIRMED_MANUAL` `CONFIRMED_DATASHEET` | 理想码值映射为：-5 V→`0x000`，0 V→`0x800`，+5 V→`0xFFF`。输入端理想 1 LSB 约为 10 V/4096 = 2.441 mV；实际精度与端点需校准。 | 用户手册 PDF 第 8 页；datasheet PDF 第 19 页 |
| `CONFIRMED_MANUAL` `CONFIRMED_SCHEMATIC` | 两路均有独立的 12-bit DATA、CLK 和 OTR。CLK 是模块输入，模块上无采样振荡器，因此采样时钟由 FPGA/外部主机提供。 | 用户手册 PDF 第 8-10 页；原理图 PDF 第 1 页 |
| `CONFIRMED_DATASHEET` | AD9238 在各自 CLK 上升沿采样模拟输入；数字输出在上升沿后 `tPD=2...6 ns` 更新，流水延迟 7 个时钟周期。 | AD9238 datasheet PDF 第 6、16、18 页 |
| `CONFIRMED_SOURCE` | 商家 `ad.v` 在 FPGA 内部 `clk65m` 上升沿寄存输入数据；由于 ADC 新数据在该沿后才更新，寄存器取得的是前一转换字。该结构没有 input delay/板级时延约束。 | `test/ax301b/srcs/ad.v`、`test/ax309/srcs/ad.v`；两平台 QSF/UCF |
| `INFERRED` | 在65MHz、同一FPGA时钟转发给ADC的前提下，同一内部上升沿捕获“前一字”比下降沿捕获“新字”具有更大的名义setup窗口：约为一周期减`tPD(max)`，而下降沿只有半周期减`tPD(max)`。因此M3首选候选是上升沿取前一字，但仍须把时钟输出、板级往返延迟、hold和偏斜完整约束后才能冻结。 | datasheet时序 + 商家RTL的工程推断 |
| `UNVERIFIED_ON_HARDWARE` | 手中模块的 PCB 修订、实际输入零点/增益、通道偏差、时钟完整性、OTR 行为和最高可靠采样率尚未测量。 | 本轮未上板、未测量 |

### 2.2 编码冲突处理

| 状态 | 冲突 | 处理结果 |
|---|---|---|
| `CONFLICT` | 手册 PDF 第 10 页把 MSB 称为“正负符号位”，容易被误读为二进制补码；同一手册第 8 页却明确给出 offset-binary 转换表。 | 以转换表、DFS 原理图拉低、AD9238 datasheet 的 DFS 定义及 `volt_cal.v` 的 `code-0x800` 处理共同判断：**模块输出是 offset binary**。MSB 只能用于判断码值位于中点之上/之下，不是二进制补码符号位。 |

### 2.3 40 针接口

| Pin | 信号 | Pin | 信号 |
|---:|---|---:|---|
| 1 | GND | 2 | +5V |
| 3 | CH2_CLK | 4 | CH2_D0 |
| 5 | CH2_D1 | 6 | CH2_D2 |
| 7 | CH2_D3 | 8 | CH2_D4 |
| 9 | CH2_D5 | 10 | CH2_D6 |
| 11 | CH2_D7 | 12 | CH2_D8 |
| 13 | CH2_D9 | 14 | CH2_D10 |
| 15 | CH2_D11 | 16 | CH2_OTR |
| 17 | NC | 18 | NC |
| 19 | CH1_D1 | 20 | CH1_D0 |
| 21 | CH1_D3 | 22 | CH1_D2 |
| 23 | CH1_D5 | 24 | CH1_D4 |
| 25 | CH1_D7 | 26 | CH1_D6 |
| 27 | CH1_D9 | 28 | CH1_D8 |
| 29 | CH1_D11 | 30 | CH1_D10 |
| 31 | CH1_CLK | 32 | CH1_OTR |
| 33 | NC | 34 | NC |
| 35 | NC | 36 | NC |
| 37 | GND | 38 | GND |
| 39 | NC | 40 | NC |

证据：`AN9238用户手册REV1.0.pdf`，PDF 第 9-10 页；`原理图/an9238-2019-9-8.pdf`，PDF 第 1 页。

### 2.4 商家例程与 AX7Z020 例程

| 平台 | 工程/顶层 | 工具与器件 | 采样实现 | 复用结论 |
|---|---|---|---|---|
| AX301B | `test/ax301b/`；`ad9238_test` | Quartus Prime Lite 17.1；Cyclone IV E `EP4CE6F17C8` | 50 MHz PLL 到 65 MHz；两路同钟；`ad.v` 上升沿寄存；SignalTap/UART | 只参考模块接口、码值换算与基础采集思想；PLL、QSF、管脚不可复用 |
| AX309 | `test/ax309/`；`ad9238_test` | ISE 14.7；Spartan-6 `XC6SLX9-2FTG256` | 50 MHz PLL 到 65/50 MHz；两路同钟；`ad.v` 上升沿寄存；ChipScope/UART | 只参考模块接口、码值换算与基础采集思想；PLL、UCF、管脚不可复用 |

- `CONFIRMED_SOURCE`：两平台的 `ad.v`、`volt_cal.v`、`bcd.v`、`clkdiv.v`、`uart.v`、`uarttx.v` 的 SHA-256 分别逐文件一致；顶层因 PLL 接口和调试核不同而不相同。
- `CONFIRMED_SOURCE`：两平台约束均使用 3.3 V I/O；均未使用或约束 OTR，也未建立 ADC 数据 input delay。
- `CONFIRMED_SOURCE`：AX7Z020 原厂 `13_ad9238_dma_hdmi` 的 J21 数据与 CLK 管脚逐位匹配本模块 40 针定义；CH2 对应工程 `adc_ch1_*`，CH1 对应 `adc_ch0_*`。OTR 两针未进入工程顶层。
- `CONFLICT`：AX7Z020 原厂 13 工程的 ADC 时钟约 66.667 MHz，高于 AD9238-65 datasheet 的 65 MSPS 最大转换率；M3 不得沿用该频率，必须选择不超过已确认额定值的时钟并重新约束/验证。
- `UNVERIFIED_ON_HARDWARE`：管脚逻辑匹配尚未经过连接方向、插接防反、Bank VCCO、输入时序和实物采样验证。

### 2.5 M3 前必须补齐

1. 确认实物模块/PCB 修订、连接器方向、AX7Z020 对应 Bank 及实测 VCCO=3.3 V。
2. 冻结采样频率 `ADC_FS_HZ <= 65_000_000`，确认时钟源、占空比、抖动、启动/停钟策略；不采用原厂 66.667 MHz 配置。
3. 根据 `tPD(min/max)`、FPGA 时钟到模块与数据返回的板级延迟建立 generated clock、`set_input_delay -min/-max` 和必要的时钟相位/IOB策略。
4. 以“同一内部上升沿取前一字”为首选候选，并与移相/下降沿方案做静态时序比较；最终以约束和ILA扫相结果冻结，不能只凭示例`posedge`。
5. 决定 OTR 是否接入、同步、计数并随调试包上报；当前原厂例程忽略 OTR。
6. 通过直流点与低频正弦校准零点、增益、通道偏差和饱和码；确认模拟源阻抗及安全幅度。

## 3. AN9767 双通道 DAC 模块

### 3.1 核心事实

| 状态 | 事实 | 证据 |
|---|---|---|
| `CONFIRMED_MANUAL` `CONFIRMED_SCHEMATIC` | 模块型号 AN9767，用户手册 REV1.0；原理图 Rev1.0。板载转换器为 1 片 AD9767。 | `AN9767用户手册REV1.0.pdf`，PDF 第 1-3 页；`原理图/AN9767-2020-4-26.pdf`，PDF 第 1 页 |
| `CONFLICT` | 原理图文件名为`AN9767-2020-4-26.pdf`，第2页标题日期为2020-02-20，第1页标题日期为2021-08-25；三者不一致。能确认Rev1.0和电路内容，但不能据文件名冻结实物PCB日期。 | AN9767原理图 PDF 第 1-2 页 |
| `CONFIRMED_MANUAL` `CONFIRMED_DATASHEET` | 双通道、每通道 14 bit，最高输出更新率 125 MSPS。 | 用户手册 PDF 第 3-4 页；`datasheet/AD9767.pdf`，PDF 第 3、11-13 页 |
| `CONFIRMED_MANUAL` `CONFIRMED_SCHEMATIC` | 每通道电流差分经第一级 AD8065 转为约 -1 V～+1 V，再由第二级 AD8065 放大到标称 -5 V～+5 V；每通道第二级有 5 kΩ 可调电阻调增益。 | 用户手册 PDF 第 5-7 页；原理图 PDF 第 1 页 |
| `CONFIRMED_DATASHEET` `CONFIRMED_SCHEMATIC` | 数字码是 straight binary：DB13 为 MSB，DB0 为 LSB。模块 MODE 通过 0 Ω 上拉到 D3V3，固定为 Dual Port，两通道各自有 14-bit DATA、WRT、CLK。 | AD9767 datasheet PDF 第 11-12 页；原理图 PDF 第 1 页 |
| `CONFIRMED_MANUAL` `CONFIRMED_DATASHEET` | 标称满增益映射：`0x0000`→-5 V，`0x2000`→0 V，`0x3FFF`→+5 V。端点幅度受可调增益、负载和模拟误差影响。 | 用户手册 PDF 第 7 页；datasheet PDF 第 11 页；原理图 PDF 第 1 页 |
| `CONFIRMED_SCHEMATIC` `CONFIRMED_DATASHEET` | 模块由 40 针 +5 V 供电，本地 1117-3.3 产生 D3V3 并给 AD9767 DVDD；因此 DATA/CLK/WRT 是 3.3 V 数字接口，不是 5 V I/O。DVDD=3 V 时 datasheet 给出 VIH≥2.1 V、VIL≤0.9 V。 | 原理图 PDF 第 1-2 页；AD9767 datasheet PDF 第 4、12 页 |
| `CONFIRMED_DATASHEET` | Dual Port 下，WRT 上升沿装载通道输入锁存器，CLK 上升沿装载 DAC 锁存器；CLK 上升沿应早于或同时于 WRT，上升沿若晚于 WRT 则间隔至少 2 ns。数据 setup≥2.0 ns、hold≥1.5 ns；最佳实践是数据在 50% 占空比时钟的下降沿附近变化。 | AD9767 datasheet PDF 第 4、11-13 页 |
| `CONFIRMED_SOURCE` `INFERRED` | 商家正弦例程把 CLK 与 WRT 都接 125 MHz，datasheet允许二者同时上升并以一拍流水工作。AX7102中ROM地址在下降沿更新，1024×14 ROM原语输出寄存器已使能；下一上升沿ROM寄存输出更新，而DAC同沿锁存此前稳定的旧ROM字。因此地址更新与模拟输出相隔流水延迟，并不自动证明DAC hold满足。 | 用户手册 PDF 第 17-18 页；AX7102 `ad9767_test.v`、`ROM.xci`；AD9767 datasheet PDF 第 11-13 页 |
| `UNVERIFIED_ON_HARDWARE` | 手中模块 PCB 修订、两个增益电位器位置、实际零点/满幅、负载、重建滤波、125 MHz 信号完整性和双通道偏差尚未测量。 | 本轮未上板、未测量 |

### 3.2 编码冲突处理

| 状态 | 冲突 | 处理结果 |
|---|---|---|
| `CONFLICT` | 用户手册 PDF 第 6 页出现“两路 DA 输出都为补码形式的电流输出”文字，但 PDF 第 7 页码值表把 `0x2000` 定义为零点。 | AD9767 datasheet 明确写 `straight binary`；MODE 原理图只选择端口时序，不改变编码；商家 ROM 从 `0x2000` 起并覆盖约 `0x0000...0x3FFF`，AX7Z020 原厂 `wave.c` 也生成 `sin*8192+8192`。因此数字接口应按 **straight binary / 无符号中点偏置** 处理。手册“补码”文字不得作为 RTL 编码依据。 |

### 3.3 40 针接口

| Pin | 信号 | Pin | 信号 |
|---:|---|---:|---|
| 1 | GND | 2 | +5V |
| 3 | P1_DATA13 | 4 | P1_DATA12 |
| 5 | P1_DATA11 | 6 | P1_DATA10 |
| 7 | P1_DATA9 | 8 | P1_DATA8 |
| 9 | P1_DATA7 | 10 | P1_DATA6 |
| 11 | P1_DATA5 | 12 | P1_DATA4 |
| 13 | P1_DATA3 | 14 | P1_DATA2 |
| 15 | P1_DATA1 | 16 | P1_DATA0 |
| 17 | P1_WRT | 18 | P1_CLK |
| 19 | P2_CLK | 20 | P2_WRT |
| 21 | P2_DATA13 | 22 | P2_DATA12 |
| 23 | P2_DATA11 | 24 | P2_DATA10 |
| 25 | P2_DATA9 | 26 | P2_DATA8 |
| 27 | P2_DATA7 | 28 | P2_DATA6 |
| 29 | P2_DATA5 | 30 | P2_DATA4 |
| 31 | P2_DATA3 | 32 | P2_DATA2 |
| 33 | P2_DATA1 | 34 | P2_DATA0 |
| 35 | NC | 36 | NC |
| 37 | GND | 38 | GND |
| 39 | NC | 40 | NC |

证据：`AN9767用户手册REV1.0.pdf`，PDF 第 8-9 页；`原理图/AN9767-2020-4-26.pdf`，PDF 第 1 页。

### 3.4 商家例程与 AX7Z020 例程

| 平台 | 目录 | 工具与器件 | 顶层/公共结构 | 复用结论 |
|---|---|---|---|---|
| AX301 | `verilog/ad9767_ax301/{sin_wave,trig_wave}/` | Quartus II 12.1；Cyclone IV E `EP4CE6F17C8` | `ad9767_test`；PLL 125 MHz；正弦 ROM 或递增码 | 参考 DATA/CLK/WRT 时序思想；QSF、PLL、ROM IP不可复用 |
| AX309 | `verilog/ad9767_ax309/{sin_wave,trig_wave}/` | ISE 14.7；Spartan-6 `XC6SLX9-2FTG256` | `ad9767_test`；PLL 125 MHz；正弦 ROM 或递增码 | 参考时序思想；UCF、PLL、ChipScope不可复用 |
| AX515 | `verilog/ad9767_ax515/{sin_wave,trig_wave}/` | Quartus II 12.1；Cyclone IV E `EP4CE15F23C8` | 与 AX301 对应顶层逐字一致 | 参考时序思想；板卡工程不可复用 |
| AX516 | `verilog/ad9767_ax516/{sin_wave,trig_wave}/` | ISE 14.7；Spartan-6 `XC6SLX16-2CSG324` | 与 AX309 对应顶层逐字一致 | 参考时序思想；板卡工程不可复用 |
| AX7102 | `verilog/ad9767_ax7102/{sin_wave,trig_wave}/` | Vivado 2015.4；Artix-7 `XC7A100T-2FGG484` | `ad9767_test`；差分 200 MHz 输入，经 Clock Wizard 得 125 MHz；正弦 ROM或递增码 | 7-series 原语/思路可阅读；XDC、器件、时钟 IP和工程配置不可复用 |

- `CONFIRMED_SOURCE`：正弦例程共同结构为两通道同一125MHz CLK/WRT、同一14-bit ROM数据、ROM地址在下降沿递增。AX7102 PLL XCI明确为200MHz输入、50/125MHz输出，ROM为1024×14且primitive output register使能；不同FPGA家族的PLL/ROM IP接口不同，顶层并非全部逐字一致。
- `CONFIRMED_SOURCE`：触发/锯齿例程在部分 Quartus 版本中对通道1使用反相 CLK/WRT、并在正沿更新数据，而 ISE/AX7102 版本使用同相时钟和下降沿更新；这些板卡专用差异不能作为新工程的统一时序规范。
- `CONFIRMED_SOURCE`：AX7102 XDC 只有管脚和 LVCMOS33，未给 DATA 相对 CLK/WRT 的 output delay。
- `CONFIRMED_SOURCE`：AX7Z020 原厂 `16_ad9767_sg_dma` 的 J21 两路 DATA/CLK/WRT 管脚逐位匹配 AN9767 40针接口；PS FCLK1 125 MHz 同时驱动模块 CLK 和发送 IP，发送 IP令 `WRT=dac_clk`，并输出 straight-binary 14-bit 数据。
- `CONFIRMED_SOURCE`：原厂16例程的数据寄存器在`dac_clk`上升沿变化，外部CLK/WRT同沿意图锁存此前稳定的前一数据字；但新数据也在该有效沿后变化，可能侵蚀1.5ns hold。XDC未给output delay，也未使用明确的ODDR/IOB源同步输出结构，不能原样复用。
- `UNVERIFIED_ON_HARDWARE`：虽然管脚与协议语义匹配，但未验证 Bank VCCO、板级偏斜、setup/hold、满速波形质量和模拟幅度。

### 3.5 M3 最小 J20 集成

状态：`CURRENT_M3_MINIMAL_STIMULUS`。

- `USER_CONFIRMED`：AN9767 已安装于 J20、使用 DAC1；AN9238 已安装于 J21、使用 AD1；DAC1 已通过模拟同轴线连接 AD1；两模块供电正常，JTAG/UART 可用。
- `CONFIRMED_MANUAL` `CONFIRMED_SCHEMATIC`：J20 Pin 1=GND、Pin 2=+5 V；DAC1 的模块 Pin 3–18 逐项连接 J20 Pin 3–18；DAC2 的 Pin 19–34 也连接 FPGA；Pin 35/36 在模块端 NC。
- `CONFIRMED_SCHEMATIC`：J20 网络 `IO1_*` 位于 Zynq Bank 34，`VCCIO_34` 通过 R68（0 Ω）接 `VCC3V3`；J20 数字输出使用 `LVCMOS33`。
- `CONFIRMED_CROSS_REFERENCE`：J20 的 DATA/CLK/WRT PACKAGE_PIN 必须由开发板手册/原理图和 AN9767 Pin 表逐项连接；原厂 16 的 J21 XDC 只用于信号语义交叉参考，不能平移管脚。
- M3 只实现 DAC1 的 `FIXED_MID`、三档安全 TWO_LEVEL、小范围 RAMP 和小幅 SINE_LUT；DAC2 不动态输出，但其 DATA/CLK/WRT 必须由 FPGA 驱动为确定性安全中点状态。
- M3 必须让 DATA 在有效上升沿相反边沿更新并进入 IOB，CLK/WRT 使用明确的 IOB 转发结构；依据 `tS=2.0 ns`、`tH=1.5 ns`和声明的板级偏斜建立 generated clock 与 `set_output_delay -min/-max`。
- 真实 VCCO、板级偏斜、setup/hold 裕量、实际零点/增益、负载和模拟输出仍是 `UNVERIFIED_ON_HARDWARE`。

### 3.6 M7 正式 DAC 子系统

状态：`FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`。

- M7 才实现通用连续 DAC 数据路径、DAC FIFO、双缓冲、underflow、停止/重启、恢复、DSP 输出源、DDR 波形回放以及按需求启用的双通道动态输出。
- 原厂 SG DMA 演示不能原样使用；是否采用 MM2S/SG 必须由 M7 吞吐和缓冲需求证明。
- M3 的最小 J20 安全测试源不构成上述正式 DAC 子系统。
- AN9767→AN9238 环回只能提供两个模块和数字链路的联合功能证据，不能拆分证明 AN9767 绝对输出电压、AN9238 绝对增益/极性、频响、失真或两个模块各自的非线性。

当前系统不存在也不使用 AD9361。M3 路线与门禁以 `docs/M3_ROUTE_FREEZE_V1.2.md` 为唯一依据。

## 4. 当前冻结结论

- `CONFIRMED_*`：M3 的目标采集模块为 AN9238/AD9238，双通道 12-bit、offset binary、FPGA 提供采样时钟、额定最高 65 MSPS。
- `CONFIRMED_*`：M3 的最小激励和 M7 的正式输出模块均为 AN9767/AD9767，双通道 14-bit、straight binary、Dual Port、额定最高 125 MSPS。
- `USER_CONFIRMED`：AN9767@J20/DAC1 到 AN9238@J21/AD1 的物理安装和同轴连接存在；该状态不是测量或实验室证据。
- `UNVERIFIED_ON_HARDWARE`：资料与源码事实、用户确认和离线实现均不能替代真实 VCCO、物理时序、模拟幅度、频响、失真和稳定性验证。
- `FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`：M3 仅实现最小安全激励；完整 DAC 数据通路继续后移到 M7。
