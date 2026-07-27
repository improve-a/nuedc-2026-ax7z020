# M1 Verification Matrix

## 1. Traceability rules

Each required case runs independently and must produce its exact marker in its own raw log. `M1_ALL_PASS` is reserved for the future M1-G aggregate and must not be emitted during M1-A. Seeds are written in hexadecimal and are part of the reproducibility record.

`PW` means `packet_words`; `S` means single mode and `C` continuous mode. For command/error-only cases, stream fields are `N/A`.

## 2. Required-case matrix

| Case ID | Requirement covered | Pattern | PW | Run | TREADY | Seed | Command timing | Expected packets | Expected fires | Expected error | PASS marker | Raw log name |
|---|---|---:|---:|:---:|---|---|---|---:|---:|---|---|---|
| TC01_ALWAYS_READY_COUNTER | 1 always ready | counter | 8 | S | always 1 | none | commit, then start | 1 | 8 | none | `TC01_ALWAYS_READY_COUNTER_PASS` | `TC01_ALWAYS_READY_COUNTER.log` |
| TC02_PERIODIC_BACKPRESSURE_COUNTER | 2 periodic backpressure | counter | 16 | S | 3 high/2 low | none | commit, then start | 1 | 16 | none | `TC02_PERIODIC_BACKPRESSURE_COUNTER_PASS` | `TC02_PERIODIC_BACKPRESSURE_COUNTER.log` |
| TC03_RANDOM_BACKPRESSURE_COUNTER_SEED_1 | 3 random ready | counter | 31 | S | random | `1A2B3C4D` | commit, then start | 1 | 31 | none | `TC03_RANDOM_BACKPRESSURE_COUNTER_SEED_1_PASS` | `TC03_RANDOM_BACKPRESSURE_COUNTER_SEED_1.log` |
| TC04_LONG_STALL_OUTPUT_STABILITY | 4,31 long stall/stability | counter | 8 | S | 64-cycle low after first valid | none | commit, start, stall | 1 | 8 | none | `TC04_LONG_STALL_OUTPUT_STABILITY_PASS` | `TC04_LONG_STALL_OUTPUT_STABILITY.log` |
| TC05_PACKET_WORDS_1 | 5,7 length one/minimum | impulse | 1 | S | always 1 | none | commit, then start | 1 | 1 | none | `TC05_PACKET_WORDS_1_PASS` | `TC05_PACKET_WORDS_1.log` |
| TC06_REGULAR_PACKET_LENGTH | 6 regular length | counter | 17 | S | always 1 | none | commit, then start | 1 | 17 | none | `TC06_REGULAR_PACKET_LENGTH_PASS` | `TC06_REGULAR_PACKET_LENGTH.log` |
| TC07_PACKET_WORDS_MAX | 8 maximum length | counter | 4096 | S | periodic | none | commit, then start | 1 | 4096 | none | `TC07_PACKET_WORDS_MAX_PASS` | `TC07_PACKET_WORDS_MAX.log` |
| TC08_REPEATED_SINGLE_STARTS | 9 repeated single packets | counter | 4 | S | always 1 | none | five accepted starts | 5 | 20 | none | `TC08_REPEATED_SINGLE_STARTS_PASS` | `TC08_REPEATED_SINGLE_STARTS.log` |
| TC09_CONTINUOUS_PACKETS | 10 continuous mode | counter | 4 | C | always 1 | none | start; stop on packet 3 tail | 3 | 12 | none | `TC09_CONTINUOUS_PACKETS_PASS` | `TC09_CONTINUOUS_PACKETS.log` |
| TC10_CONTINUOUS_NO_BUBBLE | 11 no forced bubble | counter | 4 | C | always 1 | none | observe three boundaries | 3 | 12 | none | `TC10_CONTINUOUS_NO_BUBBLE_PASS` | `TC10_CONTINUOUS_NO_BUBBLE.log` |
| TC11_RESET_WHILE_RUNNING | 12 busy reset | counter | 8 | S | always 1 | none | reset after 3 fires; recommit/start | 1 after reset | 3 discarded + 8 | none | `TC11_RESET_WHILE_RUNNING_PASS` | `TC11_RESET_WHILE_RUNNING.log` |
| TC12_RESET_WHILE_IDLE | 13 idle reset | fixed | 4 | S | always 1 | none | idle reset, recommit/start | 1 | 4 | none | `TC12_RESET_WHILE_IDLE_PASS` | `TC12_RESET_WHILE_IDLE.log` |
| TC13_SHADOW_WRITE_MID_PACKET | 14 shadow write without commit | fixed | 8 | S | periodic | none | change shadow after fire 2 | 1 | 8 | none | `TC13_SHADOW_WRITE_MID_PACKET_PASS` | `TC13_SHADOW_WRITE_MID_PACKET.log` |
| TC14_COMMIT_MID_PACKET | 15 mid-packet commit | counter -> fixed | 4 | C | always 1 | none | commit new config after fire 2 | 2 | 8 | none | `TC14_COMMIT_MID_PACKET_PASS` | `TC14_COMMIT_MID_PACKET.log` |
| TC15_ATOMIC_APPLY_NEXT_PACKET | 16 atomic boundary apply | counter -> PRBS | 4 | C | periodic | none | commit after fire 1 | 2 | 8 | none | `TC15_ATOMIC_APPLY_NEXT_PACKET_PASS` | `TC15_ATOMIC_APPLY_NEXT_PACKET.log` |
| TC16_PENDING_COMMIT_CONFLICT | 17 multiple pending commits | counter | 4 | C | periodic | none | two commits before tail | 2 | 8 | commit conflict | `TC16_PENDING_COMMIT_CONFLICT_PASS` | `TC16_PENDING_COMMIT_CONFLICT.log` |
| TC17_ALL_PATTERN_SWITCHES | 18 mode switching | all four | 4 | S | always 1 | none | commit/start each mode | 4 | 16 | none | `TC17_ALL_PATTERN_SWITCHES_PASS` | `TC17_ALL_PATTERN_SWITCHES.log` |
| TC18_FIXED_CODE | 19 fixed code | fixed | 8 | S | always 1 | none | load and advance | 1 model packet | 8 model advances | none | `TC18_FIXED_CODE_PASS` | `TC18_FIXED_CODE.log` |
| TC19_COUNTER | 20 counter | counter | 8 | C model | always 1 | none | load once; cross model boundary | 2 model packets | 8 model advances | none | `TC19_COUNTER_PASS` | `TC19_COUNTER.log` |
| TC20_IMPULSE | 21 impulse | impulse | 4 | C model | always 1 | none | packet-first on words 0 and 4 | 2 model packets | 8 model advances | none | `TC20_IMPULSE_PASS` | `TC20_IMPULSE.log` |
| TC21_PRBS31 | 22 PRBS | PRBS31 | 8 | C model | always 1 | `00000001` | load once; advance 8 | 1 model packet | 8 model advances | none | `TC21_PRBS31_PASS` | `TC21_PRBS31.log` |
| TC22_INVALID_MODE | 23 illegal mode | illegal 7 | 4 | S | N/A | none | commit | 0 | 0 | cfg mode | `TC22_INVALID_MODE_PASS` | `TC22_INVALID_MODE.log` |
| TC23_PACKET_WORDS_ZERO | 24 zero length | counter | 0 | S | N/A | none | commit | 0 | 0 | cfg packet zero | `TC23_PACKET_WORDS_ZERO_PASS` | `TC23_PACKET_WORDS_ZERO.log` |
| TC24_PACKET_WORDS_RANGE | 25 over maximum | counter | 4097 | S | N/A | none | commit | 0 | 0 | cfg packet range | `TC24_PACKET_WORDS_RANGE_PASS` | `TC24_PACKET_WORDS_RANGE.log` |
| TC25_PRBS_ZERO_SEED | 26 zero PRBS seed | PRBS31 | 4 | S | N/A | `00000000` | commit | 0 | 0 | cfg PRBS zero | `TC25_PRBS_ZERO_SEED_PASS` | `TC25_PRBS_ZERO_SEED.log` |
| TC26_START_WHILE_BUSY | 27 busy start | counter | 8 | S | periodic | none | start after fire 2 | 1 | 8 | start busy | `TC26_START_WHILE_BUSY_PASS` | `TC26_START_WHILE_BUSY.log` |
| TC27_STATUS_SINGLE_EVENT | 28 status event unit test | N/A | N/A | N/A | N/A | none | one real internal event input | 0 | 0 | selected event | `TC27_STATUS_SINGLE_EVENT_PASS` | `TC27_STATUS_SINGLE_EVENT.log` |
| TC28_ERROR_CLEAR | 29 clear errors | N/A | N/A | N/A | N/A | none | event, then clear | 0 | 0 | cleared | `TC28_ERROR_CLEAR_PASS` | `TC28_ERROR_CLEAR.log` |
| TC29_CLEAR_WITH_NEW_ERROR | 30 event priority over clear | N/A | N/A | N/A | N/A | none | clear + event same edge | 0 | 0 | new event retained | `TC29_CLEAR_WITH_NEW_ERROR_PASS` | `TC29_CLEAR_WITH_NEW_ERROR.log` |
| TC30_STALL_ASSERTIONS | 31 stall stability assertion | fixed | 8 | S | random/long | `31415926` | stall while valid | 1 | 8 | none | `TC30_STALL_ASSERTIONS_PASS` | `TC30_STALL_ASSERTIONS.log` |
| TC31_TLAST_BOUNDARIES | 32 exact TLAST | counter | 1,2,17,4096 | S | mixed | none | four configurations | 4 | 4116 | none | `TC31_TLAST_BOUNDARIES_PASS` | `TC31_TLAST_BOUNDARIES.log` |
| TC32_DATA_SEQUENCE_INTEGRITY | 33 no duplicate/loss/reorder | counter | 257 | S | random | `27182818` | commit/start | 1 | 257 | none | `TC32_DATA_SEQUENCE_INTEGRITY_PASS` | `TC32_DATA_SEQUENCE_INTEGRITY.log` |
| TC33_WATCHDOG_DETECTS_HANG | 34 watchdog self-test | fixed | 4 | S | permanently low | none | expect checker timeout | 0 | 0 | checker must detect | `TC33_WATCHDOG_DETECTS_HANG_PASS` | `TC33_WATCHDOG_DETECTS_HANG.log` |
| TC34_FIXED_SEED_REPEAT_A | 35 reproducible seed A | counter | 64 | S | random | `55AA1234` | commit/start | 1 | 64 | none | `TC34_FIXED_SEED_REPEAT_A_PASS` | `TC34_FIXED_SEED_REPEAT_A.log` |
| TC35_FIXED_SEED_REPEAT_B | 35 reproducible seed B | counter | 64 | S | random | `55AA1234` | identical repeat | 1 | 64 | none; trace equals A | `TC35_FIXED_SEED_REPEAT_B_PASS` | `TC35_FIXED_SEED_REPEAT_B.log` |
| TC36_RANDOM_SEED_REGRESSION | 36 different seeds | counter | 64 | S | random | `00000001,DEADBEEF,7FFFFFFF` | three subruns | 3 | 192 | none | `TC36_RANDOM_SEED_REGRESSION_PASS` | `TC36_RANDOM_SEED_REGRESSION.log` |

