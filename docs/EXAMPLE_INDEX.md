# AX7Z020 原厂例程索引

## 使用说明

- 本表仅记录与当前 AX7Z020 电赛工作直接相关的原厂例程。
- “输入/输出”和“主要 IP/接口”来自例程目录名、教程目录页以及本轮抽查的 `.xpr`、`.bd`、XDC 和 C 源码入口。
- 所有例程均未在本轮运行、仿真、综合或上板；“适合复现”表示推荐顺序，不表示已经验证通过。
- 42 个浅层发现的原厂 `.xpr` 均记录 Vivado 2017.4，目标器件均配置为 `xc7z020clg400-2`。

## 重点例程

| 例程名称 | 相对路径 | 功能 | 输入 / 输出 | 主要 IP 或接口 | 软件版本 | 当前是否适合复现 |
|---|---|---|---|---|---|---|
| PL LED | `course_s1/course_s1/01_led/` | 最小 PL RTL、XDC、下载链路验证 | 输入：板载时钟/复位；输出：用户 LED | 纯 RTL、XDC | Vivado 2017.4 | **是，第一优先级**；只需开发板 |
| PS AXI GPIO | `course_s1/course_s1/07_ps_axi_gpio/` | PS 经 AXI GPIO 控制 LED、读取按键 | 输入：用户按键；输出：用户 LED/串口信息 | PS7、AXI GPIO、AXI 互连、中断 | Vivado/SDK 2017.4 | 是；适合 LED 后验证 PS-PL 控制面 |
| Ethernet 基础测试 | `course_s1/course_s1/08_net_test/` | PS Ethernet/LWIP 基础网络测试 | 输入/输出：RJ45 网络数据 | PS GEM、PHY、LWIP | Vivado/SDK 2017.4 | 有条件；先确认网口配置和主机网络 |
| VDMA HDMI 输出 | `course_s1/course_s1/10_vdma_hdmi_out/` | 从 DDR 帧缓冲输出 HDMI 图像 | 输入：DDR 图像；输出：HDMI | AXI VDMA、Video Out、VTC、动态像素时钟、RGB-to-DVI | Vivado/SDK 2017.4 | 是；适合在 DDR/DMA 基础稳定后复现 |
| PS XADC | `course_s2_sdk/course_s2_sdk/02_ps_xadc/` | 读取板载 XADC 模拟通道 | 输入：板载模拟输入；输出：PS 读取/串口 | PS XADC、AXI/软件驱动 | Vivado/SDK 2017.4 | 可做低速模拟自检；**不作为高速 ADC 基线** |
| PL 读写 PS DDR | `course_s2_sdk/course_s2_sdk/06_pl_read_write_ps_ddr/` | PL 自定义 AXI4 主机以 64-bit、128 拍请求写读 DDR 并校验 | 输入：PL 生成测试数据；输出：读回比较、`error`/ILA | PS HP0、AXI4 Memory-Mapped；`aq_axi_master.v`、`mem_test.v` | Vivado/SDK 2017.4；器件 `xc7z020clg400-2` | **适合 DDR/HP 自检与学习**；不是 AXI-Stream/DMA 实时链路；自定义主机只宜参考 |
| AXI BRAM 测试 | `course_s2_sdk/course_s2_sdk/07_bram_test/` | PS 与 PL BRAM 数据交互 | 输入/输出：PS 读写 BRAM | AXI BRAM Controller、Block Memory | Vivado/SDK 2017.4 | 是；适合在复杂 DMA 前确认 AXI 地址访问 |
| DMA 回环 | `course_s2_sdk/course_s2_sdk/10_dma_loopback/` | 320 字节 DDR→MM2S→FIFO→S2MM→DDR 回环，每次测试两轮 | 输入：PS 全局 TX 缓冲；输出：RX 缓冲及软件校验 | AXI DMA Simple（32-bit MM/32-bit Stream）、1024 深度 AXIS FIFO、System ILA、HP0 | Vivado/SDK 2017.4；器件 `xc7z020clg400-2` | **最适合先学习 DMA**；需补规范 ISR、错误/超时处理并养成先武装接收端的顺序 |
| 单通道 DAC DMA | `course_s2_sdk/course_s2_sdk/11_ad9708_dma/` | DDR 波形通过 DMA 发送到外接 DAC | 输入：PS/DDR 波形表；输出：DAC 数字接口/模拟波形 | AXI DMA、自定义 DAC IP | Vivado/SDK 2017.4 | 有条件；必须先确认实际 DAC 模块和 XDC |
| ADC DMA + HDMI | `course_s2_sdk/course_s2_sdk/12_ad9280_dma_hdmi/` | 外接 ADC 采样，经 DMA 存 DDR 并显示 | 输入：外接 ADC；输出：DDR/HDMI | ADC 自定义 IP、AXI DMA、AXI VDMA、HDMI | Vivado/SDK 2017.4 | 有条件；模块型号匹配后可作为低复杂度采集显示参考 |
| 双通道高速 ADC DMA + HDMI | `course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/` | 两路 12-bit ADC 各采 1920 点，零扩展到 16 bit，经 Simple S2MM 入 DDR；CPU 绘图后由 VDMA 输出 HDMI | 输入：双通道并行 ADC；输出：两路 DDR 样本、HDMI 波形图 | 两路 `ad9238_sample`（1024 深度异步 FIFO）、两路 16-bit AXIS→64-bit S2MM、共享 HP0、VDMA/HDMI | Vivado/SDK 2017.4；器件 `xc7z020clg400-2` | **最有价值的 ADC 结构基线，但不能原样复用**；须先确认模块并修复复位、VALID/READY、FIFO溢出、CDC及“先采样后启动 DMA”问题 |
| ADC Scatter/Gather DMA + HDMI | `course_s2_sdk/course_s2_sdk/15_ad9238_sg_dma_hdmi/` | 连续 ADC 采集的 SG DMA 版本 | 输入：双通道外接 ADC；输出：DDR/HDMI | 两路 `ad9238_sample`、两路 AXI DMA（SG）、VDMA、HDMI | Vivado/SDK 2017.4 | 暂缓；先跑通 Simple DMA，再处理描述符和缓存一致性 |
| 双通道 DAC Scatter/Gather DMA | `course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/` | 两路 4096×16-bit DDR 波形，各由 4 个 SG BD 经 16-bit AXIS 送 14-bit DAC | 输入：PS 生成的无符号偏置波形；输出：双路 DAC 数据/CLK/WRT | 两路 SG MM2S（64-bit MM/16-bit Stream）、HP0+HP1、`ad9767_send` 异步 FIFO、GPIO中断 | Vivado/SDK 2017.4；器件 `xc7z020clg400-2` | **当前不应直接使用**；模块未确认，且现实现依赖 IOC 手工重启、无欠载检测、在线原地改 DMA 缓冲 |
| ADC Ethernet 传输 | `course_s2_sdk/course_s2_sdk/25_ad9280_lwip/` | ADC 采样数据通过 Ethernet 发送 | 输入：外接 ADC；输出：RJ45 网络数据 | ADC 自定义 IP、DMA/缓存、PS GEM、LWIP | Vivado/SDK 2017.4 | 暂缓；先完成本地 DMA 与吞吐测试 |
| 高速 ADC Ethernet 传输 | `course_s2_sdk/course_s2_sdk/26_ad9238_lwip/` | 高速 ADC 采样数据通过 Ethernet 发送 | 输入：外接高速 ADC；输出：RJ45 网络数据 | ADC 自定义 IP、PS GEM、LWIP | Vivado/SDK 2017.4 | 暂缓；受 UDP/TCP、缓存和带宽限制 |

