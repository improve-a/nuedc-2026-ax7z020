# AX7Z020 M3 路线冻结 V1.0

## 1. 文档定位

本文是进入 M3 前的上位路线、门禁和证据边界冻结文档，不是 M3 实施提示词或实施报告。

- M0、M1、M2 是已经验收的冻结依赖。
- 本文只冻结 M3 的阶段顺序、验收门禁、计划拓扑和结论边界。
- 本文不表示 M3 已经开始或完成。
- `AN9238@J21`、`AN9767@J20` 尚未通过机械、电气、供电、时序或上板验证。
- 具体 RTL、时钟频率与相位、XDC 管脚及延时数值、寄存器、测试向量和定点参数，留待正式 M3 执行提示词冻结。

当前条件是只有一块 AX7Z020，暂时没有示波器和信号发生器。该条件允许先建立独立数字证据和受限的单板功能环回证据，但不能完成绝对模拟性能认证。

## 2. 当前计划拓扑

状态：`PROPOSED / UNVERIFIED_ON_HARDWARE`

```text
AN9238 -> J21
AN9767 -> J20

FPGA dac_test_source
-> AN9767@J20
-> AN9767 模拟输出
-> 同轴线
-> AN9238 模拟输入
-> AN9238@J21
-> ADC 接口
-> CDC/FIFO
-> M2 Simple S2MM
-> DDR
-> PS/PC 分析
```

证据和边界：

- AX7Z020 原厂 AN9238 和 AN9767 例程都提供过 J21 参考映射。
- AN9238 继续计划安装于 J21；现有资料已确认原厂 13 的 J21 DATA/CLK 与模块 40 针逻辑定义对应，但尚未完成实物安装与电气验证。
- AN9767 改到 J20 是新的板级集成方案。必须依据 AX7Z020 开发板原理图、J20 完整管脚表和模块信号方向重新建立完整 XDC，不能平移或照抄原厂 J21 XDC。
- `AN9767@J20` 是由板级资料和已有 J21 XDC 推导出的工程计划，不是 AN9767 模块手册直接确认的事实。
- 在确认机械兼容、Pin 1 方向、Bank 归属、Bank VCCO、模块 5 V 供电和上电安全前，不得标记为 `CONFIRMED_ON_HARDWARE`。

## 3. 四级验收体系

| 门禁 | 含义 | 不能替代的证据 |
|---|---|---|
| `HARDWARE_READY_PASS` | 模块安装、方向、Bank、VCCO、供电、管脚和基本上电安全通过 | 不证明 RTL、CDC、接口时序或模拟性能 |
| `DIGITAL_PASS` | 黄金模型、RTL 仿真、协议、CDC、约束、综合实现和冻结基线回归通过 | 不证明模块已产生或采到正确模拟电压 |
| `LOOPBACK_PASS` | 在完整记录的声明工况下，单板 DAC→ADC→DMA→DDR 联合功能稳定、可重复 | 不拆分证明 ADC/DAC 各自绝对性能 |
| `LAB_PASS` | 使用独立仪器验证绝对幅度、频响、失真和物理接口时序裕量 | 只有独立仪器证据可以授予 |

在独立仪器验收前始终保留：

```text
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
```

`M3_LAB_PENDING` 是明确保留的证据缺口，不是失败状态；它不阻止在其他门禁满足后进入 M4，也不能被单板环回结果清除。

## 4. 状态定义

