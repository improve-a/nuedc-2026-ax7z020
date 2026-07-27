# AX7Z020 硬件事实

## 状态定义

- `CONFIRMED`：有当前板手册、原理图或工程文件直接支持。
- `INFERRED`：由文件组织或多个证据推断，但尚缺直接核验。
- `UNVERIFIED`：需要实物照片、完整丝印、当前工程、模块原理图或上板测量确认。

“手册记录的配置”和“当前手中实物”在本文件中严格区分。

## 板级事实

| 状态 | 事实 | 证据 | 边界说明 |
|---|---|---|---|
| CONFIRMED | 当前资料对应 ALINX AX7Z020 开发板，采用核心板加扩展底板结构。 | `AX7Z020开发板用户手册.pdf`，PDF 第 1、5-7 页 | 这是当前板手册的明确描述。 |
| CONFIRMED | 手册版本为 REV1.0。 | `AX7Z020开发板用户手册.pdf`，PDF 第 2 页 | 文档版本，不等同 PCB 硬件版本。 |
| CONFIRMED | 手册记录核心板使用 `XC7Z020-2CLG400I`，器件集成双核 Cortex-A9 PS 与 PL。 | `AX7Z020开发板用户手册.pdf`，PDF 第 6、8、9、11 页 | 这是手册/BOM 级事实；当前实物完整丝印仍需确认。 |
| CONFIRMED | 手册记录核心板有两片 Micron `MT41K256M16TW-107` DDR3，每片 `256M x 16bit`，总容量 1GB、总线宽 32bit，最高 533MHz（1066Mbps 数据率）。 | `AX7Z020开发板用户手册.pdf`，PDF 第 8、11-12 页 | 实物批次是否替换兼容料尚未检查。 |
| CONFIRMED | 手册记录板载 QSPI Flash 为 `W25Q256FVEI`，容量 256Mbit/32MB，连接到 PS Bank 500。 | `AX7Z020开发板用户手册.pdf`，PDF 第 16-17 页 | 具体实物丝印未核对。 |
| CONFIRMED | 手册记录 PS 有源时钟为 33.333333MHz，信号 `PS_CLK_500` 接器件管脚 E7。 | `AX7Z020开发板用户手册.pdf`，PDF 第 17-18 页 | 当前板实测频率未进行。 |
| CONFIRMED | 手册记录底板向 PL 提供 50MHz `PL_GCLK1`，接器件管脚 U18。 | `AX7Z020开发板用户手册.pdf`，PDF 第 18 页；`hardware/01_原理图/ax7z010_ax7z020原理图.pdf`，PDF 第 1 页框图 | 使用前仍要以当前例程 XDC 和原理图对应页复核。 |
| CONFIRMED | 手册记录 1 路 10/100/1000M Ethernet，PHY 为 `KSZ9031RNX`，通过 PS 端接口连接。 | `AX7Z020开发板用户手册.pdf`，PDF 第 29 页 | RGMII/RMII 工作方式与时钟约束需在具体工程中确认。 |
| CONFIRMED | 板载 AD 输入属于 Zynq XADC 模拟输入通道；手册给出两路外部模拟信号 SMA 输入和对应 XADC 管脚。 | `AX7Z020开发板用户手册.pdf`，PDF 第 7、34-35 页 | 这些接口不是外接高速并行 ADC 模块，不能替代电赛高速采样链路。 |
| CONFIRMED | 手册记录 HDMI 为 PL 侧输出接口，最高描述为 1080P@60Hz。 | `AX7Z020开发板用户手册.pdf`，PDF 第 35 页 | 实际分辨率取决于工程时序、像素时钟和显示器。 |
| CONFIRMED | 手册记录底板有两个 40 针扩展口；每个扩展口包含电源、地和用户 IO，并明确警告 5V 设备不能直接连接 FPGA IO。 | `AX7Z020开发板用户手册.pdf`，PDF 第 45-48 页 | 具体模块接线必须再次核对扩展口表格和模块原理图。 |
| CONFIRMED | 手册记录开发板输入电源为 DC 5V，VCCIO35 可经跳帽选择 3.3V、2.5V 或 1.8V。 | `AX7Z020开发板用户手册.pdf`，PDF 第 48 页 | 上板前必须实测跳帽和 Bank 电压，不能仅依赖默认值。 |

