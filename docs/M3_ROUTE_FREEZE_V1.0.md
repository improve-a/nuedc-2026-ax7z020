# AX7Z020 M3 路线冻结 V1.1

> **SUPERSEDED_BY_M3_ROUTE_FREEZE_V1.2**
>
> **DO_NOT_USE_FOR_CURRENT_IMPLEMENTATION**
>
> 本文件保留 Revision V1.0/V1.1 的历史内容和错误路线，作为审计记录；当前实施唯一依据是 `docs/M3_ROUTE_FREEZE_V1.2.md`。不得从本文件恢复 AD9361 激励路线。

Revision：`V1.1`

正式开发分支：`feat/m3-an9238-acquisition`

## 1. 文档定位与修订说明

本文是进入 M3 前的上位路线、门禁和证据边界冻结文档，不是 M3 实施提示词或实施报告。

- M0、M1、M2 是已经验收的冻结依赖；本次文档修订不改变其实现、配置、证据或结论。
- M3 尚未开始实施；本文只冻结 M3 的阶段顺序、计划拓扑、验收门禁和结论边界。
- V1.1 将 M3 受控模拟激励源由旧计划 `AN9767@J20` 改为 `AD9361 TX / DAC1`。
- 旧 `dac_test_source -> AN9767@J20 -> AN9238@J21` 路线仅作为历史说明，标记为 `DEPRECATED_OLD_ROUTE_NAME`；AN9767 数字接口与 J20 集成统一为 `OPTIONAL / DEFERRED_TO_M7`。
- 具体 RTL、时钟频率与相位、XDC 管脚及延时数值、寄存器、测试向量和定点参数，留待正式 M3 实施任务冻结。

当前暂缺示波器、信号发生器等独立仪器。该条件允许先建立独立数字证据和受控外部激励下的采集证据，但不能完成绝对模拟性能认证。

## 2. 当前计划拓扑

状态：`PROPOSED / UNVERIFIED_AS_ANALOG_REFERENCE`

```text
AD9361 TX / DAC1
-> 模拟同轴线
-> AN9238 AD1
-> adc_interface
-> adc_async_fifo
-> sample_format
-> 非阻塞 debug FIFO
-> packetizer
-> M2 Simple S2MM
-> HP0
-> DDR
-> PS/PC 分析
```

证据和边界：

- AD9361 TX 只是 M3 的受控模拟激励源；M3 不重新开发或重构 AD9361 发射链路。
- AD9361 不进入数字 `source_mux`。它先经模拟同轴线进入 AN9238 AD1，之后才成为 ADC 数字样本。
- AN9238 计划安装于 J21；安装方向、连接器、实际 FPGA Bank、Bank VCCO、模块 5 V 供电、采样时序和上板行为仍须按 M3 门禁验证。
- raw 数据观察出口必须先完成并通过，才能开启 AD9361 TX。
- AD9361 的绝对输出功率、幅度、频响和失真尚未得到独立仪器认证；AN9238 的绝对增益、频响和失真同样未认证。
- AN9767 仍是项目目标 DAC 模块，但其数字输出接口、J20 方案和正式闭环不属于 M3，状态统一为 `OPTIONAL / DEFERRED_TO_M7`。

## 3. 四级验收体系

| 门禁 | 含义 | 不能替代的证据 |
|---|---|---|
| `HARDWARE_READY_PASS` | AN9238、同轴连接、相关供电/Bank 和基本上电安全通过 | 不证明 RTL、CDC、接口时序或模拟性能 |
| `DIGITAL_PASS` | 黄金模型、RTL/协议、CDC、约束、实现和冻结基线回归通过 | 不证明模块已经采到绝对准确的模拟量 |
| `EXTERNAL_STIMULUS_CAPTURE_PASS` | AD9361 外部激励变化在 AN9238 数据中形成声明工况下稳定、可重复的响应 | 不证明 AD9361 或 AN9238 的独立绝对模拟性能 |
| `LAB_PASS` | 独立仪器验证绝对幅度、频响、失真和物理接口时序裕量 | 只有独立仪器证据可以授予 |

在独立仪器验收前始终保留：

```text
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
```

`M3_LAB_PENDING` 是明确保留的证据缺口，不是失败状态；它不阻止其他正式门禁满足后进入 M4，也不能被外部激励采集结果清除。

## 4. 状态定义

