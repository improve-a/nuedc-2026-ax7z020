# M1 AXI-Stream Source Interface Contract

## 1. Status and scope

This document freezes the M1 interface, state advancement, packet boundary, configuration, command concurrency and error semantics before creation of the synthesizable M1 AXI-Stream top. RTL must implement this behavior explicitly; source-code `if/else` ordering must not create unrecorded behavior.

M1 contains no DMA, DDR access, ADC/DAC interface, FIFO or DSP block. The formal synthesizable top will be `m1_top` and will not expose error-injection ports or enable parameters.

## 2. Parameters and derived widths

Module parameter defaults are:

```text
DATA_W           = 32, with DATA_W >= 31
MAX_PACKET_WORDS = 4096
PRBS_W           = 31, and the current implementation requires PRBS_W == 31
PACKET_SEQ_W     = 32
ERROR_COUNT_W    = 32
CONFIG_VERSION_W = 32
```

The package contains only defaults, enums, types and parameter-independent helper functions. Every configurable value remains in the relevant module parameter list.

Each module derives instance-dependent widths locally:

```systemverilog
localparam int PACKET_WORDS_W = $clog2(MAX_PACKET_WORDS + 1);
localparam int WORD_INDEX_W =
    (MAX_PACKET_WORDS <= 1) ? 1 : $clog2(MAX_PACKET_WORDS);
```

`packet_words` can represent zero and `MAX_PACKET_WORDS`. For the default maximum it is 13 bits, not 12 bits. Elaboration/startup checks reject `DATA_W < PRBS_W`, `PRBS_W != 31`, `MAX_PACKET_WORDS < 1`, and invalid counter widths.

## 3. Clock, reset and registered output

- `clk` is the future `proc_clk`.
- `rst` is active high, asynchronously asserted and synchronously released by the upstream reset synchronizer.
- Reset has priority over all events. A reset edge rejects/erases coincident handshake, commit, start, stop and clear requests.
- During reset, `m_axis_tvalid` is zero.
- `m_axis_tdata`, `m_axis_tvalid` and `m_axis_tlast` are registered. There is no combinational path from `m_axis_tready`, `start`, `stop` or `cfg_commit` to these outputs.
- An accepted start edge only loads initial state and enters running state. The first valid word appears in the following clock cycle.

The transfer events are:

```systemverilog
fire      = m_axis_tvalid && m_axis_tready;
tail_fire = m_axis_tvalid && m_axis_tready && m_axis_tlast;
```

Only `fire` consumes the visible word or advances sample state, word index and total transfer count. When `m_axis_tvalid && !m_axis_tready`, all visible payload and sideband state remains stable.

## 4. Formal top interface

The planned `m1_top` ports are grouped as follows. `PACKET_WORDS_W` is derived inside the module from `MAX_PACKET_WORDS`.

### Clock and command inputs

```systemverilog
input logic clk;
input logic rst;
input logic cfg_commit_i;
input logic start_i;
input logic stop_i;
input logic error_clear_i;
```

### Shadow configuration inputs

```systemverilog
input logic [2:0]                  shadow_mode_i;
input logic [DATA_W-1:0]           shadow_fixed_value_i;
input logic [DATA_W-1:0]           shadow_counter_init_i;
input logic [PRBS_W-1:0]           shadow_prbs_seed_i;
input logic [PACKET_WORDS_W-1:0]   shadow_packet_words_i;
input logic                        shadow_continuous_i;
input logic [CONFIG_VERSION_W-1:0] shadow_config_version_i;
```

The shadow bank is owned by the testbench in M1 and by a future control-plane adapter. It must be held coherent through the commit edge. `m1_top` atomically captures it into pending or active storage.

### AXI-Stream master

```systemverilog
output logic [DATA_W-1:0] m_axis_tdata;
output logic              m_axis_tvalid;
input  logic              m_axis_tready;
output logic              m_axis_tlast;
```

M1 omits `TKEEP`: all words are complete. A future 32-bit M2 DMA adapter shall drive `TKEEP=4'b1111` if the configured DMA interface exposes it.

### Status outputs