## 工程证据（不等同实物事实）

| 状态 | 事实 | 证据 | 边界说明 |
|---|---|---|---|
| CONFIRMED | `course_s1` 与 `course_s2_sdk` 浅层发现的 42 个原厂 `.xpr` 均记录 Vivado 2017.4。 | 各例程根部 `.xpr` 的 `Product Version` 注释 | 说明例程生成版本，不说明本机当前安装版本。 |
| CONFIRMED | 上述 42 个 `.xpr` 的目标器件配置均为 `xc7z020clg400-2`。 | 各例程 `.xpr` 中 `Option Name="Part"` | 说明例程配置，不足以确认实物温度等级或完整订货号。 |
| CONFIRMED | DMA 回环例程 Block Design 包含 AXI DMA、AXI-Stream Data FIFO、System ILA 和 PS7，且 DMA `c_include_sg=0`。 | `course_s2_sdk/course_s2_sdk/10_dma_loopback/dma_test.srcs/sources_1/bd/top/top.bd` | 尚未运行例程。 |
| CONFIRMED | 高速 ADC 普通 DMA 例程包含两路 `ad9238_sample`、两路 AXI DMA、AXI VDMA 和 HDMI 视频链路，DMA `c_include_sg=0`。 | `course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/ad9238_dma_hdmi.srcs/sources_1/bd/design_1/design_1.bd` | 仅证明例程结构，外接模块和上板行为未确认。 |
| CONFIRMED | 对应 SG ADC 例程的两个 DMA 均配置 `c_include_sg=1`；DAC SG 例程也配置 `c_include_sg=1` 并包含 `ad9767_send` 自定义 IP。 | `course_s2_sdk/course_s2_sdk/15_ad9238_sg_dma_hdmi/ad9238_dma_hdmi.srcs/sources_1/bd/design_1/design_1.bd`；`course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/dma_da.srcs/sources_1/bd/top/top.bd` | 尚未核查描述符布局、缓存一致性和实测吞吐。 |

## 当前 M0 工程证据

| 状态 | 事实 | 证据 | 边界说明 |
|---|---|---|---|
| CONFIRMED | M0 最小 PL 控制面已在 `xc7z020` 上通过，包含 PS GP0、AXI-Lite 寄存器、复位/ready/CDC、OCM 裸机程序和 UART1 板测。 | `work/00_m0_base/reports/M0_BUILD_STATUS.md`；`work/00_m0_base/reports/evidence/M0_BOARD_PASS.txt` | 仅验证控制面；不覆盖 ADC、DAC、DMA、DDR 数据读写或 DSP。 |
| CONFIRMED | 指定官方 `07_ps_axi_gpio` preset 的 DDR 器件字段为 `MT41J256M16 RE-125`，而板卡手册记录板级 DDR 为 `MT41K256M16TW-107`。 | `work/00_m0_base/config/ax7z020_ps7_properties.tcl`；`AX7Z020开发板用户手册.pdf`，PDF 第 8、11-12 页 | M0 保持官方 preset，不擅自替换型号；二者差异必须在独立 DDR 验证中处理。 |
| CONFIRMED | M0 上板脚本执行 `ps7_init`、`ps7_post_config`，应用程序及堆栈链接到 OCM。 | `work/00_m0_base/tcl/program_and_run.tcl`；`work/00_m0_base/sw/lscript.ld` | `PS7_DDR_INIT_SEQUENCE_EXECUTED` 不等于 DDR 数据读写通过；`DDR_READ_WRITE_INTEGRITY_NOT_VERIFIED`、`DDR_SUSTAINED_ACCESS_NOT_VERIFIED`。 |