| 状态 | 证明范围 | 不证明的内容 |
|---|---|---|
| `M3_PREPOWER_CHECK_PASS` | 断电条件下完成 AN9238 安装、连接方向、供电网络、同轴连接和输出方向审计 | 不证明通电稳定或数字/模拟功能 |
| `M3_POWERON_CHECK_PASS` | 受控上电后模块供电、异常发热、板卡配置、UART 和 M0 控制面无异常 | 不证明接口时序或数据正确 |
| `M3_HARDWARE_READY_PASS` | prepower 与 power-on 门禁均满足，安装与基本电气条件允许正式板上测试 | 不证明 `M3_DIGITAL_PASS` 或模拟性能 |
| `M3_ADC_DIGITAL_IF_PASS` | AN9238 数字采样、CDC、格式转换、状态观测、约束和实现证据满足门禁 | 不证明 ADC 模拟前端增益、极性或绝对精度正确 |
| `M3_DIGITAL_PASS` | AN9238 数字接口、协议、CDC、约束、实现和 M0–M2 基线回归形成独立数字证据闭环 | 不能由外部激励采集替代，也不等于 `LAB_PASS` |
| `M3_RAW_PATH_SMOKE_PASS` | raw 数据链、FIFO、packetizer、DMA 与 DDR 能产生可解析的有界抓取 | 悬空/未知输入不证明 0 V=`0x800`、零点、增益、极性、位序或模拟输入有效 |
| `M3_RAW_CAPTURE_PASS` | 在已声明有效输入与工况下，raw 抓取的长度、连续性、状态和数据关系满足定义 | 不证明绝对模拟幅度、频响或失真 |
| `M3_EXTERNAL_STIMULUS_CAPTURE_PASS` | AD9361 激励变化在 AN9238 数据中形成可重复响应，且 DMA/包/guard/overflow 满足声明工况 | 不证明 AD9361 实际输出功率或 AN9238 绝对增益 |
| `M3_STABILITY_PASS` | 多次启停、复位、错误恢复、多包、包长、相位/激励档位和冻结快照回归满足要求 | 只适用于报告中明确记录的工况 |
| `M3_LAB_PENDING` | 尚缺独立实验室仪器验收 | 不是失败，也不是可以隐藏的状态 |
| `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` | 绝对幅度、增益、频响、THD、SNR、SFDR、非线性和物理时序裕量未认证 | 不得由外部激励采集推断为已验证 |

历史名称 `M3_LOOPBACK_PASS` 仅允许以 `DEPRECATED_OLD_ROUTE_NAME` 出现，不再作为正式主门禁，也不得用于描述 AD9361→AN9238 路线。

## 5. 并行门禁关系

数字验证与硬件准备是两条并行轨道：

```text
设计、黄金模型、仿真、CDC、约束、实现、基线回归
                         |
                         v
                  M3_DIGITAL_PASS
                         \
                          +--> raw 抓取 --> AD9361 外部激励采集
                         /
M3_PREPOWER_CHECK_PASS
          |
          v
M3_POWERON_CHECK_PASS
          |
          v
M3_HARDWARE_READY_PASS
```

只有 `M3_DIGITAL_PASS` 与 `M3_HARDWARE_READY_PASS` 均满足后，才允许执行正式板上 raw 抓取。raw 数据观察出口通过且 DMA 已武装后，才允许开启 AD9361 TX。硬件尚未就绪时可以完成独立数字工作；数字工作未通过时，硬件已上电也不能越过数字门禁。

## 6. M3-0～M3-4 冻结顺序

### M3-0：硬件和上电检查

计划检查：

- AN9238@J21 的安装方向、连接器、Pin 1 方向和是否错位一排。
- AN9238 对应 FPGA Bank、Bank VCCO、模块 5 V 供电和信号方向。
- AD9361 TX/DAC1 到 AN9238 AD1 的同轴连接、接头和信号方向。
- FPGA 配置、UART 和 M0 控制面状态。
- AD9361 TX 初始保持关闭，或保持最大可用衰减。

该阶段依次取得：

```text
M3_PREPOWER_CHECK_PASS
M3_POWERON_CHECK_PASS
M3_HARDWARE_READY_PASS
```

扩展口固定 3.3 V 电源脚不能代替 FPGA Bank VCCO 测量。只有开发板原理图明确确认后才能写具体 Bank 名称，本路线不预猜 VCCO 编号。