## 3. Mandatory concurrency and known-answer cases

| Case ID | Requirement covered | Pattern | PW | Run | TREADY | Seed | Command timing | Expected packets | Expected fires | Expected error | PASS marker | Raw log name |
|---|---|---:|---:|:---:|---|---|---|---:|---:|---|---|---|
| TC37_START_STOP_IDLE | start + stop | fixed | 4 | S | always 1 | none | idle start+stop | 0 | 0 | illegal stop only | `TC37_START_STOP_IDLE_PASS` | `TC37_START_STOP_IDLE.log` |
| TC38_START_COMMIT_IDLE | start + commit | counter | 4 | S | always 1 | none | idle start+valid commit | 0 | 0 | none; start suppressed | `TC38_START_COMMIT_IDLE_PASS` | `TC38_START_COMMIT_IDLE.log` |
| TC39_STOP_COMMIT_MID_PACKET | stop + commit | counter -> fixed | 4 | C | periodic | none | both after fire 1 | 1 | 4 | none | `TC39_STOP_COMMIT_MID_PACKET_PASS` | `TC39_STOP_COMMIT_MID_PACKET.log` |
| TC40_STOP_ON_TAIL | stop + tail | counter | 4 | C | always 1 | none | stop with tail fire | 1 | 4 | none | `TC40_STOP_ON_TAIL_PASS` | `TC40_STOP_ON_TAIL.log` |
| TC41_COMMIT_ON_TAIL_NO_PENDING | commit + tail, no pending | counter -> PRBS | 4 | C | always 1 | `12345678` | valid commit with tail | 2 | 8 | none | `TC41_COMMIT_ON_TAIL_NO_PENDING_PASS` | `TC41_COMMIT_ON_TAIL_NO_PENDING.log` |
| TC42_COMMIT_ON_TAIL_WITH_PENDING | commit + tail, old pending | counter -> fixed | 4 | C | periodic | none | old pending; new commit at tail | 2 | 8 | commit conflict | `TC42_COMMIT_ON_TAIL_WITH_PENDING_PASS` | `TC42_COMMIT_ON_TAIL_WITH_PENDING.log` |
| TC43_STOP_COMMIT_TAIL | stop + commit + tail | counter -> fixed | 4 | C | always 1 | none | all three on tail | 1 | 4 | none | `TC43_STOP_COMMIT_TAIL_PASS` | `TC43_STOP_COMMIT_TAIL.log` |
| TC44_RESET_WITH_COMMANDS | reset + any command | fixed | 4 | S | always 1 | none | reset+commit+start+stop+clear | 0 | 0 | reset clears/rejects all | `TC44_RESET_WITH_COMMANDS_PASS` | `TC44_RESET_WITH_COMMANDS.log` |
| TC45_MULTI_ERROR_AGGREGATION | simultaneous errors | N/A | N/A | N/A | N/A | none | two events; repeat with clear | 0 | 0 | both sticky, count +1, priority code | `TC45_MULTI_ERROR_AGGREGATION_PASS` | `TC45_MULTI_ERROR_AGGREGATION.log` |
| TC46_PRBS31_KNOWN_ANSWER | required PRBS KAT | PRBS31 | 8 model | S model | always 1 | `12345678` | load once; 8 advances | 1 model packet | 8 model advances | none | `TC46_PRBS31_KNOWN_ANSWER_PASS` | `TC46_PRBS31_KNOWN_ANSWER.log` |
| TC47_CONFIG_SWITCH_RELOAD | new active data on next cycle | counter/PRBS/fixed/impulse | 4 | C | always 1 | `12345678` | boundary apply four variants | 8 | 32 | none | `TC47_CONFIG_SWITCH_RELOAD_PASS` | `TC47_CONFIG_SWITCH_RELOAD.log` |
| TC48_CONTINUOUS_TO_SINGLE | new continuous=0 | counter -> fixed | 4 | C | always 1 | none | boundary commit continuous=0 | 1 | 4 | none; enter idle | `TC48_CONTINUOUS_TO_SINGLE_PASS` | `TC48_CONTINUOUS_TO_SINGLE.log` |
| TC49_SINGLE_TO_CONTINUOUS | single applying continuous=1 | counter -> PRBS | 4 | S | always 1 | `12345678` | boundary commit continuous=1 | 1 | 4 | none; remain idle | `TC49_SINGLE_TO_CONTINUOUS_PASS` | `TC49_SINGLE_TO_CONTINUOUS.log` |

