# M3 Verification

Status: **M3_OFFLINE_DIGITAL_PASS**.

The implementation evidence model is:

```text
M3_OFFLINE_DIGITAL_PASS + M3_BOARD_DIGITAL_PATH_PASS = M3_DIGITAL_PASS
```

The offline term is asserted; the board term is not. Therefore
`M3_DIGITAL_PASS` is not asserted.

## Final simulation run

`dev_m3_sim_20260727_212500_syncresetfinal` completed 21/21 Vivado Simulator
2019.1 tests with both `M3_UNIT_ALL_PASS` and `M3_INTEGRATION_SIM_PASS`.

- Exhaustive conversion of all 4096 ADC codes and RAW container preservation.
- Whole-packet source-mux selection, reset default, isolation and busy reject.
- Packetizer transient-empty behavior, randomized stalls, negative/recovery
  paths and exact lengths 2, 4, 16, 258, 1024, 4096 and 8192 samples.
- ADC input capture, overflow/drop/fatal accounting and first-error index.
- XPM asynchronous FIFO at 47, 49, 50, 51 and 53 MHz write clocks against a
  50 MHz read clock, including stalls and reset-busy behavior.
- AXI-Lite AW/W ordering, WSTRB, W1P/W1C, response backpressure and SLVERR.
- Busy/combined commit-start rejection and abort/recovery controller behavior.
- Atomic 128-bit CDC snapshots across two asynchronous clocks.
- End-to-end 258-sample COUNTER12 capture with randomized AXI-Stream stalls.

The final RTL source hashes are recorded in the simulation evidence file. OOC
synthesis passed for all required units and `m3_top`. The complete implemented
design passed timing, DRC error, constraint and CDC gates.

## Software verification

The standalone application passed a strict ARM GCC syntax audit and an actual
XSCT/SDK 2019.1 BSP/application build. Its ELF links entirely below address
`0x00030000` in OCM; generated hardware macros confirm M2 `0x43C00000`, M3
`0x43C10000`, DMA device ID and S2MM interrupt 61. The offline capture analyzer
self-test also passed.

No result in this report is a board-level, external-stimulus or absolute analog
performance result.
