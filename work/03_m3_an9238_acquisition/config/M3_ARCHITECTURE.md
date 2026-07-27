# M3 Architecture Contract

## Scope

M3 implements one AN9238 channel (`AD1`) and preserves a parameter boundary
for future channels. M0, M1 and M2 are read-only dependencies. No AN9767 logic
is part of M3.

## Data paths

```text
AN9238 AD1 data / adc_test_source
-> adc_input_capture (ADC clock domain, no ready)
-> 16-bit raw container
-> adc_async_fifo
-> sample_format (RAW or SIGNED)
-> adc_debug_packetizer (two samples per 32-bit beat)
-> m3_dma_source_mux input 1
                                      +-> AXI DMA Simple S2MM -> HP0 -> DDR
M1 complete AXIS packets ------------+   (mux input 0, reset default)
```

The internal ADC-domain test source supports `EXTERNAL`, `COUNTER12`,
`FIXED12`, and `PRBS31_TO_12`. It never bypasses capture control, FIFO,
formatting, packetization or the DMA source mux.

## Module boundaries

| Module | Domain | Responsibility |
|---|---|---|
| `m3_ctrl_regs` | AXI/FCLK0 | independent AXI-Lite slave, shadow/command/status/snapshot semantics |
| `cdc_toggle_sync` | source/destination | request/ack event crossing with bounded busy state |
| `cdc_snapshot` | source/destination | atomic held-bus snapshot crossing |
| `adc_clocking` | FCLK0/ADC | 50 MHz MMCM outputs, lock, forwarded clock ODDR |
| `adc_reset_sync` | ADC | INIT-asserted, MMCM-lock-qualified synchronous assertion and three-stage release |
| `adc_test_source` | ADC | four source modes and deterministic state |
| `adc_input_capture` | ADC | capture window, discard, raw container, seen/enqueued/dropped counters |
| `adc_async_fifo` | ADC/AXI | XPM asynchronous FIFO, status, reset-busy and watermark observability |
| `sample_format` | AXI | RAW passthrough or offset-binary-to-signed conversion |
| `adc_debug_packetizer` | AXI | holding register, two-sample assembly, stable AXIS output and TLAST |
| `m3_dma_source_mux` | AXI | whole-packet M1/ADC arbitration, reset default M1 |
| `m3_top` | ADC/AXI | integration, fatal aggregation, counters and status |

## Frozen compatibility

- The DMA stream remains 32-bit with `TKEEP=4'b1111`.
- The M2 control base remains `0x43C00000`; DMA remains `0x40400000`.
- M3 control is planned at `0x43C10000 / 64 KiB` and must be read back by Tcl.
- Reset selects M1 at the DMA mux, so unmodified M2 software remains usable.
- One Simple S2MM arm accepts exactly one packet and exactly one TLAST.
- Software observes `SNAPSHOT_GENERATION` change before consuming a coherent
  status group; it never substitutes a fixed CDC delay.
