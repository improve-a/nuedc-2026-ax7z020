# M3 Implementation Status Model

## Baseline

`M3_BASELINE_DOCUMENTS_READY` means the route is AD9361_TX1 through analog
coax into AN9238 AD1, AN9767 is deferred to M7, M0-M2 are frozen, and external
capture does not prove absolute analog performance.

## Hardware

```text
M3_HARDWARE_READY_PASS
= M3_PREPOWER_CHECK_PASS
+ M3_POWERON_CHECK_PASS
```

Neither component may be inferred from simulation or implementation.

## Digital evidence

```text
M3_OFFLINE_DIGITAL_PASS
= unit simulation
+ integration simulation
+ OOC synthesis
+ full implementation
+ nonnegative timing
+ zero DRC errors
+ reviewed CDC and constraints

M3_DIGITAL_PASS
= M3_OFFLINE_DIGITAL_PASS
+ M3_BOARD_DIGITAL_PATH_PASS
```

`M3_BOARD_DIGITAL_PATH_PASS` requires the real board path from the ADC clock
domain internal source through FIFO, packetizer, mux, Simple S2MM and DDR with
PS word-by-word checking. Offline evidence alone never grants it.

## M4 aggregate

```text
M3_ENTER_M4_PASS
= M3_HARDWARE_READY_PASS
+ M3_OFFLINE_DIGITAL_PASS
+ M3_BOARD_DIGITAL_PATH_PASS
+ M3_DIGITAL_PASS
+ M3_RAW_CAPTURE_PASS
+ M3_EXTERNAL_STIMULUS_CAPTURE_PASS
+ M3_STABILITY_PASS
+ M3_M0_M2_REGRESSION_PASS
```

The following remain present and do not block M4:

```text
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```

No sentinel is created until its real evidence exists in a single accepted
RUN_ID.
