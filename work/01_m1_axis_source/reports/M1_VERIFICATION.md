# M1 Verification Status

## Gate status

- M1-A pattern engine: PASS.
- M1-B registered AXI-Stream source/backpressure: PASS.
- M1-C packetizer/basic run control: PASS.
- M1-D commit/run control: PASS.
- M1-E error/status and formal top: PASS.
- M1-F random/concurrency/checker sensitivity: PASS.
- M1-G synthesis/final evidence audit: PASS.
- Overall M1: PASS; `M1_ALL_PASS` was emitted by the accepted final RUN_ID.
- M1-H: NOT IMPLEMENTED / OPTIONAL and not a condition of M1 overall PASS.

## Accepted M1-B run

- Git branch: `feat/m1-axis-source`
- Git commit at run start: `f4bdb46721b2ddae6bc024b777251f3c61b88bfb`
- RUN_ID: `m1_20260726_182411_520_d660742b`
- Vivado/xsim: `Vivado v2019.1 (64-bit)`
- Command: `powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1b.ps1`
- Raw log root: `reports/logs/generated/m1_20260726_182411_520_d660742b/`
- Aggregate: `reports/logs/generated/m1_20260726_182411_520_d660742b/M1_B_AGGREGATE.log`
- Machine evidence: `reports/evidence/M1_m1_20260726_182411_520_d660742b_M1B_PASS.txt`
- Aggregate SHA-256: `2931474099649E6CC5C95109898F51EB8B888498EBE152323C32BC3725930077`

The accepted run contains six independent M1-A sentinels and fifteen independent M1-B sentinels. A post-run scan found all 21 sentinels, no raw-log `ERROR`/`FATAL` result and no forbidden `M1_ALL_PASS`, packetizer, configuration-commit or error-status marker in the aggregate/evidence.

## M1-A regression in the accepted RUN_ID

The regression was mandatory because M1-B added `next_data_o` to `rtl/m1_pattern_engine.sv`. All six cases passed again in the accepted RUN_ID:

| Case | Marker |
|---|---|
| TC17 | `TC17_ALL_PATTERN_SWITCHES_PASS` |
| TC18 | `TC18_FIXED_CODE_PASS` |
| TC19 | `TC19_COUNTER_PASS` |
| TC20 | `TC20_IMPULSE_PASS` |
| TC21 | `TC21_PRBS31_PASS` |
| TC46 | `TC46_PRBS31_KNOWN_ANSWER_PASS` |

The aggregate contains `M1_TEST_PATTERN_PASS` and `M1_A_ALL_PASS` before the M1-B results.

## M1-B results

| Case | Seed | Target/actual transfers | Stalls | Ready signature | Marker |
|---|---:|---:|---:|---:|---|
| M1B_TC01_ALWAYS_READY_COUNTER | `00000000` | 16/16 | 0 | `0001FFFF` | `M1B_TC01_ALWAYS_READY_COUNTER_PASS` |
| M1B_TC02_ALWAYS_READY_PRBS | `00000000` | 16/16 | 0 | `0001FFFF` | `M1B_TC02_ALWAYS_READY_PRBS_PASS` |
| M1B_TC03_PERIODIC_BACKPRESSURE | `00000000` | 24/24 | 15 | `CE739CDE` | `M1B_TC03_PERIODIC_BACKPRESSURE_PASS` |
| M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED | `55AA1234` | 128/128 | 75 | `6B9CDC17` | `M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED_PASS` |
| M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED | `DEADBEEF` | 64/64 | 25 | `1DA516C8` | `M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED_PASS` |
| M1B_TC06_LONG_STALL_STABILITY | `00000000` | 8/8 | 128 | `000000FF` | `M1B_TC06_LONG_STALL_STABILITY_PASS` |
| M1B_TC07_BACK_TO_BACK_THROUGHPUT | `00000000` | 32/32 | 0 | `FFFFFFFE` | `M1B_TC07_BACK_TO_BACK_THROUGHPUT_PASS` |
| M1B_TC08_RESET_WHILE_STREAMING | `00000000` | 12/12 | 0 | `0001F1FF` | `M1B_TC08_RESET_WHILE_STREAMING_PASS` |
| M1B_TC09_RESET_WHILE_STALLED | `00000000` | 10/10 | 8 | `007001FF` | `M1B_TC09_RESET_WHILE_STALLED_PASS` |
| M1B_TC10_MIDCYCLE_READY_TOGGLE | `00000000` | 8/8 | 0 | `000000FF` | `M1B_TC10_MIDCYCLE_READY_TOGGLE_PASS` |
| M1B_TC11_FIXED_CODE_BACKPRESSURE | `00000000` | 16/16 | 22 | `C6318C7B` | `M1B_TC11_FIXED_CODE_BACKPRESSURE_PASS` |
| M1B_TC12_IMPULSE_BACKPRESSURE | `13579BDF` | 16/16 | 3 | `0003EBFF` | `M1B_TC12_IMPULSE_BACKPRESSURE_PASS` |
| M1B_TC13_START_WHILE_RUNNING_IGNORED | `00000000` | 32/32 | 0 | `FFF1FFE0` | `M1B_TC13_START_WHILE_RUNNING_IGNORED_PASS` |
| M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED | `00000000` | 32/32 | 0 | `FFF1FFE0` | `M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED_PASS` |
| M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER | `00000000` | 8/8 | 0 | `000001FF` | `M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER_PASS` |