| 状态 | 证明范围 | 不证明的内容 |
|---|---|---|
| `M3_PREPOWER_CHECK_PASS` | 断电条件下完成机械、方向、错位、管脚方向、供电网络和输出冲突审计 | 不证明通电稳定或数字/模拟功能 |
| `M3_POWERON_CHECK_PASS` | 受控上电后模块供电、异常发热、板卡配置、UART 和 M0 控制面无异常 | 不证明接口时序或数据正确 |
| `M3_HARDWARE_READY_PASS` | prepower 与 power-on 门禁均满足，安装与基本电气条件允许正式板上测试 | 不证明 `DIGITAL_PASS` 或模拟性能 |
| `M3_DAC_DIGITAL_IF_PASS` | AN9767 数字输出接口的模型、RTL、约束、时序和实现证据满足当阶段门禁 | 不证明 AN9767 已产生正确模拟电压 |
| `M3_ADC_DIGITAL_IF_PASS` | AN9238 数字采样、CDC、格式转换、状态观测、约束和实现证据满足当阶段门禁 | 不证明 ADC 模拟前端增益、极性或绝对精度正确 |
| `M3_DIGITAL_PASS` | DAC/ADC 数字接口、协议、CDC、约束、实现和 M0–M2 基线回归形成独立数字证据闭环 | 不能由模拟环回替代，也不等于 `LAB_PASS` |
| `M3_RAW_PATH_SMOKE_PASS` | raw 数据链、FIFO、packetizer、DMA 与 DDR 能产生可解析的有界抓取 | 悬空/未知输入不证明 0 V=`0x800`、零点、增益、极性、位序或模拟输入有效 |
| `M3_RAW_CAPTURE_PASS` | 在已声明有效输入与工况下，raw 抓取的长度、连续性、状态和数据关系满足定义 | 不证明绝对模拟幅度、频响或失真 |
| `M3_LOOPBACK_PASS` | 两个模块与完整数字链路在声明工况下实现稳定可重复的联合环回 | 不拆分证明 ADC、DAC 各自绝对模拟性能，也不替代 `M3_DIGITAL_PASS` |
| `M3_STABILITY_PASS` | 多次启停、复位、错误恢复、多包、包长和冻结快照回归满足要求 | 只适用于报告中明确记录的工况 |
| `M3_LAB_PENDING` | 尚缺独立实验室仪器验收 | 不是失败，也不是可以隐藏的状态 |
| `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` | 绝对幅度、增益、频响、THD、SNR、SFDR、非线性和物理时序裕量未认证 | 不得由联合环回推断为已验证 |

这些状态互不替代。特别是：

- `M3_DAC_DIGITAL_IF_PASS` 不证明 AN9767 已产生正确模拟电压。
- `M3_ADC_DIGITAL_IF_PASS` 不证明 ADC 模拟前端增益和极性正确。
- `M3_RAW_PATH_SMOKE_PASS` 不证明零点、增益、位序或模拟输入有效。
- `M3_LOOPBACK_PASS` 只证明两个模块和数字链路的联合功能。
- `M3_DIGITAL_PASS` 必须由独立数字证据取得，不能由模拟环回代替。

## 5. 并行门禁关系

数字验证与硬件准备是两条并行轨道：

```text
设计、黄金模型、仿真、CDC、约束、实现、基线回归
                         |
                         v
                  M3_DIGITAL_PASS
                         \
                          +--> 正式板上 raw 抓取与模拟环回
                         /
M3_PREPOWER_CHECK_PASS
          |
          v
M3_POWERON_CHECK_PASS
          |
          v
M3_HARDWARE_READY_PASS
```

只有 `M3_DIGITAL_PASS` 与 `M3_HARDWARE_READY_PASS` 均满足后，才允许执行正式的板上 raw 抓取与模拟环回验收。硬件尚未就绪时可以完成独立数字工作；数字工作未通过时，硬件已上电也不能越过数字门禁。

## 6. M3-0～M3-5 冻结顺序

### M3-0：双模块硬件准备

计划检查：

- AN9238@J21、AN9767@J20 的机械兼容性、Pin 1 方向和是否错位一排。
- J20/J21 完整管脚审计、实际 FPGA Bank 归属、信号方向和输出对输出冲突。
- 模块 5 V 供电、FPGA Bank VCCO 和双模块同时上电能力。
- 上电后的异常发热、FPGA 配置、UART 和 M0 控制面状态。

供电证据必须分开：

```text
MODULE_5V_POWER_PASS
FPGA_BANK_VCCO_PASS
```

