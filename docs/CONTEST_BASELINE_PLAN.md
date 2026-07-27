# AX7Z020 电赛 FPGA 基线架构与复用方案

> 历史规划说明：本文主体形成于 M0 实现前。M0、M1、M2 现已完成并冻结，M3 AN9238 数字子系统已实现；当前事实以 `docs/CURRENT_STATUS.md`、`docs/M0_M2_FINAL_ARCHITECTURE.md` 和各阶段报告为准。M3 上位路线以 `docs/M3_ROUTE_FREEZE_V1.2.md` 为唯一依据，旧 V1.1 路线只保留作历史审计。

## 1. 文档定位与证据边界

本文件是后续工程的架构计划，不是已实现或已上板验证的工程说明。依据为：

- `docs/HARDWARE_FACTS.md`
- `docs/EXAMPLE_INDEX.md`
- `docs/DATA_PATH_ANALYSIS.md`
- `docs/OPEN_QUESTIONS.md`
- `docs/MODULE_FACTS.md`
- 已定向分析的 `06_pl_read_write_ps_ddr`、`10_dma_loopback`、`13_ad9238_dma_hdmi`、`16_ad9767_sg_dma`

已确认的工程背景：当前资料围绕 AX7Z020，原厂重点例程记录 Vivado 2017.4、目标器件 `xc7z020clg400-2`；本机使用Vivado/SDK/XSCT 2019.1且不使用Vitis。目标模块已确认为AN9238与AN9767，但实物修订、Bank电压、板级时延和比赛最终采样指标尚未验证，因此本计划只冻结有手册/原理图/datasheet/源码证据的参数，不填写未知XDC时序数值。

## 2. 第一版基线的冻结原则

第一版优先得到一个可分阶段验证、可观察、出错可定位的单通道链路：

- 默认先实现 `NUM_ADC_CH=1`；模块边界保留参数化和复制通道的能力，双通道只在需求确认后启用。
- 实时算法全部位于 PL，DDR/DMA不是实时判决的必经路径。
- DMA 第一版只使用 Simple S2MM，主要用于有界原始数据或中间结果抓取。
- PS 使用裸机软件，承担配置、DMA缓冲、缓存维护、中断和低速结果交互。
- 原始数据调试旁路不得反压实时 DSP 主路径。
- HDMI、Linux、HLS、SG DMA 和 Ethernet 连续上传不是第一版必需功能。M3 使用 AN9767 DAC1@J20 的最小安全测试源作为外部模拟激励；完整 DAC FIFO、MM2S/SG、DDR 回放、双缓冲、DUC 和双通道动态输出状态为 `FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`。
- 所有时钟、位宽、编码、帧长和抽取率先参数化；确认实物和指标后再冻结数值。

### 2.1 M3 V1.2 路线覆盖

当前 M3 正式拓扑为：`AX7Z020 FPGA -> J20 -> AN9767 DAC1 -> 模拟同轴线 -> AN9238 AD1 -> J21 -> adc_input_capture -> adc_async_fifo -> sample_format -> adc_debug_packetizer -> m3_dma_source_mux -> M2 Simple S2MM -> HP0 -> DDR`。AN9767 是独立外部模拟激励，不进入数字 `source_mux`；当前系统不存在也不使用 AD9361。

M3 正式采用四级门禁：

| 门禁 | 含义 |
|---|---|
| `HARDWARE_READY_PASS` | AN9767@J20、AN9238@J21、同轴连接、相关供电/Bank 和基本上电安全 |
| `DIGITAL_PASS` | AN9238 与 AN9767 最小接口的 RTL/协议、CDC、约束、实现和冻结基线回归 |
| `AN9767_STIMULUS_CAPTURE_PASS` | 声明的安全工况下 AN9767 DAC1 码值变化在 AN9238 AD1 数据中稳定、可重复 |
| `LAB_PASS` | 独立仪器验证绝对幅度、频响、失真和物理时序裕量 |

