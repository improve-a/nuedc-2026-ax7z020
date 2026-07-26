# M1 Design Status

## Current implemented stage: M1-G (core complete)

M1-B extends the accepted M1-A pattern engine with a one-slot registered AXI-Stream source. The source runs continuously after one accepted start and returns idle only on reset. This stage deliberately has no packetizer or run-completion behavior: `m_axis_tlast` is fixed to zero.

Implemented files:

- `rtl/m1_axis_source_pkg.sv`: constants, modes and DUT PRBS31 helper.
- `rtl/m1_pattern_engine.sv`: four pattern modes plus current/next data outputs.
- `rtl/m1_axis_stream_source.sv`: accepted-start control, run-configuration registers and registered AXI-Stream output slot.

## Accepted start and first word

The exact internal events are:

```systemverilog
accepted_start_event = !rst && !running_q && start_i;
axis_fire            = !rst && m_axis_tvalid && m_axis_tready;
pattern_load         = accepted_start_event;
pattern_advance      = axis_fire;
```

On accepted-start rising edge K, the source simultaneously:

- latches `mode_i`, `fixed_value_i`, `counter_init_i` and `prbs_seed_i` into run configuration;
- loads the pattern engine from those same pre-edge external inputs;
- registers the first data word directly from those same external inputs;
- sets `running_q` and `m_axis_tvalid`.

The K edge is not a transfer even when `m_axis_tready` is already high, because `m_axis_tvalid` was low before that edge. The first possible transfer is K+1.

The accepted-start mux on the pattern-engine inputs is intentional. Nonblocking assignments do not make newly latched run registers visible within edge K, so using only the run registers on that edge would load stale configuration. After K, only the locked run configuration drives the engine; external configuration changes and further `start_i` activity are ignored until reset.

## Output-slot and engine-state alignment

The registered output slot always contains the word offered for the next transfer. At start it receives the initial word. When `axis_fire` is true, the pattern engine advances and the output slot receives `pattern_data_next`, both from the same pre-edge state. Therefore:

- counter: the transferred value is N and the next offered value becomes N+1;
- PRBS31: the transferred state is S and the next offered value becomes the independent next state;
- fixed: the next offered value remains fixed;
- impulse in this non-packetized stage: the first offered value is `fixed_value_i`, then all subsequent offered values are zero.

With `m_axis_tvalid && !m_axis_tready`, neither `pattern_advance` nor the output-slot registers change. With continuous ready, every rising edge after K transfers one word without bubbles.

## Reset and run state

`rst` asynchronously clears `running_q`, `m_axis_tvalid`, `m_axis_tdata`, pattern states and the first-word state. While running, a pulse or held-high `start_i` cannot assert `accepted_start_event`, so it cannot reload the engine. If `start_i` remains high through reset release, it is accepted exactly once at the first eligible rising edge.

## TREADY structural review

In `rtl/m1_axis_stream_source.sv`, `m_axis_tready` appears at the input declaration (line 16) and only once in logic, in the `axis_fire` assignment (line 49). It does not feed `m_axis_tdata`, `m_axis_tvalid` or `m_axis_tlast` combinationally. `m_axis_tdata` and `m_axis_tvalid` are written only in the clocked output-slot process (lines 87-111); `m_axis_tlast` is a constant zero (line 113). The mid-cycle ready-toggle test supplements this source review by proving that an off-edge ready change neither changes outputs nor increments the transfer count before the next rising edge.

RTL 数据依赖审查和定向仿真均未发现 TREADY 到 TVALID、TDATA 或 TLAST 的组合依赖。该结论是源代码数据依赖审查加定向仿真的结果，不表述为形式化证明。

## Historical M1-B boundaries

The following were not implied by the historical M1-B gate; M1-C through M1-G below subsequently implement and verify them:

- M1-C: packet length and exact `TLAST`.
- M1-D: single/continuous run selection and stop behavior.
- M1-E: shadow/pending/active commit behavior.
- M1-F: synthesizable error/status block.
- M1-G: complete integration regression and `M1_ALL_PASS`.

## M1-C implemented packetizer

`m1_packet_source` establishes the packetized path around one packed `run_config_q`. The same object owns mode, fixed/counter/PRBS values, packet length and continuous selection; the pattern-state, word-index and output-slot processes retain no parallel configuration copies. M1-D evolves this owner in place into the active member of the frozen shadow/active/pending path.

The output slot records both data and TLAST. Its word index describes the visible slot, not a speculative next word. Only a rising edge sampling `axis_fire=1` may consume it, and only a rising edge sampling `tail_fire=1` may increment `packet_seq`, end a single run or establish a continuous next packet. A held TLAST with ready low is therefore ordinary stalled state and has no boundary side effects.

