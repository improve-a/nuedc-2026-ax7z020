# AX7Z020 电赛相关数据链路分析

## 1. 范围、证据与结论边界

本文件只分析以下四个 AX7Z020 原厂例程：

- `course_s2_sdk/course_s2_sdk/06_pl_read_write_ps_ddr/`
- `course_s2_sdk/course_s2_sdk/10_dma_loopback/`
- `course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/`
- `course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/`

四个 `.xpr` 都记录 Vivado 2017.4，目标器件都是 `xc7z020clg400-2`。本文中的连接、位宽、时钟和软件行为均来自 `.xpr`、`.bd`、源 `.xci`、RTL/XDC 和裸机 C 源码，属于“工程文件中存在”。本轮没有运行 Vivado/Vitis、没有综合、没有生成 bitstream、没有上板，因此不代表这些工程已在当前开发板和当前外接模块上验证。

## 2. 总览

| 工程 | 核心作用 | DDR 侧接口 | 流接口 | DMA 模式 | PS HP 端口 | 主要数据时钟 |
|---|---|---|---|---|---|---|
| `06_pl_read_write_ps_ddr` | PL 主动写读 DDR 并比较 | 自定义 AXI4 Memory-Mapped，64 bit | 无 | 无 DMA | HP0，64 bit | FCLK0 实际约 153.333 MHz |
| `10_dma_loopback` | DDR→DMA→FIFO→DMA→DDR 回环 | DMA MM2S/S2MM 均为 32 bit，接 HP0 前有宽度转换 | 32-bit AXI-Stream | Simple | HP0，64 bit | FCLK0 100 MHz |
| `13_ad9238_dma_hdmi` | 双路 12-bit ADC 分帧采集到 DDR，并由 CPU 绘图、HDMI 显示 | 每路 S2MM 为 64 bit；VDMA MM2S 为 64 bit | ADC 路径 16 bit；视频路径 24 bit | 两路 Simple S2MM；另有 VDMA MM2S | 三个主设备共享 HP0 | 控制 100 MHz；数据面约 142.857 MHz；ADC 时钟约 66.667 MHz |
| `16_ad9767_sg_dma` | DDR 中两路波形经 SG DMA 连续送双路 14-bit DAC | 每路 MM2S/SG 为 64 bit | 16-bit AXI-Stream | SG MM2S | 通道 0 用 HP0，通道 1 用 HP1 | DMA/控制约 142.857 MHz；DAC 时钟 125 MHz |

## 3. 工程 06：PL 读写 PS DDR

### 3.1 关键文件

- 工程：`pl_read_write_ps_ddr.xpr`
- 顶层：`pl_read_write_ps_ddr.srcs/sources_1/new/top.v`
- 自定义 AXI 主机：`pl_read_write_ps_ddr.srcs/sources_1/rtl/aq_axi_master.v`
- 数据发生和比较：`pl_read_write_ps_ddr.srcs/sources_1/rtl/mem_test.v`
- Block Design：`pl_read_write_ps_ddr.srcs/sources_1/bd/system/system.bd`
- 约束：`pl_read_write_ps_ddr.srcs/constrs_1/new/top.xdc`
- PS 软件：`pl_read_write_ps_ddr.sdk/hello/src/helloworld.c`

### 3.2 完整数据流

`mem_test` 生成 64-bit 测试字和突发请求  
→ `aq_axi_master` 产生 AXI4 Memory-Mapped 写事务  
→ BD 中 AXI Interconnect  
→ PS `S_AXI_HP0`  
→ DDR 地址区间写入  
→ `aq_axi_master` 从同一区间发起 AXI4 读事务  
→ `mem_test` 逐拍比较读回值  
→ `error` 管脚和 ILA 探针观察结果。

这不是 AXI-Stream，也没有 AXI DMA。PS 程序只打印 `Hello World`；DDR 测试由 PL 自主完成。

### 3.3 事务、地址与位宽

- `MEM_DATA_BITS=64`，一个数据拍 8 字节。
- `BURST_LEN=128`，一次上层请求为 128 拍，即 1024 字节；`aq_axi_master` 还包含按 AXI 最大 256 拍拆分请求的逻辑。
- 顶层把字地址左移 3 位后交给 AXI 主机。起始字地址 `0x02000000` 对应字节地址 `0x10000000`。
- 测试长度为 `0x02000000` 个 64-bit 字，即约 256 MiB，目标区间约为 `[0x10000000, 0x20000000)`。
- 写数据的每个字节都填入相同的递增计数值；读回后按同一规则比较。

### 3.4 时钟、复位、中断与风险

