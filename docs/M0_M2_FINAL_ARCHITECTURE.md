# AX7Z020 电赛项目 M0–M2 最终架构冻结档案

> 文档性质：本文件是进入 M3 前的总架构档案，不是开发步骤、工具运行记录或新增功能声明。
> 冻结依据：现有项目知识库，以及已经验收的 M0、M1、M2 设计、配置、验证和构建报告。
> 证据边界：本文只汇总已有结果，没有重新运行仿真、综合、实现、软件构建或上板测试。

## 状态定义

- `CONFIRMED`：由当前设计文件、接口契约、构建报告或验收证据直接支持。
- `VERIFIED_ON_BOARD`：已经在当前 AX7Z020 板上运行并通过相应阶段验收。
- `UNVERIFIED`：当前阶段未覆盖，不能由已有结果外推。

## 1. 项目定位

| 项目 | 冻结结论 | 状态 |
|---|---|---|
| 开发板 | ALINX AX7Z020 | `CONFIRMED`、`VERIFIED_ON_BOARD` |
| SoC | Zynq-7000 XC7Z020；M0/M1/M2 工程器件为 `xc7z020clg400-2` | `CONFIRMED` |
| 工具链 | Vivado 2019.1 + Xilinx SDK 2019.1；不使用 Vitis | `CONFIRMED` |
| 当前阶段 | M0、M1、M2 均已完成并通过各自验收，准备进入真实 ADC 与 DSP 阶段 | `CONFIRMED` |

当前项目的职责重点是 PL 侧实时数据处理、ADC/DAC 数字接口、CDC/FIFO、AXI-Stream、DMA 与 PS–PL 协同。M0–M2 已建立并验证控制面、内部流测试源和 PL→DDR 调试搬运链路；它们尚未证明真实 ADC、DSP 算法或 DAC 输出。

## 2. 当前完整系统架构

### 2.1 当前 M2 实际集成架构

```text
PS（Cortex-A9）

UART1 <--------------------- 裸机程序（代码、数据、堆栈位于 OCM）
                                  |
                                  | 控制、状态读取、DMA 配置
                                  v
                         M_AXI_GP0 / AXI-Lite
                                  |
                    +-------------+-------------+
                    |                           |
                    v                           v
          M2 控制寄存器                  AXI DMA S_AXI_LITE
       0x43C00000 / 64 KiB              0x40400000 / 64 KiB
                    |                           |
                    | M1 配置/命令/状态          | S2MM 地址、BTT、状态
                    v                           |

PL 数据路径（数据方向从左到右）

M1 m1_top
内部 AXIS 测试源
      |
      | 32-bit TDATA / TVALID / TREADY / TLAST
      v
m2_axis_dma_adapter
透明适配，TKEEP=4'b1111
      |
      v
AXI DMA 7.1 Simple S2MM
      |
      | M_AXI_S2MM
      v
PS S_AXI_HP0
      |
      v
DDR：A/B ping-pong slot 与 sacrificial slot

中断路径：AXI DMA s2mm_introut -> xlconcat -> PS IRQ_F2P -> GIC/ISR
时钟路径：FCLK0 50 MHz -> M1、M2 AXI-Lite、DMA Stream/MM、GP0、HP0
```

数据方向是 `PL → DMA S2MM → HP0 → DDR`。控制方向主要是 `PS → GP0 → M2/DMA`，完成和错误事件通过中断由 `PL → PS` 返回。PS 在 DMA 提交前初始化并刷新整个 DDR slot，在完成后失效缓存、检查 guard、有效数据、未使用区 poison 和状态快照。

### 2.2 M0 与当前 M2 镜像的关系

M0 已验证的独立控制链路为：

```text
PS 裸机程序 -> M_AXI_GP0 -> AXI Interconnect
             -> m0_ctrl_regs（0x43C00000 / 64 KiB）-> AXI 返回
```

M2 的实际 Block Design **没有同时实例化 M0 控制 IP**。M2 继承并保持的是 M0 已验证的 AX7Z020 PS7 preset、FCLK/reset 方法、AXI-Lite 实现原则、OCM 软件模型、UART、构建与证据方法；当前 `0x43C00000` 地址由 M2 控制寄存器使用。因此，“M0 控制面不能被破坏”是后续架构兼容要求，不表示 M0 与 M2 寄存器 IP 当前并存。