M1-C gate `m1_20260726_194640_082_4e078663` passed all 31 M1-A/B/C cases. The 4096-word maximum, four continuous no-bubble counter packets, cross-packet PRBS, per-packet impulse, random fixed backpressure, 128-edge stalled tail, mid-packet reset and stalled-tail reset were dynamically checked.

## M1-D implementation plan (not yet a PASS claim)

The packed M1-C owner will become packed `active_config_q`; one same-type pending slot is the only other committed configuration state. Shadow remains external and is atomically sampled only by commit. Boundary selection produces one `next_config` object which simultaneously controls mode reload, first data, packet length, continuous decision and active version. `tail_fire`, never visible TLAST alone, is the sole apply/stop/sequence boundary.

## M1-D implemented configuration/run control

M1-D uses packed `active_config_q` and `pending_config_q`; the earlier `run_config_q` no longer exists. Commit capture/apply, boundary data, TLAST, continuous decision and active version all select the same packed object. The accepted start reads only active. Direct tail commit and old-pending apply both reload pattern state and register the new first word on the real tail-transfer edge. Stop may latch while a tail is stalled but completes only when that tail is actually transferred.

Gate `m1_20260726_202247_930_f6559e25` passed 43/43 M1-A through M1-D cases and emitted `M1_CONFIG_COMMIT_PASS`, `M1_RUN_CONTROL_PASS` and `M1_D_ALL_PASS`.

## M1-E implementation plan (not yet a PASS claim)

`m1_packet_source` will expose an internal ten-category real-event vector to `m1_status_error`. `m1_top` will close that connection and expose only frozen commands, shadow configuration, AXI-Stream and formal status. The unit test may directly drive the status module event input; integrated tests may not. Clear-plus-new uses current-event set dominance and resets the count to one.

## M1-E implemented status and formal top

`m1_status_error` implements sticky aggregation, fixed current-cycle priority, saturating count and exact clear-plus-new behavior. `m1_packet_source` derives all externally triggerable error categories from real command/configuration state. `m1_top` keeps that event bus internal and exposes no test backdoor.

Gate `m1_20260726_204524_975_8278427a` passed 56/56 M1-A through M1-E cases and emitted `M1_ERROR_STATUS_PASS` and `M1_E_ALL_PASS`.

## M1-F verification implementation plan

No production RTL behavior changes in M1-F. A randomized system testbench will model the full external state machine independently, record deterministic stimulus/result signatures and exercise the three frozen seeds with one complete repeat. Separate focused concurrency cases close mandatory same-cycle/reset/boundary combinations. A standalone simulation checker and wrapper inject eight classified faults without touching `m1_top`.

## M1-F implemented verification infrastructure

The randomized model owns independent packed active/pending objects and recreates PRBS31 locally. It compares every formal output after each sampled edge and records ready/stimulus hashes plus transfer, packet, stall, error and final status fields. The checker-negative path is simulation-only and classifies eight faults explicitly.

Gate `m1_20260726_212349_551_efe631c4` passed 75/75 cases, including identical complete signatures for the two `13579BDF` executions, and emitted all three M1-F markers.

## M1-G synthesis and final-regression plan

The existing `m1_top` is the formal top. M1-G adds no control/data feature: it will OOC synthesize that hierarchy for the frozen XC7Z020 part, classify every warning, audit configuration ownership/version widths/backdoors/TREADY dependence, then run all 75 simulations plus synthesis under one new RUN_ID. No bitstream or board integration is in scope.

## M1-G final implementation and synthesis result

`m1_top` is complete and contains only the formal interface. Synthesis retained the 32-bit configuration-version input/output path and the single packed active owner; no `run_config_q` or test/debug backdoor exists. Source-dependency review found `m_axis_tready` only at the source input and `axis_fire` expression, with no combinational path to `TDATA`, `TVALID` or `TLAST`.

Final RUN_ID `m1_20260726_223056_514_ca9c6e5d` passed 75 xsim cases and one OOC synthesis case. The synthesized hierarchy uses 611 LUTs and 559 FFs, with no BRAM or DSP. Vivado synthesis reported 0 errors, 0 critical warnings and 0 synthesis warnings. A 10 ns analysis-only clock produced WNS +5.023 ns; this is an OOC logic estimate, not placed-and-routed board timing.

Three non-failing tool/environment messages are classified in `m1_warning_classification.txt`: insufficient size for parallel synthesis, absent parent clock buffer location in OOC timing, and the expected ZPS7-1 warning for a PL-only OOC module. M1 intentionally does not contain PS7; the later board parent must provide it. No bitstream or hardware test was performed.