- 数据通路、AXI 互连和测试逻辑都使用同一 PS FCLK0；BD 记录实际频率约 153.333 MHz。
- 复位由 PS reset 模块同步到该时钟域。
- 没有 DMA 中断；结果依靠 `error` 和 ILA。
- `aq_axi_master` 的 FIFO 状态接口被测试顶层常量化，并不具备面向任意上游/下游的完整弹性缓存能力。
- 读路径 `RD_FIFO_WE` 直接使用 `RVALID`，未与 `RREADY` 同时限定；当前工程又把“满”条件固定为不满，所以只适合这个受控测试场景。
- 源码中写侧的 FIFO 计数比较使用了 `RD_LEN`；本例读写长度相同，未暴露影响，但不应原样当作通用 AXI 主机。
- XDC 的 debug hub 元数据写有 300 MHz，而实际连接时钟约 153.333 MHz，属于需要重新生成/检查的调试配置痕迹。

### 3.5 定位

适合学习“PL 作为 AXI4 主设备通过 HP 口访问 DDR”，也适合作为 DDR 通路自检参考；不适合作为 ADC/DAC 实时流基线。

## 4. 工程 10：DMA Loopback

### 4.1 关键文件

- 工程：`dma_test.xpr`
- 顶层包装：`dma_test.srcs/sources_1/bd/top/hdl/top_wrapper.v`
- Block Design：`dma_test.srcs/sources_1/bd/top/top.bd`
- DMA 配置：`dma_test.srcs/sources_1/bd/top/ip/top_axi_dma_0_0/top_axi_dma_0_0.xci`
- 裸机程序：`dma_test.sdk/dma_intr/src/dma_intr.c`

工程没有外接数据管脚，因此没有需要复用的板级数据 XDC。

### 4.2 完整数据流

PS 全局发送缓冲区 `TxBufferPtr`  
→ AXI DMA MM2S 从 DDR 读取  
→ 32-bit `M_AXIS_MM2S`  
→ AXI-Stream Data FIFO（深度 1024）  
→ 32-bit `S_AXIS_S2MM`  
→ AXI DMA S2MM 写入 DDR 的 `RxBufferPtr`  
→ S2MM 完成中断  
→ PS 失效接收缓存并逐字节比较。

### 4.3 DMA、包长和帧边界

- DMA 为 Simple Mode：`C_INCLUDE_SG=0`，MM2S 和 S2MM 都启用。
- DDR 侧 MM2S/S2MM 数据宽度均为 32 bit；经自动宽度转换后接入 64-bit HP0。
- AXI-Stream 为 32 bit，具有 `TVALID/TREADY/TKEEP/TLAST`。
- 软件定义 80 个 32-bit 字，即一次传输 320 字节；测试循环执行两次。
- MM2S 根据 SimpleTransfer 的字节长度生成包尾 `TLAST`，FIFO完整传递该帧，S2MM按同一长度写回。
- DRE 关闭，缓冲地址和长度必须满足 DMA 对齐要求；示例的全局数组布局没有显式 `aligned` 属性，虽通常由链接器对齐，但后续工程应显式保证缓存行和 DMA 对齐。
- 长度寄存器宽度为 14 bit，单次长度上限受该配置限制。

### 4.4 时钟、复位、FIFO和中断

- PS FCLK0 为 100 MHz；DMA、AXI-Stream FIFO、AXI 互连、ILA 使用同一时钟域，不涉及数据 CDC。
- AXI-Stream FIFO 位于 MM2S 和 S2MM 之间，吸收短时背压并为 ILA 提供清晰观察点。
- BD 把 MM2S 和 S2MM 中断均接入 PS；软件只注册 S2MM IOC 中断并关闭 MM2S 中断。
- System ILA 同时观察 FIFO 前后的 AXI-Stream，可直接用于学习 `TVALID/TREADY/TDATA/TLAST`。

### 4.5 软件和缓存风险

- 发送前对 TX 缓冲执行 `Xil_DCacheFlushRange`；接收完成中断中对 RX 缓冲执行 `Xil_DCacheInvalidateRange`，方向正确。
- 软件先启动 MM2S、后启动 S2MM。当前回环中有 FIFO和完整背压，320 字节又远小于 FIFO 容量，通常可演示；面向不可停顿的数据源时应先武装 S2MM，再允许源发送。
- 中断回调把无参数的 `CheckData(void)` 强制转换成 GIC 回调类型，函数签名不规范。
- 只处理 IOC，不处理 DMA error；比较失败的返回值也不会传回主循环，缺少超时、错误清除和 DMA 复位恢复。

### 4.6 定位