J20/J21 上提供给模块的固定 3.3 V 电源脚不能代替 FPGA Bank VCCO 测量。只有开发板原理图明确确认后才能写具体 Bank 名称，本路线不预猜 VCCO 编号。

### M3-1：AN9767 数字接口

第一版只建立最小 `dac_test_source`：

- `0x2000` 中点固定码。
- 极小码差两电平方波。
- 递增码。
- 小型正弦 LUT。

数字接口范围包括 J20 新 XDC、DATA/CLK/WRT、IOB 输出寄存器、ODDR 或等效时钟转发、generated clock 和 output delay。该阶段最高只能得到：

```text
M3_DAC_DIGITAL_IF_PASS
```

不得声称模拟输出已被独立验证。

### M3-2：AN9238 数字采样接口

计划范围：ADC 时钟生成和转发、输入寄存器/IOB、generated clock、input delay、采样相位候选、12-bit offset binary、signed 格式转换、异步 FIFO、full/almost_full、overflow sticky/count、水位、可选 OTR 统计，以及启动、停止和复位。

该阶段最高只能得到：

```text
M3_ADC_DIGITAL_IF_PASS
```

不得带入原厂约 66.667 MHz ADC 时钟。具体采样率和相位在 M3 实施时冻结，且不得超过 AD9238-65 已确认的 65 MSPS 额定上限。

### M3-3：ADC raw 观察出口

计划链路：

```text
AN9238
-> adc_interface
-> adc_async_fifo
-> sample_format
-> 非阻塞 debug FIFO
-> packetizer
-> M2 Simple S2MM
-> DDR
-> PS/PC 分析
```

必须先建立可靠 raw 观察出口，再评价 DAC→ADC 环回。未知、悬空或未经确认的模拟输入只允许得到：

```text
M3_RAW_PATH_SMOKE_PASS
```

悬空抓取不能证明 0 V 对应 `0x800`、数据极性、模拟增益、模拟前端正常或位序完全正确。

### M3-4：小幅 DAC→ADC 模拟环回

无示波器时按保守码差逐级推进：

```text
0x2000
0x1FF0 <-> 0x2010
0x1FC0 <-> 0x2040
0x1F00 <-> 0x2100
```

每级检查是否长期停在 `0x000/0xFFF`、OTR、ADC 峰峰值的近似单调性、平均值是否在中点附近且可重复、两电平顺序和方向、FIFO overflow、DMA 长度和 guard。随后才测试方波、递增/斜坡、小幅正弦、多档频率、多档幅度和多个初始相位。

该阶段可以获得：

```text
M3_RAW_CAPTURE_PASS
M3_LOOPBACK_PASS
```

但不能证明 DAC 绝对输出电压、ADC 绝对增益、频响平坦度、THD/SNR/SFDR、ADC/DAC 各自非线性，或 ADC/DAC 零偏没有互相抵消。

### M3-5：稳定性、恢复和冻结基线回归

计划验证多次启动/停止、软复位、FIFO 清理、无旧数据残留、DMA timeout、DMA error/reset recovery、不同包长、多包连续性、多档 ADC 相位筛选，以及 M0/M1/M2 全量回归。

正式证据必须使用新 `RUN_ID`、单一冻结源码快照，禁止拼接旧 PASS。该阶段输出：

```text
M3_STABILITY_PASS
```

MMCM 相位扫描只能形成：

```text
ADC_PHASE_SWEEP_SCREENING_PASS
```

它不能表示物理接口时序完成认证；最终 setup/hold 和物理裕量仍属于 `LAB_PASS`。

## 7. 有界抓取与“无丢样”边界

任何 M3 证据都不得写成“任意工况下连续无丢样”。`RAW_CAPTURE_PASS`、`LOOPBACK_PASS` 和 `STABILITY_PASS` 必须记录：