数字验证与硬件准备并行推进；只有 `M3_DIGITAL_PASS` 和 `M3_HARDWARE_READY_PASS` 均满足后才能正式做 raw 抓取。首次板级动作先确定性加载并保持 `0x2000`；固定中点捕获通过后才从 PRESET_1 开始动态测试。`M3_LAB_PENDING` 不阻止进入 M4，但必须持续保留 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` 和 `PHYSICAL_IO_MARGIN_UNVERIFIED`。

## 3. 已冻结参数与剩余占位符

| 参数 | 含义 | 当前处理 |
|---|---|---|
| `ADC_MODEL` | ADC 精确型号与模块修订 | 冻结为AN9238/AD9238；实物PCB修订仍为`UNVERIFIED_ON_HARDWARE` |
| `ADC_CHANNELS` | 实际启用通道数 | 第一版建议 1；最终待需求确认 |
| `ADC_BITS` | ADC 原始数据位宽 | 冻结为12 |
| `ADC_ENCODING` | 原始输出编码 | 冻结为offset binary；`sample_format`执行`unsigned_code-12'h800` |
| `ADC_SAMPLE_RATE_HZ` | 实际采样率 | 参数；必须`<=65_000_000`，具体值待带宽和时序方案确认 |
| `ADC_CLK_DIRECTION` | ADC提供时钟或FPGA提供时钟 | 冻结为FPGA向AN9238提供CH1/CH2_CLK |
| `ADC_HAS_OTR` | 两路过量程指示 | 冻结为有CH1/CH2_OTR；是否接入新工程及语义待定 |
| `ADC_HAS_CAPTURE_GATE` | 是否允许门控采样/触发窗口 | 参数，默认不能依赖 |
| `PROC_CLK_HZ` | PL DSP 处理时钟 | 待时序和吞吐预算确认 |
| `AXI_CLK_HZ` | AXI-Lite、DMA和HP端口时钟 | 待工具和BD方案确认 |
| `SAMPLE_W` | 内部规范化有符号样本宽度 | 建议 `>= ADC_BITS+1`，具体值参数化 |
| `COEF_W`、`FIR_TAPS` | FIR 系数宽度和抽头数 | 由算法与资源预算确定 |
| `NCO_W`、`PHASE_W` | NCO幅度和相位累加器宽度 | 由杂散和频率分辨率指标确定 |
| `CIC_R`、`CIC_N`、`CIC_M` | CIC抽取率、级数和差分延时 | 由DDC输出带宽确定 |
| `FFT_N`、`FFT_W` | FFT点数和输入宽度 | 由频率分辨率、延迟和资源确定 |
| `PACKET_WORDS` | 一次DMA调试包的输出字数 | AXI-Lite可配置，提交时锁存 |
| `DMA_TDATA_W` | DMA流数据宽度 | 参数化为字节整数倍；在吞吐预算后选定 |
| `DAC_MODEL` | M3最小激励与M7正式DAC模块 | 冻结为AN9767/AD9767，双通道14-bit、straight binary、Dual Port；M3只动态使用DAC1 |
| `DAC_UPDATE_HZ` | M3 AN9767 更新率 | 参数；必须`<=125_000_000`，由M3时钟结构、时序约束和安全低频测试模式冻结 |

## 4. 推荐第一版系统架构

### 4.1 总体数据通路

外接 ADC  
→ `adc_interface`  
→ `adc_async_fifo`  
→ `sample_format`  
→ 非阻塞分支：

- 实时主路径：`dc_block` → `fir_filter` → `ddc_nco` → `cic_decimator` → `fft_or_detector` → `result_registers`
- 调试旁路：原始/格式化/各级DSP观察点 → `debug_stream_mux` → `axis_packetizer` → 必要时的 AXI-Stream 异步 FIFO → `dma_subsystem` → PS DDR

AXI-Lite控制路径：

PS GP Master  
→ AXI-Lite Interconnect  
→ `result_registers`及各模块的影子配置寄存器  
→ 通过跨域提交握手把配置送入处理域或ADC域。

DMA数据路径：

选定调试数据  
→ `axis_packetizer`生成固定长度、明确`TLAST`的AXI-Stream包  
→ Simple S2MM  
→ PS HP端口  
→ DDR ping-pong缓冲  
→ PS在完成中断后失效缓存并检查包序号、长度和状态。

### 4.2 ADC采样时钟域

- 时钟名称：`adc_clk`；由FPGA送往AN9238，频率参数化且不超过65 MHz。原厂13例程约66.667 MHz不得沿用。
- 只放置与物理采样直接相关的逻辑：输入寄存/IDDR（若模块接口需要）、通道对齐、采样有效判定、原始样本计数、FIFO写端和溢出事件捕获。
- AN9238在上升沿采样，DATA在上升沿后2...6 ns更新；首选候选为同一内部上升沿取前一字，因为名义setup窗口接近一整周期。最终仍必须由板级往返时延、generated clock、input delay、hold和实测冻结，不能只照抄商家`posedge`。
- 物理 ADC 通常不能接受AXI式反压。除非数据手册明确允许，否则不门控 ADC 时钟、不假设可以暂停转换。
- 复位采用本域“异步置位、同步释放”，不得直接使用其他时钟域未同步的复位释放信号。

### 4.3 FPGA处理时钟域

- 时钟名称：`proc_clk`，运行`sample_format`和全部实时DSP。
- 第一版让所有DSP共用一个处理时钟，避免在 FIR、DDC、CIC、FFT之间增加不必要CDC。
- `proc_clk`必须满足平均处理能力大于输入样本率；若一个时钟周期无法处理一个输入样本，应采用提高时钟、并行多样本或先做明确抽取，不能依靠FIFO长期掩盖吞吐不足。
- DSP模块接口统一采用AXI-Stream式`valid/ready/data`契约，但集成后的实时主路径必须达到目标工况下无持续背压。

### 4.4 AXI/DMA时钟域

- 时钟名称：`axi_clk`，用于AXI-Lite、AXI DMA、PS HP端口、DMA侧数据FIFO和中断逻辑。
- 第一版若时序和吞吐允许，建议让`proc_clk`与`axi_clk`使用同一物理时钟，以减少一个CDC；文档和RTL仍按两个逻辑边界设计。
- 若二者不同，`axis_packetizer`与DMA之间必须放标准AXI-Stream异步FIFO，不能逐个同步`TDATA/TVALID/TLAST`。
- DMA第一版只启用S2MM Simple Mode；PS必须先武装DDR目标缓冲，再允许`axis_packetizer`启动一包。

### 4.5 时钟域之间的跨域方法

