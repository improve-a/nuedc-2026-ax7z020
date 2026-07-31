# M4 Stream and Configuration Contract V1

## 流事件与样本身份

各级只使用本级握手：

```text
m4_in_fire  = m4_in_valid  && m4_in_ready
dc_in_fire  = dc_in_valid  && dc_in_ready
fir_in_fire = fir_in_valid && fir_in_ready
m4_out_fire = m4_out_valid && m4_out_ready
```

`sample_index[63:0]`、`source_id[1:0]`、`m3_config_version[31:0]` 在 M4 输入 fire 时锁存并原样传递。M4 只维护独立的 `m4_config_version[31:0]`，成功接受改变算法行为的 commit 后 modulo-2^32 加一。

所有输出 sideband 与 data 经完全相同的 buffer 和握手；`valid && !ready` 时必须稳定。内部已有样本可在无新输入时排空。

## Backpressure 架构

Vivado 2019.1 FIR Compiler 7.2 revision 12 实测结果：

```text
architecture = SCHEME_A_NATIVE_AXIS_TREADY_STALLABLE_FIR_COMPILER
input TREADY = present
output TREADY = present
unified ACLKEN = absent/not needed
FIR input width = 17
FIR full-precision output width = 35
FIR pipeline latency = 41 cycles
FIR internal in-flight capacity before input ready deasserts = 70 samples
verified continuous output stall = 8 cycles
```

仿真在 output `TREADY=0` 时填满 IP，确认第 70 个 accepted sample 后输入 `TREADY` 拉低；保持 stall 期间输出稳定，恢复后 256 个非平凡样本逐项卷积一致、无丢失、重复或乱序。因此冻结：

```text
ELASTIC_BUFFER_DEPTH = 0 (不需要外置 FIR elastic FIFO)
READY_DEASSERT_THRESHOLD = 0 (由 IP native TREADY 管理)
SKID_MARGIN = 0
MAX_VERIFIED_STALL_CYCLES = 8
```

该协议能力不改变物理平台分类：`UPSTREAM_PAUSABLE=false`。正式实时门禁检查：

```text
input_overflow_count = 0
input_drop_count = 0
realtime_violation_sticky = 0
```

所有 steady-state 模式必须保持 1 sample/clock；不得以 FIR TREADY 反压物理 ADC 作为正常运行方式。

## 延迟

```text
format_adapter latency = 1
dc_stage latency = 1
FIR pipeline latency = 41
post_scale_quantizer latency = 1
M4_NOMINAL_LATENCY_CYCLES = 44
FIR_GROUP_DELAY_SAMPLES = 31
```

RAW、DC_ONLY、FIR_ONLY、DC_FIR 通过 41-cycle FIR bypass compensation 获得相同无 stall 名义延迟。群延迟、IP pipeline latency 和 M4 nominal latency 不得混用。

## 配置、清除和优先级

同周期优先级：

```text
reset
> accepted algorithm_state_clear / accepted commit
> stage fire
> hold
```

- `m4_idle = input_stream_stopped && no_internal_inflight_samples && !m4_out_valid`。
- enable 变化和显式 algorithm clear 仅在 idle 接受；busy 时拒绝且 active 配置不变。
- 成功 enable 变化自动清 DC/FIR history、warmup 和所有算法流水 valid。
- `status_clear` 仅清 sticky、事件/周期/最大值计数，不改变算法状态。
- sticky 状态在 clear 同周期发生新事件时，新事件优先保留。
- 所有 32 位计数器饱和到全 1，不回卷；多字状态通过 snapshot generation 一致性读取。

## Debug/DMA 所有权

```text
CONCURRENT_CAPTURE_SUPPORTED = false
DMA_CHANNEL_OWNERSHIP = one of M1 or M4 debug owns AXI_DMA_0_S2MM
DEBUG_CAPTURE_OWNERSHIP = M3 packet-safe mux exclusive owner
DEBUG_BUFFER_DEPTH_SAMPLES = 8192
```

debug source/owner 只在 M3 capture、M4 pipeline 和 DMA 均 idle 时切换。主路径在每个 accepted sample 产生调试副本；debug buffer 无空间时只丢弃副本并对该样本计一次 `debug_drop`，主路径继续。

## 地址与寄存器计划

- M4 AXI-Lite segment：`0x43C20000 / 64 KiB`。
- M4 debug register subwindow：`0x43C28000`，属于上述 segment。
- 现有 DMA/M2/M3 窗口保持 `0x40400000`、`0x43C00000`、`0x43C10000`。

详细 offset 由 `m4_stream_plan_v1.json` 冻结并进入生成的 build profile。`validate_address_map.py` 已证明不与 M3 reserved ranges 重叠。M4-F 必须比较硬件地址、HDF 和软件宏完全一致。

## A4 门禁边界

本阶段只声明：

```text
BACKPRESSURE_ARCHITECTURE_SELECTED
BACKPRESSURE_CAPACITY_BOUND_PROVED
FIR_IP_FLOW_CONTROL_CHARACTERIZED
```

`STALL_ALIGNMENT_TEST_PASS` 与 `PIPELINE_DRAIN_TEST_PASS` 必须等待正式 M4-D/E RTL 测试。