## 4. M1-A execution subset

M1-A implements and runs only the stateless/mode-state engine cases needed before the AXI output stage:

```text
TC17_ALL_PATTERN_SWITCHES
TC18_FIXED_CODE
TC19_COUNTER
TC20_IMPULSE
TC21_PRBS31
TC46_PRBS31_KNOWN_ANSWER
```

These cases verify mode data, explicit load/advance behavior, counter/PRBS continuity across a modeled packet boundary, impulse restart per packet, and the PRBS known answer. They do not emit `M1_ALL_PASS`, `M1_BACKPRESSURE_PASS`, `M1_PACKETIZER_PASS`, `M1_CONFIG_COMMIT_PASS` or `M1_ERROR_STATUS_PASS`.

## 5. Aggregate marker gates

- `M1_TEST_PATTERN_PASS`: all M1-A case logs and sentinels exist.
- `M1_BACKPRESSURE_PASS`: all ready/stability cases exist and pass.
- `M1_PACKETIZER_PASS`: all length, `TLAST`, single/continuous cases exist and pass.
- `M1_CONFIG_COMMIT_PASS`: all commit/concurrency/config-switch cases exist and pass.
- `M1_ERROR_STATUS_PASS`: all real error and status-unit cases exist and pass.
- `M1_RANDOM_REGRESSION_PASS`: fixed-repeat and multi-seed logs exist and pass.
- `M1_ALL_PASS`: every required Case ID in this document has a real independent PASS log and sentinel.