| 跨域对象 | 方法 | 禁止做法 |
|---|---|---|
| ADC连续样本：`adc_clk`→`proc_clk` | 有真实`full/empty/overflow`观测的异步FIFO | 逐位双触发器同步数据总线 |
| 调试AXIS：`proc_clk`→`axi_clk` | 标准AXI-Stream异步FIFO；同钟时可旁路 | 单独同步`TVALID`或`TLAST` |
| 单比特启动/清零事件 | toggle或request/ack握手，并在目标域生成单周期脉冲 | 未确认接收就重复发脉冲 |
| 多位配置 | AXI域影子寄存器保持稳定，`apply`握手后在目标域原子锁存 | 像原厂ADC IP那样仅对多位总线逐级打拍 |
| 多位状态/计数器 | 目标域快照+ack，或Gray计数器后转换 | 直接从异步计数器逐位读取 |
| 中断事件 | 目标域粘滞状态/事件计数器，AXI域读取并显式清除 | 短脉冲直接跨域 |

### 4.6 原始数据调试旁路

- 在`sample_format`后设置原始样本观察点，也允许选择DC、FIR、DDC、CIC和FFT输入/输出观察点。
- 调试分支是主路径的“复制/抽样端”，不能通过`TREADY`反向停住实时主路径。
- 第一版默认做有界抓取：PS先启动S2MM，确认DMA可接收，再发出`capture_start`，准确收集`PACKET_WORDS`个所选观察点数据。
- 若调试FIFO满，立即设置`debug_overflow_sticky`、增加丢包/丢样计数，并中止当前调试包；实时主路径继续工作。
- 全速连续原始数据上传只有在DDR、DMA和PS消费带宽实测通过后才启用；不能把深FIFO当作平均带宽不足的解决办法。

### 4.7 实时DSP主路径

- 主路径不经过DDR、DMA或PS软件，避免软件延迟和DDR仲裁影响实时判决。
- 数据格式、定点缩放、饱和/截断和每级延迟必须在模块参数与测试向量中记录。
- `dc_block`、`fir_filter`、`ddc_nco`、`cic_decimator`可按题目需要逐级旁路。
- `fft_or_detector`提供两种实现方向：需要频谱时使用定长FFT；只需能量/峰值/门限时优先采用更轻量的流式检测器。
- 低速判决结果写入`result_registers`，通过AXI-Lite让PS读取；事件可产生PL到PS中断。

### 4.8 AXI-Lite控制与状态路径

第一版寄存器至少包括：

- 版本号、构建ID和能力位。
- 全局使能、软复位请求、配置提交和模块旁路位。
- 调试源选择、`PACKET_WORDS`、抓取开始/停止和包序号。
- ADC/DSP参数的影子寄存器；具体字段只在算法和模块确认后启用。
- FIFO高水位、`overflow/underflow`粘滞位、事件/丢样/丢包计数器。
- 当前配置版本、运行状态、最后完成包长度和最后错误码。
- 峰值、能量、频率bin、门限结果等低速快照。

软件清状态应采用写一清零或明确命令；硬件事件与软件清零同时发生时，事件优先，避免丢失错误。

### 4.9 PS端职责边界

PS应承担：

- 初始化时钟/外设、写入配置影子寄存器并提交。
- 先武装Simple S2MM，再启动一次有界抓取。
- 管理DDR ping-pong缓冲、地址/长度对齐、cache flush/invalidate。
- 处理DMA完成和错误中断，带超时、复位恢复和统计。
- 读取低速结果、打印日志、保存少量测试数据和执行非实时控制。
- 根据状态寄存器报告溢出、丢包和配置版本。

PS不应承担：

- 逐样本FIR、DDC、CIC、FFT或实时门限判决。
- 依靠中断逐帧维持ADC的无缝连续采集。
- 通过软件轮询给不可暂停ADC提供实时节拍。
- 在DMA拥有缓冲区期间原地改写该缓冲区。
- 在第一版引入Linux、图形界面或复杂网络栈作为实时链路依赖。

## 5. 模块边界

### 5.1 位宽约定

- `RAW_W = ADC_BITS`。
- `SAMPLE_W >= ADC_BITS+1`，用于转换成以零为中心的有符号数并保留保护位；最终值由ADC编码和算法动态范围确定。
- FIR累加宽度建议按 `SAMPLE_W + COEF_W + ceil(log2(FIR_TAPS))` 估算，再显式定义舍入、饱和和输出宽度。
- CIC内部最大增长按 `CIC_N * ceil(log2(CIC_R*CIC_M))` 预留；不能直接沿用输入位宽。
- DMA容器宽度`DMA_TDATA_W`必须为8的整数倍。是否一拍一个样本、双通道打包或多样本打包，在实际吞吐确认后冻结。

### 5.2 模块表