The accepted aggregate emits `M1_BACKPRESSURE_PASS` and `M1_B_ALL_PASS`.

## Checker and scoreboard boundary

The independent scoreboard observes only the formal external source/configuration/AXI-Stream ports. It captures a run configuration at the externally inferable idle start, implements its own PRBS31 expression, and consumes/compares data only on a rising edge that samples `TVALID && TREADY`. It does not call the DUT package PRBS helper or observe pattern-engine internals.

The separate protocol checker uses testbench hierarchical bindings, not added DUT debug ports, to verify exact load/advance/fire relations, state-change legality, first-word timing, reset clearing and stall stability. Testbench control inputs and ordinary ready patterns are changed on falling edges; TC10 intentionally changes ready off-edge and proves no combinational output/count reaction.

## Failed attempts retained

- `m1_20260726_181450_688_90af99dc`: M1-A passed, then M1-B compilation rejected instance name `checker` as a SystemVerilog keyword in Vivado 2019.1. The instance was renamed; no M1-B evidence was produced.
- `m1_20260726_181710_295_2e640e4a`: M1-A and M1-B TC01-TC14 passed, but TC15 elaboration exceeded the Windows path-length limit. Generated M1-B project names were shortened to `b01` through `b15` while full case IDs remained in logs/markers; no evidence was produced for this incomplete run.

Both failed raw RUN_ID directories remain Git-ignored for audit and are not treated as PASS evidence.

## Non-failing warnings

- Vivado continues to print its generic long-path advisory, but the accepted shortened M1-B paths compiled and elaborated through TC15.
- xsim cannot add the dynamic SystemVerilog `string case_id` to the default waveform. The string is used only for plusarg case selection and messages.

## Not yet verified

M1-B does not verify or claim packet lengths, generated `TLAST`, single/continuous completion, stop behavior, configuration commit, error/status aggregation, DMA/DDR/FIFO integration, ADC/DAC interfaces or DSP behavior. Those remain gated at M1-C or later.

## Accepted M1-C run

- RUN_ID: `m1_20260726_194640_082_4e078663`
- Command: `powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1c.ps1`
- Coverage: M1-A 6/6, M1-B 15/15, M1-C 10/10
- Sentinels: 31/31
- Markers: `M1_PACKETIZER_PASS`, `M1_C_ALL_PASS`
- Evidence: `reports/evidence/M1_m1_20260726_194640_082_4e078663_M1C_PASS.txt`
- Raw aggregate: `reports/logs/generated/m1_20260726_194640_082_4e078663/M1_C_AGGREGATE.log`

The accepted run confirms exact lengths 1, 2 and 4096; single and continuous modes; continuous no-bubble boundaries; counter/PRBS continuity; per-packet impulse restart; fixed/random backpressure; a 128-edge stalled tail with no early sequence/boundary action; and both requested reset positions.

One prior stage attempt ran all 31 simulations successfully but failed while aggregating M1-C log hashes because the PowerShell result table omitted the C log-path assignment. It generated no M1-C PASS evidence. The assignment was fixed and the complete regression was rerun under the accepted RUN_ID above.

## Accepted M1-D run

- RUN_ID: `m1_20260726_202247_930_f6559e25`
- Command: `powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1d.ps1`
- Coverage: M1-A 6/6, M1-B 15/15, M1-C 10/10, M1-D 12/12
- Sentinels: 43/43
- Markers: `M1_CONFIG_COMMIT_PASS`, `M1_RUN_CONTROL_PASS`, `M1_D_ALL_PASS`
- Evidence: `reports/evidence/M1_m1_20260726_202247_930_f6559e25_M1D_PASS.txt`

The accepted run covers idle, mid-packet, tail and stalled-tail commits; old-pending conflict priority; shadow isolation; atomic pattern/PW/version switching; stop at non-tail, tail and stalled tail; stop+commit concurrency; start arbitration; continuous transitions; and invalid commit state preservation.