四个工程中最适合先学习 AXI DMA、SimpleTransfer、AXI-Stream 帧、缓存维护、中断和 ILA。它是协议教学基线，不是连续采集架构。

## 5. 工程 13：双通道 AD9238 DMA + HDMI

### 5.1 关键文件

- 工程：`ad9238_dma_hdmi.xpr`
- 顶层包装：`ad9238_dma_hdmi.srcs/sources_1/bd/design_1/hdl/design_1_wrapper.v`
- Block Design：`ad9238_dma_hdmi.srcs/sources_1/bd/design_1/design_1.bd`
- ADC XDC：`ad9238_dma_hdmi.srcs/constrs_1/new/ad9238.xdc`
- HDMI XDC：`ad9238_dma_hdmi.srcs/constrs_1/new/hdmi_out.xdc`
- 自定义 IP：`repo/ad9238_sample_1.0/`
- 采样核心：`repo/ad9238_sample_1.0/src/ad9238_sample.v`
- 软件入口：`ad9238_dma_hdmi.sdk/dma_ad/src/main.c`
- DMA/绘图控制：`ad9238_dma_hdmi.sdk/dma_ad/src/adc_dma_ctrl.c`、`adc_dma_ctrl.h`

### 5.2 ADC 到 DDR 的完整数据流

外部 ADC 通道 0/1 的 12-bit 并行数据  
→ 每路 `ad9238_sample` 在 `adc_clk` 域按 `sample_len` 采样  
→ 12 bit 零扩展为 16 bit  
→ 每路 1024 深度、16-bit XPM 异步 FIFO  
→ 在 AXI 数据时钟域形成 16-bit AXI-Stream（`TKEEP=2'b11`，末拍产生 `TLAST`）  
→ AXI-Stream Register Slice  
→ 每路 AXI DMA Simple S2MM  
→ 两路 DMA 通过共享 AXI Interconnect 和 PS HP0 写入各自 DDR 数组  
→ DMA 完成中断使 PS 失效对应缓存  
→ CPU 把两路 1920 点数据绘制到 RGB 帧缓冲。

当前软件每通道 `ADC_CAPTURELEN=1920`，每样本 2 字节，所以每次 DMA 写 3840 字节。两路 DDR 接收数组各预留 8 MiB，但一次只使用前 3840 字节。

### 5.3 HDMI 的独立数据流

PS 在 DDR 帧缓冲中生成网格和两路波形图  
→ AXI VDMA MM2S 通过同一个 HP0 读取 DDR 帧缓冲  
→ 24-bit AXI4-Stream Video  
→ AXI4-Stream to Video Out + VTC  
→ RGB-to-DVI  
→ HDMI TMDS 输出。

HDMI 不在 ADC→DMA 的采集主链上，也不直接显示原始 ADC 流；它显示的是 CPU 根据 DDR 样本重新绘制的图像。VDMA 会与两路 ADC DMA 共享 HP0 带宽。

### 5.4 时钟、复位和中断

- FCLK0 100 MHz：PS GP0 控制面和部分外设。
- FCLK1 实际约 142.857 MHz：两路 DMA 数据面、ADC IP 的 AXI-Stream 读侧、VDMA/视频数据面。
- FCLK2 实际约 66.667 MHz：作为两路 ADC 采样时钟并输出到模块，同时驱动 FIFO写侧。
- ADC 数据使用 XPM 异步 FIFO从约 66.667 MHz 跨到约 142.857 MHz。
- 两路 S2MM 完成中断、VDMA MM2S 中断和 VTC 中断经 `xlconcat` 送 PS `IRQ_F2P`；ADC 软件使用两路 S2MM IOC 中断。

### 5.5 ADC 数据编码

- 外部端口为 12 bit；IP 直接做 `{4'b0000, adc_data}`，DDR 中每个样本是 16-bit 无符号容器的低 12 bit。
- 软件绘图也按 `UNSIGNEDSHORT`、`ADC_BITS=12` 处理，并用 `ADC_COE=16` 做显示缩放。
- 这只能确认原厂工程按“无符号码”解释数据，不能证明实际 ADC 模块的物理输出一定是 offset binary，也不能证明满量程、共模和模拟增益。

### 5.6 AXI-Stream、FIFO和连续采集风险

以下问题由源文件直接确认，尚未做仿真或上板复现：