| 模块 | 功能 | 输入 / 输出 | 建议数据位宽 | 时钟域 | Backpressure | TLAST | 来源与处理 |
|---|---|---|---|---|---|---|---|
| `adc_interface` | 采集AN9238并行数据，完成输入寄存、可选OTR同步/计数和双通道对齐 | 输入：12-bit DATA、FPGA转发CLK、可选OTR；输出：`raw_data`、`raw_valid`、采样序号/错误 | 输入12 bit；序号建议32或64 bit | `adc_clk` | **无**；物理ADC不可AXIS反压 | 不产生 | 参考`13`端口组织和J21映射；采样/时序部分**重新编写** |
| `adc_async_fifo` | ADC域到处理域CDC，记录水位、full和overflow | 输入：原始样本；输出：AXIS样本、状态 | 数据至少`ADC_BITS`，可附通道/连续性标志 | 写：`adc_clk`；读：`proc_clk` | 读侧支持；写侧不能向ADC反压 | 不产生，可透传内部标志 | 参考`13`的XPM FIFO思想；封装和控制**重新编写** |
| `sample_format` | 将AN9238 offset-binary转换为以零为中心的有符号样本，完成`code-0x800`、符号扩展、通道标签和可选校准 | AXIS raw → AXIS signed sample | 12 bit→`SAMPLE_W`（至少13 bit） | `proc_clk` | 有；停顿时保持输出稳定 | 不产生，若已有则透传 | 商家`volt_cal.v`仅参考中点思想；本模块**重新编写** |
| `dc_block` | 一阶去直流/均值跟踪，可旁路 | AXIS signed sample → AXIS signed sample | 输入`SAMPLE_W`；内部状态增加保护位；输出参数化 | `proc_clk` | 有；设计为1样本/周期吞吐 | 透传 | 原厂无；**重新编写** |
| `fir_filter` | 抗混叠、通带整形或匹配滤波，可旁路、系数可冻结或双缓冲提交 | AXIS sample → AXIS filtered sample | 乘积/累加按公式增长，输出显式舍入饱和到`FIR_OUT_W` | `proc_clk` | 有；持续输入时不得形成平均背压 | 透传并补偿流水延迟 | 原厂无；**重新编写或采用已确认配置的FIR IP** |
| `ddc_nco` | NCO、正交混频，输出I/Q | AXIS real sample + phase increment → AXIS I/Q | NCO`NCO_W`；乘积`SAMPLE_W+NCO_W`；缩放到`DDC_W` | `proc_clk` | 有；流水满速 | 透传 | 原厂无；**重新编写/组合DDS与乘法IP** |
| `cic_decimator` | 对I/Q按`CIC_R`抽取，降低后级数据率 | AXIS I/Q → 低速AXIS I/Q | 内部按CIC增长公式；输出`CIC_OUT_W` | `proc_clk` | 有；输入侧应满速接收 | 输入TLAST需按抽取规则处理；输出帧尾重新对齐 | 原厂无；**重新编写或采用已确认配置的CIC IP** |
| `fft_or_detector` | 可选FFT，或更轻量的峰值/能量/门限检测 | AXIS real/IQ → FFT流或结果事件 | FFT输入`FFT_W`；能量累加宽度按窗口长度增长；结果32/64 bit | `proc_clk` | 有；前端需有足够弹性 | FFT模式每`FFT_N`点需要帧界；检测器可不需要 | 原厂无；**重新编写控制/检测，FFT可使用Xilinx IP** |
| `result_registers` | 保存低速结果、状态、计数器并提供AXI-Lite快照/中断 | 输入：结果事件与错误；输出：AXI-Lite读写和IRQ | 寄存器32 bit；长计数建议64 bit或高低字快照 | 写入事件来自`proc_clk/adc_clk`；总线为`axi_clk` | 不得反压实时结果；用快照或小事件FIFO | 不需要 | 参考原厂AXI-Lite包装；寄存器语义和CDC**重新编写** |
| `debug_stream_mux` | 在包边界选择raw、DC、FIR、DDC、CIC或FFT观察点；与主路径解耦 | 多路观察流 → 单路调试流 | 各源先转换为统一`DEBUG_W` | `proc_clk` | 只反压内部调试缓存；**不得反压主路径** | 不生成；携带源边界供检查 | 原厂无；**重新编写** |
| `axis_packetizer` | 将选定调试流组成固定字数DMA包，计数、序号、异常中止并产生`TLAST` | 调试流 + `PACKET_WORDS` → AXIS DMA流 | `DMA_TDATA_W`，`TKEEP=DMA_TDATA_W/8` | `proc_clk`或`axi_clk` | 有，仅限调试分支 | **需要且由本模块统一生成** | 原厂ADC的TLAST思想不可直接复用；**重新编写** |
| `dma_subsystem` | Simple S2MM、HP端口、AXI-Lite控制、中断和DDR缓冲搬运 | AXIS包 → DDR；AXI-Lite配置；IRQ | Stream为`DMA_TDATA_W`；HP侧由DMA/互连配置 | `axi_clk` | 有；通过调试FIFO隔离，不得传到主路径 | S2MM必须在期望长度内收到包尾；长度与TLAST一致 | 直接参考`10`、结构参考`13`；BD和软件**抽取后修改** |

## 6. AXI-Stream强制规则

### 6.1 基本握手

1. `TVALID`的产生不得依赖`TREADY`。
2. 只有在`TVALID && TREADY`的上升沿，才完成一次传输并推进样本计数、地址、流水状态或FIFO读指针。
3. 当`TVALID=1 && TREADY=0`时，`TDATA`、`TKEEP`、`TLAST`及所有sideband必须保持稳定。
4. 从FIFO读取数据必须与可保存该数据的输出寄存器空间绑定；不能因为`TREADY`短暂拉高就提前丢弃FIFO字。
5. 任何改变速率或延迟的模块都必须明确`valid`对齐，不能只延迟`TDATA`。