## 已抽查的关键源码入口

- DMA 回环 C 程序：`course_s2_sdk/course_s2_sdk/10_dma_loopback/dma_test.sdk/dma_intr/src/dma_intr.c`
- PL 读写 DDR RTL：`course_s2_sdk/course_s2_sdk/06_pl_read_write_ps_ddr/pl_read_write_ps_ddr.srcs/sources_1/rtl/`
- 高速 ADC XDC：`course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/ad9238_dma_hdmi.srcs/constrs_1/new/ad9238.xdc`
- 高速 ADC 自定义 IP：`course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/repo/ad9238_sample_1.0/`
- 高速 ADC 软件：`course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/ad9238_dma_hdmi.sdk/dma_ad/src/`
- 高速 DAC XDC：`course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/dma_da.srcs/constrs_1/new/ad9767.xdc`
- 高速 DAC 自定义 IP：`course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/ip_repo/ad9767_send_1.0/`
- 高速 DAC 软件：`course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/dma_da.sdk/dma_da/src/`

## 第二阶段深读结论入口

- 四个重点工程的数据流、时钟/复位/中断、协议风险和复用边界：`docs/DATA_PATH_ANALYSIS.md`
- 这里的“工程文件中存在”不等于当前开发板已经上板验证；本阶段没有运行工具链，也没有做硬件验证。

## 建议复现顺序

1. `01_led`：确认器件、时钟、XDC、下载和基本 IO。
2. `06_pl_read_write_ps_ddr`：理解 PS HP 口、DDR 地址和 PL AXI Master；只把它当测试参考。
3. `10_dma_loopback`：先确认 AXI DMA、AXI-Stream FIFO、中断、缓存和 ILA。
4. 复制并修正 `13_ad9238_dma_hdmi` 的采集骨架，再接入已确认型号的真实 ADC；初期可移除 HDMI。
5. 先建立可靠的 Simple MM2S/DAC 输出，再从 `16_ad9767_sg_dma` 选取双 HP 和 SG 结构；不要原样启动该工程。