## 6. M1-B directed matrix

All drivers change configuration, start and ready at a falling edge or another explicit off-edge point. Scoreboard consumption occurs only at rising edges that sample `!rst && TVALID && TREADY`. `Expected stalls` counts rising edges that sample `TVALID && !TREADY`; random cases compare deterministic statistics and ready signatures generated from the recorded seed.

| Case ID | Purpose | Mode/configuration | TREADY strategy | Seed | Target transfers | Expected data | Expected stalls | Reset/start timing | PASS marker | Raw log |
|---|---|---|---|---|---:|---|---|---|---|---|
| M1B_TC01_ALWAYS_READY_COUNTER | counter order and start-load alignment | counter init `10203040` | high before start | none | 16 | init through init+15 | 0 | one-cycle start pulse | `M1B_TC01_ALWAYS_READY_COUNTER_PASS` | `M1B_TC01_ALWAYS_READY_COUNTER.log` |
| M1B_TC02_ALWAYS_READY_PRBS | PRBS order and start-load alignment | PRBS seed `12345678` | high before start | none | 16 | independent PRBS31 model | 0 | one-cycle start pulse | `M1B_TC02_ALWAYS_READY_PRBS_PASS` | `M1B_TC02_ALWAYS_READY_PRBS.log` |
| M1B_TC03_PERIODIC_BACKPRESSURE | handshake-only advancement | counter init `01020304` | 3 high/2 low | none | 24 | contiguous counter | deterministic, nonzero | start while ready low | `M1B_TC03_PERIODIC_BACKPRESSURE_PASS` | `M1B_TC03_PERIODIC_BACKPRESSURE.log` |
| M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED | random stall and same-seed repeat | counter init `31415926` | LFSR ready, repeated twice | `55AA1234` | 128 total | two identical 64-word runs | repeated runs equal | reset/start between repeats | `M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED_PASS` | `M1B_TC04_RANDOM_BACKPRESSURE_FIXED_SEED.log` |
| M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED | second-seed regression | PRBS seed `2468ACE1` | LFSR ready | `DEADBEEF` | 64 | independent PRBS31 model | deterministic, nonzero | one start | `M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED_PASS` | `M1B_TC05_RANDOM_BACKPRESSURE_SECOND_SEED.log` |
| M1B_TC06_LONG_STALL_STABILITY | unlimited output holding | counter init `89ABCDEF` | low 128 cycles, then high | none | 8 | contiguous counter | exactly 128 | start before long stall | `M1B_TC06_LONG_STALL_STABILITY_PASS` | `M1B_TC06_LONG_STALL_STABILITY.log` |
| M1B_TC07_BACK_TO_BACK_THROUGHPUT | one transfer per cycle | counter init `00001000` | always high | none | 32 | contiguous counter | 0 | start then uninterrupted run | `M1B_TC07_BACK_TO_BACK_THROUGHPUT_PASS` | `M1B_TC07_BACK_TO_BACK_THROUGHPUT.log` |
| M1B_TC08_RESET_WHILE_STREAMING | reset cancels active output | counter, two distinct inits | always high | none | 12 total | 4 old then 8 restarted | 0 | reset after 4 transfers | `M1B_TC08_RESET_WHILE_STREAMING_PASS` | `M1B_TC08_RESET_WHILE_STREAMING.log` |
| M1B_TC09_RESET_WHILE_STALLED | reset clears held valid/data | PRBS, two distinct seeds | high for 2, low for >=8, reset, high | none | 10 total | 2 old then 8 restarted | at least 8 | reset during held valid | `M1B_TC09_RESET_WHILE_STALLED_PASS` | `M1B_TC09_RESET_WHILE_STALLED.log` |
| M1B_TC10_MIDCYCLE_READY_TOGGLE | no observable ready-to-output combinational path | fixed `A55A3CC3` | mid-cycle low-to-high toggle | none | 8 | fixed value | 0 sampled stalls | ready changes away from edge | `M1B_TC10_MIDCYCLE_READY_TOGGLE_PASS` | `M1B_TC10_MIDCYCLE_READY_TOGGLE.log` |
| M1B_TC11_FIXED_CODE_BACKPRESSURE | captured fixed value under stalls | fixed `C0DEC0DE` | 2 high/3 low | none | 16 | captured fixed value | deterministic, nonzero | one start | `M1B_TC11_FIXED_CODE_BACKPRESSURE_PASS` | `M1B_TC11_FIXED_CODE_BACKPRESSURE.log` |
| M1B_TC12_IMPULSE_BACKPRESSURE | first accepted word only is impulse | impulse `7FFF0001` | periodic/random mix | `13579BDF` | 16 | fixed then fifteen zeros | nonzero | one start | `M1B_TC12_IMPULSE_BACKPRESSURE_PASS` | `M1B_TC12_IMPULSE_BACKPRESSURE.log` |
| M1B_TC13_START_WHILE_RUNNING_IGNORED | pulse and held-high start suppression | counter, then impulse | always high | none | 32 total | uninterrupted sequences | 0 | running pulse; reset; start high >=3 edges | `M1B_TC13_START_WHILE_RUNNING_IGNORED_PASS` | `M1B_TC13_START_WHILE_RUNNING_IGNORED.log` |
| M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED | atomic run configuration capture | fixed, then counter | always high | none | 32 total | original captured configs | 0 | alter all external config after transfer 4 | `M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED_PASS` | `M1B_TC14_RUNTIME_CONFIG_CHANGE_IGNORED.log` |
| M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER | exact K/K+1 timing | counter init `76543210` | high before start | none | 8 | init through init+7 | 0 | verify K has no transfer, K+1 first transfer | `M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER_PASS` | `M1B_TC15_READY_HIGH_DURING_START_NO_EARLY_TRANSFER.log` |

