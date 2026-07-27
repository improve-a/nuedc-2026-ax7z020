# M3 AN9238 Acquisition

This directory contains the reproducible M3 implementation for the single-channel
AN9238 AD1 acquisition path. The canonical external stimulus identifier is
`AD9361_TX1`; it is an analog source and is never a digital mux input.

The implementation data path is:

```text
AN9238 AD1 / ADC-domain test source
-> adc_input_capture
-> adc_async_fifo
-> sample_format
-> adc_debug_packetizer
-> m3_dma_source_mux
-> M2 AXI DMA Simple S2MM
-> HP0
-> DDR
```

M0, M1 and M2 are read-only frozen dependencies. Generated Vivado, SDK and log
trees are isolated below ignored directories. The current execution state and
resume point are authoritative in `reports/evidence/M3_EXECUTION_STATE.md`.

No hardware PASS is implied by tracked RTL, simulation, synthesis or
implementation artifacts. `M3_DIGITAL_PASS` requires both offline and real
board digital-path evidence.