### 6.2 TLAST与包长

- 面向DMA的`TLAST`定义为“当前DDR调试包的最后一个有效传输字”，不是ADC模拟帧、CPU绘图行或任意时钟计数。
- `axis_packetizer`是DMA路径`TLAST`的唯一所有者；它锁存`PACKET_WORDS`，只在握手成功时计数，并在第`PACKET_WORDS`个传输上拉高`TLAST`。
- 包长由PS在AXI-Lite影子寄存器中配置，只有packetizer空闲时才能提交；运行中写寄存器不得改变当前包。
- DMA字节长度必须等于`PACKET_WORDS * DMA_TDATA_W/8`，且满足DRE关闭时的地址和长度对齐要求。
- 选择FFT输出时，`PACKET_WORDS`必须与`FFT_N`及输出通道布局一致；packetizer应检查FFT帧尾与期望边界，错位则置错误状态并中止包。

### 6.3 FIFO、溢出和不可反压采样源

- `full`表示当前不能再写，`almost_full`表示预警；只有在写请求到来且`full=1`时才记为真实overflow。
- 必须提供粘滞overflow位、overflow事件计数、FIFO高水位和可选丢样计数；软件读取后显式清除。
- 异步FIFO的`wr_rst_busy/rd_rst_busy`必须纳入启动条件，复位期间不接受样本或启动DMA包。
- 对不可暂停的连续ADC，不能把DMA的`TREADY`一路传回ADC。入口FIFO只吸收短时相位和调度抖动，不能修复长期平均吞吐不足。
- 实时主路径发生入口overflow应视为系统完整性失败：硬件记录事件和样本序号，结果标记无效，测试PASS条件要求目标工况下overflow始终为0。
- 调试旁路积压时，第一版采用“中止并丢弃当前调试包、记录包序号和丢包计数、等待下一次显式抓取”的策略；不阻塞实时主路径。
- 只有在ADC数据手册明确允许、时钟电气也允许时，才考虑暂停采样或门控采样时钟。
- 加深FIFO只用于覆盖已量化的最坏短时背压；如果平均输入率高于处理/DMA率，必须提高并行度、提高处理时钟、在PL明确抽取，或接受有标记的丢包。

### 6.4 第一版调试采集时序

1. PS停止旧抓取并确认DMA空闲。
2. 清除DMA和PL粘滞错误，设置DDR目标地址、DMA字节长度、调试源和`PACKET_WORDS`。
3. PS启动S2MM，使DMA先进入可接收状态。
4. PS提交`capture_start`；packetizer确认配置版本后开始取调试数据。
5. 最后一个握手字同时给出`TLAST`。
6. DMA完成中断后，PS检查DMA错误、PL包长/序号/overflow状态，再失效DDR缓存并使用数据。
7. 任一步超时都停止本包、复位相应通道并记录错误码，不能无限等待。

## 7. 原厂内容复用表

### 7.1 可直接参考的结构

| 来源 | 可参考内容 | 使用边界 |
|---|---|---|
| `10_dma_loopback` | PS GP控制DMA、Simple DMA、HP0、S2MM中断、AXI-Stream FIFO、ILA、缓存维护的总体结构 | 只参考结构；改成S2MM优先的有界抓取，补错误和超时 |
| `13_ad9238_dma_hdmi` | 双路ADC→异步FIFO→AXIS→双S2MM→DDR的分层、AXI-Lite寄存器包装、中断汇聚 | 不带入HDMI；不照抄ADC核心和启动顺序 |
| `16_ad9767_sg_dma` | 双HP端口分流、DDR→MM2S→异步FIFO→DAC的方向性参考 | 只留作M7扩展参考，不进入第一版 |
| `06_pl_read_write_ps_ddr` | HP端口和DDR通路的确定性测试思路 | 不复用自定义AXI主机到实时链路 |

### 7.2 可抽取后修改的源码

| 源码 | 可保留思想 | 必须修改 |
|---|---|---|
| `10/dma_intr.c` | DMA初始化、SimpleTransfer、GIC、cache flush/invalidate | 规范ISR签名；先启动S2MM；增加error IRQ、超时、reset恢复、对齐和长度检查 |
| `13/adc_dma_ctrl.c` | 双DMA实例管理、按实例识别中断、RX缓存失效 | 先武装DMA后触发采样；改成明确的缓冲所有权；移除100 ms显示循环依赖；加入包序号/错误状态 |
| `13`的AXI-Lite IP包装 | 寄存器映射和驱动目录组织 | 改为影子寄存器+apply/ack；事件优先的粘滞状态；不能直接跨域多位寄存器 |
| `13/ad9238_sample.v` | “物理采样、CDC FIFO、AXIS输出”三层划分 | 核心逻辑按下节要求重构，不复制问题实现 |
| `16/ad9767_sender.v` | AXIS握手写FIFO、`almost_full`背压、异步FIFO预填充 | 仅M7考虑；补underflow、停止/重启、帧边界和模块专用时序 |
| `16/wave.c` | 生成以0x2000为中点的straight-binary确定性波形 | 保留公式思想；按AN9767实测增益、安全范围和缓冲所有权重写参数 |