## 已选外接模块事实

模块级状态和证据采用更细的 `CONFIRMED_MANUAL/SCHEMATIC/DATASHEET/SOURCE` 标记，完整内容见 `docs/MODULE_FACTS.md`。

| 状态 | 事实 | 证据 | 边界说明 |
|---|---|---|---|
| CONFIRMED | 当前计划使用的高速 ADC 模块为 AN9238：1片 AD9238，双通道 12-bit，offset binary，FPGA提供两路采样时钟，额定最高 65 MSPS，模块模拟输入标称 -5 V～+5 V。 | `D:\FPGA\AN9238\CD\CD\AN9238用户手册REV1.0.pdf`，PDF 第 4-10 页；模块原理图 PDF 第 1-2 页；AD9238 datasheet PDF 第 6、16、19 页 | 是资料与选型事实；实物修订、电气和上板行为未验证。 |
| CONFIRMED | 当前计划使用的高速 DAC 模块为 AN9767：1片 AD9767，双通道 14-bit，straight binary，Dual Port，额定最高 125 MSPS，模块模拟输出标称/可调至 -5 V～+5 V。 | `D:\FPGA\AN9767\AN9767_CD\AN9767_CD\CD\AN9767用户手册REV1.0.pdf`，PDF 第 3-9 页；模块原理图 PDF 第 1-2 页；AD9767 datasheet PDF 第 3-4、11-13 页 | 是资料与选型事实；实物修订、增益、负载和上板行为未验证。 |
| CONFIRMED | AX7Z020 原厂 13 例程的 J21 DATA/CLK 与 AN9238 40针接口逐位相符；未接入两个 OTR。 | AX7Z020手册 PDF 第 47-48 页；`13_ad9238_dma_hdmi/.../ad9238.xdc`；AN9238手册 PDF 第 9-10 页 | 逻辑管脚对应已确认，不代表连接方向、Bank电压或时序已验证。 |
| CONFIRMED | AX7Z020 原厂 16 例程的 J21 双路 DATA/CLK/WRT 与 AN9767 40针接口逐位相符。 | AX7Z020手册 PDF 第 47-48 页；`16_ad9767_sg_dma/.../ad9767.xdc`；AN9767手册 PDF 第 8-9 页 | 逻辑管脚对应已确认，不代表 output delay 或模拟输出已验证。 |
| CONFIRMED | AN9238 模块数字输出和 AN9767 模块数字输入均为 3.3 V 逻辑；两套 AX7Z020 原厂 XDC 均使用 LVCMOS33。 | 两模块原理图；AD9238/AD9767 datasheet；原厂 13/16 XDC | 上板前仍必须实测相关 Bank VCCO/跳帽。 |
| CONFIRMED | 原厂 13 例程约 66.667 MHz ADC 时钟高于 AD9238-65 的 65 MSPS datasheet 上限，不能作为 M3 冻结频率。 | `13_ad9238_dma_hdmi` BD；AD9238 datasheet PDF 第 6 页 | M3 必须重新选择不超过 65 MHz 的采样频率并做时序约束。 |

## M3 计划安装与激励拓扑