### M3-1：AN9238 数字采样接口

计划范围：

- ADC 时钟生成和转发、输入寄存器与 IOB。
- generated clock、input delay 和采样相位候选。
- 12-bit offset binary 与 signed 格式转换。
- 异步 FIFO、full、almost_full、overflow sticky/count 和水位。
- 可选 OTR 统计，以及启动、停止和复位。

该阶段最高取得：

```text
M3_ADC_DIGITAL_IF_PASS
```

不得沿用原厂约 66.667 MHz ADC 时钟。正式频率不得超过 AD9238-65 已确认的 65 MSPS 额定上限，具体频率和相位由实施任务冻结。

### M3-2：ADC raw → DMA → DDR

计划链路：

```text
AN9238
-> adc_interface
-> adc_async_fifo
-> sample_format
-> 非阻塞 debug FIFO
-> packetizer
-> M2 Simple S2MM
-> HP0
-> DDR
-> PS/PC 分析
```

未知、悬空或未经确认的模拟输入只允许得到：

```text
M3_RAW_PATH_SMOKE_PASS
```

只有在受控输入和明确声明工况下，才能取得：

```text
M3_RAW_CAPTURE_PASS
```

悬空抓取不能证明 0 V 对应 `0x800`、数据极性、模拟增益、模拟前端正常或位序完全正确。

### M3-3：AD9361 受控激励动态采集

计划链路：

```text
AD9361 TX / DAC1
-> 模拟同轴线
-> AN9238 AD1
-> ADC raw 路径
-> DMA
-> DDR
```

正式门禁：

```text
M3_EXTERNAL_STIMULUS_CAPTURE_PASS
```

该门禁只证明：

- AD9361 激励变化可以在 AN9238 数据中形成可重复响应。
- 声明工况下周期和数据方向合理。
- FIFO overflow 为 0，DMA 长度、packet sequence 和 guard 正确。
- 多次启停和错误恢复后的采集结果一致。
- FPGA 结果可以与软件对同一批 ADC 输入样本的计算比较。

不得把该路线称为闭环，也不得据此证明 AD9361 实际输出功率、AN9238 绝对增益、模拟频响、THD、SNR、SFDR 或器件非线性。

### M3-4：稳定性、恢复和 M0～M2 回归

计划验证：

- 多次启动/停止、软复位、FIFO 清理和无旧包残留。
- DMA timeout、DMA error/reset recovery、不同包长和多包连续性。
- 多档 ADC 相位筛选和多档 AD9361 激励。
- M0、M1、M2 全量回归。
- 新 `RUN_ID` 和单一冻结源码快照；禁止拼接旧 PASS。

该阶段输出：

```text
M3_STABILITY_PASS
```

MMCM 相位扫描只能形成 `ADC_PHASE_SWEEP_SCREENING_PASS`；它不能表示物理接口时序完成认证，最终 setup/hold 和物理裕量仍属于 `LAB_PASS`。

## 7. AD9361 激励安全规则

初始状态必须满足以下至少一项：

```text
AD9361_TX_STATE = OFF
```

或：

```text
AD9361_TX_ATTENUATION = MAXIMUM_AVAILABLE
```

正确开启顺序：

```text
AN9238 数字接口通过
-> raw 观察出口通过
-> DMA 已武装
-> FIFO 和错误状态已清除
-> 配置最低风险 AD9361 激励
-> 最后开启 TX
```

raw 路径未通过前不得开启 AD9361 TX。M3 不开发或重构 AD9361 发射链路，只使用已存在且经单独控制的 TX/DAC1 能力作为外部模拟激励。

每次测试至少记录：

```text
AD9361_TX_FREQUENCY_HZ
AD9361_TX_ATTENUATION_DB
AD9361_TX_MODE
AD9361_WAVEFORM_OR_SOURCE
ADC_FS_HZ
ADC_PHASE_SETTING
ACTIVE_ADC_CHANNELS
SAMPLES_PER_PKT
PACKET_COUNT
CAPTURE_MODE
```

无法取得的参数写为 `UNAVAILABLE`，不得猜测。

## 8. 欠采样、混叠与有界抓取边界

