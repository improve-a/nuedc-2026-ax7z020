# M3 External Stimulus Status

Status: **M3_LAB_PENDING**.

```text
STIMULUS_SOURCE=AN9767_DAC1
DAC_CONNECTOR=J20
ACTIVE_ADC_INPUT=AN9238_AD1
ADC_CONNECTOR=J21
```

Installation, DAC1/AD1 selection, coax, module power, JTAG, and UART are
`USER_CONFIRMED`. They are not `MEASURED`, `TOOL_VERIFIED`, or
`LAB_VERIFIED`.

No corrected bitstream or ELF has been downloaded, J20 has not been driven by
this task, and no real capture has run. The next allowed hardware action is
fixed midpoint only after the exact authorization phrase. Dynamic preset 1,
larger presets, sine, and ramp remain later staged actions.

`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` and
`PHYSICAL_IO_MARGIN_UNVERIFIED` remain asserted.
