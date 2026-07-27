# AX7Z020 项目资料地图

## 范围与状态

- 本索引仅面向当前 AX7Z020 开发板和电赛相关的 FPGA/DSP 工作。
- Primary 项目为 `D:\FPGA\AX7Z020`，是唯一可写目录。
- `D:\FPGA\AN9238` 与 `D:\FPGA\AN9767` 是外部商家 Source folders，均按只读资料处理；不复制、迁移或修改其中内容。
- 当前索引包含初始浅层盘点、四个 AX7Z020 例程深读及 AN9238/AN9767 定向深读。M0、M1、M2 已完成并冻结；正式 M3 开发分支为 `feat/m3-an9238-acquisition`，M3 尚未实施，当前状态见 `docs/CURRENT_STATUS.md`。
- 原厂教程工程仅作为参考例程；未经过本轮仿真、综合、实现或上板验证。
- 路径均相对于仓库根目录 `D:\FPGA\AX7Z020`。

## 根目录资料入口

| 路径 | 用途 | 本轮处理 |
|---|---|---|
| `AGENTS.md` | 工作规则、证据优先级、FPGA 工程约束 | 已读取 |
| `CODEX_INIT_PROMPT.md` | 第一阶段知识库目标 | 已读取 |
| `readme_学习从我开始.txt` | 原厂资料包目录说明；注明教程以 Vivado 2017.4 为基准 | 已读取（按 GBK 解码） |
| `AX7Z020开发板用户手册.pdf` | 当前开发板功能、器件、接口和页码依据 | 已核对目录及关键页面 |
| `cource_s1_ALINX_ZYNQ(AX7Z010_AX7Z020)开发平台基础教程V1.04.pdf` | Vivado、PL/PS、XDC、ILA、AXI、VDMA 等基础教程 | 仅核对封面、版本和目录页 |
| `course_s2_ALINX_ZYNQ(AX7Z020_AX7Z010)开发平台SDK应用教程V1.05.pdf` | 裸机、DDR、BRAM、DMA、ADC、DAC、Ethernet 等教程 | 仅核对封面、版本和目录页 |

## 外部只读模块资料

| 绝对路径 | 属性 | 资料组织 | 当前最高优先级入口 |
|---|---|---|---|
| `D:\FPGA\AN9238` | 只读 Source folder | 逻辑根 `CD\CD\`；手册、3页原理图、AD9238 datasheet、AX301B/AX309例程 | `AN9238用户手册REV1.0.pdf`、`原理图\an9238-2019-9-8.pdf`、`芯片手册\AD9238.pdf`、`test\*\srcs\` |
| `D:\FPGA\AN9767` | 只读 Source folder | 逻辑根 `AN9767_CD\AN9767_CD\CD\`；手册、2页原理图、AD9767 datasheet、五个平台正弦/递增码例程 | `AN9767用户手册REV1.0.pdf`、`原理图\AN9767-2020-4-26.pdf`、`datasheet\AD9767.pdf`、`verilog\ad9767_*\` |

模块集中事实、40针定义、编码、时序、冲突和 M3/M7 门禁见 `docs/MODULE_FACTS.md`。AN9767 的完整输出路径状态为 `OPTIONAL / DEFERRED_TO_M7`。

## 项目路线与冻结档案

| 文档 | 定位 |
|---|---|
| `docs/M0_M2_FINAL_ARCHITECTURE.md` | 进入 M3 前的 M0–M2 总架构冻结档案 |
| `docs/M3_ROUTE_FREEZE_V1.0.md` | Revision V1.1：M3 上位路线、M3-0～M3-4 顺序、AD9361 外部激励安全规则、门禁和证据边界的主依据；不是实施报告 |
| `docs/CONTEST_BASELINE_PLAN.md` | M0–M7 总体架构与阶段规划；M3 细节引用上位路线冻结文档 |

当前 M3 路线摘要：

```text
PROPOSED / UNVERIFIED_AS_ANALOG_REFERENCE