### 2.3 当前模块作用

| 模块 | 作用 | 主要方向 | 时钟 |
|---|---|---|---|
| PS 裸机程序 | 配置 M1/M2、武装 DMA、管理 DDR slot/cache、处理中断与恢复、UART 报告 | 控制下行，状态/IRQ 上行 | PS 时钟域 |
| GP0 控制互连 | PS 到 PL 的 AXI-Lite 控制通道 | PS→PL | FCLK0 50 MHz |
| M2 控制寄存器 | M1 shadow/commit/start/stop/reset、状态快照和错误状态 | PS↔M1 | FCLK0 50 MHz |
| `m1_top` | 产生 counter、fixed、impulse、PRBS31 测试包 | AXIS Master→DMA | FCLK0 50 MHz（M2 集成时） |
| `m2_axis_dma_adapter` | 透明传递 AXIS 四信号并补全 `TKEEP=1111` | M1→DMA | FCLK0 50 MHz |
| AXI DMA Simple S2MM | 将有界 AXI-Stream 包写入 DDR；提供 IOC/ERR 状态和中断 | PL Stream→HP0 | FCLK0 50 MHz |
| HP0 | DMA 到 PS DDR 的高性能 AXI Memory-Mapped 入口 | PL→DDR | FCLK0 50 MHz 接口域 |
| DDR slots | 保存接收数据、guard 与 poison；A/B 轮换，sacrificial 用于受控错误测试 | DMA 写、CPU 验证 | PS DDR 域 |

## 3. M0 总结

### 3.1 已完成

- 完整保留官方板级 PS/MIO preset，建立 XC7Z020 最小工作工程。
- 建立 `PS -> GP0 -> AXI-Lite m0_ctrl_regs` 控制面。
- 完成 `FCLK_RESET0_N`、复位反相、`proc_sys_reset` 和域内复位同步。
- 建立 M0 基础 CDC：单比特 ready 经两级同步返回 AXI 域；三个逻辑域当前同源、同频、同相。
- 完成独立 AW/W 缓存、读快照、WSTRB、W1C、SLVERR 等 AXI-Lite 行为。
- 生成并验收 bitstream、HDF、BSP 与 OCM ELF。
- 裸机程序通过 UART1 在 XC7Z020 板上完成 VERSION、STATUS、HEARTBEAT、CONTROL 和 W1C 测试。

### 3.2 状态分类

| 状态 | M0 结论 |
|---|---|
| `CONFIRMED` | PS7 配置、GP0/AXI-Lite 地址窗口、50 MHz FCLK0、复位树、ready/单比特 CDC、OCM 裸机链接、bit/HDF/ELF 均有设计和构建证据。 |
| `VERIFIED_ON_BOARD` | VERSION、STATUS、HEARTBEAT、CONTROL 全字写读及 W1C 已通过 AX7Z020 板测；最终状态为 `BOARD_TEST_PASS`。 |
| `UNVERIFIED` | DMA、DDR 数据完整性与持续访问、ADC、DAC、FIFO 数据通路和 DSP 均不属于 M0 证明范围；板上 AXI-Lite 窄写是可选未执行项。 |

M0 程序执行过 `ps7_init` 和 `ps7_post_config`，但这不等价于 M0 已验证 DDR 读写。

## 4. M1 总结

### 4.1 已实现功能

- 32-bit AXI4-Stream source，正式综合顶层为 `m1_top`。
- 四种确定性模式：递增 `counter`、`fixed`、每包首字 `impulse`、`PRBS31`。
- 可配置包长 `1..4096` words，精确生成 `TLAST`。
- 单包与连续运行；连续包可在边界无气泡输出。
- shadow / pending / active 配置和原子 `config commit`，含 32-bit 配置版本。
- `start`、`stop`、提交冲突和包边界的确定仲裁规则。
- packet sequence、总传输计数、最后完成长度等状态。
- 十类 sticky error、饱和错误计数、最后错误码和 clear-plus-new 事件优先规则。