M1-B aggregation may emit only `M1_BACKPRESSURE_PASS` and `M1_B_ALL_PASS`. Because M1-B adds `next_data_o` to `m1_pattern_engine`, the accepted M1-B RUN_ID must first rerun all six M1-A cases and contain `M1_A_ALL_PASS`. It must not emit `M1_PACKETIZER_PASS`, `M1_CONFIG_COMMIT_PASS`, `M1_ERROR_STATUS_PASS` or `M1_ALL_PASS`.

## 7. M1-C directed matrix

M1-C uses legal direct-start configuration only. Every entry has its own xsim log and sentinel; packet completion means a rising edge sampling `!rst && TVALID && TREADY && TLAST`.

| Case ID | Purpose/configuration | TREADY | Target packets/fires | Required observations | PASS marker | Raw log |
|---|---|---|---:|---|---|---|
| M1C_TC01_LEN1_SINGLE | counter, PW=1, single | high before start | 1/1 | first word has TLAST; K is not a transfer; then idle | `M1C_TC01_LEN1_SINGLE_PASS` | `M1C_TC01_LEN1_SINGLE.log` |
| M1C_TC02_LEN2_SINGLE_PRBS | PRBS seed `12345678`, PW=2, single | always high | 1/2 | two independent PRBS words; TLAST only on word 2 | `M1C_TC02_LEN2_SINGLE_PRBS_PASS` | `M1C_TC02_LEN2_SINGLE_PRBS.log` |
| M1C_TC03_MAX4096_SINGLE | counter, PW=4096, single | always high | 1/4096 | exact maximum length, one tail, no width truncation | `M1C_TC03_MAX4096_SINGLE_PASS` | `M1C_TC03_MAX4096_SINGLE.log` |
| M1C_TC04_CONT_COUNTER_NO_BUBBLE | counter, PW=4, continuous | always high | 4/16 | contiguous counter and four packets with no boundary bubble | `M1C_TC04_CONT_COUNTER_NO_BUBBLE_PASS` | `M1C_TC04_CONT_COUNTER_NO_BUBBLE.log` |
| M1C_TC05_CONT_PRBS_PERIODIC_BP | PRBS seed `2468ACE1`, PW=5, continuous | 3 high/2 low | 3/15 | PRBS continuity across tails; stall stability | `M1C_TC05_CONT_PRBS_PERIODIC_BP_PASS` | `M1C_TC05_CONT_PRBS_PERIODIC_BP.log` |
| M1C_TC06_CONT_IMPULSE_RESET | impulse `7FFF0001`, PW=4, continuous | always high | 3/12 | fixed first word and three zero words in every packet | `M1C_TC06_CONT_IMPULSE_RESET_PASS` | `M1C_TC06_CONT_IMPULSE_RESET.log` |
| M1C_TC07_FIXED_RANDOM_BP | fixed `C0DEC0DE`, PW=7, single, seed `6D2B79F5` | deterministic random | 1/7 | fixed data/TLAST stable and nonzero stall count | `M1C_TC07_FIXED_RANDOM_BP_PASS` | `M1C_TC07_FIXED_RANDOM_BP.log` |
| M1C_TC08_STALLED_TAIL | counter, PW=4, continuous | tail low for 128 edges | 2/8 | held TLAST/data; no early sequence increment or next packet | `M1C_TC08_STALLED_TAIL_PASS` | `M1C_TC08_STALLED_TAIL.log` |
| M1C_TC09_RESET_MID_PACKET | counter, PW=8, single | always high | 1/11 total | reset after 3 old fires clears run/sequence; restart completes 8 | `M1C_TC09_RESET_MID_PACKET_PASS` | `M1C_TC09_RESET_MID_PACKET.log` |
| M1C_TC10_RESET_STALLED_TAIL | PRBS, PW=2, continuous | stall on tail then reset | 1/3 total | reset clears held tail and sequence; restart completes one packet | `M1C_TC10_RESET_STALLED_TAIL_PASS` | `M1C_TC10_RESET_STALLED_TAIL.log` |