1. `M_AXIS_tvalid` 被组合定义为 `M_AXIS_tready & (...)`，即 VALID 依赖 READY。这不符合可通用复用的 AXI-Stream 主机写法；若下游采用“看到 VALID 才拉高 READY”的策略，可能死锁。
2. FIFO 的 `full/overflow` 均未连接，采样状态机在采样窗口内仍逐拍写入。下游背压超过 1024 个样本时会丢数据，软件无法获知。
3. 两个采样状态机过程使用 `posedge adc_rst_n`，过程内部却按低有效复位判断，异步复位敏感边沿与判断极性不一致；这是源码级复位缺陷。
4. `sample_len` 是 32-bit 多位控制量，只经过逐级寄存器跨域，没有“先锁存参数、再同步脉冲、再确认”的原子握手；内部 XDC 的 false path 不能替代 CDC 正确性。
5. 软件先写 ADC `START`，再启动两路 S2MM DMA；而一次采 1920 点、FIFO 只有 1024 深度。DMA 尚未 READY 时采样已经开始，存在前段 FIFO 溢出和两通道起始时刻不一致风险。可靠顺序应是先武装两路 DMA，再同步释放采样触发。
6. 软件每轮完成后由 CPU 画图、等待 100 ms，再触发下一帧；这是低占空比分帧演示，不是连续无缝采集。
7. ISR 只处理 IOC，不处理 DMA error，也没有超时、溢出计数、帧号或丢帧恢复。

### 5.7 XDC 风险

- 工程存在两路 12-bit ADC 数据、两路输出采样时钟的 PACKAGE_PIN、LVCMOS33 和输入 IOB 属性。
- 源 XDC 没有为 ADC 接口建立清晰的输入/输出时延约束，也没有说明数据相对采样时钟的建立保持窗口。
- 因此这些管脚只能在“当前实物模块、连接器版本、Bank 电压和时钟方向完全匹配”后作为起点，不能直接复制到未知模块。

### 5.8 定位

如果实际模块确实匹配，它是四个工程中最接近未来 ADC 采集工程的结构基线；但应复制到新工作工程后先修复复位、AXI-Stream 握手、FIFO 溢出监测、CDC 和启动顺序，再谈连续采集。

## 6. 工程 16：双通道 AD9767 SG DMA

### 6.1 关键文件

- 工程：`dma_da.xpr`
- 顶层包装：`dma_da.srcs/sources_1/bd/top/hdl/top_wrapper.v`
- Block Design：`dma_da.srcs/sources_1/bd/top/top.bd`
- XDC：`dma_da.srcs/constrs_1/new/system.xdc`、`ad9767.xdc`
- 自定义 IP：`ip_repo/ad9767_send_1.0/`
- DAC 发送核心：`ip_repo/ad9767_send_1.0/src/ad9767_sender.v`
- 软件入口：`dma_da.sdk/dma_da/src/dma_da.c`
- SG 描述符辅助：`dma_da.sdk/dma_da/src/dma_bd/dma_bd.c`、`dma_bd.h`
- 波形生成：`dma_da.sdk/dma_da/src/wave.c`、`wave.h`

### 6.2 DDR 到 DAC 的完整数据流

PS 在 DDR 全局数组中生成每路 4096 个 16-bit 无符号波形样本并刷新缓存  
→ 每路建立 4 个 SG Buffer Descriptor  
→ 通道 0 DMA 经 HP0、通道 1 DMA 经 HP1 从 DDR 取数  
→ 每路 AXI DMA MM2S 输出 16-bit AXI-Stream  
→ `ad9767_send` 在 AXI 时钟域接受 `TVALID && TREADY` 数据  
→ 每路 1024 深度、16-bit XPM 异步 FIFO  
→ DAC 125 MHz 域持续读 FIFO  
→ 只取 `TDATA[13:0]` 输出到外部 DAC 数据口，同时输出 DAC CLK/WRT。

### 6.3 SG 描述符、包长和帧边界

- 两路 DMA 都是 SG MM2S-only；DDR 侧 64 bit，AXI-Stream 侧 16 bit，最大 burst 128，DRE 关闭。
- 每路总缓冲为 4096 样本，即 8192 字节；4 个 BD 平分后每个 BD 2048 字节，即 1024 样本。
- 第一个 BD 设置 SOF，最后一个 BD 设置 EOF；DMA 因此在第 4096 个样本上产生 `TLAST`。
- `ad9767_sender` 接口含 `TKEEP/TLAST`，但内部完全不使用它们。DAC 输出没有基于帧尾的重启、相位复位或错误检查。
- 描述符的 Next 指针组成环，但软件没有启用驱动层的 cyclic DMA。到达 tail BD 并产生 IOC 后，ISR 清除 BD 状态并再次写 DMA 启动寄存器；因此“连续”依赖中断及时重启，包间仍可能出现供数空隙。

### 6.4 时钟、复位、FIFO和中断

