# M3 Final Methodology Audit

RUN_ID: `m3_final_20260728_1138_87df871`
Git HEAD: `87df871fc972f174f4e4065060ecc0bb4677c124`
Raw report SHA-256: `F0F7F03F510E39BE528BA846B057D4360E479BEF4098575865410B9E467A6287`

Vivado 2019.1 reports 21 Warning-severity items and no Critical item. All 21
are accounted for below. There is no unexplained new AN9767 violation.

| Item | Rule ID | Severity | Object path | Attribution |
|---:|---|---|---|---|
| 1 | LUTAR-1#1 | Warning | `m3_system_i/hp0_memory_interconnect/s00_couplers/auto_pc/inst/gen_axi4_axi3.axi3_conv_inst/USE_WRITE.write_addr_inst/USE_BURSTS.cmd_queue/inst/S_AXI_AREADY_I_i_2` | Generated Xilinx AXI protocol-converter infrastructure; inherited, not M3 AN9767 logic. |
| 2 | LUTAR-1#2 | Warning | `m3_system_i/hp0_memory_interconnect/s00_couplers/auto_pc/inst/gen_axi4_axi3.axi3_conv_inst/USE_WRITE.write_addr_inst/USE_BURSTS.cmd_queue/inst/fifo_gen_inst/inst_fifo_gen/gconvfifo.rf/grf.rf/rstblk/gc0.count_d1[4]_i_2` | Generated Xilinx AXI protocol-converter FIFO reset logic; inherited. |
| 3 | LUTAR-1#3 | Warning | `m3_system_i/hp0_memory_interconnect/s00_couplers/auto_pc/inst/gen_axi4_axi3.axi3_conv_inst/USE_WRITE.write_addr_inst/USE_B_CHANNEL.cmd_b_queue/inst/fifo_gen_inst/inst_fifo_gen/gconvfifo.rf/grf.rf/rstblk/gc0.count_d1[4]_i_2` | Generated Xilinx AXI protocol-converter FIFO reset logic; inherited. |
| 4 | LUTAR-1#4 | Warning | `m3_system_i/m2_stream_subsystem_0/inst/u_ctrl/bvalid_q_i_2` | Frozen M2 reset-control implementation; inherited, not AN9767. |
| 5 | LUTAR-1#5 | Warning | `m3_system_i/m2_stream_subsystem_0/inst/u_source_reset/release_sync_q[1]_i_1` | Frozen M2 reset synchronizer; inherited, not AN9767. |
| 6 | TIMING-18#1 | Warning | `dac1_data_o[0]` | One of the 14 DAC1 DATA pins. Explicit max/min output delays exist; Vivado 2019.1 does not associate them with its forwarded-port-clock methodology check. |
| 7 | TIMING-18#2 | Warning | `dac1_data_o[10]` | DAC1 DATA; same documented tool behavior. |
| 8 | TIMING-18#3 | Warning | `dac1_data_o[11]` | DAC1 DATA; same documented tool behavior. |
| 9 | TIMING-18#4 | Warning | `dac1_data_o[12]` | DAC1 DATA; same documented tool behavior. |
| 10 | TIMING-18#5 | Warning | `dac1_data_o[13]` | DAC1 DATA; same documented tool behavior. |
| 11 | TIMING-18#6 | Warning | `dac1_data_o[1]` | DAC1 DATA; same documented tool behavior. |
| 12 | TIMING-18#7 | Warning | `dac1_data_o[2]` | DAC1 DATA; same documented tool behavior. |
| 13 | TIMING-18#8 | Warning | `dac1_data_o[3]` | DAC1 DATA; same documented tool behavior. |
| 14 | TIMING-18#9 | Warning | `dac1_data_o[4]` | DAC1 DATA; same documented tool behavior. |
| 15 | TIMING-18#10 | Warning | `dac1_data_o[5]` | DAC1 DATA; same documented tool behavior. |
| 16 | TIMING-18#11 | Warning | `dac1_data_o[6]` | DAC1 DATA; same documented tool behavior. |
| 17 | TIMING-18#12 | Warning | `dac1_data_o[7]` | DAC1 DATA; same documented tool behavior. |
| 18 | TIMING-18#13 | Warning | `dac1_data_o[8]` | DAC1 DATA; same documented tool behavior. |
| 19 | TIMING-18#14 | Warning | `dac1_data_o[9]` | DAC1 DATA; same documented tool behavior. |
| 20 | TIMING-18#15 | Warning | `dac1_wrt_o` | Expected forwarded write strobe, implemented with the clock-forwarding ODDR structure. |
| 21 | TIMING-18#16 | Warning | `dac2_wrt_o` | Expected forwarded write strobe for the deterministic unused channel. |

Cross-checks:

- Items 6-19 are exactly the 14 DAC1 data lines.
- Items 20-21 are exactly the two expected forwarded WRT outputs.
- The implementation gate finds 14 DAC1 max-delay and 14 DAC1 min-delay constraints.
- DRC error count is zero; timing and CDC gates pass.
- DAC2 data is constant `14'h2000`; DAC2 CLK/WRT use deterministic continuous aligned ODDR forwarding.

```text
M3_METHODOLOGY_AUDIT_PASS
DAC2_UNUSED_CHANNEL_SAFE_PASS
```