### 4.2 AXI-Stream 契约

`m_axis_tdata`、`m_axis_tvalid`、`m_axis_tlast` 均为寄存输出。`TVALID` 不依赖 `TREADY`；只有 `TVALID && TREADY` 才推进模式状态、字索引和计数。停顿期间 payload 与 `TLAST` 保持稳定，只有真实 `TVALID && TREADY && TLAST` 才完成包、应用边界配置或执行边界停止。

### 4.3 验收结论

| 状态 | M1 结论 |
|---|---|
| `CONFIRMED` | M1-A～M1-G 全部通过；最终运行含 75/75 个 xsim case 和 1/1 次 `m1_top` OOC synthesis，并发出 `M1_ALL_PASS`。 |
| `CONFIRMED` | OOC 综合目标为 `xc7z020clg400-2`，资源为 611 LUT、559 FF、0 BRAM、0 DSP；10 ns 分析时钟下 WNS 为 +5.023 ns。 |
| `UNVERIFIED` | M1 未生成板级 bitstream，也未独立进行硬件测试；它不包含 ADC、DMA、DDR、FIFO、DSP、DAC 或 AXI-Lite 总线封装。 |

M1 是**内部协议与数据链路测试源**，不是真实 ADC 采集。它在 M2 中被集成并用于板上 DMA/DDR 验证，但这不能把 M1 的数据解释为物理采样值。

## 5. M2 总结

### 5.1 已实现功能

- AXI DMA 7.1，Simple Mode，仅启用 S2MM；SG 和 MM2S 关闭。
- 32-bit AXI-Stream，DRE 关闭，BTT width 为 23；M1 最大包为 4096 words / 16384 bytes。
- 透明 M1→DMA adapter：`TDATA/TVALID/TREADY/TLAST` 原样传递，`TKEEP=4'b1111`。
- DMA 通过 PS `S_AXI_HP0` 写 DDR；PS 通过 GP0 控制 M2 与 DMA。
- 裸机控制、D-cache flush/invalidate、IOC/ERR IRQ、超时、DMA reset、M1 source soft reset 和恢复流程。
- 三个固定大小、64-byte 对齐的 DDR slot；A/B 实现 ping-pong 所有权，sacrificial slot 隔离错误实验。
- 原子状态快照、guard、poison、逐字比较和 `FREE -> DMA_OWNED -> CPU_OWNED -> FREE` 所有权规则。

### 5.2 验收结论

独立 FINAL 运行 `m2_final_20260727_013956_248_0d3b7800` 发出：

- `M2_OFFLINE_ALL_PASS`
- `M2_BOARD_PASS`
- `M2_ALL_PASS`

已验证内容：

| 项目 | 结论 | 状态 |
|---|---|---|
| Simple S2MM DMA 与 HP0 DDR 写入 | 多包长、四种模式、polling 和 IRQ 均逐字一致 | `VERIFIED_ON_BOARD` |
| DDR 与 cache | 三 slot CPU 预检、全 slot flush/invalidate、guard 与 poison 检查通过 | `VERIFIED_ON_BOARD` |
| IOC/ERR IRQ | GIC/ISR/ack 路径通过；真实短 BTT 错误得到 IRQ `0x00005000`、DMASR `0x00000011` | `VERIFIED_ON_BOARD` |
| ping-pong | PRBS31 连续 100/100 包、25700 words，A/B 所有权转换正确 | `VERIFIED_ON_BOARD` |
| 最大包 | counter 16/16 包、65536 words 通过 | `VERIFIED_ON_BOARD` |
| recovery | stop/restart、timeout、DMA/source reset、slot 清理和后续正常传输通过 | `VERIFIED_ON_BOARD` |

当前未验证：

- 真实 ADC 连续输入和 ADC 异步 CDC。
- 不可背压输入、无间隙 DMA 或持续原始数据上传。
- FIR、DDC、CIC、FFT、检测等 DSP 算法。
- MM2S、SG DMA 和 DAC 输出。

Simple DMA 每次完成后由软件提交下一笔传输，中间存在重新武装间隔。M2 可以通过 `TREADY` 合法暂停 M1，因此 M2 的通过结果不能直接证明不可暂停 ADC 的连续无丢样采集。