M1-C gate reruns all M1-A and M1-B cases in the same RUN_ID because the packet output path is new. Only after all 31 sentinels exist may it emit `M1_PACKETIZER_PASS` and `M1_C_ALL_PASS`; it must not emit later-stage or overall markers.

## 8. M1-D directed matrix

| Case ID | Primary requirements | Key sequence | Expected result | PASS marker | Raw log |
|---|---|---|---|---|---|
| M1D_TC01_IDLE_COMMIT_START | idle commit, version, start suppression | valid commit+start; then standalone start | commit applies version `11`; coincident start suppressed; later single packet runs | `M1D_TC01_IDLE_COMMIT_START_PASS` | `M1D_TC01_IDLE_COMMIT_START.log` |
| M1D_TC02_PENDING_APPLY_SHADOW_ISOLATION | mid-packet pending, shadow isolation | continuous counter; commit fixed v22; mutate shadow | old packet completes; pending v22—not later shadow—starts next packet | `M1D_TC02_PENDING_APPLY_SHADOW_ISOLATION_PASS` | `M1D_TC02_PENDING_APPLY_SHADOW_ISOLATION.log` |
| M1D_TC03_STALLED_TAIL_PENDING_CONFLICT | stalled tail and conflict | stall TLAST; first commit; second commit | no apply/sequence change while stalled; old pending applies on real tail; second conflicts | `M1D_TC03_STALLED_TAIL_PENDING_CONFLICT_PASS` | `M1D_TC03_STALLED_TAIL_PENDING_CONFLICT.log` |
| M1D_TC04_DIRECT_TAIL_COMMIT | tail commit without pending | valid commit exactly on continuous tail | commit accept+apply; next packet uses new data/PW/version without bubble | `M1D_TC04_DIRECT_TAIL_COMMIT_PASS` | `M1D_TC04_DIRECT_TAIL_COMMIT.log` |
| M1D_TC05_PENDING_TAIL_NEW_COMMIT | old pending plus new tail commit | pending v51; new v52 on tail | v51 applies, v52 rejected, conflict pulses | `M1D_TC05_PENDING_TAIL_NEW_COMMIT_PASS` | `M1D_TC05_PENDING_TAIL_NEW_COMMIT.log` |
| M1D_TC06_STOP_MID_WITH_COMMIT | stop+commit non-tail | continuous packet; stop and legal commit together | stop/pending set; pending applies at tail; then idle; restart uses new active | `M1D_TC06_STOP_MID_WITH_COMMIT_PASS` | `M1D_TC06_STOP_MID_WITH_COMMIT.log` |
| M1D_TC07_STOP_COMMIT_TAIL | stop+commit+tail | no pending, all on real tail | packet completes, commit applies atomically, stream enters idle | `M1D_TC07_STOP_COMMIT_TAIL_PASS` | `M1D_TC07_STOP_COMMIT_TAIL.log` |
| M1D_TC08_START_ARBITRATION | accepted-start gates | no-active start; start+commit; start+stop; busy start | only standalone idle/active/no-command start is accepted; no reload otherwise | `M1D_TC08_START_ARBITRATION_PASS` | `M1D_TC08_START_ARBITRATION.log` |
| M1D_TC09_CONTINUOUS_TRANSITIONS | continuous 1→0 and single 0→1 | boundary applies in two subruns | 1→0 enters idle; single remains idle even when new active is continuous | `M1D_TC09_CONTINUOUS_TRANSITIONS_PASS` | `M1D_TC09_CONTINUOUS_TRANSITIONS.log` |
| M1D_TC10_PATTERN_VERSION_SWITCHES | four pattern reloads and PW/version atomicity | boundary switch counter→PRBS→fixed→impulse | each next packet first word, length and version use one new packed config | `M1D_TC10_PATTERN_VERSION_SWITCHES_PASS` | `M1D_TC10_PATTERN_VERSION_SWITCHES.log` |
| M1D_TC11_STOP_STALLED_TAIL | stop on stalled tail | TLAST held ready-low; assert stop; release ready | stop pending holds, no completion early, idle only after real tail transfer | `M1D_TC11_STOP_STALLED_TAIL_PASS` | `M1D_TC11_STOP_STALLED_TAIL.log` |
| M1D_TC12_INVALID_COMMIT_NO_CHANGE | invalid commit rejection | illegal mode/zero/range/zero PRBS in idle and busy | no accept/apply, no active/pending/version/data change | `M1D_TC12_INVALID_COMMIT_NO_CHANGE_PASS` | `M1D_TC12_INVALID_COMMIT_NO_CHANGE.log` |

