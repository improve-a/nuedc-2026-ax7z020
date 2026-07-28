# AX7Z020 待确认问题

## 已冻结、无需重复讨论的事实

- M0、M1、M2 已完成验收并作为冻结依赖。
- ADC 模块为 AN9238/AD9238：双通道 12-bit、offset binary、FPGA 提供时钟、额定最高 65 MSPS。
- DAC 模块为 AN9767/AD9767：双通道 14-bit、straight binary、Dual Port、额定最高 125 MSPS。
- M3 正式拓扑为 `AN9767 DAC1@J20 -> 模拟同轴线 -> AN9238 AD1@J21 -> raw/DMA/DDR`。
- `STIMULUS_SOURCE=AN9767_DAC1`、`ACTIVE_ADC_INPUT=AN9238_AD1`、`DAC_CONNECTOR=J20`、`ADC_CONNECTOR=J21`。
- 用户已确认两模块安装、通道、同轴连接、供电、JTAG 和 UART；状态为 `USER_CONFIRMED`，不是测量或实验室证据。
- 当前系统不存在也不使用 AD9361。
- M3 只实现 AN9767 最小安全测试源；完整 DAC FIFO/MM2S/SG/DDR 回放/双缓冲/DUC/双通道动态路径继续后移到 M7。
- 独立仪器验收前必须保留 `M3_LAB_PENDING`、`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` 与 `PHYSICAL_IO_MARGIN_UNVERIFIED`。

M3 路线和状态定义以 `docs/M3_ROUTE_FREEZE_V1.2.md` 为唯一依据。

## M3-0 硬件和上电检查待确认

### J20/J21 与电气

- 首次下载前如何用实物丝印再次确认 J20/J21 Pin 1 方向并排除错位一排？
- 如何实测 J20 Bank 34 VCCO=3.3 V、J21 Bank 35 VCCO 与模块数字电平兼容？原理图值不能替代实物测量。
- AN9767 与 AN9238 的实物 PCB 修订是否与所读 REV1.0 手册/原理图一致？
- AN9767 DAC1 到 AN9238 AD1 的同轴线、接头、阻抗、负载和连接损耗如何记录？
- AN9767 两个增益电位器当前设置、DAC1 安全输出范围和 AN9238 AD1 实际输入余量如何测量？

### 上电与中点初始安全

- 上电后是否存在异常发热、FPGA 配置失败、UART 异常或 M0/M2 控制面回归失败？
- 如何用板级读回确认 `DAC_INIT_DONE=1`、`DAC_SAFE_MID_ACTIVE=1`，且未自动进入动态模式？
- 固定 `0x2000` 阶段的 ADC raw 是否无持续 `0x000/0xFFF`、无持续 OTR、DMA/guard 正常且重复可捕获？

## M3-1 AN9238 数字接口待确认

- `ADC_FS_HZ`、FPGA 输出时钟占空比和真实板级相位裕量如何由测量确认？当前离线实现不能授予物理时序 PASS。
- `set_input_delay -min/-max` 的板级往返偏斜假设是否覆盖当前实物和温度/电压变化？
- 实物 OTR 行为、最高可靠采样率、通道偏差和有效模拟范围如何确认？
- 单通道 AD1 路线通过后，是否以及何时需要 AD2 与双通道对齐？

## M3-2 raw 抓取待确认

- 固定中点和各档安全动态模式下，raw 包的数据排列、字节序、signed 格式、包序号和配置版本是否与离线契约一致？
- 多包连续性、FIFO 清理、无旧包、timeout、DMA ERR/reset recovery 如何绑定同一板级 RUN_ID 与冻结源码/产物哈希？
- M2 Simple S2MM 的有界抓取在真实不可背压 ADC 下是否仍保持 overflow=0、samples_dropped=0？

## M3-3 AN9767 最小激励待确认

- 实物 DATA 相对 WRT/CLK 上升沿的 setup/hold、占空比、毛刺和板级偏斜如何测量？
- 固定中点装载序列是否在配置后可靠执行，停止、force-mid、软复位和错误恢复是否都返回 `0x2000`？
- `0x1FF0 <-> 0x2010` 的首次低频 TWO_LEVEL 是否在 ADC 中产生稳定、可重复且不饱和的变化？
- 第一档稳定后，何时允许逐级执行 `0x1FC0 <-> 0x2040`、`0x1F00 <-> 0x2100`、小幅 SINE_LUT 和小范围 RAMP？
- DAC2 虽不动态使用，其中点静态驱动是否在实物上保持确定且无异常输出？
- `M3_AN9767_STIMULUS_CAPTURE_PASS` 的重复次数、允许变化和失败阈值如何由板级结果最终冻结？

## M3-4 稳定性与回归待确认

- 多次启停、软复位、FIFO 清理、无旧包、DMA timeout/error recovery、不同包长和多包连续性如何覆盖？
- 多档 ADC 相位与多档 AN9767 安全激励如何选择，如何确保每档记录完整工况？
- M0/M1/M2 全量回归如何与 M3 使用同一新板级 RUN_ID 和单一冻结源码快照，禁止拼接旧 PASS？
- MMCM 相位扫描只能形成筛选证据；最终物理时序裕量如何在独立仪器阶段确认？

## M4–M6 需求待确认

- 比赛最终 ADC 采样率、有效带宽、动态范围、允许延迟和通道数是什么？
- 是否需要连续原始数据上传；若需要，持续字节率、允许丢包率和存储端消费能力是什么？
- FIR/DDC/CIC/FFT 是否都需要，还是轻量 peak/energy/threshold 足够？
- FFT 点数、窗口、刷新率、门限和定点误差预算是什么？

## M7 正式 DAC 子系统问题区

状态：`FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`。

- 正式连续 DAC 路径是否真的需要 MM2S/SG，还是较小的 PL FIFO/双缓冲足够？
- straight-binary 转换、DAC FIFO、underflow、帧边界、双缓冲、停止/重启、恢复和缓冲所有权如何验证？
- 是否需要 DAC2 动态输出、双通道同步、DUC 或任意波形回放？
- 实际输出带宽、负载、重建滤波、幅度精度、THD/SNR/SFDR 目标是什么？

## 赛前独立仪器预验收

应尽量借用示波器、信号发生器或频谱分析仪完成：AN9767 三点码和安全波形的实际输出、AN9238 已知输入下的零点/增益/极性/饱和、DAC/ADC DATA 与 CLK/WRT 的物理时序，以及目标频段的频响和所需失真/噪声指标。

在上述独立证据完成前，`LAB_PASS` 不得授予，AN9767→AN9238 环回也不得清除绝对模拟性能和物理 I/O 裕量未验证状态。

## 已确认但仍不得复用的问题结构

- 原厂 `13_ad9238_dma_hdmi` 的约 66.667 MHz 超过 AD9238-65 额定上限；原采集 IP 还存在 reset、TVALID/TREADY、FIFO overflow、多位 CDC 和先采样后武装 DMA 问题。
- 原厂 `16_ad9767_sg_dma` 使用 J21、缺 output delay/underflow/稳健缓冲所有权，只能作为信号和架构参考，PACKAGE_PIN 不得复制到 J20。
- 商家 PLL、QSF/UCF、XDC、管脚和板卡工程配置不能带入 AX7Z020 新工程。
- M2 Simple S2MM 已验证的是有界可背压抓取，不代表任意工况下连续无丢样。