## 6. 当前数据链路与未来替换点

当前已经验收的数据链路为：

```text
M1 内部测试源
        |
        v
M2 透明 AXIS Adapter
        |
        v
AXI DMA Simple S2MM
        |
        v
HP0 -> DDR
```

进入 M3 后的目标链路为：

```text
AX7Z020 FPGA -> J20 -> AN9767 DAC1 -> 模拟同轴线 -> AN9238 AD1 -> J21
                                                                  |
                                                                  v
AN9238 ADC
    |
    v
adc_interface
    |
    v
adc_async_fifo
    |
    v
sample_format
    |
    +-----------------------> 实时 DSP 主路径（M4-M6）
    |
    +-> 非阻塞调试选择/packetizer -> M2 DMA 调试通路 -> DDR
```

M1 **不会删除**。后续应在 ADC 与 M1 之间设置明确的数据源选择边界：

- M1 用于脱离外设的回归、自检、DMA 重测和 DSP 确定性输入。
- ADC 路径用于真实采样。
- 切换只在停止状态或明确包边界原子进行，不允许中途混流。
- M1 的 AXI 协议契约继续作为所有新 AXIS master 的最低合规标准。

AN9767 DAC1 是独立外部模拟激励，不进入数字 `source_mux`；M3 只实现安全中点和受限测试波形。完整 DAC FIFO、MM2S/SG、DDR 波形回放、双缓冲、DUC 和双通道动态输出继续后移到 M7。

## 7. 时钟架构

| 时钟/逻辑域 | 当前冻结事实 | 状态 | M3 入口要求 |
|---|---|---|---|
| `FCLK0` | M0 和 M2 使用 PS 输出的 50 MHz FCLK0 | `CONFIRMED`、`VERIFIED_ON_BOARD` | 保留为控制/DMA基线，除非有独立证据和完整回归支持变更 |
| AXI-Lite / GP0 时钟 | M2 控制、DMA S_AXI_LITE 和 GP0 互连使用 FCLK0 50 MHz | `CONFIRMED`、`VERIFIED_ON_BOARD` | 不引入未经处理的跨域配置或状态总线 |
| M1 时钟 | M1 接口本身定义为单一 `clk`；集成到 M2 时接 FCLK0 50 MHz | `CONFIRMED`、`VERIFIED_ON_BOARD`（经 M2） | 继续遵守 M1 单时钟 AXIS 契约 |
| DMA Stream/MM 时钟 | M2 的 S2MM Stream、Memory-Mapped、GP0、HP0 均处于同一 FCLK0 域 | `CONFIRMED`、`VERIFIED_ON_BOARD` | 若以后分频，必须加入受支持的 AXIS async FIFO 或 AXI clock converter |
| M0 `axi/proc/adc` 逻辑域 | 名称不同，但 M0 中均是同源、同频、同相的 FCLK0 50 MHz 分支 | `CONFIRMED` | 不得把 M0 的“adc 逻辑域”误认为真实 ADC 时钟域 |
| 未来 `adc_clk` | 由 FPGA 向 AN9238 提供，最终频率不得超过已确认的 65 MHz 额定上限 | `UNVERIFIED`，待 M3 确认 | 冻结频率、相位、抖动、generated clock、input delay、IOB/采样沿及本域复位 |
| 未来 `proc_clk` | DSP 处理域尚未实现和冻结 | `UNVERIFIED` | 根据 ADC 吞吐、DSP 并行度和时序预算确定；与 ADC/AXI 异钟时显式 CDC |

复位规则继续冻结为：各时钟域可异步置位，但必须在本域同步释放；跨域连续数据使用异步 FIFO，多位配置使用 shadow + request/ack 原子提交，单比特脉冲使用 toggle 或握手。

## 8. AXI 规则冻结

### 8.1 AXI-Lite 控制面

