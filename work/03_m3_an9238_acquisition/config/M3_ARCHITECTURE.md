# M3 Architecture Contract

## Canonical topology

```text
AN9767 DAC1 test source -> J20 -> coax -> AN9238 AD1 -> J21
-> adc_input_capture -> adc_async_fifo -> sample_format
-> adc_debug_packetizer -> m3_dma_source_mux
-> frozen M2 AXI DMA Simple S2MM -> HP0 -> DDR
```

`STIMULUS_SOURCE=AN9767_DAC1`, `ACTIVE_ADC_INPUT=AN9238_AD1`,
`DAC_CONNECTOR=J20`, and `ADC_CONNECTOR=J21`. Installation, coax, power,
JTAG, and UART availability are `USER_CONFIRMED`; no board or analog result is
claimed by this contract.

## Independent data paths

The AN9767 path is an independent PL peripheral output. It never enters the
ADC test-source selector, `m3_dma_source_mux`, M1, or M2 S2MM input directly.
M3 implements only `FIXED_MID`, `TWO_LEVEL`, `RAMP`, and `SINE_LUT`; it does
not implement MM2S, SG, DDR waveform playback, a DAC FIFO, DUC, or a complete
M7 DAC subsystem.

The AN9238 path and frozen M1/M2 compatibility remain unchanged. Reset selects
M1 at the packet-safe mux. The stream stays 32-bit with `TKEEP=4'b1111`, and
one Simple S2MM arm accepts one packet and one TLAST.

## Module boundaries

| Module | Domain | Responsibility |
|---|---|---|
| `m3_ctrl_regs` | AXI/FCLK0 | one AXI-Lite slave for ADC and DAC shadow/command/status/snapshot semantics |
| `an9767_ctrl_cdc` | AXI/DAC | atomic 197-bit configuration handshake and command-pulse CDC |
| `an9767_test_source` | DAC | safe-window validation and four deterministic waveform modes |
| `an9767_dac1_interface` | DAC/I/O | falling-edge DATA IOB registers, ODDR CLK/WRT, deterministic midpoint load, static-safe DAC2 |
| `adc_clocking` | FCLK0/ADC/DAC | 50 MHz MMCM outputs and AN9238 forwarded clock |
| `adc_input_capture` / `adc_async_fifo` | ADC/AXI | bounded capture and asynchronous data crossing |
| `sample_format` / `adc_debug_packetizer` | AXI | sample conversion, packing, backpressure, TLAST |
| `m3_dma_source_mux` | AXI | whole-packet M1/ADC arbitration, reset default M1 |
| `m3_top` | ADC/DAC/AXI | integration, error aggregation, coherent snapshots and IRQ |

## Frozen addresses

- M2 control: `0x43C00000 / 64 KiB`.
- M3 control: `0x43C10000 / 64 KiB`.
- AXI DMA control: `0x40400000 / 64 KiB`.
- DMA remains Simple S2MM, 32-bit, DRE off, SG off, MM2S off, HP0.

`M3_LAB_PENDING`, `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`, and
`PHYSICAL_IO_MARGIN_UNVERIFIED` remain asserted.
