# M5-M7 Clock/Reset/CDC 契约 V1.0

## 实际时钟域

- `adc_capture_clk/dac_clk`：M3 MMCM 50 MHz，ADC capture、AN9767 source/interface；reset 高有效，
  MMCM 未锁/soft reset 异步置位、锁定后 3 个时钟沿同步释放。
- `S_AXI_ACLK/FCLK0`：M3/M4 control、DMA packetizer、M4 DSP 和本轮 M5/M6 主流，50 MHz；
  新模块使用低有效 `rst_n`，assert 可异步来自系统 reset，deassert 必须由现有 proc_sys_reset 同步释放。
- AXI DMA/DDR：保留现有 BD 时钟和所有权，不新增跨域数据路径。

虽 nominal frequency 相同，ADC/DAC 与 FCLK0 一律按异步处理。M5 ready 只到 M4 bounded stream；
物理 ADC 经现有 8192-depth `xpm_fifo_async`，禁止把 ready 接到 ADC。

## CDC 方法

- streaming data：复用 M3 `xpm_fifo_async`；不得新增裸多位跨域。
- configuration：FCLK0 shadow/active 在 frame boundary 原子生效。若配置需进入 DAC 域，复用 M3
  197-bit `xpm_cdc_handshake`，source bus 在 ack 前保持不变。
- command：复用 dedicated `xpm_cdc_pulse`；不得对单 bit 未同步采样。
- status/error：事件用 pulse/toggle synchronizer；多位 snapshot 复用 M3 generation-tagged coherent snapshot。
- request/ack：source 发 request 并保持 payload；destination 捕获一次并 ack；source 见 ack 后才可更新。
- reset：所有 elastic valid、frame counter、filter state、NCO phase 和 FFT config handshake 均确定性清零。

本轮没有修改 M3/M4 时钟、复位、XDC 或 BD；任何未来跨域新增都必须补 `report_cdc` 和仿真。