- FCLK0 实际约 142.857 MHz：AXI-Lite、两路 DMA MM2S/SG、HP 通路和 FIFO写侧。
- FCLK1 为 125 MHz：两路 DAC 时钟、WRT 和 FIFO读侧。
- 异步 FIFO承担约 142.857 MHz 到 125 MHz 的 CDC；`almost_full` 直接形成 `S_AXIS_tready` 背压。
- `send_start` 是单比特寄存器，经三级触发器同步到 DAC 域；进入发送态前要求 FIFO 中可读数据大于 256。
- 两路 DMA MM2S 中断和 PL AXI GPIO 按键中断送往 PS；PS MIO 54 按键使用 PS GPIO 自身中断。

### 6.5 DAC 数据编码和持续输出风险

- 软件生成范围以 14-bit 无符号满量程 `0..16383` 为目标，波形中心约为 8192；发送 IP 直接截取 16-bit 样本的低 14 bit。
- 这只能确认例程采用无符号偏置波形表，不能证明实际 DAC 模块所需编码、模拟输出极性、满量程或时钟相位。
- FIFO 为空时 `dac_buf_rd` 停止，但状态机永久停留在 SEND，`dac_data` 没有 underflow 标志或静音策略，只会继续保持/重复 FIFO 的旧输出值。
- 中断重启 SG 的延迟若超过 FIFO余量，会形成欠载；源码没有欠载计数、相位连续性检查或自动恢复。
- 按键切换波形时，CPU 直接改写并刷新 DMA 正在循环读取的同一个缓冲区，没有双缓冲或帧边界切换，可能输出混合帧或瞬态跳变。
- `dma_bd.c` 直接写描述符和 DMA 寄存器，缺少官方 BD ring API 的所有权、错误状态和超时管理；适合作为描述符格式教学，不适合作为稳健生产代码直接复制。
- 软件先置 `send_start`，后启动 DMA。发送 IP 会等待 FIFO 大于 256 点，因此初始阶段被内部阈值掩护；这不是通用的启动同步方案。

### 6.6 XDC 风险

- 工程为两路 14-bit 数据、CLK/WRT 配置了具体管脚和 LVCMOS33。
- 源 XDC 没有明确的 DAC 输出时延、板级飞行时间或相对时钟相位约束。
- CLK 与 WRT 在 BD 中来自同一 125 MHz 时钟网；这种接法是否满足实际模块必须由模块原理图和 DAC 数据手册确认。

### 6.7 定位

适合学习双 HP 端口、双路 SG MM2S、描述符布局和 DDR→DAC 的整体方向；在实际 DAC 模块未确认、SG 重启和欠载策略未重构前，不应直接作为当前电赛输出工程。

## 7. 四个工程的递进关系

### 7.1 PL 访问 DDR 与 DMA 的区别

`06` 中 PL 自定义逻辑直接实现 AXI4 Memory-Mapped 主机，自己承担地址、突发、响应和读写状态机；适合固定模式的 DDR 测试。`10/13/16` 使用 AXI DMA 把 DDR 的 Memory-Mapped 事务与 PL 中更适合流水处理的 AXI-Stream 隔离，PS 只需配置地址、长度或描述符并处理中断。后续 FIR/DDC/FFT 更适合放在 AXI-Stream 一侧，而不是重新实现 DDR AXI 主机。

### 7.2 Simple DMA 与 SG DMA 的区别

- Simple DMA：PS 每次给出一个缓冲地址和一个字节长度；逻辑简单，适合单帧、触发采集和最初 bring-up，但每次都要软件重新武装。
- SG DMA：DMA 从 DDR 读取描述符链，一个任务可由多个不连续缓冲组成，可进一步实现环形/流水缓冲；代价是描述符对齐、所有权、SOF/EOF、缓存一致性、错误恢复和环管理更复杂。
- `16` 虽配置为 SG，但源码采用“完成中断后手工清状态并重启”方式，不能直接等同于已经实现无缝 cyclic DMA。

### 7.3 ADC、DAC 与 HDMI 的角色

- ADC 工程：外部采样数据经采集 IP 和 CDC FIFO变成 AXI-Stream，再由 S2MM 写入 DDR。
- DAC 工程：DDR 波形由 MM2S 变成 AXI-Stream，经 CDC FIFO按 DAC 时钟输出到外部模块。
- HDMI：只从 DDR 帧缓冲读图像，是观察/显示后端；它不参与 ADC 原始数据搬运，还会占用 HP0 和 DDR 带宽。

## 8. 可复用内容与边界

### 8.1 可复用 RTL

