# M3 External Stimulus Status

Status: **M3_AN9767_STIMULUS_CAPTURE_PASS / M3_LAB_PENDING**.

```text
STIMULUS_SOURCE=AN9767_DAC1
DAC_CONNECTOR=J20
ACTIVE_ADC_INPUT=AN9238_AD1
ADC_CONNECTOR=J21
```

Installation, DAC1/AD1 selection, coax and module power remain
`USER_CONFIRMED`. JTAG/UART, deterministic DAC control and the bounded
AN9767-DAC1 to AN9238-AD1 capture response are now `TOOL_VERIFIED` by final
hardware RUN_IDs recorded in `M3_BOARD_STATUS.md`.

Fixed midpoint, three increasing TWO_LEVEL presets, safe SINE_LUT and safe
RAMP were executed in order. Every stage returned to `0x2000`, and all
accepted captures had zero drops, overflow and DMA errors with intact guards.
This establishes the bounded M3 stimulus/capture path, not calibrated analog
performance.

`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` and
`PHYSICAL_IO_MARGIN_UNVERIFIED` remain asserted.