```systemverilog
output logic                        commit_accept_o;
output logic                        config_apply_o;
output logic                        commit_conflict_o;
output logic                        pending_valid_o;
output logic                        active_config_valid_o;
output logic [CONFIG_VERSION_W-1:0] active_config_version_o;
output logic                        busy_o;
output logic                        idle_o;
output logic                        stop_pending_o;
output logic [PACKET_SEQ_W-1:0]     packet_seq_o;
output logic [63:0]                 total_transfer_count_o;
output logic [PACKET_WORDS_W-1:0]   last_completed_words_o;
output logic [M1_ERROR_BITS-1:0]    sticky_error_o;
output logic [ERROR_COUNT_W-1:0]    error_count_o;
output logic [7:0]                  last_error_code_o;
```

`commit_accept_o` pulses when a valid commit is captured or directly applied. `config_apply_o` pulses only when active configuration changes.

## 5. Pattern definitions and advancement

Modes use a 3-bit field. Only these values are legal:

```text
0: COUNTER
1: FIXED
2: IMPULSE
3: PRBS31
```

### Counter

- Accepted start loads `counter_state = active.counter_init`.
- The visible word is the current counter state.
- Each `fire` increments it by one modulo `2^DATA_W`.
- Ordinary continuous packet boundaries do not reload it.
- An active configuration switch reloads the new `counter_init` for the next word.
- Stop followed by another accepted start reloads the current active initial value.

### Fixed

Every visible word equals active `fixed_value`.

### Impulse

- The first successful transfer of every packet is active `fixed_value`.
- All remaining successful transfers in that packet are zero.
- Packet-first state advances only on `fire` and resets at every packet boundary.

### PRBS31

The only supported algorithm is:

```systemverilog
logic [30:0] prbs_state;
logic        feedback;

feedback   = prbs_state[30] ^ prbs_state[27];
next_state = {prbs_state[29:0], feedback};
m_axis_tdata = {{(DATA_W-PRBS_W){1'b0}}, prbs_state};
```

The polynomial is `x^31 + x^28 + 1`; bit 30 is the MSB and bit 0 is the LSB. The current state is output before it advances. State advances only on `fire`.

- Accepted start loads active `prbs_seed`.
- Ordinary continuous packet boundaries do not reload it.
- An active configuration switch loads the new seed for the next word.
- Stop followed by accepted start reloads the current active seed.
- A zero seed is illegal only when the committed mode is PRBS31; that commit is rejected.

If internal `state_load` and `state_advance` are both asserted at a boundary, the current visible word has already completed its `fire` semantics, then load wins for the next visible word. This is required for a configuration switch at `tail_fire`.

DUT may use the package helper for PRBS next state. The scoreboard must contain an independent expression and must not call that helper.

Known-answer seed `31'h12345678` must produce:

```text
12345678 2468ACF0 48D159E0 11A2B3C0
23456780 468ACF00 0D159E01 1A2B3C03
```

## 6. Packet and sequence semantics

- Legal packet length is `1..MAX_PACKET_WORDS`.
- `TLAST` is high only on the word whose zero-based word index is `active.packet_words-1`.
- The word index advances only on `fire`.
- Length one produces `TVALID=1` and `TLAST=1` on its first word.
- `last_completed_words` updates to the active packet length on `tail_fire`.
- `packet_seq` is the number of packets completed since the most recent reset.
- It clears only on reset and increments once on every `tail_fire` modulo `2^PACKET_SEQ_W`.
- Stop, start, commit, configuration application and error clear do not clear it.

The current packet is associated with the pre-tail value. The first packet is sequence 0. The scoreboard compares sequence 0 while checking its words, then expects `packet_seq_o==1` immediately after its tail edge.

## 7. Configuration validity and commit

A commit can report every applicable validation error in the same cycle. It is valid only if:

- mode is one of 0 through 3;
- packet length is nonzero;
- packet length is not greater than `MAX_PACKET_WORDS`;
- PRBS31 mode has a nonzero seed.

An invalid commit changes neither active nor pending configuration and does not pulse `commit_accept_o` or `config_apply_o`.

Commit behavior uses the value of `pending_valid` before the edge:

| State/event | Result |
|---|---|
| idle, valid commit | Directly replace active; accept and apply pulse |
| idle, invalid commit | Reject; record all validation errors |
| busy non-tail, no old pending, valid commit | Capture one pending slot; accept pulse only |
| busy non-tail, old pending exists, any new commit | Reject new commit; old pending unchanged; conflict error |
| tail, old pending exists | Apply old pending; same-cycle new commit is rejected with conflict |
| tail, no old pending, valid same-cycle commit | Apply shadow directly at this boundary; accept and apply pulse |
| tail, no old pending, invalid same-cycle commit | Reject; retain old active; continuous operation may continue with old config |

Ordinary shadow changes without commit never affect pending or active state.

## 8. Single/continuous run semantics

Single mode sends exactly one packet per accepted start. It enters idle after `tail_fire`, even if a newly applied boundary configuration has `continuous=1`. A later start is required.

Continuous mode starts another packet without a forced empty cycle unless a stop is pending or the configuration active for the next packet has `continuous=0`.

At a continuous boundary:

- new active `continuous=0`: complete the old packet and enter idle; do not send an automatic single packet;
- new active `continuous=1`: the next cycle may present the new configuration's first word without a bubble;
- counter/PRBS load from the new initial state;
- fixed/impulse use the new fixed value immediately.

## 9. Same-cycle event table

All rows assume no reset unless stated. A handshake that is already true is always completed before command consequences are applied.

| Same-cycle events and pre-edge state | Data-path result | Configuration result | Run result | Error result |
|---|---|---|---|---|
| reset + any events | No transfer accepted; outputs reset | active/pending invalidated | idle | all error state cleared |
| ordinary `fire` | Consume word; advance pattern/index/count | none | remain in current packet | none |
| `tail_fire`, no commands | Complete word and packet; increment sequence | apply old pending if present | single -> idle; continuous follows resulting active mode | none |
| `cfg_commit`, idle | no transfer | valid -> direct active; invalid -> reject | unchanged | validation errors if invalid |
| `cfg_commit`, busy non-tail, no pending | current transfer, if any, completes | valid -> pending; invalid -> reject | unchanged | validation errors if invalid |
| `cfg_commit`, old pending exists | current transfer, if any, completes | reject new commit; preserve old pending | unchanged | commit conflict |
| `cfg_commit + tail_fire`, no old pending | complete old tail | valid -> direct boundary apply; invalid -> retain old active | single -> idle; continuous follows resulting active | validation errors only if invalid |
| `cfg_commit + tail_fire`, old pending | complete old tail | apply old pending; reject new commit | follows applied old pending unless stop | commit conflict |
| stop, continuous non-tail | current fire completes if present | none | set `stop_pending`; finish packet | none |
| stop + tail_fire, continuous | complete packet | process commit independently if present | enter idle regardless of resulting active mode | commit errors, if any |
| stop, idle or single run | current single fire completes if present | process commit independently if present | start is not accepted; single packet otherwise continues | illegal stop |
| start, idle, active valid, no commit/stop | none | none | accept; load state; first valid next cycle | none |
| start, busy | current fire completes if present | process commit/stop independently | start rejected | illegal busy start |
| start, idle, no active, no commit/stop | none | none | start rejected | no-active start |
| start + commit, idle | none | process commit normally | start suppressed, with no start-specific error | commit validation error if applicable |
| start + stop, idle | none | process commit if also present | start suppressed | illegal stop; plus commit errors if applicable |
| stop + commit, continuous non-tail | current fire completes if present | valid commit becomes pending unless conflict | set stop pending | commit error if applicable |
| stop + commit + tail_fire | complete packet | apply old pending or valid same-cycle commit per commit rules | enter idle | conflict/validation errors as applicable |
| error clear, no new error | data/config/run unaffected | unaffected | unaffected | clear sticky, count and last code |
| error clear + one or more new errors | data/config/run rules still apply | rules still apply | rules still apply | record all new sticky bits; count once; highest-priority last code |

## 10. Start and stop acceptance details

An accepted start is exactly:

```text
idle && active_config_valid && !cfg_commit && !stop
```

- `error_clear` does not prevent acceptance.
- A start suppressed by same-cycle commit or stop does not itself set a start error.
- Busy start always records `ERR_START_BUSY`.
- Idle start alone with no active configuration records `ERR_START_NO_ACTIVE`.

