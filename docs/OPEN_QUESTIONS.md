# AX7Z020 待确认问题

## 已冻结、无需重复讨论的事实

- M0、M1、M2 已完成验收并作为冻结依赖。
- ADC 模块为 AN9238/AD9238：双通道 12-bit、offset binary、FPGA 提供时钟、额定最高 65 MSPS。
- DAC 模块为 AN9767/AD9767：双通道 14-bit、straight binary、Dual Port、额定最高 125 MSPS。
- 本机工具链为 Vivado/SDK/XSCT 2019.1，不使用 Vitis；原厂 2017.4 工程不直接升级。
- M3 V1.0 计划拓扑为 `AN9238@J21`、`AN9767@J20`，模拟输出经同轴线回到 ADC 输入；该拓扑仍是 `PROPOSED / UNVERIFIED_ON_HARDWARE`。
- 当前没有示波器和信号发生器不阻止 M3 独立数字门禁和单板功能环回基建，但独立仪器验收前必须保留 `M3_LAB_PENDING` 与 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`。

M3 路线和状态定义以 `docs/M3_ROUTE_FREEZE_V1.0.md` 为主依据。

## M3-0 硬件准备待确认

### J20/J21 与机械安装

- J20 的实际 FPGA 管脚、信号方向和 Bank 归属是什么？
- J20/J21 的 Pin 1 方向、模块插接方向和是否存在错位一排风险如何确认？
- AN9238@J21、AN9767@J20 是否在机械尺寸、连接器高度和同轴线布置上兼容？
- 两个扩展口是否存在输出对输出、供电短接或保留脚冲突？

### 供电与上电安全

- J20、J21 对应 FPGA Bank 的真实 VCCO 测量位置在哪里？
- 两个模块的 5 V 供电路径、总电流能力和双模块同时上电稳定性是否满足要求？
- `MODULE_5V_POWER_PASS` 与 `FPGA_BANK_VCCO_PASS` 如何分别取得证据？
- 扩展口固定 3.3 V 电源脚不得作为 Bank VCCO 的替代证据。
- 双模块上电后是否存在异常发热、FPGA 配置失败、UART异常或 M0 控制面回归失败？

## M3-1 AN9767 数字接口待确认

- J20 DATA、CLK、WRT 的完整新 XDC 如何由 AX7Z020 原理图和 J20 管脚表建立？原厂 J21 XDC 不能平移使用。
- 最小 `dac_test_source` 的实际更新率、CLK/WRT 关系和启动/停止行为如何冻结？
- IOB 输出寄存器、ODDR 或等效时钟转发结构如何选择？
- generated clock、`set_output_delay -min/-max` 和板级偏斜预算如何建立？
- 无示波器条件下，第一轮安全码差是否从 `0x1FF0 <-> 0x2010` 开始，何时允许逐级增大？
- `0x2000` 中点、递增码和小型正弦的数字证据如何与模拟证据分离？

## M3-2 AN9238 数字接口待确认

- `ADC_FS_HZ`、FPGA 输出时钟结构、占空比和启动/停钟策略如何冻结？频率不得超过 65 MSPS，且不得采用原厂约 66.667 MHz。
- 同沿取前一字、移相或下降沿采样中，哪一种在 generated clock、input delay、setup/hold 和实现结果下最稳健？
- `set_input_delay -min/-max`、IOB/IDDR/IDELAY 候选和板级往返时延如何建立？
- ADC CDC FIFO 的深度、FWFT/standard-read 语义、full/almost_full、overflow sticky/count 和水位门禁如何冻结？
- OTR 是否接入；若接入，采用同步统计、包状态还是独立调试 sideband？OTR 不得混入普通 DSP 样本。
- 单/双通道、首样本对齐、通道偏斜和通道标签如何定义？

## M3-3～M3-5 抓取、环回和稳定性待确认

- raw 调试包的数据排列、字节序、样本 signed 格式、通道顺序、包头和元数据位置如何冻结？
- 配置版本、包序号、样本序号和源编号放入 DMA 包头、TUSER、状态寄存器还是专用 debug 模式？不得作为 FIR/DDC/CIC/FFT 的普通样本。
- 如何确保非阻塞 debug FIFO/packetizer 拥塞时不把 DMA `TREADY` 反压回真实 ADC？
- 每项 `RAW_CAPTURE_PASS/LOOPBACK_PASS/STABILITY_PASS` 的声明工况如何记录：`ADC_FS_HZ`、`DAC_FS_HZ`、活动通道、包长、包数、捕获模式、ADC 相位和源模式？
- 实际安全 DAC 码差上限如何在无独立仪器时保守筛选？饱和码、OTR、峰峰值单调性和均值只能提供联合功能证据。
- 多包连续性、FIFO 清理、无旧包、timeout、DMA ERR/reset recovery 和 M0/M1/M2 全量回归如何绑定同一新 RUN_ID 与冻结源码快照？
- MMCM 相位扫描只能形成 `ADC_PHASE_SWEEP_SCREENING_PASS`；最终物理时序裕量如何在独立仪器阶段确认？

## M4–M7 需求待确认

- 比赛最终 ADC/DAC 采样或更新率、有效带宽、动态范围、允许延迟和通道数是什么？
- 是否需要连续原始数据上传；若需要，声明工况、持续字节率、允许丢包率和存储端消费能力是什么？
- FIR/DDC/CIC/FFT 是否都需要，还是轻量 peak/energy/threshold 足够？
- FFT 点数、窗口、刷新率、门限和定点误差预算是什么？
- 正式 DAC 路径何时需要 FIFO、双缓冲、underflow、DDS/回放/DSP输出和闭环？

## 赛前独立仪器预验收

应尽量在赛前借用示波器、信号发生器或频谱分析仪完成一次独立预验收，至少覆盖：

- DAC `0x0000/0x2000/0x3FFF` 和安全小信号码值的实际电压、负载与毛刺。
- ADC 已知 0 V、直流点和低频正弦下的零点、增益、极性、饱和和通道一致性。
- DATA/CLK/WRT 与 ADC DATA/CLK 的物理 setup/hold 裕量。
- 目标频段内频响，以及按比赛需要选择的 THD、SNR、SFDR 指标。

在上述独立证据完成前，`LAB_PASS` 不得授予，单板环回也不得清除绝对模拟性能未验证状态。

## 已确认但仍不得复用的问题结构

- 原厂 `13_ad9238_dma_hdmi` 的约 66.667 MHz 超过 AD9238-65 额定上限；原采集 IP 还存在 reset、TVALID/TREADY、FIFO overflow、多位 CDC 和先采样后武装 DMA 问题。
- 原厂 `16_ad9767_sg_dma` 缺 output delay、underflow 和稳健缓冲所有权；原厂管脚为 J21，不是当前计划 J20。
- 商家 PLL、QSF/UCF、管脚和板卡工程配置不能带入 AX7Z020 新工程。
- M2 Simple S2MM 已验证的是有界可背压抓取，不代表任意工况下连续无丢样。