### 7.3 ADC原厂IP的强制修正

新工程不能直接复制`ad9238_sample.v`的问题代码，至少必须完成：

1. 把所有复位改成一致的低有效或高有效策略；每个时钟域异步置位、同步释放，敏感边沿与判断极性一致。
2. 使用标准输出寄存器/skid buffer或经过验证的AXIS FIFO适配器，使`TVALID`独立于`TREADY`。
3. 只有`TVALID && TREADY`才能消耗AXIS输出字并推进DMA包计数。
4. 连接FIFO `full/almost_full/overflow`，增加粘滞错误、计数器和可读取的首次错误样本序号。
5. 将`sample_len`等多位配置改为影子寄存器+request/ack原子提交，禁止逐位打拍后直接使用。
6. 软件和硬件顺序改为“DMA已武装 → FIFO已就绪 → 配置已提交 → 同步启动采样”。
7. 双通道模式使用同一个同步触发事件，并记录各通道首样本序号；不能靠两次软件寄存器写实现严格同步。
8. 为随机`TREADY`、FIFO满、复位中断、包长1/2/边界值和配置运行中更新建立仿真断言。
9. 根据真实ADC时序建立输入时钟、input delay和必要的相位/IOB约束；未知模块XDC不得沿用。

### 7.4 必须重新编写的模块

- `adc_interface`的模块专用采样部分。
- 安全的`adc_async_fifo`封装和溢出观测。
- `sample_format`及实际ADC编码转换。
- `dc_block`、`fir_filter`控制包装、`ddc_nco`、`cic_decimator`。
- `fft_or_detector`控制、峰值/能量/门限逻辑。
- `result_registers`的CDC快照、事件计数和中断语义。
- 非阻塞`debug_stream_mux`、`axis_packetizer`和测试用AXIS源/记分板。
- 第一版PS端DMA状态机、缓冲所有权、错误/超时恢复。

### 7.5 第一版不纳入的功能

- HDMI/VDMA显示链路。
- Linux、Qt、OpenCV和HLS。
- SG DMA、cyclic descriptor ring及连续原始数据上传。
- 正式连续 AN9767 输出、DUC、通用波形回放、DAC FIFO、双缓冲和双通道动态输出；全部为 `FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`。M3 只实现 AN9767 DAC1 的最小安全测试源，并把未使用 DAC2 固定为安全中点状态。
- Ethernet/LWIP原始数据传输。
- 未确认需求的第二ADC通道。
- 在DMA活动时动态原地改写缓冲区。

## 8. M0–M7分阶段实现顺序

本节保留分阶段规划。M0、M1、M2 已完成并冻结；M3 AN9238 数字子系统已实现，AN9767 拓扑纠偏正在进行；M4–M7 尚未实施，不能把规划内容当成当前工程状态。

### M0：新工程骨架和时钟复位

- 输入：已确认Vivado/SDK 2019.1、`xc7z020clg400-2`工程器件配置、完整官方板级 PS/MIO preset，以及最小 PL 控制面时钟/复位需求。
- 输出：新的工作工程骨架、独立`adc_clk/proc_clk/axi_clk`复位树、版本寄存器、心跳计数器和最小AXI-Lite读写。
- PASS条件：所有域复位异步置位/同步释放；复位顺序可重复；PS能稳定读取版本/状态并写一清零测试位；无未定义跨域路径。
- 推荐仿真：三域不同时钟周期和随机复位释放；检查复位后寄存器、握手和计数器状态。
- 推荐ILA：各域复位、锁定/时钟有效、心跳计数低位、AXI-Lite写提交与ack。
- 尚需硬件：AX7Z020实物、完整板版本/器件确认；不需要ADC/DAC。

### M1：内部测试数据源和AXI-Stream自检

- 输入：可选递增计数、PRBS、冲激和固定码测试源；随机下游`TREADY`模型。
- 输出：规范AXI-Stream、可配置包长、packetizer和RTL记分板。
- PASS条件：随机停顿、包长1及边界长度下无重复/丢失/乱序；停顿时data/sideband稳定；`TLAST`只在第N次握手出现；错误注入能置粘滞状态。
- 推荐仿真：自检testbench、随机背压、复位打断、运行中写配置、FIFO临界水位和断言检查。
- 推荐ILA：`TDATA/TVALID/TREADY/TLAST`、传输计数、配置版本、FIFO水位和overflow。
- 尚需硬件：仅开发板；不需要外接ADC。

### M2：DMA数据写入DDR

- 输入：M1测试流、Simple S2MM、DDR ping-pong缓冲和裸机DMA控制程序。
- 输出：DDR中长度准确的测试包、DMA完成/错误中断、PS端逐字校验结果。
- PASS条件：多种包长和缓冲地址下数据逐字一致；PS始终先武装S2MM；cache invalidate正确；超时和错误路径可恢复；连续多包无地址越界或所有权冲突。
- 推荐仿真：先保持packetizer/DMA接口单元仿真；条件允许时用AXI VIP验证背压和突发，不以BD行为仿真替代上板DDR测试。
- 推荐ILA：DMA入口AXIS四信号、packet计数、S2MM IRQ/error、调试FIFO水位。
- 尚需硬件：AX7Z020和DDR；不需要ADC/DAC。