## Accepted M1-E run

- RUN_ID: `m1_20260726_204524_975_8278427a`
- Command: `powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1e.ps1`
- Coverage: M1-E directed 13/13, then M1-A 6/6, M1-B 15/15, M1-C 10/10 and M1-D 12/12
- Sentinels: 56/56
- Markers: `M1_ERROR_STATUS_PASS`, `M1_E_ALL_PASS`
- Evidence: `reports/evidence/M1_m1_20260726_204524_975_8278427a_M1E_PASS.txt`
- Aggregate: `reports/logs/generated/m1_20260726_204524_975_8278427a/M1_E_AGGREGATE.log`

The five unit cases prove event aggregation, priority, clear, clear-plus-new and saturation. Eight formal-top cases trigger every externally reachable category using real commands/configuration and prove that rejected commits do not perturb the stream or configuration version. All preceding stages passed under the same RUN_ID after the M1-E directed tests.

## Accepted M1-F run

- RUN_ID: `m1_20260726_212349_551_efe631c4`
- Command: `powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1f.ps1`
- Coverage: M1-F 19/19 plus complete M1-A through M1-E regression 56/56
- Sentinels: 75/75
- Seeds: `13579BDF` twice, `2468ACE1`, `C001D00D`
- Repeat result: exact signature match (`stim=04083424`, `ready=f7f6a6f1`, fires 261, packets 33, stalls 312, error cycles 112, final sticky `204`, count 4, code `0A`, active version `C5864CCA`)
- Markers: `M1_RANDOM_REGRESSION_PASS`, `M1_CONCURRENT_EVENTS_PASS`, `M1_F_ALL_PASS`
- Evidence: `reports/evidence/M1_m1_20260726_212349_551_efe631c4_M1F_PASS.txt`
- Aggregate: `reports/logs/generated/m1_20260726_212349_551_efe631c4/M1_F_AGGREGATE.log`

The checker-negative cases use a standalone simulation checker and classified detection bits. Their PASS means each injected violation was detected; none is described as a DUT error-status event. The random scoreboard reads only formal ports and uses its own configuration state machine and PRBS expression.

## Accepted M1-G final run

- RUN_ID: `m1_20260726_223056_514_ca9c6e5d`
- Command: `powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1g.ps1`
- Coverage: 75/75 xsim cases plus 1/1 `m1_top` OOC synthesis case
- Sentinels: 76/76
- Aggregate: `reports/logs/generated/m1_20260726_223056_514_ca9c6e5d/M1_G_AGGREGATE.log`
- Aggregate SHA-256: `00060DAD6FE9AE13A505C8C9BA81181D73CECCF0EE5D13BD6F1EF7BBBD41621F`
- Synthesis log: `reports/logs/generated/m1_20260726_223056_514_ca9c6e5d/M1G_SYNTH01_FORMAL_TOP.log`
- Synthesis log SHA-256: `B15C71E0372040AD2C532E8422E286F3614222687827F60161A0D4AFA1F5E21D`
- Final evidence: `reports/evidence/M1_m1_20260726_223056_514_ca9c6e5d_PASS.txt`
- Final evidence SHA-256 before this Markdown-only status update: `48A66E016A0B49BBD41675E50AC5B073AFA615223EC03F77269B3BFE7A4D11A8`

The final aggregate contains every required marker from `M1_TEST_PATTERN_PASS` through `M1_ALL_PASS`. The repeated `13579BDF` runs again produced the exact signature `stim=04083424`, `ready=f7f6a6f1`, fires 261, packets 33, stalls 312, error cycles 112, sticky `204`, count 4, code `0A`, active version `C5864CCA`.

OOC synthesis for `xc7z020clg400-2` used 611 LUTs, 559 FFs, 0 BRAM and 0 DSP. Synthesis itself reported 0 errors, 0 critical warnings and 0 warnings. The analysis-only 10 ns clock met with WNS +5.023 ns. The parallelism, HD.CLK_SRC and ZPS7-1 OOC messages are individually classified in the generated warning report; none is hidden as “warnings ignored.”

## Final-gate failed attempt retained

RUN_ID `m1_20260726_215959_730_e4f00f74` completed all 75 simulations and synthesis, but the first final aggregator incorrectly matched the text `0 Critical Warnings` as a real critical warning. It produced no `M1_G_AGGREGATE.log`, no final evidence and no `M1_ALL_PASS`. The regex was restricted to line-start `CRITICAL WARNING:` and the entire final gate was rerun under the accepted RUN_ID above. Its valid M1-F sub-gate evidence remains historical only.