Stop is legal only while the source is running from a continuous-mode start. Non-tail stop latches `stop_pending`; tail stop enters idle immediately after completing that tail. Stop never cancels or truncates a transfer or packet.

## 11. Error aggregation

The frozen sticky categories and descending `last_error_code` priority are:

| Priority | Sticky bit | Last error code | Meaning |
|---:|---|---|---|
| 1 | `ERR_INTERNAL_STATE_BIT` | `ERR_INTERNAL_STATE` | illegal state-machine state |
| 2 | `ERR_INTERNAL_COUNT_BIT` | `ERR_INTERNAL_COUNT` | word index/length invariant violation |
| 3 | `ERR_COMMIT_CONFLICT_BIT` | `ERR_COMMIT_CONFLICT` | new commit while old pending exists |
| 4 | `ERR_CFG_MODE_BIT` | `ERR_CFG_MODE` | illegal mode |
| 5 | `ERR_CFG_PACKET_RANGE_BIT` | `ERR_CFG_PACKET_RANGE` | packet length greater than maximum |
| 6 | `ERR_CFG_PACKET_ZERO_BIT` | `ERR_CFG_PACKET_ZERO` | zero packet length |
| 7 | `ERR_CFG_PRBS_ZERO_BIT` | `ERR_CFG_PRBS_ZERO` | zero seed for valid PRBS31 mode |
| 8 | `ERR_START_BUSY_BIT` | `ERR_START_BUSY` | start while busy |
| 9 | `ERR_START_NO_ACTIVE_BIT` | `ERR_START_NO_ACTIVE` | standalone start without active config |
| 10 | `ERR_STOP_ILLEGAL_BIT` | `ERR_STOP_ILLEGAL` | stop while idle or in single run |

All errors present in a cycle set their sticky bits. `error_count` increments by one per cycle containing at least one error, regardless of the number of simultaneous errors, and saturates at all ones. `last_error_code` records the highest-priority error from that cycle.

If `error_clear` occurs with no error, it clears sticky bits, count and last code together. If any new error occurs, all new errors win over clear and are recorded; the previous sticky set is cleared first and then replaced by that cycle's errors. This gives clear-plus-event deterministic set dominance without preserving unrelated old sticky bits.

Error clear never changes active/pending configuration, packet sequence or stream state.

For the avoidance of ambiguity, when `error_clear_i` and one or more new error events are sampled together, `error_count_o` becomes exactly one after the edge. Clear first establishes zero and the current error-bearing cycle then contributes one. Sticky state becomes exactly the current event vector, and last code is the highest-priority current event. This rule is parameter-independent and is used by the status-unit and integrated scoreboards.

`m1_status_error` is a synthesizable status owner whose event-vector input is an internal module interface. The formal `m1_top` connects only real validation, command and invariant events from `m1_packet_source`; it does not expose that vector or any generic injection enable externally.

## 12. Verification independence

- The scoreboard advances only on `fire`.
- Scoreboard PRBS logic repeats the written XOR/shift equation independently and does not import the DUT helper.
- Protocol disturbance is permitted only in simulation wrappers/checkers. A negative checker test passes only if the checker detects the injected violation.
- Checker-generated protocol errors are not DUT error events.
- The formal `m1_top` has no generic test-error backdoor.

## 13. M1-B provisional run interface

M1-B implements only a non-terminating legal-config stream run. It does not implement packet length, packet sequence, commit, stop or error status. Its synthesizable module is `m1_axis_stream_source` with:

```systemverilog
input  logic              clk;
input  logic              rst;
input  logic              start_i;
input  logic [2:0]        mode_i;
input  logic [DATA_W-1:0] fixed_value_i;
input  logic [DATA_W-1:0] counter_init_i;
input  logic [PRBS_W-1:0] prbs_seed_i;
output logic [DATA_W-1:0] m_axis_tdata;
output logic              m_axis_tvalid;
input  logic              m_axis_tready;
output logic              m_axis_tlast;
output logic              running_o;
```

`m_axis_tlast` is tied to zero. `running_o` is ordinary run status, not a verification counter or backdoor. M1-B accepts only legal modes and a nonzero PRBS seed; illegal run-configuration behavior is undefined and unverified until the later configuration/error stage.

The M1-B events are combinational conditions sampled at a rising edge:

```systemverilog
accepted_start_event = !rst && !running_q && start_i;
axis_fire             = !rst && m_axis_tvalid && m_axis_tready;
pattern_load          = accepted_start_event;
pattern_advance       = axis_fire;
```

At accepted-start rising edge K, the source simultaneously:

- captures mode, fixed value, counter initial value and PRBS seed into run registers;
- presents the same pre-edge external values to the pattern engine load inputs;
- loads the output slot from a direct `start_initial_data` function of those external values;
- sets running and `TVALID` after the edge.

The pre-edge `TVALID` is zero, so K is not a successful-transfer event. With `TREADY=1`, the earliest successful transfer is sampled at K+1.

The pattern engine provides current-state data and one-advance next-state data. Before a successful-transfer edge the output slot contains current-state data. On that edge the current word is consumed, the engine advances once, and the output slot loads `next_data_o` calculated from the same pre-edge state. After the edge both engine state and output slot represent the next word. This prevents a repeated old word while retaining one-word-per-cycle throughput.

During a run all pattern inputs use captured run configuration. Only the accepted-start edge selects external inputs so that engine load and direct first-word loading use exactly the same configuration. External configuration changes and unaccepted starts do not alter the run.

Reset asynchronously clears running, valid and data. After reset release, data remains zero until another accepted start. There is no M1-B stop; reset is the only return to idle.

## 14. M1-C packet-source interface and ownership

M1-C introduces synthesizable `m1_packet_source`. Its only configuration-state owner is one packed `run_config_q` containing `mode`, `fixed_value`, `counter_init`, `prbs_seed`, `packet_words` and `continuous`. The packet index, pattern engine and output-slot logic read this same owner; no field has a parallel run register.

The M1-C interface extends the legal-config M1-B start interface with:

```systemverilog
input  logic [PACKET_WORDS_W-1:0] packet_words_i;
input  logic                      continuous_i;
output logic                      running_o;
output logic [PACKET_SEQ_W-1:0]   packet_seq_o;
```

Only legal `mode`, nonzero PRBS seed when applicable, and `packet_words` in `1..MAX_PACKET_WORDS` are supplied in M1-C. Runtime validation and error reporting remain M1-E work.

The M1-C sampled conditions are:

```systemverilog
accepted_start_event = !rst && !running_q && start_i;
axis_fire             = !rst && m_axis_tvalid && m_axis_tready;
tail_fire             = axis_fire && m_axis_tlast;
```

On accepted-start rising edge K, `run_config_q` captures the complete external configuration, the pattern engine loads from those same pre-edge external values, packet index becomes zero, and the output slot registers the first word and `TLAST=(packet_words_i==1)`. K itself is not a successful transfer. All later packet/data decisions use `run_config_q` only.

The word index is the zero-based position of the currently registered output word. It changes only on a successful-transfer edge. A non-tail transfer increments it and loads the next word. A real `tail_fire` increments `packet_seq_o`; a stalled tail changes no packet, pattern, sequence, run or output-slot state.

For single mode, `tail_fire` clears running and the whole output slot. For continuous mode, `tail_fire` establishes index zero and the first registered word of the next packet without an empty cycle. Counter and PRBS use the once-advanced state across an ordinary boundary, fixed remains fixed, and impulse explicitly reloads the per-packet first-word presentation. `packet_seq_o` clears only on reset and otherwise wraps naturally.

## 15. M1-D ownership evolution and reset values

M1-D replaces the M1-C `run_config_q` object in place with exactly one `active_config_q` and one optional `pending_config_q`, both of the same complete packed type. There is no surviving parallel run-config bank. External shadow inputs are captured atomically only by a legal commit. Packetizer, pattern, TLAST and run control read `active_config_q` exclusively.

Reset sets `active_config_valid_o=0`, `active_config_version_o=0`, `pending_valid_o=0`, `stop_pending_o=0`, `packet_seq_o=0`, transfer count zero and idle output state. Reset does not synthesize a default valid active configuration. A legal idle commit atomically sets all active fields, version and valid, and pulses both commit-accept and config-apply.

For M1-D validation, a shadow configuration is legal exactly when mode is 0..3, packet length is `1..MAX_PACKET_WORDS`, and PRBS mode has a nonzero seed. M1-D rejects invalid commits without state change; M1-E adds their error records.