- `mem_test.v`：可改造成 DDR/数据通路的确定性自检发生器和比较器。
- `aq_axi_master.v`：可用于理解 AXI4 突发主机；复用前必须修正握手和 FIFO假设，不建议作为实时采集主链。
- `ad9238_sample.v`：其“采样窗口 + 异步 FIFO + AXI-Stream + TLAST”分层思想可复用；现有源码必须先修复复位、VALID/READY、FIFO满和多位 CDC。
- `ad9767_sender.v`：其 AXI-Stream 接收、异步 FIFO、`almost_full` 背压和预填充思想可复用；需增加 underflow 处理、帧边界策略和可停止/重启状态。
- `wave.c`：无符号测试波形生成可用于软件侧联调，但幅度/偏置要按真实 DAC 编码重新定义。

### 8.2 可复用自定义 IP

- 两个 IP 的 AXI-Lite 寄存器包装、驱动目录和 BD 封装方式可作为新 IP 模板。
- ADC/DAC 核心不能按“原样直接复用”处理；应在复制的工作工程中修复并加入溢出/欠载状态寄存器、采样计数、帧号和可观测信号。

### 8.3 可复用 Block Design 结构

- `10`：单 DMA、HP0、AXI-Lite 控制、中断汇聚、AXI-Stream FIFO和 ILA，是最干净的 DMA 学习模板。
- `13`：双 S2MM + 共享 HP0 + 中断 + 可选 VDMA/HDMI，可作为双路 ADC 系统框架；比赛初期建议先移除或隔离 HDMI，降低 DDR 争用和调试复杂度。
- `16`：双 MM2S、HP0/HP1 分流和双 SG 通道可作为双 DAC 带宽结构参考。
- PS reset、AXI Interconnect、`xlconcat` 和 GP0 控制面连接方式可复用，但时钟频率和复位域必须按新链路重新计算。

### 8.4 可复用 XDC

- 只能复用约束的组织方式和信号命名思路。
- 具体 PACKAGE_PIN、IOSTANDARD、时钟方向和 IOB 属性，必须同时匹配当前 AX7Z020 板、当前模块修订、Bank 电压和模块原理图后才可采用。
- ADC/DAC 源约束都缺少足够的接口时序约束；不能把“有管脚约束”误认为“时序已经闭合”。

### 8.5 可复用 PS 端 C 代码

- `10/dma_intr.c`：DMA 初始化、SimpleTransfer、cache flush/invalidate 和 GIC 框架；需补齐规范 ISR、错误中断、超时和正确启动顺序。
- `13/adc_dma_ctrl.c`：双 S2MM 初始化、按 DMA 实例区分 ISR、接收缓存失效和 DDR 样本到显示帧的流程；需把 DMA 武装提前到采样开始之前，并改为 ping-pong/ring 缓冲。
- `16/dma_bd/*`：可帮助理解 SG BD 字段和 SOF/EOF；稳健工程应优先使用驱动 BD ring API、明确描述符所有权和缓存维护。
- `16/dma_da.c`：双通道初始化、发送缓存刷新和波形生成可参考；动态改波形必须改为双缓冲、在帧边界原子切换。

### 8.6 只能参考、不能直接复制

- 任何未经当前模块核对的 ADC/DAC XDC。
- `ad9238_sample.v` 当前 AXI-Stream 和复位实现。
- `dma_bd.c` 的裸寄存器 SG 重启方式。
- ADC 工程中“先启动采样、后武装 DMA”的顺序。
- DAC 工程中“在 DMA 读取期间原地改波形”的方式。
- HDMI 全链路；除非比赛确实需要屏显，否则它会增加时钟、DDR 带宽和软件复杂度。
- `06` 的测试型 AXI 主机作为通用实时数据搬运模块。

## 9. 后续电赛链路建议

### 9.1 推荐基线

- 未来 ADC 采集基线：目标模块已确认为 AN9238；选择 `13_ad9238_dma_hdmi` 的“双路采集 IP → AXI-Stream → S2MM → DDR”骨架，在独立新工程中删除/旁路 HDMI，并重写问题采集核心。原厂约66.667 MHz超过AD9238-65额定65 MSPS，不能沿用。
- 学习 DMA：先用 `10_dma_loopback`，把 `TVALID/TREADY/TLAST`、缓存和中断彻底跑明白，再进入外接 ADC。
- 当前不应直接使用：`16_ad9767_sg_dma`。M3 只参考其 DATA/CLK/WRT、straight-binary 和中点语义；J21 PACKAGE_PIN、SG/MM2S、DDR 波形回放、同沿数据更新和无 underflow 状态的发送结构均不得复用。完整连续 DAC 数据通路仍只作为 M7 参考。
- `06_pl_read_write_ps_ddr` 保留为 DDR/HP 基础知识和自检参考，不作为主数据流起点。