- AD9361 TX 频率可能高于 AN9238 采样率的一半，抓取结果可能表现为欠采样后的别名频率。
- ADC 中观察到的离散频率不一定等于 AD9361 实际发射频率。
- 每次分析必须同时记录发射频率与 ADC 采样率，并先计算预期混叠频率，再评价抓取结果。
- 不能把符合预期的别名频率直接判为接口错误；本路线不提前冻结具体发射频率。
- 任何 M3 证据都不得写成“任意工况下连续无丢样”。

只允许在声明工况下检查：ADC 起止计数符合捕获窗口、FIFO overflow count=0、capture sample count 正确、packet sequence 连续、DMA 实际字节数正确、guard 未破坏、无旧包、无 timeout、无 DMA error。

配置版本、包序号、样本序号和源编号不是普通 DSP 样本，禁止送入 FIR、DDC、CIC 或 FFT。元数据应进入 DMA 包头、TUSER、独立状态寄存器、独立调试 sideband 或专用 sequence-debug 抓取模式。

## 9. 数据源和接口边界

正式 M3 数据源结构：

```text
M1 source -> m1_source_adapter --------------------+
可选最小数字测试源 -> digital_source_adapter -----+-> source_mux -> 后续 DSP
AN9238 -> sample_format ---------------------------+
```

AD9361 不接入 `source_mux`。它只通过模拟线进入 AN9238，之后才成为 `sample_format` 的输入样本。

统一内部样本接口至少包含：

```text
signed sample_data
sample_valid
optional channel_id
```

M1 的 32-bit AXI-Stream、数字测试源和 AN9238 的 12-bit offset-binary raw code 不能未经转换直接接入同一个 MUX。切换只在停止状态或明确包边界原子进行。

真实 ADC 不接受 AXI 式反压。禁止把 DMA `TREADY` 经 DSP 链传回 ADC；非阻塞 debug FIFO/packetizer 拥塞时应中止并记录调试包，不得停住 ADC 或实时处理主路径。

## 10. M0、M1、M2 冻结依赖

```text
M0/M1/M2 为冻结依赖。
```

除非发现能够由新独立测试证明的真实基线缺陷，否则禁止修改：

- M0 PS7 preset、控制面、复位和裸机 bring-up。
- M1 AXI-Stream 握手、包长、TLAST、配置和错误语义。
- M2 Simple S2MM、HP0、DDR slot、cache、IRQ、所有权和恢复机制。
- 现有 M0/M1/M2 验收脚本和 PASS 规则。

M3 通过新增适配层、source mux、AN9238 接口和非阻塞调试支路接入，不把 M3 特例侵入 M1/M2 核心模块。

## 11. M4～M7 高层方向

### M4

扩展 vector replay、完整 digital DDS、自动测试向量生成、DC Block 和 FIR。Python bit-accurate 黄金模型是第一证据；实际 ADC 输入与软件对同一批样本逐样本比较。必须处理固定延迟、启动瞬态、舍入和饱和。

### M5

加入 NCO、DDC、I/Q、CIC、抽取相位和输出 valid 速率。数字直注是第一证据，外部激励采集只是系统集成证据。

### M6

加入窗函数、FFT、peak、energy 和 threshold。覆盖整 bin、非整 bin、bin 边界、双音、噪声和多个初始相位。Python 定点黄金向量是第一证据，外部激励扫频是第二证据。

### M7

AN9767 状态：`OPTIONAL / DEFERRED_TO_M7`。

M7 建立正式 AN9767 数据路径、straight-binary 格式转换、DAC FIFO、underflow、双缓冲、停止/重启/恢复，以及 DDS、回放和 DSP 输出源。J20 方案、Bank、完整 XDC、generated clock、output delay 和板级时序必须在 M7 重新冻结，不能把旧 M3 计划直接当作已确认拓扑。独立仪器验收前继续保持 `M3_LAB_PENDING` 和 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`。

## 12. 进入 M4 的条件

进入 M4 必须同时具备：

```text
M3_HARDWARE_READY_PASS
M3_DIGITAL_PASS
M3_RAW_CAPTURE_PASS
M3_EXTERNAL_STIMULUS_CAPTURE_PASS
M3_STABILITY_PASS

M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
```

`M3_LAB_PENDING` 不阻止进入 M4，但必须公开保留，且不能由 `M3_EXTERNAL_STIMULUS_CAPTURE_PASS` 清除。赛前应尽量借用独立仪器完成预验收，不应把第一次 ADC 或激励源独立模拟验证留到正式比赛当天。
