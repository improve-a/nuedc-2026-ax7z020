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

## 推断与待确认

| 状态 | 事项 | 当前依据 | 需要的确认 |
|---|---|---|---|
| INFERRED | 原厂例程可作为当前板的初始参考工程。 | 例程 `.xpr` 目标器件与当前板手册一致，且教程目录对应这些例程。 | 复制工程后检查 XDC、Bank 电压、接口模块版本并重新生成报告。 |
| INFERRED | `hardware/` 与 `01_hardware/hardware/` 很可能是同一硬件资料的两个入口。 | 两者浅层目录分类相同。 | 后续只读比较文件清单或哈希后选择单一索引入口。 |
| UNVERIFIED | 当前实物 Zynq 的完整丝印、速度等级和温度等级。 | 手册记录 `XC7Z020-2CLG400I`，例程配置为 `xc7z020clg400-2`。 | 拍摄清晰芯片丝印照片，或读取当前真实工程器件配置后与实物交叉核对。 |
| UNVERIFIED | 当前底板/核心板的 PCB 修订版本及是否与 REV1.0 手册和 2019 原理图完全一致。 | 尚未查看实物丝印和 PCB 版本。 | 拍摄正反面、版本号、跳帽和关键芯片。 |
| UNVERIFIED | 实际购买的高速 ADC 模块型号、位宽、采样率、编码格式、时钟方式和模拟输入范围。 | 仅发现原厂参考例程，未获得实物模块证据。 | 模块照片、完整型号、原理图和手册。 |
| UNVERIFIED | 实际购买的高速 DAC 模块型号、位宽、更新率、编码格式、时钟方式和模拟输出范围。 | 浅层仅确认存在 `AN9767.zip`，未解压且未确认实物。 | 模块照片、完整型号、原理图和手册。 |
| UNVERIFIED | 当前各 PL Bank 的真实供电电压及扩展口模块的 I/O 标准兼容性。 | 手册说明部分 VCCIO 可调，但未检查跳帽和模块。 | 上电前检查原理图、跳帽位置并用万用表测量。 |
| UNVERIFIED | 当前本机 Vivado/Vitis 版本，以及是否存在待继续开发的用户工程。 | 本轮未运行工具链，根目录浅层未发现独立用户工程。 | 用户指定工程路径；只读检查 `.xpr` 后再决定迁移策略。 |
