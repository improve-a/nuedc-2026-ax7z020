# M3 路线冻结 V1.2

```text
Revision = V1.2
Status = CANONICAL
Supersedes = M3_ROUTE_FREEZE_V1.0.md internal revision V1.1
Correction reason = AD9361/AN9767 hardware identity error
STIMULUS_SOURCE = AN9767_DAC1
ACTIVE_ADC_INPUT = AN9238_AD1
DAC_CONNECTOR = J20
ADC_CONNECTOR = J21
```

## 1. 纠正声明

Revision V1.1 错把不存在于当前系统的 AD9361 写成 M3 外部激励源，并把实际安装在 J20 的 AN9767 推迟到 M7。V1.2 以普通后续修订纠正该硬件身份错误，不删除、不改写旧审计历史。

当前 M3 不存在也不使用 AD9361。`AD9361_TX1`、`AD9361 TX / DAC1` 和由此衍生的启动、衰减、混叠及 PASS 语义均不是当前实施依据。

## 2. 用户确认的实物状态

以下事实的可信度为 `USER_CONFIRMED`，不升级为 `MEASURED`、`TOOL_VERIFIED` 或 `LAB_VERIFIED`：

- AN9767 已安装在 J20，使用 DAC1。
- AN9238 已安装在 J21，使用 AD1。
- AN9767 DAC1 已通过模拟同轴线连接 AN9238 AD1。
- 两个模块当前供电正常。
- JTAG 和 UART 可用。
- 当前系统不存在也不使用 AD9361。

AN9767 是否亮灯不构成任何门禁；现有资料没有定义“上电必须亮灯”的有效判据。

## 3. 唯一正式拓扑

```text
AX7Z020 FPGA
-> J20
-> AN9767 DAC1
-> 模拟同轴线
-> AN9238 AD1
-> J21
-> AX7Z020 FPGA
-> adc_input_capture
-> adc_async_fifo
-> sample_format
-> adc_debug_packetizer
-> m3_dma_source_mux
-> M2 AXI DMA Simple S2MM
-> HP0
-> DDR
```

AN9767 是独立模拟激励外设，不进入 `m3_dma_source_mux`、M1 AXI 源、M2 S2MM 输入或 ADC 内部测试源选择器。ADC 采集控制与 DAC 输出控制彼此独立，source mux 的选择不得影响 DAC 输出。

## 4. M3 与 M7 边界

M3 只增加安全、可观测、可停止的 AN9767 DAC1 最小测试源：

- `FIXED_MID`，固定 `14'h2000`；
- 三档受限 `TWO_LEVEL`；
- 安全窗口内的 `RAMP`；
- 以 `14'h2000` 为中心的小幅 `SINE_LUT`；
- 确定性中点初始化、控制 CDC、状态/错误寄存器、J20 XDC 和离线验证。

M3 不实现 MM2S DMA、SG DMA、DDR 波形回放、DAC 异步 FIFO、双缓冲、完整 underflow 子系统、DUC、双通道动态 DAC 或通用任意波形播放器。

M7 仍负责正式 DAC 数据通路、连续波形播放器、FIFO/underflow、双缓冲、停止/重启恢复、DSP 输出源和按需求扩展的双通道输出。M3 的最小测试源不是 M7 正式 DAC 子系统。

## 5. 数字编码和安全窗口

```text
DAC_FORMAT   = 14-bit straight binary
DAC_SAFE_MIN = 14'h1F00
DAC_MID      = 14'h2000
DAC_SAFE_MAX = 14'h2100
RESET_MODE   = FIXED_MID
```

任何超出安全窗口的动态配置或非法模式都必须拒绝 commit、保持 `14'h2000` 并置位 `DAC_CONFIG_ERROR`，不得截断后继续输出。

三档 TWO_LEVEL 固定为：

```text
PRESET_1 = 14'h1FF0 <-> 14'h2010
PRESET_2 = 14'h1FC0 <-> 14'h2040
PRESET_3 = 14'h1F00 <-> 14'h2100
```

复位后不自动进入动态模式；首次板级动态测试只能从 PRESET_1 开始。

## 6. J20 与电气基线

板级资料确认：

- J20 Pin 1 为 GND，Pin 2 为 +5 V，Pin 37/38 为 GND，Pin 39/40 为 +3.3 V。
- J20 数字网络 `IO1_*` 接 Zynq PL Bank 34。
- 原理图以 R68（0 Ω）把 `VCC3V3` 接到 `VCCIO_34`，当前资料基线为 3.3 V。
- AN9767 数字电源为 3.3 V，J20 数字信号使用 `LVCMOS33`。
- AN9767 DAC1 接 J20 Pin 3–18；DAC2 数字输入接 Pin 19–34，虽然 M3 不让 DAC2 动态输出，仍必须由 FPGA 驱动安全中点静态状态，不能留下浮空或未知值。

证据：`AX7Z020开发板用户手册.pdf`，PDF 第 45–48 页；`hardware/01_原理图/ax7z010_ax7z020原理图.pdf`，PDF 第 2、13、14 页；`AN9767用户手册REV1.0.pdf`，PDF 第 8–9 页；AN9767 原理图 PDF 第 1 页。逐信号 PACKAGE_PIN 表以 M3 `M3_J20_AN9767_PIN_AUDIT.md` 为准。