### 9.2 FIR、DDC、FFT 的插入位置

推荐 ADC 实时链路：

外部 ADC  
→ 输入寄存/正确约束的采样接口  
→ CDC FIFO  
→ AXI-Stream 整形与帧计数  
→ **FIR / DDC（NCO + 混频 + CIC/FIR 抽取）**  
→ **FFT（按固定帧长产生/传递 TLAST）**  
→ 峰值、能量、阈值判决  
→ 分支 A：S2MM DMA 到 DDR 做记录/PS 后处理  
→ 分支 B：ILA或轻量状态寄存器做现场调试。

FIR/DDC 应在 ADC CDC 之后、DMA 之前，以避免先把全速原始数据写 DDR 再由 PS 实时处理。FFT 前必须明确窗口长度、抽取后采样率、定点格式和 `TLAST` 帧边界。若只需少量判决结果，DDR 只保存抽样波形或事件前后窗口，不必承载全部原始流。

推荐 DAC 链路：

DDR/NCO 参数  
→ MM2S DMA 或 PL DDS  
→ **DUC / 插值 FIR / 数字混频**  
→ 速率匹配 FIFO  
→ DAC 发送接口  
→ 外部 DAC。

### 9.3 必须等实物与板级测量后决定的事项

- 实物AN9238/AN9767的PCB修订、插接方向、增益/零点及是否与所读原理图完全一致。
- 实际采样/更新率、时钟相位、抖动和建立保持裕量；AN9238时钟由FPGA提供且不得超过65 MHz。
- Bank 电压、连接器管脚、IOSTANDARD、输入输出时延和是否需要差分/源同步接口。
- ADC 模拟输入范围、共模、偏置、输入阻抗；DAC 满量程、输出极性和重建滤波。
- 是否需要双通道同步、允许的通道间偏斜，以及比赛算法需要的持续吞吐、帧长和最大允许丢样策略。

## 10. 本轮结论

四个工程构成清晰的学习阶梯：直接 AXI4 访问 DDR → Simple DMA 回环 → 外部 ADC 的 Simple S2MM 分帧采集 → 外部 DAC 的 SG MM2S 输出。最值得保留的是标准 AXI DMA/HP/中断骨架、CDC FIFO分层思想和缓存维护框架；最需要警惕的是 ADC IP 的协议与复位缺陷、ADC 软件启动顺序、无溢出/欠载观测、SG 中断重启造成的空隙、原地改写 DMA 缓冲，以及 ADC/DAC XDC 缺少完整接口时序约束。

## 11. AN9238 / AN9767 模块级物理数据通路补充

### 11.1 AN9238 到工程13

模拟输入SMA（标称-5V～+5V）<br>
→ AD8065按约1/5.02缩放<br>
→ AD8138单端转差分（AD9238端约-1V～+1V差分）<br>
→ AD9238在FPGA提供的CH1/CH2_CLK上升沿采样<br>
→ 7周期流水、上升沿后2...6ns输出两路12-bit offset-binary DATA及OTR<br>
→ 40针J21<br>
→ AX7Z020原厂XDC逐位接入`adc_ch0/1_data`与`adc_ch0/1_clk`（OTR未接）<br>
→ `ad9238_sample`零扩展到16 bit并写异步FIFO<br>
→ 16-bit AXI-Stream<br>
→ 两路Simple S2MM<br>
→ PS DDR<br>
→ CPU绘图/VDMA/HDMI，或未来非阻塞raw调试旁路。

接口对应结论为`CONFIRMED_SOURCE`，上板行为仍为`UNVERIFIED_ON_HARDWARE`。原厂13的约66.667MHz高于AD9238-65额定上限；M3必须改为参数化且不超过65MHz。现有XDC只有PACKAGE_PIN/LVCMOS33/输入IOB，没有对“FPGA时钟输出→模块转换→数据返回”的环路建立generated clock和input delay。

### 11.2 AN9767 从工程16输出

PS生成0...16383 straight-binary波形并写DDR<br>
→ 两路SG MM2S分别经HP0/HP1读出<br>
→ 16-bit AXI-Stream<br>
→ `ad9767_sender`异步FIFO<br>
→ 取低14 bit到`dac_ch0/1_data`<br>
→ PS FCLK1 125MHz同时作为两路`dac_ch*_clk`和发送IP时钟，IP令WRT=CLK<br>
→ 40针J21逐位进入AN9767两路DATA/CLK/WRT<br>
→ WRT上升沿装载输入锁存器、CLK上升沿装载DAC锁存器<br>
→ AD9767 straight-binary电流输出<br>
→ 第一级AD8065电流/电压转换约-1V～+1V<br>
→ 第二级可调增益AD8065<br>
→ BNC标称-5V～+5V。