### M3：AN9238 采集、raw 观察与 AN9767 最小安全激励

M3 的详细状态、工况字段和 PASS 边界以 `docs/M3_ROUTE_FREEZE_V1.2.md` 为准。高层顺序冻结为：

1. **M3-0 硬件和上电检查**：审计 AN9767@J20/DAC1、AN9238@J21/AD1、Bank/VCCO/IOSTANDARD、模块供电、同轴连接、FPGA/UART/M0/M2 控制面；所有动态源默认停止并保持 `0x2000`。
2. **M3-1 AN9238 数字采样接口**：建立 ADC 时钟/输入寄存、generated clock、input delay、相位候选、offset-binary 转换、异步 FIFO、overflow/watermark 和可选 OTR 统计；不得沿用原厂约 66.667 MHz。
3. **M3-2 ADC raw→DMA→DDR**：完成 `adc_interface -> adc_async_fifo -> sample_format -> 非阻塞 debug FIFO -> packetizer -> M2 S2MM -> HP0 -> DDR`；悬空或未知输入只能得到 `M3_RAW_PATH_SMOKE_PASS`，受控输入和明确工况下才能取得 `M3_RAW_CAPTURE_PASS`。
4. **M3-3 AN9767 最小安全激励**：实现确定性中点初始化、FIXED_MID、三档 TWO_LEVEL、安全 RAMP/SINE_LUT、控制 CDC、J20 XDC 和数字时序观测；不实现 MM2S/SG/DDR 波形回放。
5. **M3-4 板级环回、稳定性与基线回归**：经用户明确允许后先完成固定中点短包捕获，再从 PRESET_1 逐级测试；覆盖多次启停、软复位、FIFO 清理、DMA recovery、多包/包长、多档 ADC 相位及 M0/M1/M2 全量回归；使用新 RUN_ID 和单一冻结源码快照，禁止拼接旧 PASS。

正式进入 M4 必须同时具备 `M3_HARDWARE_READY_PASS`、`M3_DIGITAL_PASS`、`M3_RAW_CAPTURE_PASS`、`M3_AN9767_STIMULUS_CAPTURE_PASS` 和 `M3_STABILITY_PASS`，并公开保留 `M3_LAB_PENDING`、`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` 与 `PHYSICAL_IO_MARGIN_UNVERIFIED`。所有抓取结论绑定完整声明工况，不声称任意工况下连续无丢样。

### M4：去直流和FIR

- 输入：M3规范化有符号样本、扩展 vector replay、完整 digital DDS、已量化系数和参考测试向量。
- 输出：可旁路的`dc_block`和`fir_filter`流，以及raw/DC/FIR三级可选抓取点。
- PASS条件：Python bit-accurate 黄金模型为第一证据；冲激响应、直流抑制、通带/阻带和固定点结果与参考逐样本一致；固定延迟、启动瞬态、舍入/饱和符合文档；目标吞吐下无背压和溢出。实际 ADC 对同一批样本的比较是集成证据。
- 推荐仿真：零输入、满量程、正负直流、冲激、阶跃、单音、多音、随机噪声和极限溢出向量。
- 推荐ILA：输入/输出valid、样本、旁路选择、饱和标志、滤波状态摘要和包序号。
- 尚需硬件：ADC链路最好已稳定；也可先完全用内部测试源验证。

### M5：DDC、CIC或降采样

- 输入：滤波后实数样本、NCO频率字、抽取率和位宽/缩放方案。
- 输出：I/Q基带流、低速抽取流和频率/相位配置快照。
- PASS条件：数字直注与黄金模型为第一证据；测试单音被搬移到期望基带，I/Q符号、抽取相位和输出valid速率正确，CIC增长不溢出，混叠抑制满足题目预算。AN9767→AN9238 外部环回只作为系统集成证据。
- 推荐仿真：正负频偏单音、多音、带外干扰、相位连续的配置切换、不同抽取率和满量程输入。
- 推荐ILA：NCO相位高位、I/Q混频结果、CIC integrator/comb溢出摘要、抽取脉冲和输出valid。
- 尚需硬件：比赛采样率、目标带宽和频率分辨率必须明确；ADC可用内部源替代到最后联调。

### M6：FFT、峰值、能量和门限

- 输入：原始/基带/抽取后流，`FFT_N`或检测窗口长度，门限和平均策略。
- 输出：FFT频谱或峰值、能量、bin、门限判决、事件时间戳和AXI-Lite结果快照。
- PASS条件：Python 定点黄金向量为第一证据；整bin、非整bin、bin边界、双音、噪声和多个初始相位与参考一致；窗口和`TLAST`无错位；事件不因PS读取慢而丢失。AN9767→AN9238 安全小幅扫频为第二证据，不替代黄金模型。
- 推荐仿真：bit-accurate定点向量、窗口函数、饱和/缩放模式、峰值并列、门限抖动和连续帧。
- 推荐ILA：FFT帧开始/结束、输入/输出valid、bin索引、幅度/能量、峰值更新、判决和事件FIFO状态。
- 尚需硬件：题目判决指标、FFT必要性、允许延迟和动态范围；硬件ADC并非算法单元仿真的前置条件。

### M7：DAC或显示等扩展功能

