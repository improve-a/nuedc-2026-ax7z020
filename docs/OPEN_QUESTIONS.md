# AX7Z020 待确认问题

## 已冻结、无需重复讨论的事实

- M0、M1、M2 已完成验收并作为冻结依赖。
- ADC 模块为 AN9238/AD9238：双通道 12-bit、offset binary、FPGA 提供时钟、额定最高 65 MSPS。
- DAC 模块为 AN9767/AD9767：双通道 14-bit、straight binary、Dual Port、额定最高 125 MSPS；其完整输出路径状态为 `OPTIONAL / DEFERRED_TO_M7`。
- 本机工具链为 Vivado/SDK/XSCT 2019.1，不使用 Vitis；原厂 2017.4 工程不直接升级。
- M3 V1.1 计划拓扑为 `AD9361 TX / DAC1 -> 模拟同轴线 -> AN9238 AD1 -> raw/DMA/DDR`，状态为 `PROPOSED / UNVERIFIED_AS_ANALOG_REFERENCE`。
- AD9361 只作为 M3 受控模拟激励源，不进入数字 `source_mux`，M3 不重新开发或重构其发射链路。
- 独立仪器验收前必须保留 `M3_LAB_PENDING` 与 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`。

M3 路线和状态定义以 `docs/M3_ROUTE_FREEZE_V1.0.md` 的 Revision V1.1 为主依据。

## M3-0 硬件和上电检查待确认

### AN9238 与同轴连接

- AN9238@J21 的 Pin 1 方向、模块插接方向和是否存在错位一排风险如何确认？
- AN9238 对应 FPGA Bank、Bank VCCO、模块 5 V 供电和信号方向如何形成可审计证据？
- AD9361 的哪个物理 TX/DAC1 输出口用于激励，接头和同轴线类型是什么？
- AD9361 TX/DAC1 到 AN9238 AD1 的连接方向、阻抗、衰减和安全输入范围如何确认？
- AN9238 模块标称 -5 V～+5 V 输入范围不等于任意 AD9361 配置都安全；第一轮测试的最大允许输入如何冻结？

### 上电与 TX 初始安全

- `MODULE_5V_POWER_PASS` 与 `FPGA_BANK_VCCO_PASS` 如何分别取得证据？扩展口固定 3.3 V 电源脚不得作为 Bank VCCO 的替代证据。
- 上电后是否存在异常发热、FPGA 配置失败、UART 异常或 M0 控制面回归失败？
- 如何确认初始化期间 `AD9361_TX_STATE = OFF` 或 `AD9361_TX_ATTENUATION = MAXIMUM_AVAILABLE`？
- raw 路径通过前，如何从操作流程和可观察状态上防止误开启 AD9361 TX？

## M3-1 AN9238 数字接口待确认

- `ADC_FS_HZ`、FPGA 输出时钟结构、占空比和启动/停钟策略如何冻结？频率不得超过 65 MSPS，且不得采用原厂约 66.667 MHz。
- 同沿取前一字、移相或下降沿采样中，哪一种在 generated clock、input delay、setup/hold 和实现结果下最稳健？
- `set_input_delay -min/-max`、IOB/IDDR/IDELAY 候选和板级往返时延如何建立？
- ADC CDC FIFO 的深度、FWFT/standard-read 语义、full/almost_full、overflow sticky/count 和水位门禁如何冻结？
- OTR 是否接入；若接入，采用同步统计、包状态还是独立调试 sideband？OTR 不得混入普通 DSP 样本。
- 单/双通道、首样本对齐、通道偏斜和通道标签如何定义？

## M3-2 raw 抓取待确认

- raw 调试包的数据排列、字节序、样本 signed 格式、通道顺序、包头和元数据位置如何冻结？
- 配置版本、包序号、样本序号和源编号放入 DMA 包头、TUSER、状态寄存器还是专用 debug 模式？不得作为 FIR/DDC/CIC/FFT 的普通样本。
- 如何确保非阻塞 debug FIFO/packetizer 拥塞时不把 DMA `TREADY` 反压回真实 ADC？
- `M3_RAW_PATH_SMOKE_PASS` 与 `M3_RAW_CAPTURE_PASS` 的有效输入和声明工况如何区分？
- 多包连续性、FIFO 清理、无旧包、timeout、DMA ERR/reset recovery 如何绑定同一新 RUN_ID 与冻结源码快照？

## M3-3 AD9361 外部激励待确认

- AD9361 TX 的最低风险启动配置是什么？配置来源、模式和控制入口是否已经独立验证？
- `AD9361_TX_FREQUENCY_HZ`、`AD9361_TX_ATTENUATION_DB`、`AD9361_TX_MODE` 和 `AD9361_WAVEFORM_OR_SOURCE` 如何读取并记录？无法读取时必须写 `UNAVAILABLE`。
- 首次开启 TX 应采用什么频率、最大衰减和波形，如何避免 AN9238 饱和或输入超限？本轮不预猜具体数值。
- AD9361 TX 频率高于 `ADC_FS_HZ/2` 时，预期混叠频率如何计算并与抓取结果比对？
- 如何区分符合预期的别名频率、采样相位问题、位序错误和真实接口错误？
- 同轴线、接头、转接头和必要衰减器的型号、方向与损耗如何记录？
- `M3_EXTERNAL_STIMULUS_CAPTURE_PASS` 的声明工况、重复次数和可重复响应阈值如何冻结？不得把该路径称为闭环。

## M3-4 稳定性与回归待确认

- 多次启停、软复位、FIFO 清理、无旧包、DMA timeout/error recovery、不同包长和多包连续性如何覆盖？
- 多档 ADC 相位和多档 AD9361 激励如何选择，如何确保每档都记录完整工况？
- M0/M1/M2 全量回归如何与 M3 使用同一新 RUN_ID 和单一冻结源码快照，禁止拼接旧 PASS？
- MMCM 相位扫描只能形成 `ADC_PHASE_SWEEP_SCREENING_PASS`；最终物理时序裕量如何在独立仪器阶段确认？

## M4–M6 需求待确认

- 比赛最终 ADC 采样率、有效带宽、动态范围、允许延迟和通道数是什么？
- 是否需要连续原始数据上传；若需要，声明工况、持续字节率、允许丢包率和存储端消费能力是什么？
- FIR/DDC/CIC/FFT 是否都需要，还是轻量 peak/energy/threshold 足够？
- FFT 点数、窗口、刷新率、门限和定点误差预算是什么？

## M7 AN9767 问题区

状态：`OPTIONAL / DEFERRED_TO_M7`。

- AN9767 的 J20 DATA、CLK、WRT、实际 FPGA Bank 和完整 XDC 如何依据 AX7Z020 原理图重新冻结？原厂 J21 XDC 不能平移使用。
- AN9767 的 setup/hold、generated clock、`set_output_delay -min/-max` 和板级偏斜预算如何建立？
- 正式路径的 straight-binary 转换、DAC FIFO、underflow、双缓冲、停止/重启、恢复和缓冲所有权如何验证？
- AN9767 实物 PCB 修订、连接器方向、5 V 供电、增益、负载、实际输出范围和重建滤波如何确认？
- 双模块同时插接、J20 机械兼容和正式 DAC→ADC 闭环只在 M7 需求确认后评估，不是 M3 前置条件。

## 赛前独立仪器预验收

应尽量在赛前借用示波器、信号发生器或频谱分析仪完成一次独立预验收，至少覆盖：

- AD9361 实际输出功率、频率、幅度和失真，以及同轴连接损耗。
- ADC 已知 0 V、直流点和低频正弦下的零点、增益、极性、饱和和通道一致性。
- ADC DATA/CLK 的物理 setup/hold 裕量。
- 目标频段内频响，以及按比赛需要选择的 THD、SNR、SFDR 指标。
- M7 若启用 AN9767，再独立覆盖其 `0x0000/0x2000/0x3FFF` 输出、负载、毛刺和 DATA/CLK/WRT 时序。

在上述独立证据完成前，`LAB_PASS` 不得授予，外部激励采集也不得清除绝对模拟性能未验证状态。

## 已确认但仍不得复用的问题结构

- 原厂 `13_ad9238_dma_hdmi` 的约 66.667 MHz 超过 AD9238-65 额定上限；原采集 IP 还存在 reset、TVALID/TREADY、FIFO overflow、多位 CDC 和先采样后武装 DMA 问题。
- 原厂 `16_ad9767_sg_dma` 缺 output delay、underflow 和稳健缓冲所有权；它只作为 M7 参考。
- 商家 PLL、QSF/UCF、管脚和板卡工程配置不能带入 AX7Z020 新工程。
- M2 Simple S2MM 已验证的是有界可背压抓取，不代表任意工况下连续无丢样。