接口对应结论为`CONFIRMED_SOURCE`，上板行为仍为`UNVERIFIED_ON_HARDWARE`。原厂16的数据寄存器在同一125MHz上升沿改变，外部DAC同沿意图锁存此前已稳定的旧字；但新数据也在有效沿后变化，可能侵蚀datasheet要求的1.5ns hold。现有XDC没有相对CLK/WRT的output delay，也没有冻结ODDR/IOB和板级偏斜；M3 最小 J20 接口和 M7 正式路径都必须改为下降沿附近更新 DATA。

### 11.3 商家例程可复用边界

- AN9238：可复用“FPGA供钟、并行数据寄存、offset-binary减中点、UART/片上逻辑分析”思想；不能复用Quartus/ISE PLL、QSF/UCF和板卡管脚。商家两个平台的六个公共子模块逐文件一致，但顶层因PLL和调试核不同。
- AN9767：可复用“CLK与WRT同频同相、用0x2000为零点的ROM/递增码测试、将数据变化与有效上升沿分离”的思想；不能复用任何平台管脚、PLL/ROM IP和工程配置。AX7102同步ROM在上升沿更新注册输出，并非天然在下降沿改变DAC DATA；不同平台递增码顶层还存在时钟反相差异，必须重新设计并约束输出相位。
- AX7Z020 13：J21 的 AN9238 信号命名和映射可作为 ADC 交叉参考。AX7Z020 16 的 J21 AN9767 映射只能参考信号语义，不得用于 J20 PACKAGE_PIN；J20 必须独立依据开发板手册/原理图与 AN9767 Pin 表建立。

## 12. M3 V1.2 AN9767 外部激励采集链路

状态：`CANONICAL`。详细门禁以 `docs/M3_ROUTE_FREEZE_V1.2.md` 为唯一依据。用户已确认模块安装、同轴连接、供电、JTAG 和 UART，均标记为 `USER_CONFIRMED`；数字实现与模拟行为必须分别取证。

```text
AX7Z020 FPGA
-> J20 -> AN9767 DAC1
-> 模拟同轴线
-> AN9238 AD1 -> J21
-> adc_input_capture
-> adc_async_fifo
-> sample_format
-> adc_debug_packetizer
-> m3_dma_source_mux
-> M2 Simple S2MM -> HP0 -> DDR
-> PS/PC 分析
```

- AN9767 是独立外部模拟激励，不进入数字 `source_mux`；DAC 控制与 ADC capture/source mux 控制彼此独立。
- M3 只实现 `FIXED_MID`、三档安全 TWO_LEVEL、小范围 RAMP、小幅 SINE_LUT、确定性中点初始化、控制 CDC 和 J20 XDC，不实现 MM2S/SG/DDR 波形回放、DAC FIFO、双缓冲、DUC 或双通道动态输出。
- AN9767 DAC1 使用 J20 Pin 3–18；未使用 DAC2 的 Pin 19–34 仍连接 FPGA，必须以连续安全时钟/装载关系和固定 `0x2000` 驱动，不能浮空或出现 X/Z。
- 开启顺序固定为：AN9238 数字与 raw 路径就绪 → DMA 武装并清理 FIFO/错误 → AN9767 确定性加载 `0x2000` → 检查 `DAC_INIT_DONE`/`DAC_SAFE_MID_ACTIVE` → 有界 capture。动态测试必须在固定中点阶段通过后从 PRESET_1 开始。
- 真实 ADC 不接受 AXI 式反压。debug packetizer 和 M2 有界抓取不得改变 ADC overflow/samples_dropped 的显式观测语义。
- `M3_AN9767_STIMULUS_CAPTURE_PASS` 只证明声明工况下安全码变化在 AN9238 数据中形成可重复响应，且 overflow、samples_dropped、DMA 长度、packet sequence 和 guard 正确。
- 该门禁不能证明 AN9767 绝对输出电压、AN9238 绝对增益、模拟频响、THD、SNR、SFDR、器件非线性或物理时序裕量；必须保留 `M3_LAB_PENDING`、`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` 和 `PHYSICAL_IO_MARGIN_UNVERIFIED`。
- 任何“连续无丢样”结论必须绑定采样率、DAC 模式/频率/码值、通道数、包长、包数、FIFO overflow、DMA 长度、packet sequence、guard、timeout 和 error 状态，不能外推到任意工况。

M7 继续负责完整正式 DAC 数据通路；M3 的最小 AN9767 测试源不构成 M7 连续输出架构。
