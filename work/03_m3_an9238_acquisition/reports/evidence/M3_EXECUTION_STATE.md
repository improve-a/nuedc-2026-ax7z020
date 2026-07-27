# M3 Execution State

```text
CURRENT_STAGE = M3_HARDWARE_GATE
STAGE_STATUS = BLOCKED
RUN_ID = dev_m3_offline_20260727_211518_final
GIT_BRANCH = feat/m3-an9238-acquisition
GIT_HEAD = e3f897060152a6ffe0d8333b7d966c672adc5155
WORKTREE_AT_TASK_START = CLEAN
ROUTE_DOCUMENT = docs/M3_ROUTE_FREEZE_V1.0.md
ROUTE_INTERNAL_REVISION = V1.1
CANONICAL_STIMULUS = AD9361_TX1
LAST_SUCCESSFUL_COMMAND = powershell tools/audit_m2_dma.ps1
LAST_FAILED_COMMAND = Vivado full-build log audit before clean-final rerun
LAST_FAILURE_EXIT_CODE = 0
ROOT_CAUSE = XDC used unsupported if syntax and BD Tcl wrote a read-only DMA width property, producing critical warnings despite a successful implementation
MODIFICATION_SUMMARY = removed unsupported XDC control flow and the read-only DMA property write while retaining generated-clock and 32-bit DMA readback checks
VERIFICATION_RESULT = 21/21 simulation PASS; OOC PASS; clean full implementation PASS; CDC safely timed; SDK/OCM PASS; analyzer self-test PASS; M3_OFFLINE_DIGITAL_PASS
EVIDENCE_PATH = work/03_m3_an9238_acquisition/reports/evidence
NEXT_RESUME_ENTRY = perform read-only physical PREPOWER audit after user supplies actual hardware evidence; do not program until M3_PREPOWER_CHECK_PASS
HARDWARE_STATUS = NOT_STARTED
AD9361_TX1_STATE = UNTOUCHED_BY_CODEX
CONTINUE_ALLOWED = NO_UNTIL_HARDWARE_ACTION_AUTHORIZED
```

## State vocabulary

`NOT_STARTED`, `IN_PROGRESS`, `BLOCKED`, `FAILED_RECOVERABLE`, `FAILED_FATAL`,
and `PASS` are the only stage-state values.

## Event log