AD9361 TX / DAC1
-> 模拟同轴线
-> AN9238 AD1
-> adc_interface / adc_async_fifo / sample_format
-> 非阻塞 debug FIFO / packetizer
-> M2 Simple S2MM / HP0 / DDR
```

AD9361 只作为受控模拟激励源，不进入数字 `source_mux`；raw 观察出口通过前不得开启 TX。AN9767 J20 集成与正式输出路径推迟至 M7。

## 目录地图

| 路径 | 主要用途 | 重要内容或入口 |
|---|---|---|
| `01_hardware/hardware/` | 原厂硬件资料的包装目录 | 原理图、PCB、结构图、芯片手册；本轮未与 `hardware/` 逐项比对 |
| `hardware/` | 直接可访问的硬件资料 | `01_原理图/`、`02_PCB/`、`03_结构尺寸图/`、`04_芯片手册/` |
| `course_s1/course_s1/` | Vivado/Zynq 基础原厂例程 | LED、HDMI、PS、EMIO、AXI GPIO、Ethernet、自定义 PWM IP、VDMA HDMI |
| `course_s2_sdk/course_s2_sdk/` | SDK 裸机与数据通路原厂例程 | XADC、DDR、BRAM、DMA、ADC、DAC、HDMI、Ethernet 等 |
| `配套模块/` | 扩展模块压缩资料 | 浅层确认存在 `AN9767.zip`；本轮未解压，未把压缩包内容作为证据 |

## 硬件资料位置

| 类别 | 位置 | 说明 |
|---|---|---|
| 当前板原理图 | `hardware/01_原理图/ax7z010_ax7z020原理图.pdf` | 14 个 PDF 页；本轮仅视觉核对 PDF 第 1 页系统框图，后续需要按接口逐页核对 |
| PCB | `hardware/02_PCB/AX7Z010_AX7Z020_PCB_Allegro.brd` | 原厂 Allegro PCB 文件；本轮未打开 |
| 结构尺寸 | `hardware/03_结构尺寸图/AX7Z010_AX7Z020.pdf`、同目录 DXF | PDF 1 页；后续机械装配时使用 |
| Zynq 资料 | `hardware/04_芯片手册/ZYNQ7000/` | 数据手册、TRM、封装管脚、SelectIO、时钟、BRAM、DSP48E1、XADC 等 |
| DDR3 资料 | `hardware/04_芯片手册/DDR3/` | Micron/兼容 DDR3 数据手册 |
| QSPI Flash | `hardware/04_芯片手册/FLASH/W25Q256FV.pdf` | 板载 QSPI 器件资料 |
| 千兆 PHY | `hardware/04_芯片手册/GPHY/KSZ9031RNX.pdf` | Ethernet PHY 资料 |
| 电源 | `hardware/04_芯片手册/POWER/` | 电源芯片资料 |
| 板间连接器 | `hardware/04_芯片手册/Connector/` | 核心板与底板连接器资料 |

## Vivado 与软件工程位置

当前已完成阶段分别位于 `work/00_m0_base/`、`work/01_m1_axis_source/` 和 `work/02_m2_dma_ddr/`。M0–M2 的手写源码、配置、测试和里程碑报告受 Git 管理，生成目录保持忽略；当前状态以 `docs/CURRENT_STATUS.md` 为准。

### 工程组织规律

原厂例程通常采用以下布局：

```text
<example>/
  <project>.xpr             Vivado 工程入口
  <project>.srcs/           XDC、RTL、Block Design
  <project>.sdk/            裸机应用、BSP、硬件导出
  repo/ 或 ip_repo/         自定义 IP 源码
  *.runs/、*.cache/ 等      生成目录，本轮未扫描
```

浅层检查到 `course_s1` 与 `course_s2_sdk` 共 42 个直接位于例程根部的 `.xpr`。这些 `.xpr` 的头部均记录 Vivado 2017.4，器件配置均为 `xc7z020clg400-2`。这只是原厂例程配置，不代表当前实物速度等级已经确认。

### 重点源文件入口

| 功能 | Vivado 工程 | XDC/RTL/BD | 裸机 C 源码或自定义 IP |
|---|---|---|---|
| AXI GPIO | `course_s1/course_s1/07_ps_axi_gpio/ps_axi_gpio.xpr` | `ps_axi_gpio.srcs/constrs_1/new/led.xdc`；`sources_1/bd/design_1/design_1.bd` | `ps_axi_gpio.sdk/axi_led/src/`、`ps_axi_gpio.sdk/key_test/src/` |
| VDMA HDMI | `course_s1/course_s1/10_vdma_hdmi_out/vdma_hdmi_out.xpr` | `vdma_hdmi_out.srcs/constrs_1/new/hdmi_out.xdc`；`sources_1/bd/design_1/design_1.bd` | `vdma_hdmi_out.sdk/vdma_hdmi/src/`；`repo/ip/` |
| PL 读写 PS DDR | `course_s2_sdk/course_s2_sdk/06_pl_read_write_ps_ddr/pl_read_write_ps_ddr.xpr` | `sources_1/new/top.v`、`sources_1/rtl/aq_axi_master.v`、`mem_test.v`、`constrs_1/new/top.xdc` | `pl_read_write_ps_ddr.sdk/hello/src/` |
| DMA 回环 | `course_s2_sdk/course_s2_sdk/10_dma_loopback/dma_test.xpr` | `dma_test.srcs/sources_1/bd/top/top.bd` | `dma_test.sdk/dma_intr/src/dma_intr.c` |
| 高速 ADC + DMA + HDMI | `course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/ad9238_dma_hdmi.xpr` | `constrs_1/new/ad9238.xdc`、`hdmi_out.xdc`；`sources_1/bd/design_1/design_1.bd` | `ad9238_dma_hdmi.sdk/dma_ad/src/`；`repo/ad9238_sample_1.0/` |
| 高速 DAC + SG DMA | `course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/dma_da.xpr` | `constrs_1/new/ad9767.xdc`、`system.xdc`；`sources_1/bd/top/top.bd` | `dma_da.sdk/dma_da/src/`；`ip_repo/ad9767_send_1.0/` |

## 本轮明确未扫描的内容

- `*.runs/`、`*.cache/`、`*.hw/`、`*.ip_user_files/`、`*.sim/` 等 Vivado 生成目录。
- SDK BSP、编译输出和元数据目录的内部内容。
- 任意 ZIP 压缩包内容。
- 非当前阶段需要的 HLS、Linux 和网络协议栈资料。
- M0–M2 已建立并验收控制面、内部 AXI-Stream 测试源和 Simple S2MM/DDR 抓取基线；真实 ADC、DSP 和正式 DAC 数据路径尚未实施。
- 外部商家工程的 `db/`、`output_files/`、`.Xil/`、`*.runs/`、`*.cache/`、`*.sim/` 和其他生成内容；索引只采用手写顶层、约束及少量工程元数据。
