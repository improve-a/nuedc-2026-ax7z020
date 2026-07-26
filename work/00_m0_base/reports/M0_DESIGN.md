# M0 Design

M0 验证 `PS裸机 → M_AXI_GP0 → AXI Interconnect → m0_ctrl_regs → AXI返回` 的最小控制面，不包含任何采样数据通路。

配置定位是“最小 PL 控制面，完整保留官方板级 PS/MIO preset”，不是“最少 PS 外设”。M0 软件实际使用 UART1、FCLK0、FCLK_RESET0_N、M_AXI_GP0 和 OCM；preset 中其他已启用 PS 外设不由 M0 软件使用。

```text
processing_system7_0/M_AXI_GP0
  -> axi_interconnect_0/S00_AXI
  -> axi_interconnect_0/M00_AXI
  -> m0_ctrl_regs_0/S_AXI (0x43C00000, 64 KiB)
```

## 时钟

`FCLK_CLK0` 显式连接到 PS GP0 ACLK、Interconnect ACLK/S00_ACLK/M00_ACLK、寄存器 S_AXI_ACLK、domain_support 的 axi/proc/adc 三个逻辑时钟、event_gen 的 axi_clk 和 proc_sys_reset 的 slowest_sync_clk。当前三个逻辑域是同源、同频、同相的 50 MHz 分支；没有引入 Clocking Wizard。

## 复位

`FCLK_RESET0_N → reset_request_inverter → proc_sys_reset_0/ext_reset_in`，反相器输出带 ACTIVE_HIGH reset 接口元数据，生成参数确认 `C_EXT_RESET_HIGH=1`；aux 与 debug reset 接 0，且 `C_AUX_RESET_HIGH=1`，dcm_locked 接 1。`interconnect_aresetn` 接 Interconnect 的 ARESETN/S00_ARESETN/M00_ARESETN，`peripheral_aresetn` 接 AXI Slave。`peripheral_reset` 同时是 domain_support 的 `axi_reset`、唯一 `system_reset_request` 以及 event_gen 的 `axi_reset`。proc/adc 域分别通过独立 `reset_sync` 异步置位、同步释放。

## ready 与 CDC

每个域在复位释放后连续运行至少两个本域周期才产生 local ready。proc/adc 的稳定单比特电平再经两级 `bit_sync` 进入 axi_clk；STATUS 只读取 axi 域信号。该结构不用于脉冲、多位数据或 AXI-Stream。

## AXI 边界

AW 与 W 分别使用深度 1 保持缓存，只有两者都有效且无未完成 B 响应时提交。提交的地址、数据与 WSTRB 全部来自缓存。读地址握手时锁存完整 16 位本地地址对应的数据与响应，RVALID 等待期间保持快照。M0 地址窗口固定为 64 KiB，`C_S_AXI_ADDR_WIDTH` 必须等于 16。M0 与 M1 的边界是 `control_o` 和可替换的 proc/adc 时钟接口；M0 不含 ADC、DMA、FIFO 或 DSP。