- PS 使用 `M_AXI_GP0` 访问 PL 控制寄存器。
- 当前 M2 地址：M2 control `0x43C00000 / 64 KiB`，AXI DMA control `0x40400000 / 64 KiB`。
- AW 与 W 必须允许独立到达并分别锁存；不得假设同周期握手。
- B/R backpressure 期间响应、读数据和状态快照必须稳定。
- RW 寄存器遵守 `WSTRB`；未映射、非对齐及非法写入返回 `SLVERR`。
- 命令采用一次性 W1P，sticky 状态采用 W1C；同周期硬件新事件优先于软件清除。
- 多字段运行配置必须先写 shadow，再通过 commit 原子应用；运行中直接改 shadow 不得改变当前 active 配置。
- 多字、变化中的状态必须使用原子 snapshot，不得把异步或变化中的 LO/HI 两次读取当作一致快照。

### 8.2 AXI-Stream 数据面

- `TVALID` 的产生不得依赖 `TREADY`。
- 只有时钟上升沿采样到 `TVALID && TREADY` 时，当前 beat 才完成传输。
- `TVALID=1 && TREADY=0` 时，`TDATA`、`TLAST`、`TKEEP` 及其他 sideband 必须保持稳定。
- M1 当前 `TDATA` 为 32 bit；M2 adapter 固定 `TKEEP=4'b1111`，不修改数据、包尾或握手。
- M1 的 pattern state、word index、transfer count 只在真实握手后推进。
- `TLAST` 表示当前有界 DMA 包的最后一个有效 AXIS beat；只有 `TVALID && TREADY && TLAST` 才构成真实包尾。
- 当前包长由 M1 active configuration 锁存，合法范围为 `1..4096` words；DMA BTT 必须严格等于 `packet_words * 4` bytes。
- 不得破坏 M1 已通过 75 个 xsim case 和 OOC 综合验证的协议、包边界、配置提交、停止及错误语义。

进入 M3 后，物理 ADC 不能因 DMA 拉低 `TREADY` 而被随意反压。ADC 写侧必须通过显式异步 FIFO 与实时路径隔离，并记录 `full/almost_full/overflow`、水位和样本连续性；调试支路拥塞时不得停住实时 DSP 主路径。

## 9. M3–M7 入口约束

### 9.1 M3 V1.2 正式拓扑与证据边界

状态：`CANONICAL`。用户确认的物理安装和连接标记为 `USER_CONFIRMED`，不等于测量或实验室证据。

```text
AX7Z020 FPGA
-> J20 -> AN9767 DAC1
-> 模拟同轴线
-> AN9238 AD1 -> J21
-> adc_interface
-> adc_async_fifo
-> sample_format
-> 非阻塞 debug FIFO / packetizer
-> M2 Simple S2MM
-> HP0
-> DDR
```

- AN9767 仅作为独立受控模拟激励，不进入数字 `source_mux`；复位默认固定并实际装载 `0x2000`，固定中点捕获通过后才从 PRESET_1 开始动态测试。
- 用户已确认 AN9767@J20/DAC1、AN9238@J21/AD1、同轴连接、供电、JTAG 和 UART；真实 VCCO、物理 I/O 裕量和模拟行为仍未测量。
- 外部环回只用于声明工况下的联合响应验证，不是 AN9767 或 AN9238 的绝对模拟性能认证。
- M3 实现最小 J20 安全激励；完整 DAC 连续输出子系统统一为 `FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`。
- M3 上位路线、状态定义和 M3-0～M3-4 顺序以 `docs/M3_ROUTE_FREEZE_V1.2.md` 为唯一依据。

### 9.2 四级门禁

| 门禁 | 入口意义 |
|---|---|
| `HARDWARE_READY_PASS` | AN9767@J20、AN9238@J21、同轴连接、相关供电/Bank 和基本上电安全通过 |
| `DIGITAL_PASS` | AN9238 与 AN9767 最小接口的 RTL/协议、CDC、约束、实现和 M0–M2 回归形成独立数字证据 |
| `AN9767_STIMULUS_CAPTURE_PASS` | AN9767 安全码变化在 AN9238 数据中形成声明工况下稳定可重复的响应 |
| `LAB_PASS` | 独立仪器完成绝对幅度、频响、失真和物理时序裕量认证 |

