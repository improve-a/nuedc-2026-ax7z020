# M3 Implementation Status Model

The canonical baseline is `docs/M3_ROUTE_FREEZE_V1.2.md`:
`AN9767_DAC1@J20 -> coax -> AN9238_AD1@J21`, with M0-M2 frozen.

## Corrected offline evidence

```text
M3_CORRECTED_OFFLINE_DIGITAL_PASS
= corrected 25-test simulation
+ OOC synthesis
+ clean full implementation and nonnegative setup/hold timing
+ zero DRC errors and zero unconstrained endpoints
+ reviewed CDC, I/O, IOB, generated-clock and output-delay reports
+ corrected SDK/ELF and OCM audit

M3_AN9767_DIGITAL_IF_PASS
= safe RTL/control semantics
+ DATA/CLK/WRT simulation model
+ J20 constraint closure under the declared board-skew assumption
+ software safe-control build
```

These gates may also assert `M3_TOPOLOGY_CORRECTION_PASS` and
`M3_AUTOMATABLE_WORK_COMPLETE`. They do not prove analog output, physical
setup/hold margin, or external capture.

## Hardware gates

No offline run may create `M3_AN9767_STIMULUS_CAPTURE_PASS`,
`M3_RAW_CAPTURE_PASS`, `M3_BOARD_DIGITAL_PATH_PASS`, `M3_DIGITAL_PASS`,
`M3_STABILITY_PASS`, or `M3_ENTER_M4_PASS`. The first hardware action remains
authorization-gated. After authorization, the required progression is
fixed-mid, preset 1, presets 2/3, then safe sine/ramp.

`M3_LAB_PENDING`, `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`, and
`PHYSICAL_IO_MARGIN_UNVERIFIED` remain asserted throughout offline work.