M1-D gate includes current M1-A/B/C regression and these twelve cases. It may emit `M1_CONFIG_COMMIT_PASS`, `M1_RUN_CONTROL_PASS` and `M1_D_ALL_PASS`, but no M1-E/F/G marker.

## 9. M1-E error/status matrix

| Case ID | Evidence method | Requirement | Expected status | PASS marker | Raw log |
|---|---|---|---|---|---|
| M1E_UNIT01_SINGLE_ERROR | status-unit event input | one real event category | selected sticky, count 1, matching code | `M1E_UNIT01_SINGLE_ERROR_PASS` | `M1E_UNIT01_SINGLE_ERROR.log` |
| M1E_UNIT02_MULTI_PRIORITY | status-unit event input | multiple simultaneous categories | all sticky bits, count once, frozen highest-priority code | `M1E_UNIT02_MULTI_PRIORITY_PASS` | `M1E_UNIT02_MULTI_PRIORITY.log` |
| M1E_UNIT03_CLEAR | status-unit event input | accumulated errors then clear-only | sticky/count/code all zero | `M1E_UNIT03_CLEAR_PASS` | `M1E_UNIT03_CLEAR.log` |
| M1E_UNIT04_CLEAR_WITH_NEW | status-unit event input | clear plus multiple new errors | sticky=current events, count=1, current priority code | `M1E_UNIT04_CLEAR_WITH_NEW_PASS` | `M1E_UNIT04_CLEAR_WITH_NEW.log` |
| M1E_UNIT05_SATURATION | status unit with `ERROR_COUNT_W=3` | repeated error cycles through maximum | count holds at all ones without wrap | `M1E_UNIT05_SATURATION_PASS` | `M1E_UNIT05_SATURATION.log` |
| M1E_TC01_INVALID_MODE | formal top, real commit | shadow mode 7 | mode sticky/code; commit rejected | `M1E_TC01_INVALID_MODE_PASS` | `M1E_TC01_INVALID_MODE.log` |
| M1E_TC02_PACKET_LENGTH_ERRORS | formal top, real commits | packet length zero, then 4097 | zero and range sticky; two error cycles | `M1E_TC02_PACKET_LENGTH_ERRORS_PASS` | `M1E_TC02_PACKET_LENGTH_ERRORS.log` |
| M1E_TC03_PRBS_ZERO | formal top, real commit | PRBS mode with zero seed | PRBS-zero sticky/code | `M1E_TC03_PRBS_ZERO_PASS` | `M1E_TC03_PRBS_ZERO.log` |
| M1E_TC04_START_ERRORS | formal top, real commands | no-active start; later busy start | both start categories accumulated; stream not reloaded | `M1E_TC04_START_ERRORS_PASS` | `M1E_TC04_START_ERRORS.log` |
| M1E_TC05_STOP_ERRORS | formal top, real commands | idle stop; single-run stop | stop-illegal sticky; one increment per error cycle | `M1E_TC05_STOP_ERRORS_PASS` | `M1E_TC05_STOP_ERRORS.log` |
| M1E_TC06_COMMIT_CONFLICT | formal top, real commits | new commit while old pending exists | conflict recorded; old pending/version preserved | `M1E_TC06_COMMIT_CONFLICT_PASS` | `M1E_TC06_COMMIT_CONFLICT.log` |
| M1E_TC07_MULTI_REAL_CLEAR | formal top, real commands | busy single `start+stop`, then `clear+start+stop` | both real errors, one count/cycle; clear+new replaces and count=1 | `M1E_TC07_MULTI_REAL_CLEAR_PASS` | `M1E_TC07_MULTI_REAL_CLEAR.log` |
| M1E_TC08_INVALID_PRESERVES_STREAM | formal top, real invalid commit | invalid commit during active counter stream | data/order/active/pending/version unchanged; error recorded | `M1E_TC08_INVALID_PRESERVES_STREAM_PASS` | `M1E_TC08_INVALID_PRESERVES_STREAM.log` |

The status-unit cases are legitimate module-unit event tests. Integrated cases use only formal `m1_top` commands and shadow inputs. Protocol disturbance is not counted as a DUT error event. M1-E may emit only `M1_ERROR_STATUS_PASS` and `M1_E_ALL_PASS` in addition to prior gates.

## 10. M1-F randomized, concurrency and checker-sensitivity matrix

The seed list below is frozen before formal M1-F execution. All random cases run the same cycle budget and independent external reference model. `M1F_RND01` and `M1F_RND02` are a complete same-seed repeat; automation compares full signatures rather than PASS text.