数字验证与硬件准备是并行轨道。只有 `M3_DIGITAL_PASS` 与 `M3_HARDWARE_READY_PASS` 都满足后，才能进行正式板上 raw 抓取；首次只允许确定性中点初始化。进入 M4 还必须取得 `M3_RAW_CAPTURE_PASS`、`M3_AN9767_STIMULUS_CAPTURE_PASS` 和 `M3_STABILITY_PASS`。`M3_LAB_PENDING` 不阻止进入 M4，但在独立仪器验收前必须同时保留 `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` 和 `PHYSICAL_IO_MARGIN_UNVERIFIED`。

### 9.3 阶段入口

| 阶段 | 目标 | 进入时必须保持的基线 |
|---|---|---|
| M3 | 按 M3-0～M3-4 完成 AN9238 采集、raw 出口、AN9767 最小安全激励与稳定性回归 | M0 控制语义、M1 source 回归入口、M2 先武装 S2MM/再启动采集；AN9767 复位固定中点，动态测试从 PRESET_1 逐级允许 |
| M4 | 以数字黄金模型优先加入 vector replay、完整 DDS、DC Block 与 FIR | 真实/内部源可切换；主路径满吞吐；调试分支不反压主路径；固定延迟/舍入/饱和明确 |
| M5 | 以数字直注为第一证据加入 DDC、NCO、I/Q、CIC 和降采样 | 固定点格式、速率变化、抽取相位、I/Q 顺序和输出 valid 可追踪；外部激励采集只是集成证据 |
| M6 | 以 Python 定点黄金向量为第一证据加入窗、FFT、峰值、能量和门限 | 帧长与 `TLAST` 一致；覆盖 bin 边界/双音/噪声/初相；外部激励扫频是第二证据 |
| M7 | `FULL_DAC_SUBSYSTEM_DEFERRED_TO_M7`：建立正式连续 AN9767 数据路径 | 不改变 M0–M6 主链接口；完成 FIFO、underflow、双缓冲、停止/重启、恢复、MM2S/DDR 回放、DSP 输出源和按需双通道；LAB 仍可 pending |

### 9.4 不得破坏的三条冻结基线

1. **M0 控制面**：PS7 preset、GP0 AXI-Lite基本行为、复位策略、OCM/UART bring-up 和错误可观测性。
2. **M1 AXIS 契约**：握手、停顿稳定性、包长、`TLAST`、配置提交、start/stop 和错误状态语义。M1 作为内部确定性源长期保留。
3. **M2 DMA 链路**：Simple S2MM、HP0、先武装 DMA 后启动源、BTT/包长一致、cache维护、slot所有权、IRQ/超时/错误恢复和 guard 检查。

若后续修改上述任一契约，必须将其视为基线变更并进行对应层级回归；不能以 M3–M7 新功能通过替代原有门禁。

M3 应通过新增适配层、source mux、AN9238 接口和非阻塞调试支路接入，禁止把 M3 特例侵入 M1/M2 核心模块或改写其验收规则。AN9767 是独立外设输出，不接入数字 `source_mux`。

## 10. 风险列表

