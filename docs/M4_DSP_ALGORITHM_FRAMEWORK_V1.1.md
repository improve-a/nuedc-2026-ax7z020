# M4 DSP 算法框架实施补充规范 V1.1

状态：M4-A0 平台实施补充。本文继承下载目录冻结版 `M4_DSP_ALGORITHM_FRAMEWORK_V1.0(3).md` 的全部算法、定点和流协议规则；若冲突，以本文为准。本文不复制或重新讨论 V1.0 已冻结的数学规则。

## 1. M3 最终 handoff

- 产品提交：`87df871fc972f174f4e4065060ecc0bb4677c124`。
- 最终证据提交：`036f896e0ddc9231d8d84299cae80edc4e972e6a`。
- 当前 M3 内部 canonical 值为 16 位 signed integer ADC code，12 位有效值，`INPUT_FRAC_W=0`。
- AD1、ADC capture、FCLK0/处理域均为单样本流；ADC capture 与处理域名义频率均为 50 MHz，但按异步域处理，经 8192 深度 FWFT `xpm_fifo_async` 跨域。
- M3 的 64 位 `sample_counter`、2 位 source mode 和 32 位 active capture config version 是 M4 sideband 的权威来源。

现有 M3 没有把 data 与三项 sideband 捆成外部端口。M4-F 必须只通过系统顶层连接和新增 M4 bridge，在 FIFO 写入/读出边界逐样本绑定元数据；禁止由 M4 算法级重新编号 `sample_index`，禁止修改 M0～M3 内部模块语义。

## 2. 平台实例化

```text
adc_clk 50 MHz
  -> M3 capture + metadata bind
  -> async FIFO
proc_clk / S_AXI_ACLK 50 MHz
  -> format_adapter
  -> DC stage
  -> FIR stage
  -> post-scale/quantizer
  -> always-draining downstream placeholder
  +-> non-blocking debug replica -> bounded M3 packetizer/DMA
```

物理 ADC 不可暂停，因此平台归类为：

```text
READY_PRESENT = true
UPSTREAM_PAUSABLE = false
```

M4 必须持续达到每时钟一采样稳态吞吐，并实现 overflow/drop/realtime-violation 状态。有限 backpressure 仅用于协议和容量验证，不能成为物理 ADC 的正常节流机制。

## 3. 实施阶段与 profile 生命周期

- A0 生成只含平台事实的 `m4_platform_profile_v1.json`，A0 PASS 后只读。
- A1/A2 的 reference profile 是可替换算法选择，不代表赛题最终参数。
- A4 的 `m4_build_profile_v1.json` 是模型、RTL、Tcl 和软件生成的唯一计划输入，禁止手工改派生字段。
- F 阶段的 `m4_integration_manifest_v1.json` 只记录实际端口、时钟、地址、IP、HDF 和软件宏观察值。
- FINAL RUN 必须在临时目录重新生成冻结文件并逐字节比较。

## 4. Backpressure 和 debug/DMA

正式架构在 A4 根据 Vivado 2019.1 FIR Compiler characterization 二选一并冻结。若 FIR 不能立即停顿，必须在输入 ready 拉低前为全部在途结果和 skid margin 保留空间。

M3 只有一个 Simple S2MM DMA。M1 和 M4 debug 不能并发拥有它；debug source/owner 只能在 M3、M4 和 DMA 均 idle 时切换。M4 debug 是复制支路，拥塞只产生 `debug_drop`，不得回压 M4 主链。

## 5. 地址与控制

- 保留：DMA `0x40400000/64 KiB`、M2 `0x43C00000/64 KiB`、M3 `0x43C10000/64 KiB`。
- M4-A4 只能从 A0 给出的候选空闲窗口分配地址。
- 硬件地址、软件宏和 HDF 地址必须由工具比较一致。
- `algorithm_state_clear` 与 `status_clear` 保持独立；enable 变化只在 `m4_idle` 接受并自动清算法状态。

## 6. 工具链与证据顺序

工具链为 Vivado/SDK/XSCT 2019.1，目标 `xc7z020clg400-2`，Python 3.12.4。产品提交冻结后才开始 FINAL RUN；技术门禁完成后依次生成最终状态、sentinel、evidence commit，再做 evidence-only 与干净工作区审计。

以下未验证状态继续保留：

```text
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```