```text
ADC_FS_HZ
DAC_FS_HZ
ACTIVE_ADC_CH
ACTIVE_DAC_CH
SAMPLES_PER_PKT
PACKET_COUNT
CAPTURE_MODE
ADC_PHASE_SETTING
SOURCE_MODE
```

只允许在声明工况下检查：ADC 起止计数符合捕获窗口、FIFO overflow count=0、capture sample count 正确、packet sequence 连续、DMA 实际字节数正确、guard 未破坏、无旧包、无 timeout、无 DMA error。

配置版本、包序号、样本序号和源编号不是普通 DSP 样本，禁止送入 FIR、DDC、CIC 或 FFT。元数据应进入 DMA 包头、TUSER、独立状态寄存器、独立调试 sideband 或专用 sequence-debug 抓取模式。

## 8. 数据源和接口边界

M3 不一次建立完整测试平台。最小集合为：

```text
dac_test_source
source adapter
source_mux
debug_tap_mux
```

所有源必须先转换为统一内部样本格式：

```text
M1 source -> m1_source_adapter --------------------+
最小数字源 -> digital_source_adapter -------------+-> source_mux -> 后续 DSP
AN9238 -> sample_format ---------------------------+
```

统一接口至少包含：

```text
signed sample_data
sample_valid
optional channel_id
```

M1 的 32-bit AXI-Stream、数字测试源和 AN9238 的 12-bit offset-binary raw code 不能未经转换直接接入同一个 MUX。

真实 ADC 不接受 AXI 式反压，禁止把 DMA `TREADY` 经 DSP 链传回 ADC。DSP 内部可以选用固定吞吐 `data+valid`、ready/valid 弹性流水或 Xilinx AXI-Stream IP，但目标工况下平均消费能力必须满足输入速率，并以 FIFO 或明确策略隔离不可反压 ADC。

## 9. M0、M1、M2 冻结依赖

```text
M0/M1/M2 为冻结依赖。
```

除非发现能够由新独立测试证明的真实基线缺陷，否则禁止修改：

- M0 PS7 preset、控制面、复位和裸机 bring-up。
- M1 AXI-Stream 握手、包长、TLAST、配置和错误语义。
- M2 Simple S2MM、HP0、DDR slot、cache、IRQ、所有权和恢复机制。
- 现有 M0/M1/M2 验收脚本和 PASS 规则。

M3 通过新增适配层、MUX、ADC/DAC 接口和调试支路接入，不把 M3 特例侵入 M1/M2 核心模块。

## 10. M4～M7 高层方向

### M4

扩展 vector replay、完整 digital DDS、自动测试向量生成、DC Block 和 FIR。Python bit-accurate 黄金模型是第一证据；实际 ADC 输入与软件对同一批样本逐样本比较。必须处理固定延迟、启动瞬态、舍入和饱和。

### M5

加入 NCO、DDC、I/Q、CIC、抽取相位和输出 valid 速率。数字直注是第一证据，DAC→ADC 环回是系统集成证据。

### M6

加入窗函数、FFT、peak、energy 和 threshold。覆盖整 bin、非整 bin、bin 边界、双音、噪声和多个初始相位。Python 定点黄金向量是第一证据，DAC→ADC 自动扫频是第二证据。

### M7

建立正式 DAC 数据路径、straight-binary 格式转换、DAC FIFO、underflow、双缓冲、停止/重启/恢复，以及 DDS、回放和 DSP 输出源，形成正式闭环。独立仪器验收前继续保持 `M3_LAB_PENDING` 和 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`。

## 11. 进入 M4 的条件

进入 M4 必须同时具备：

```text
M3_HARDWARE_READY_PASS
M3_DIGITAL_PASS
M3_RAW_CAPTURE_PASS
M3_LOOPBACK_PASS
M3_STABILITY_PASS

M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
```

`M3_LAB_PENDING` 不阻止进入 M4，但必须公开保留。赛前应尽量借用实验室仪器完成独立预验收，不应把第一次 ADC/DAC 独立模拟验证留到正式比赛当天。