| 风险 | 当前状态 | 对后续的约束/门禁 |
|---|---|---|
| ADC CDC | `UNVERIFIED` | AN9238 的不可背压连续采样必须经异步 FIFO 进入处理域；禁止逐位同步数据总线。M3 必须验证复位、满/空、水位、overflow 和样本连续性。 |
| ADC IO 时序 | `UNVERIFIED` | 必须结合 AD9238 `tPD`、FPGA 转发时钟和板级往返延迟决定采样沿/相位；商家或原厂 `posedge` 不能代替静态时序与实测。 |
| Bank 电压和 I/O 电平 | `UNVERIFIED_ON_HARDWARE` | 资料显示 AN9238/AN9767 数字侧为 3.3 V，但接入前仍须核对连接器方向、Bank、跳帽并实测 VCCO；不得凭 XDC 猜测。 |
| ADC `input delay` | `UNVERIFIED` | M3 必须建立 generated clock 和 `set_input_delay -min/-max`，并核查 setup/hold、偏斜和 IOB 策略。 |
| DAC `output delay` | `UNVERIFIED_ON_HARDWARE` | M3 最小接口和 M7 正式路径都必须按 AD9767 CLK/WRT/DATA 时序建立 `set_output_delay -min/-max`，优先让 DATA 在有效上升沿之外更新；物理 hold 裕量须实测。 |
| ADC 编码和量程 | 资料为 `CONFIRMED`，实物为 `UNVERIFIED` | AN9238 按 12-bit offset binary，`0x800` 为理想零点；实际零偏、增益、通道差和饱和点必须在 M3 校准。 |
| DSP 定点设计 | `UNVERIFIED` | 每级必须冻结 signedness、Q 格式、系数、位宽增长、舍入、饱和/截断、流水延迟和 bit-accurate 参考向量。 |
| DMA 实时性 | 有界可背压链路已 `VERIFIED_ON_BOARD`；连续 ADC 为 `UNVERIFIED` | Simple DMA 软件重装存在间隙；FIFO 只能吸收有限抖动。若平均输入率超过消费率，必须在 PL 抽取/降速、增加明确缓存策略或记录丢包，不能靠加深 FIFO 掩盖。 |
| 调试通路反压 | `UNVERIFIED` | raw/DSP 调试支路必须与实时主路径解耦；调试拥塞时中止并记录调试包，不得回压 ADC 或实时判决链。 |
| 双通道同步 | `UNVERIFIED` | 是否启用双通道、首样本对齐、通道偏斜和吞吐预算必须在 M3 需求与实测后冻结。 |
| DAC 连续输出 | `UNVERIFIED` | M7 前需解决 FIFO underflow、双缓冲、帧边界、更新相位、模拟增益/负载和恢复；原厂 SG 演示不能直接作为闭环基线。 |
| AN9767 最小激励安全 | `CANONICAL / UNVERIFIED_ON_HARDWARE` | 复位和异常固定 `0x2000`；动态码只允许 `0x1F00..0x2100`，首次从 PRESET_1 开始；任何非法配置拒绝并 force-mid。 |
| 波形频率与采样解释 | `UNVERIFIED_ON_HARDWARE` | 必须记录 `DAC_UPDATE_HZ`、模式参数、期望波形频率和 `ADC_FS_HZ`；不得把配置错误、混叠或模拟带宽限制误判为数字接口故障。 |
| AN9767 J20 集成 | `CONFIRMED_SCHEMATIC / PHYSICAL_IO_MARGIN_UNVERIFIED` | J20 DATA/CLK/WRT、Bank 34、VCCIO_34=3.3 V 原理图和 LVCMOS33 已冻结；原厂 J21 XDC 不得平移，实物 VCCO 和物理时序仍须测量。 |
| 外部激励证据混淆 | `UNVERIFIED` | `M3_AN9767_STIMULUS_CAPTURE_PASS` 只证明声明工况下的可重复联合响应；不能清除 `M3_LAB_PENDING`，也不能证明绝对幅度、频响、失真或器件独立非线性。 |
| 元数据污染 DSP 样本 | `UNVERIFIED` | 配置版本、包/样本序号和源编号只能进入包头、TUSER、状态寄存器或调试 sideband，不得作为普通样本送入 FIR/DDC/CIC/FFT。 |

## 冻结结论

进入 M3 前，项目已经拥有三层可重复使用的已验收基线：

1. M0：AX7Z020/PS7、50 MHz FCLK0、复位、GP0 AXI-Lite、OCM 裸机与 UART 板级控制面。
2. M1：遵循完整握手与包边界契约的 32-bit AXI-Stream 内部测试源。
3. M2：M1→Simple S2MM→HP0→DDR 的有界、可背压、具备 cache/IRQ/所有权/恢复机制的数据抓取链路。

M3 的正确入口不是重新建立 DMA，而是保留 M1 作为内部确定性源，在并列位置接入 AN9238@J21 的真实采样接口和异步 FIFO，再把 raw 调试包送入已经验收的 M2 DMA 链路；AN9767 DAC1@J20 作为独立最小安全模拟激励，不进入数字 source mux。完整连续 AN9767 数据路径推迟到 M7。任何真实 ADC 连续性、DSP 算法、DAC 输出或绝对模拟性能结论，都必须由 M3–M7 及独立仪器门禁分别验证，不能从 M0–M2 的通过结果推导。