| Event | Status | Evidence / note |
|---|---|---|
| Git recovery gate | PASS | formal branch, clean start, `origin/main` ancestor |
| Corrected baseline semantic gate | PASS | AD9361 analog stimulus, AN9238 target, AN9767 deferred, M0-M2 frozen |
| M2 DMA/DDR audit attempt 1 | FAILED_RECOVERABLE | duplicate consistent Tcl property occurrence rejected by parser; exit 1 |
| M2 DMA/DDR audit parser repair | PASS | requires one unique value across one or more occurrences |
| M2 DMA/DDR audit attempt 2 | PASS | 23-bit BTT; 16 KiB slot; 4096 words; 32-bit stream; DRE off; 8192 M3 samples |
| M3 offline hardware review | PASS | candidate AD1 pins/source facts classified; Bank/VCCO/orientation/physical timing remain unverified |
| M3-1 tests-first entry | IN_PROGRESS | testbench sources must precede RTL sources |
| M3 simulation compile attempt 1 | FAILED_RECOVERABLE | runner path had one extra parent traversal; no HDL was compiled |
| M3 format exhaustive | PASS | all offset-binary codes 0x000..0xFFF plus RAW container preservation |
| M3 source mux directed | PASS | reset default M1, idle switching, packet lock, isolation, DMA-active rejection |
| M3 packetizer elaboration attempt 1 | FAILED_RECOVERABLE | missing package timescale rejected by Vivado 2019.1 |
| M3 packetizer directed rerun | PASS | odd reject, transient empty nonfatal, random-like backpressure, exact data/TLAST |
| M3 input capture attempt 1 | FAILED_RECOVERABLE | scoreboard read in producer_done NBA edge; test expected values unchanged |
| M3 input capture attempt 2 | FAILED_RECOVERABLE | diagnostic proved final registered write is consumed one rising edge after producer_done |
| M3 input capture attempt 3 | FAILED_RECOVERABLE | second negative capture correctly restarted COUNTER12 at zero; scoreboard expected index was not transaction-local |
| M3 input capture attempt 4 | PASS | exact counter capture plus FIFO-full/drop fatal and first-error index |
| M3 XPM FIFO elaboration attempt 1 | FAILED_RECOVERABLE | official XPM FIFO model required the official XPM CDC model |
| M3 XPM FIFO elaboration attempt 2 | FAILED_RECOVERABLE | official XPM CDC model required Xilinx `glbl` simulation module |
| M3 XPM FIFO test launch attempt 1 | FAILED_RECOVERABLE | 2019.1 Windows xsim wrapper rejected testplusarg forwarding; use elaborated top parameter instead |
| M3 XPM FIFO test launch attempt 2 | FAILED_RECOVERABLE | 2019.1 Windows xelab wrapper also split `NAME=value`; explicit parameterized wrapper tops avoid wrapper parsing |
| M3 XPM FIFO behavioral attempt 1 | FAILED_RECOVERABLE | FWFT `data_valid` is level-valid, not a read pulse; optional 2019.1 sleep checker also emits false reports for constant sleep=0 |
| M3 XPM FIFO behavioral attempt 2 | FAILED_RECOVERABLE | default `USE_ADV_FEATURES=0707` disables bit-12 data-valid and bit-3 almost-full ports; wrapper now explicitly uses `170F` |
| M3 XPM FIFO five-frequency rerun | PASS | 47/49/50/51/53 MHz write domains versus 50 MHz read domain, ordered data, stalls, reset busy |
| M3 AXI-Lite directed | PASS | independent AW/W order, WSTRB, W1P/W1C, event priority, B/R backpressure, SLVERR |
| M3 CDC snapshot directed | PASS | two asynchronous clocks, coherent 128-bit snapshots, busy rejection |
| M3 full integration attempt 1 | FAILED_RECOVERABLE | 2 ms timeout; add stage and live-state diagnostics without changing timeout |
| M3 full integration attempt 2 | FAILED_RECOVERABLE | stage 2 proved AXI BFM resampled READY after DUT NBA update and self-locked; DUT idle and clocks healthy |
| M3 full integration attempt 3 | PASS | 258 COUNTER12 samples end-to-end with randomized AXIS stalls and atomic counter snapshot |
| M3 unified simulation runner attempt 1 | FAILED_RECOVERABLE | PowerShell parsed `$top:` as an invalid scoped variable; no Vivado phase started |
| M3 unified simulation runner attempt 2 | PASS | 20/20 unit/integration tops under one RUN_ID and source-hash manifest |
| M3 OOC synthesis attempt 1 | FAILED_RECOVERABLE | `adc_input_capture` passed (581 cells); next project lacked explicit built-in XPM library registration |
| M3 OOC synthesis attempt 2 | PASS | all seven required tops; M3 top 5162 cells |
| M3 full build attempt 1 | FAILED_RECOVERABLE | both IP packages passed; BD module-reference requires the frozen pure-Verilog reset adapter to be typed `Verilog` despite `.sv` suffix |
| M3 full build attempt 2 | FAILED_RECOVERABLE | IP/BD/address/DMA gates passed; redundant `save_project_as` to the already-open project path was rejected |
| M3 full build attempt 3 | PASS | synthesis, route, bit/HDF, WNS 8.301 ns, TNS 0, WHS 0.032 ns, DRC errors 0, unconstrained/no-clock 0 |
| Implementation CDC audit | PASS | Vivado report states `All paths are Safely Timed`; no unsafe or unknown CDC classification |
| ADC FIFO overflow CDC review | FAILED_RECOVERABLE | packetizer referenced the ADC-domain XPM overflow output directly despite the asynchronous-domain contract |
| ADC FIFO overflow CDC repair | PASS | overflow is latched as fatal in ADC domain, rejected-write accounting is corrected, and only synchronized fatal reaches packetizer |
| Coherent snapshot software completion | PASS | added read-only generation counter at 0x00B0; software waits for generation change instead of a guessed delay |
| M3 reset methodology review | FAILED_RECOVERABLE | multi-input reset expression drove ADC asynchronous reset synchronizer and produced LUTAR-1 |
| M3 reset methodology repair | PASS | final ADC reset release is synchronous; software reset crosses through `xpm_cdc_single`; no final methodology violation names M3 |
| M3 standalone source strict compile | PASS | ARM GCC `-Wall -Wextra -Werror -fsyntax-only` against the 2019.1 BSP headers |
| Capture analyzer self-test | PASS | 50 MS/s synthetic aliased tone; expected/observed alias within 1.5 FFT bins |
| Final XDC syntax audit | FAILED_RECOVERABLE | unsupported `if` in XDC produced one critical warning; generated clock itself resolved correctly |
| Final XDC repair and rebuild | PASS | unsupported control flow removed; WNS 8.301 ns; DRC errors 0; constraints and CDC pass |
| Final BD log audit | FAILED_RECOVERABLE | AXI DMA stream-width parameter is read-only and produced one critical warning during BD creation |
| Final BD repair and clean rebuild | PASS | read-only write removed; 32-bit width still asserted by readback; package/create/build have zero actual critical warnings/errors |
| Standalone XSCT/SDK build | PASS | ELF built with SDK 2019.1, OCM section audit PASS, generated address/interrupt macro audit PASS |
| Offline aggregate gate | PASS | `M3_AUTOMATABLE_WORK_COMPLETE` and `M3_OFFLINE_DIGITAL_PASS` asserted |
| First hardware gate | BLOCKED | requires actual connector/rail/VCCO/conflict/input evidence before any programming or 50 MHz clock drive |
