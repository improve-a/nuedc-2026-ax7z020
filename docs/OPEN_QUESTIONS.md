# AX7Z020 待确认问题

## 已由本轮资料解决

- ADC目标模块：AN9238，AD9238，双通道12-bit，offset binary，额定最高65 MSPS，FPGA提供采样时钟。
- DAC目标模块：AN9767，AD9767，双通道14-bit，straight binary，Dual Port，额定最高125 MSPS。
- 两个模块的40针逻辑定义与AX7Z020原厂13/16例程J21 XDC逐位对应；AN9238的两个OTR未被13例程使用。
- 本机工具链：Vivado/SDK/XSCT 2019.1，不使用Vitis；原厂2017.4工程不直接升级。

以上是资料/工程文件事实，不是实物或上板验证。模块详细证据见 `docs/MODULE_FACTS.md`。

## 当前最关键的五项

### 1. M3 的 AN9238 输入时序和采样频率如何冻结？

- 状态：`UNVERIFIED_ON_HARDWARE`
- 已确认：AD9238在CLK上升沿采样，数据在该沿后`tPD=2...6 ns`更新，流水7周期；商家例程用65 MHz并在FPGA同一内部时钟上升沿取前一字。
- 冲突/风险：AX7Z020原厂13例程约66.667 MHz，高于AD9238-65的65 MSPS上限；现有XDC没有generated clock或`set_input_delay -min/-max`。
- 待决定：`ADC_FS_HZ`、同沿取前一字/移相/下降沿方案、CLK输出结构、IOB/IDDR/IDELAY需要、DCS策略。
- PASS前证据：板级时钟与数据飞行时间估计、静态时序、ILA扫相/测试码或直流点验证；额定频率不得超过65 MHz。

### 2. M7 的 AN9767 输出时序和模拟范围如何冻结？

- 状态：`UNVERIFIED_ON_HARDWARE`
- 已确认：straight binary；WRT和CLK均在上升沿锁存，二者可同时上升；数据setup≥2.0 ns、hold≥1.5 ns，datasheet建议在下降沿附近改变数据。
- 现有工程：商家正弦例程在下降沿更新ROM地址；AX7Z020原厂16例程令CLK=WRT=125 MHz，并在同一时钟上升沿更新输出寄存器，使DAC锁存此前稳定字。
- 待决定：输出寄存器/ODDR/IOB结构、generated clock、`set_output_delay -min/-max`、实际更新率、两通道相位、增益电位器、负载和重建滤波。
- PASS前证据：示波器/逻辑分析仪时序、`0x0000/0x2000/0x3FFF`三点电压、满速频谱/毛刺和underflow测试。

### 3. AX7Z020与两个模块的实物电气和机械连接是否一致？

- 状态：`UNVERIFIED_ON_HARDWARE`
- 已确认：资料中的模块数字侧均为3.3 V，原厂13/16 XDC均用LVCMOS33；J21逻辑映射吻合。
- 尚未确认：手中模块PCB修订、插接方向、防反、AX7Z020底板/核心板修订、相关Bank实际VCCO/跳帽、上电前连通性及模块+5V电流。
- 所需证据：双方正反面和版本照片、扩展口方向照片、断电连通检查、上电前/后万用表测量。
- 原则：在这些证据齐全前，不冻结最终XDC和电气参数，不接入模块上电。

### 4. 新 ADC 基线如何修复采集IP、OTR和启动顺序？

- 状态：`UNVERIFIED`（方案未实现或仿真）；源码问题本身已确认。
- 已确认问题：原厂`ad9238_sample.v`复位敏感边沿/判断极性不一致；`TVALID`依赖`TREADY`；忽略FIFO full/overflow；`sample_len`多位逐位CDC；软件先采样后武装DMA；FIFO 1024小于1920点帧。
- 新增问题：原厂13未接两路OTR；连续采样时必须定义OTR同步、计数和包状态语义。
- 待决定：标准AXIS输出寄存器/FIFO接口、溢出策略、双通道同步触发、DMA先武装状态机、OTR是否进入样本sideband或统计寄存器。
- 所需验证：随机`TREADY`、复位打断、FIFO满、长度边界、双通道对齐、OTR注入和断言测试。

### 5. 比赛链路究竟需要何种吞吐、分帧和双通道能力？

- 状态：`UNVERIFIED`
- 待明确：实际采样率/更新率、有效带宽、单/双通道、原始/抽取后位宽、帧长、触发前后窗口、允许丢样率、最大延迟、是否连续上传原始数据、是否确实需要DAC输出。
- 影响：决定Simple DMA+ping-pong是否足够，何时需要SG/cyclic ring，FIR/DDC/CIC/FFT位置，`TLAST`语义，以及HP/DDR带宽。
- 第一版默认：单路可调试、Simple S2MM有界抓取、PL实时处理；HDMI、SG DMA和连续原始上传不是必需功能。

## 已确认但尚未处理的工程风险

- `13_ad9238_dma_hdmi`：约66.667 MHz超过AD9238-65额定最高65 MSPS；M3不得复制此频率。
- `13_ad9238_dma_hdmi`：每路FIFO深度1024小于1920点帧，且先采样后启动S2MM，存在溢出/起点错位风险。
- `13_ad9238_dma_hdmi`：两路ADC DMA与HDMI VDMA共享HP0；持续采集时需重新做带宽预算。
- `16_ad9767_sg_dma`：XDC只有PACKAGE_PIN/LVCMOS33，没有相对CLK/WRT的output delay；发送IP无underflow状态和恢复。
- `16_ad9767_sg_dma`：4个BD的Next指针构成环，但每圈仍依赖IOC ISR清状态并重启；按键切波原地改写DMA读取缓冲。
- AN9238商家例程：OTR未使用；QSF/UCF无数据输入延时约束。
- AN9767商家例程：不同平台递增码版本的通道时钟相位处理不一致；管脚、PLL和ROM IP均不可带入AX7Z020。
- `10_dma_loopback`：ISR签名不规范，只处理IOC，无error/timeout/reset恢复。
- `06_pl_read_write_ps_ddr`：自定义AXI主机含测试场景常量和握手假设，只宜做DDR自检参考。

## 次级待确认

- 实物Zynq完整丝印、速度/温度等级及核心板/底板PCB修订号。
- 信号发生器输出阻抗、幅度定义与AN9238输入范围/保护的匹配。
- AN9238两个通道的增益、零偏、相位一致性要求，以及OTR是否必须实时参与判决。
- AN9767输出端负载、线缆、重建滤波及比赛允许幅度；两个可调增益是否需要校准锁定。
- DMA缓存采用cacheable+显式维护还是不可缓存区；描述符与数据缓存分别设计。
- 是否需要HDMI；若仅调试，优先ILA、UART和有界DDR抓取。
