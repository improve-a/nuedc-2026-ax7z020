# M5-M7 基线与保护路径审计

## 结论

`M57-A PASS`。唯一源码基线为 `c7544770051f6262123e689548f7a7dcf5d17dd3`，Tree 为
`5143247b3afad79e5ee110fce66419d4b12395dc`。只读证据提交为
`59859e90393feb19e5545e910379adf47e76a070`，M4 FINAL ID 为
`m4_final_20260728_105201_utc_c754477_744af6a8`。

核验结果：两个 commit 均存在；产品 Tree 严格匹配；产品到证据提交恰有 54 个变化路径，
全部位于 `work/04_m4_dc_fir/reports/**`；创建 worktree 前 M4 原工作区为 clean。

独立实施位置为 `D:/FPGA/AX7Z020_m5_m7_combined`，分支为
`feat/m5-m7-combined`，初始 HEAD 为上述产品提交。未切换、reset、rebase 或修改 M4 原工作区。

## M4 入口事实

依据 `work/04_m4_dc_fir/rtl/m4_dsp_pipeline.sv`、
`docs/M4_FIXED_POINT_CONTRACT_V1.md` 和 M4 FINAL：

- M4 输出是 signed 18-bit two's-complement、FRAC=0、ADC-code 单位。
- 输出含 `valid/ready`、64-bit sample index、2-bit source ID、M3/M4 32-bit config version。
- M4 处理域为 PS FCLK0 50 MHz，低有效复位；44-cycle 名义流水延迟不含 FIR 群延迟。
- M4 输出属于有界捕获、已缓冲、可背压流。物理 ADC 本身不可暂停，仍由 M3 的 8192-depth
  异步 FIFO 解耦；M5 ready 不直接传播到 ADC 引脚。
- M3 packet sequence 与 A/B buffer ownership 提供 capture/buffer 身份。M5 adapter 显式携带
  `capture_id`，每个测量 `frame_id` 由 adapter 确定生成，不按时间接近猜测同帧。
- AN9767 已验证物理接口接收 14-bit code，中点/安全码为 `0x2000`。M7 只产生 source code，
  不复制或修改 `an9767_dac1_interface.sv`。

## 保留限制

以下继承状态不得改写为 PASS：`M3_LAB_PENDING`、
`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`、`PHYSICAL_IO_MARGIN_UNVERIFIED`。