| 状态 | 计划 | 当前证据 | 未验证边界 |
|---|---|---|---|
| `PROPOSED / UNVERIFIED_ON_HARDWARE` | AN9238 计划安装于 J21，作为 M3 高速 ADC；其数字输出进入 FPGA 采集链。 | 原厂 13 的 J21 DATA/CLK 与模块 40 针逻辑定义对应；模块接口和编码事实见 `docs/MODULE_FACTS.md`。 | 机械方向、Pin 1、实际 Bank、Bank VCCO、模块 5 V 供电、时钟/数据时序和上板行为均未验证。 |
| `PROPOSED / UNVERIFIED_ON_HARDWARE` | `AD9361 TX / DAC1 -> 模拟同轴线 -> AN9238 AD1`，AD9361 只作为 M3 受控模拟激励源。 | 当前正式 M3 路线见 `docs/M3_ROUTE_FREEZE_V1.0.md` Revision V1.1。 | 作为模拟参考仍是 `UNVERIFIED_AS_ANALOG_REFERENCE`；AD9361 物理输出口、频率、衰减、波形/源、同轴接头、连接损耗、AN9238 安全输入范围及双方绝对模拟性能均未确认。 |
| `OPTIONAL / DEFERRED_TO_M7` | AN9767 是项目目标 DAC 模块；J20 方案、正式数字接口和闭环统一推迟至 M7。 | AN9767 模块与原厂 J21 参考接口事实见 `docs/MODULE_FACTS.md`。 | J20 DATA/CLK/WRT、实际 Bank、Bank VCCO、完整 XDC、output delay、机械兼容、供电和模拟输出均未验证。 |

上述 M3 拓扑是工程计划，不是 AD9361 或 AN9238 的独立模拟性能确认。扩展口固定 3.3 V 电源脚不能作为 FPGA Bank VCCO 的测量证据；raw 观察出口通过前不得开启 AD9361 TX。

## 推断与待确认

| 状态 | 事项 | 当前依据 | 需要的确认 |
|---|---|---|---|
| INFERRED | 原厂例程可作为当前板的初始参考工程。 | 例程 `.xpr` 目标器件与当前板手册一致，且教程目录对应这些例程。 | 复制工程后检查 XDC、Bank 电压、接口模块版本并重新生成报告。 |
| INFERRED | `hardware/` 与 `01_hardware/hardware/` 很可能是同一硬件资料的两个入口。 | 两者浅层目录分类相同。 | 后续只读比较文件清单或哈希后选择单一索引入口。 |
| UNVERIFIED | 当前实物 Zynq 的完整丝印、速度等级和温度等级。 | 手册记录 `XC7Z020-2CLG400I`，例程配置为 `xc7z020clg400-2`。 | 拍摄清晰芯片丝印照片，或读取当前真实工程器件配置后与实物交叉核对。 |
| UNVERIFIED | 当前底板/核心板的 PCB 修订版本及是否与 REV1.0 手册和 2019 原理图完全一致。 | 尚未查看实物丝印和 PCB 版本。 | 拍摄正反面、版本号、跳帽和关键芯片。 |
| UNVERIFIED | 手中 AN9238 实物的 PCB 修订、连接器方向、输入校准、通道偏差、OTR行为和最高可靠采样率。 | 型号与资料已确认，但本轮未查看实物或测量。 | 模块正反面照片、上电前连通/电压检查、直流点和时钟/数据实测。 |
| UNVERIFIED | 手中 AN9767 实物的 PCB 修订、连接器方向、两个增益电位器设置、负载、重建滤波和最高可靠更新率。 | 型号与资料已确认，但本轮未查看实物或测量。 | 模块正反面照片、上电前连通/电压检查、三点码值和时钟/数据实测。 |
| UNVERIFIED | 当前各 PL Bank 的真实供电电压及扩展口模块的 I/O 标准兼容性。 | 手册说明部分 VCCIO 可调，但未检查跳帽和模块。 | 上电前检查原理图、跳帽位置并用万用表测量。 |
| CONFIRMED | 本机工具链采用 Vivado/SDK/XSCT 2019.1，不使用 Vitis；原厂2017.4工程保持只读，M0 新工程已完成仿真、综合、实现和板测。 | `docs/TOOLCHAIN_STATUS.md`；`work/00_m0_base/reports/M0_BUILD_STATUS.md` | 不代表原厂例程已重新构建，也不扩展为 ADC/DAC/DMA/DDR 数据路径验证。 |
