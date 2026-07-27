# M3 Verification Matrix

## Status ownership

| Gate | Required evidence |
|---|---|
| `M3_UNIT_ALL_PASS` | all directed module tests and negative cases |
| `M3_INTEGRATION_SIM_PASS` | full ADC-source-to-AXIS randomized scoreboard |
| `M3_OOC_SYNTH_PASS` | listed M3 modules synthesize for XC7Z020 |
| `M3_IMPLEMENTATION_PASS` | clean Tcl rebuild, route, WNS/TNS, DRC, CDC, I/O and constraints review |
| `M3_OFFLINE_DIGITAL_PASS` | all four gates above |
| `M3_BOARD_DIGITAL_PATH_PASS` | real board internal ADC-domain source through FIFO/mux/DMA/DDR |
| `M3_DIGITAL_PASS` | offline plus board digital path |

## Unit simulation

- `sample_format`: exhaust all 4096 raw codes in RAW and SIGNED modes.
- `adc_test_source`: external, counter, fixed and PRBS31-to-12; commit only idle.
- `adc_input_capture`: discard, exact windows, no ready, full/drop/overflow,
  first error, start/end counters and producer done.
- `adc_async_fifo`: ADC clocks 47/49/50/51/53 MHz, AXI 50 MHz, randomized
  phase/reset/stall; ordered data, reset-busy, full/empty and watermark.
- `adc_debug_packetizer`: legal 2/4/16/258/1024/4096/max sample counts;
  randomized backpressure, long stalls and transient empty.
- Packetizer negatives: 0/1/3/odd/above-max, start busy, reset/abort mid-packet,
  producer_done short data, dropped/full, count mismatch and timeout.
- `m3_dma_source_mux`: reset M1, idle ADC switch, in-packet request, two valid
  sources, unselected isolation, reset and random backpressure.
- `m3_ctrl_regs`: independent AW/W, WSTRB, W1P/W1C, simultaneous clear/event,
  B/R backpressure, snapshot, alignment/unmapped SLVERR, commit/ack, illegal
  active updates, fatal clear and reset recovery.
- `m3_capture_controller`: commit while packetizer active, start while busy,
  simultaneous commit/start rejection, configuration-version stability, and
  legal idle start.

No assertion, scoreboard or failure case may be removed to obtain PASS.

## Integration simulation

```text
AD9238 behavior model or adc_test_source
-> adc_input_capture
-> asynchronous FIFO
-> sample_format
-> packetizer
-> source mux
-> randomized AXIS sink
```

The scoreboard checks sample origin/order/format/packing, TLAST, stall
stability, all four counters, fatal classification, abort and the first packet
after recovery. The AD9238 model covers 2-6 ns tPD, seven-cycle conversion
latency, configurable skew, fixed/counter/sine/random codes, OTR, reset and
startup transient.

## Board digital path

For sample counts 2/16/258/1024/4096/M3_MAX_SAMPLES, run polling and IRQ,
RAW and SIGNED, and alternating A/B slots. Every capture is a new DMA arm.
Counter, fixed and PRBS sources must traverse the ADC clock domain, FIFO,
packetizer and mux. M1/M2 key tests prove reset-default M1 compatibility.

## Real ADC and external stimulus

Real raw smoke is performed with AD9361_TX1 OFF or at maximum attenuation.
AD9361_TX1 tests start only after hardware ready, total digital PASS and raw
smoke. At least two frequencies, two attenuation settings and three captures
per setting are required, with alias prediction before comparison.

## Stability and recovery

- 100 independent counter captures x 4096 samples.
- 30 independent external captures x 4096 samples.
- 16 independent maximum-sample captures.
- 20 start/stop and 20 soft-reset rounds.
- 100 A/B slot captures.
- Negative board tests use the sacrificial slot and prove the first recovery
  capture after odd/busy/active-update/abort/reset/short-BTT/fatal conditions.

## Frozen regression

M0, M1 75/75 plus OOC, and all specified M2 offline/board modes run under one
new RUN_ID with unchanged PASS rules. Historical sentinels are not copied.