At a real tail transfer, the pre-edge active configuration identifies the packet that completed. If an old pending configuration exists it is the only configuration applied, and any same-edge commit conflicts. Otherwise a legal same-edge commit is applied directly. The applied packed object supplies next data, next TLAST, next continuous decision and active version on the same edge.

An accepted start is:

```systemverilog
!rst && !running_q && active_config_valid_q &&
!cfg_commit_i && !stop_i && start_i
```

Stop is state-changing only for a currently continuous run. A legal non-tail request sets `stop_pending`; a legal tail request or prior pending request enters idle only on `tail_fire`. Stop and commit are evaluated independently, so a configuration may be captured/applied at the same boundary at which stop returns the stream to idle.

## 16. M1-E error/status semantics

`m1_packet_source` produces an internal ten-bit real-event vector; only `m1_top` connects it to `m1_status_error`. The formal top does not expose the event vector or any error-injection port. Invalid mode, packet range/zero, zero PRBS seed, pending conflict, busy/no-active start, illegal stop and two internal invariants have the fixed package bit/code mapping and priority documented above.

One or more events sampled in one clock count as one error cycle. Sticky bits OR all current categories. `last_error_code` selects the highest-priority current category. A clear-only cycle clears sticky/count/code. Clear with one or more current events gives current events priority: sticky becomes exactly the current vector, count becomes exactly one, and last code is selected from the current vector. The count saturates at all ones.

Accepted gate `m1_20260726_204524_975_8278427a` dynamically verified the status unit and formal top together with all M1-A through M1-D regressions.

## 17. M1-F verification contract

M1-F adds no synthesizable functional behavior. Its randomized scoreboard is an external reference model: it maintains its own shadow/active/pending configuration, versions, run/stop state, word index, counter/PRBS/impulse expectation, AXI slot, packet sequence and error status. It neither calls the DUT PRBS helper nor reads DUT internal state for expected values.

The frozen nonzero random seeds are `13579BDF`, `2468ACE1` and `C001D00D`. Seed `13579BDF` is executed twice from reset. Reproducibility requires identical stimulus/control hashes, ready hash, transfer/packet/stall/error statistics and final formal status; marker equality alone is insufficient.

Random tests have a finite cycle limit, global watchdog and no-progress watchdog. They randomize ready, legal and illegal shadow configurations, every command, packet length, mode, single/continuous selection, version, reset and tail-stall length. A failed run prints recent control/transfer history and the reference active/pending versions and cannot create a PASS sentinel.

Checker-negative tests drive only a simulation wrapper around a standalone protocol checker. Detection of injected stall/data/TLAST/valid, boundary and sequence faults proves checker sensitivity only; it is never reported as a DUT error-status event and introduces no fault logic into `m1_top`.

Accepted gate `m1_20260726_212349_551_efe631c4` passed all 19 M1-F directed cases and all 56 preceding cases. Its repeated `13579BDF` signatures are byte-identical.

## 18. M1-G formal build contract

`m1_top` is the only formal synthesis top. Its ports are exactly the clock/reset, shadow configuration, command, AXI-Stream and status interfaces listed in Section 4; `commit_conflict_o` is a formal status pulse. Transfer and last-completed-word counters are formal observability status, not test-only controls. The top contains no error injection, protocol disturbance, debug command or verification enable.

The M1-G synthesis target is the previously frozen M0 part `xc7z020clg400-2` under Vivado 2019.1. The gate performs RTL elaboration and OOC synthesis only; it does not create a bitstream, board project, XDC or hardware connection. Source and synthesized-netlist audits must find one `active_config_q` owner, no `run_config_q`, an unconstrained 32-bit version input/output path, and no combinational TREADY-to-output path in RTL.

`M1_ALL_PASS` may be generated only by a fresh M1-G RUN_ID containing every M1-A through M1-F simulation, the same-seed signature comparison and successful `m1_top` synthesis. Historical stage evidence is development history, not a substitute.

Final gate `m1_20260726_223056_514_ca9c6e5d` met this contract: 75 simulation cases, one synthesis case, 76 independent sentinels, exact repeat signature match, and the complete marker chain through `M1_ALL_PASS`.