- 状态：`FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`；M3 最小安全测试源保留为已建立的诊断入口。
- 输入：已稳定的M0–M6基线、AN9767资料、明确的输出/显示需求，以及实测电气/增益/负载条件。
- 输出：正式 DAC 数据路径、straight-binary 格式转换、DAC FIFO、underflow、双缓冲、停止/重启/恢复，以及 DDS、回放和 DSP 输出源；可选 DUC/插值、低速显示或网络调试扩展不得改变主路径已冻结接口。
- PASS条件：DAC无欠载、编码/时钟正确且缓冲只在所有权切换后更新；正式闭环可重复；显示/网络扩展关闭时不影响实时链路。独立仪器完成前仍保留 `M3_LAB_PENDING` 和绝对模拟性能未验证状态。
- 推荐仿真：DAC FIFO欠载/背压、双缓冲切换、DUC定点向量；显示只做模块级帧测试。
- 推荐ILA：DAC FIFO水位、underflow、MM2S AXIS、帧边界和缓冲所有权；显示侧观察VDMA错误但不占用主链观察资源。
- 尚需硬件：AN9767实物、正确Bank/接线、示波器及模拟负载/滤波；SG DMA只在Simple方案不足且需求证明必要后评估。

## 9. 架构冻结前必须确认的问题

### 9.1 硬件与电气

- AN9238/AN9767 实物 PCB 修订、连接器方向及是否与当前手册/原理图完全一致。
- AN9238已冻结为双12-bit offset binary、标称-5V～+5V、最高65 MSPS；仍需确认校准、源阻抗、通道同步和OTR用途。
- AN9767已冻结为双14-bit straight binary、Dual Port、最高125 MSPS；仍需确认可调增益、负载、实际输出范围和重建滤波。
- AN9238 与 AN9767 数字侧资料均为 3.3 V；J20/Bank 34 原理图为 3.3 V，J21/Bank 35 可调，仍需实测对应 VCCO/跳帽并确认兼容。
- 相关Bank实际供电电压、跳帽位置和上电测量结果。
- AN9238 数据、时钟、overrange 等信号的连接器和 FPGA 管脚；AN9767 DAC1 物理输出口、同轴接头、连接方向、增益设置及安全输入范围。
- AN9238由FPGA供钟；需冻结不超过65MHz的频率、相位/抖动、generated clock和input delay。AN9767 M3 接口必须冻结不超过125MHz的 CLK/WRT关系、ODDR/IOB和output delay，物理裕量仍待测量。
- 是否需要单通道还是双通道，以及双通道同步、相位和幅度误差指标。

### 9.2 工具和工程基线

- 工具版本已确认：Vivado/SDK/XSCT 2019.1，不使用Vitis；仍需确认许可证和首次复制工程的迁移记录。
- 新工作工程从哪个最小骨架复制，器件速度等级如何与实物完整丝印交叉确认。
- IP版本冻结、生成物管理、仿真器和版本迁移策略；确认前不升级原厂IP。

### 9.3 算法与吞吐

- 比赛预期最高输入频率、ADC采样率、有效带宽、动态范围和允许延迟。
- FIR/DDC/CIC/FFT是否都需要，还是使用更轻的峰值/能量检测即可。
- FFT点数、频率分辨率、窗口函数、检测刷新率和门限定义。
- 是否需要连续原始数据上传；若需要，持续字节率、接口、主机存储速度和允许丢包率是多少。
- DMA抓取是触发单帧、周期性快照还是连续ping-pong；每包的语义和长度是多少。
- DDR/HP带宽预算是否包含第二通道、DAC、显示或网络；第一版默认不包含这些竞争者。

### 9.4 软件和数据一致性

- DMA缓冲是cacheable并显式维护，还是采用不可缓存映射；描述符和数据缓冲策略需分别定义。
- 缓冲所有权状态机、超时、DMA error恢复和掉包报告格式。
- 调试包的数据排列、符号、字节序、通道顺序、缩放、包序号和错误状态如何记录。
- 参数更新是在停止状态提交，还是允许帧边界原子切换；第一版建议停止或包边界提交。

## 10. 推荐的第一版最小交付形态

M3 的最小基建链路是：

AX7Z020 FPGA → J20 → AN9767 DAC1 → 模拟同轴线 → AN9238 AD1 → J21 → 安全 CDC → 规范化样本 → 非阻塞调试支路 → M2 Simple S2MM → HP0 → DDR；同时保留 ADC 内部测试源和 M1 回归入口。AN9767 不进入数字 `source_mux`，复位默认固定并实际装载 `0x2000`。

M4 开始的最小处理闭环是：

内部测试源/单路ADC  
→ 安全CDC  
→ 规范化有符号样本  
→ 可旁路的DC/FIR  
→ 轻量检测或占位直通  
→ AXI-Lite结果寄存器；同时通过非阻塞调试支路完成一次Simple S2MM有界抓取。

只有相应数字黄金模型、接口门禁、声明工况外部激励采集、ILA和DDR数据对照均可重复通过后，才依次加入DDC/CIC、FFT、第二通道以及正式DAC/显示扩展。该顺序能把外设电气、CDC、AXI协议、DMA缓存和算法定点问题分开定位。外部激励采集始终不能替代独立仪器的绝对模拟性能验收。
