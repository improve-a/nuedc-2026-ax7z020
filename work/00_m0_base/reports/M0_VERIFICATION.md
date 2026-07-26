# M0 Verification

自动仿真由 `sim/run_sim.tcl` 在统一 RUN_ID 目录中运行：

- reset_sync：异步置位、任意相位撤销、两级同步释放、多次复位、不同周期时钟域独立性。
- domain_support：三个 ready 至少两个本域周期后置位，proc/adc 经 bit_sync 返回 axi 域，复位重新到来时清零。
- AXI 定向：寄存器、AW/W 两种先后和同周期、长等待保持、B/R backpressure、四字节 WSTRB、W1C、事件/清零碰撞、RO 写、非对齐与未映射行为、复位值。
- 地址镜像：0x0020、0x0100、0x1000、0xFF00 及 0x0104、0x0108、0x100C、0xFF10 逐项读写。
- 随机：250 笔混合读写，AW/W 间隔 0–10 周期、随机先后、B/R 延迟、WSTRB、合法/未映射/非对齐地址；BFM 含 200 周期 watchdog 与 CONTROL 参考模型。

实际结果：全部 PASS。`TB_RESET_SYNC_PASS`、`TB_DOMAIN_SUPPORT_PASS`、`ADDRESS_MIRROR_TEST_PASS`、`RANDOM_AXI_TEST_PASS transactions=250`、`TB_M0_CTRL_REGS_PASS` 均由仿真自动判定；无 watchdog 超时。CONTROL 的四个 WSTRB 字节、TEST_FLAGS 的 W1C/WSTRB 与硬件事件优先级均在 RTL 仿真覆盖。

最终板测通过 VERSION、STATUS、HEARTBEAT、CONTROL 全字写读与 W1C；板上窄写未执行，属于可选项。原始证据：

- [M0_BOARD_PASS.txt](evidence/M0_BOARD_PASS.txt)（可跟踪的小型板测证据）

- `reports/logs/generated/m0_20260725_225621/phase_b_reset_sync_final.log`
- `reports/logs/generated/m0_20260725_225621/phase_b_domain_support_final.log`
- `reports/logs/generated/m0_20260725_225621/phase_b_ctrl_regs_retry2.log`
- `reports/logs/generated/m0_20260725_225621/phase_f_program_and_run_final_pass_attempt.log`
- `reports/logs/generated/m0_20260725_225621/phase_f_com4_raw.log`