| Case ID | Seed / focus | Required result | PASS marker | Raw log |
|---|---|---|---|---|
| M1F_RND01_SEED_A | `13579BDF`, repeat A | model agreement; finite watchdog; signature A | `M1F_RND01_SEED_A_PASS` | `M1F_RND01_SEED_A.log` |
| M1F_RND02_SEED_A_REPEAT | `13579BDF`, repeat B | model agreement; signature exactly equals A | `M1F_RND02_SEED_A_REPEAT_PASS` | `M1F_RND02_SEED_A_REPEAT.log` |
| M1F_RND03_SEED_B | `2468ACE1` | independent randomized model agreement | `M1F_RND03_SEED_B_PASS` | `M1F_RND03_SEED_B.log` |
| M1F_RND04_SEED_C | `C001D00D` | independent randomized model agreement | `M1F_RND04_SEED_C_PASS` | `M1F_RND04_SEED_C.log` |
| M1F_CONC01_IDLE_ARBITRATION | start+stop; start+commit | reset/idle priority and start suppression | `M1F_CONC01_IDLE_ARBITRATION_PASS` | `M1F_CONC01_IDLE_ARBITRATION.log` |
| M1F_CONC02_STOP_COMMIT_MID | stop+commit non-tail | pending captured, old packet completes, then idle | `M1F_CONC02_STOP_COMMIT_MID_PASS` | `M1F_CONC02_STOP_COMMIT_MID.log` |
| M1F_CONC03_TAIL_MATRIX | stop/commit combinations on real tail | only real `tail_fire` completes/applies/stops | `M1F_CONC03_TAIL_MATRIX_PASS` | `M1F_CONC03_TAIL_MATRIX.log` |
| M1F_CONC04_CLEAR_MATRIX | clear+single and clear+multi errors | current-event dominance and one count/cycle | `M1F_CONC04_CLEAR_MATRIX_PASS` | `M1F_CONC04_CLEAR_MATRIX.log` |
| M1F_CONC05_RESET_PRIORITY | reset+commands; stalled valid/tail | reset rejects commands/transfer/completion and clears state | `M1F_CONC05_RESET_PRIORITY_PASS` | `M1F_CONC05_RESET_PRIORITY.log` |
| M1F_CONC06_PENDING_TAIL_MATRIX | pending apply with commit/stop/both | old pending priority, conflict, stop boundary semantics | `M1F_CONC06_PENDING_TAIL_MATRIX_PASS` | `M1F_CONC06_PENDING_TAIL_MATRIX.log` |
| M1F_CONC07_ATOMIC_SWITCHES | PW/mode/continuous/version boundary switches | one packed active object changes atomically | `M1F_CONC07_ATOMIC_SWITCHES_PASS` | `M1F_CONC07_ATOMIC_SWITCHES.log` |

| Checker case | Injected simulation-only fault | Required classified detection | PASS marker |
|---|---|---|---|
| M1F_CHK01_STALL_DATA | stalled `TDATA` change | stall-data bit | `M1F_CHK01_STALL_DATA_PASS` |
| M1F_CHK02_STALL_LAST | stalled `TLAST` change | stall-last bit | `M1F_CHK02_STALL_LAST_PASS` |
| M1F_CHK03_STALL_VALID | stalled `TVALID` withdrawal | stall-valid bit | `M1F_CHK03_STALL_VALID_PASS` |
| M1F_CHK04_EARLY_LAST | early `TLAST` | early-last bit | `M1F_CHK04_EARLY_LAST_PASS` |
| M1F_CHK05_LATE_LAST | late `TLAST` | late-last bit | `M1F_CHK05_LATE_LAST_PASS` |
| M1F_CHK06_MISSING_LAST | stream end without required `TLAST` | missing-last bit | `M1F_CHK06_MISSING_LAST_PASS` |
| M1F_CHK07_DUPLICATE_DATA | repeated counter word | duplicate-data bit | `M1F_CHK07_DUPLICATE_DATA_PASS` |
| M1F_CHK08_SKIPPED_DATA | skipped counter word | skipped-data bit | `M1F_CHK08_SKIPPED_DATA_PASS` |

Requirement traceability: the four random cases cover random/backpressure/integrity/reproducibility requirements 30, 32, 34, 35 and 36; M1-B/C cover stall/watchdog/packet boundary requirements 29, 31 and 33; the seven concurrency cases map all mandatory command/reset/boundary combinations; checker cases map all eight required negative sensitivities. Every row has an independent log and sentinel. M1-F may emit only `M1_RANDOM_REGRESSION_PASS`, `M1_CONCURRENT_EVENTS_PASS` and `M1_F_ALL_PASS` in addition to prior-stage markers.

## 11. M1-G final gate

| Case ID | Scope | Required evidence | PASS marker | Log |
|---|---|---|---|---|
| M1G_SYNTH01_FORMAL_TOP | `m1_top`, `xc7z020clg400-2`, OOC synthesis | elaborated hierarchy, utilization, warning classification, structural audits, no fatal/error | `M1G_SYNTH01_FORMAL_TOP_PASS` | `M1G_SYNTH01_FORMAL_TOP.log` |

The final RUN_ID must execute all 75 simulation cases named in Sections 4 and 6 through 10, verify the repeated-seed signature, and execute `M1G_SYNTH01_FORMAL_TOP`. Each simulation retains its own marker/sentinel; synthesis has its own marker, sentinel, utilization report and warning report. Only this fresh complete gate may append `M1_SYNTHESIS_PASS`, `M1_G_ALL_PASS` and `M1_ALL_PASS` after every earlier aggregate marker.

Accepted final execution: RUN_ID `m1_20260726_223056_514_ca9c6e5d`, 75/75 simulation cases, 1/1 synthesis case and 76/76 sentinels. Aggregate: `reports/logs/generated/m1_20260726_223056_514_ca9c6e5d/M1_G_AGGREGATE.log`. Machine evidence: `reports/evidence/M1_m1_20260726_223056_514_ca9c6e5d_PASS.txt`.