真实实物 VCCO、板级偏斜、连接方向和模拟行为仍须板级复核，持续保留 `PHYSICAL_IO_MARGIN_UNVERIFIED`。

## 7. DAC 时序和初始化基线

AD9767 Dual Port 模式在 WRT 上升沿装载输入锁存器、CLK 上升沿装载 DAC 锁存器。DATA 必须在有效上升沿前满足至少 2 ns setup、后满足至少 1.5 ns hold；当 CLK 晚于 WRT 时二者间隔至少 2 ns，最高更新率 125 MSPS。

M3 优先采用：DATA 在下降沿经 IOB 输出寄存器更新，CLK/WRT 由 ODDR 或等效 IOB 结构连续转发且上升沿关系明确。XDC 必须建立 generated clock、基于 datasheet 与板级偏斜假设计算的 `set_output_delay -max/-min`，禁止复制其他板卡数值或用宽泛 false path 掩盖接口时序。

确定性初始化顺序：

```text
FPGA 配置完成
-> DAC 时钟稳定
-> DATA 固定 14'h2000
-> 满足 setup
-> 产生足够的 WRT/CLK 装载沿
-> DAC_INIT_DONE = 1
-> DAC_SAFE_MID_ACTIVE = 1
```

在 `DAC_INIT_DONE` 前禁止启动动态波形。软复位、停止、错误和异常恢复都必须返回并保持 `14'h2000`。

## 8. 控制与 CDC 契约

继续使用 M3 AXI-Lite 地址 `0x43C10000 / 64 KiB`。M2 控制地址 `0x43C00000`、AXI DMA 地址 `0x40400000` 以及 Simple S2MM、32-bit stream、DRE/SG/MM2S 关闭、HP0 等冻结设置均不得改变。

DAC 多位配置采用：

```text
AXI shadow
-> COMMAND_DAC_COMMIT
-> DAC-domain request/ack
-> DAC-domain atomic latch
```

运行中 commit、重复 start 和非法配置必须拒绝并记录错误；`COMMAND_DAC_FORCE_MID` 优先于 start、commit 和普通 stop。DAC 状态进入现有原子 snapshot，不得破坏 ADC snapshot 语义。

## 9. M3 顺序与门禁

1. M3-0：J20/J21、电气、参考资料、时序和工程契约审计。
2. M3-1：保留并回归 AN9238 数字采集路径。
3. M3-2：保留并回归 raw/packetizer/M2 Simple S2MM 路径。
4. M3-3：实现并离线验证 AN9767 DAC1 最小安全激励接口。
5. M3-4：经用户明确允许后，按固定中点、PRESET_1、PRESET_2、PRESET_3、小幅正弦、小范围斜坡的顺序做有界环回和稳定性回归。

离线阶段可授予：

```text
M3_TOPOLOGY_CORRECTION_PASS
M3_AN9767_DIGITAL_IF_PASS
M3_CORRECTED_OFFLINE_DIGITAL_PASS
M3_AUTOMATABLE_WORK_COMPLETE
```

离线阶段不得授予：

```text
M3_AN9767_STIMULUS_CAPTURE_PASS
M3_RAW_CAPTURE_PASS
M3_BOARD_DIGITAL_PATH_PASS
M3_DIGITAL_PASS
M3_STABILITY_PASS
M3_ENTER_M4_PASS
```

进入 M4 必须同时具备：

```text
M3_HARDWARE_READY_PASS
M3_DIGITAL_PASS
M3_RAW_CAPTURE_PASS
M3_AN9767_STIMULUS_CAPTURE_PASS
M3_STABILITY_PASS
```

`M3_LAB_PENDING` 不阻止满足其他条件后进入 M4，但必须与 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` 和 `PHYSICAL_IO_MARGIN_UNVERIFIED` 一起公开保留；任何数字实现或环回结果都不能清除它们。

## 10. 首次硬件动作门禁

在用户明确回复以下唯一允许语句前，不得下载新 bitstream、运行新 ELF、驱动 J20 时钟、启动 DAC 动态模式或进行正式板级采集：

```text
ALLOW_M3_AN9767_FIXED_MID_0X2000
```

首次允许只覆盖确定性中点初始化和短包 raw 抓取，不自动授权动态模式。固定中点阶段不假设 DAC `0x2000` 必须被 ADC 精确采成 `0x800`，只检查链路可运行、无持续 `0x000/0xFFF`、无持续 OTR、无丢样、DMA/guard 正常且捕获可重复。

## 11. 证据边界

`M3_AN9767_STIMULUS_CAPTURE_PASS` 仅证明 AN9767 DAC1@J20 的安全码变化能经同轴线在 AN9238 AD1@J21 数据中形成稳定、可重复且方向合理的变化，同时 overflow、samples_dropped、DMA 长度和 guard 正常。

它不证明 AN9767 绝对输出电压、AN9238 绝对输入增益、绝对幅度精度、频响、THD、SNR、SFDR、模块非线性、模拟噪声性能或最终物理 setup/hold 裕量。
