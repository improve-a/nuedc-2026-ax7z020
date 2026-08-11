# M3-LAB Instrument Validation Plan

RUN_ID: `m3_lab_20260728_220126_616c74f`

Base mode: `M3_LAB_BASE_MODE=LATEST_MAIN_CONTAINING_M3`

This supplement validates the frozen M3 image with independent laboratory
instruments. It does not alter or re-run the historical AN9767-to-AN9238
loopback acceptance.

## Ordered stages

1. M3-LAB-A: verify Git ancestry, artifact hashes, VISA identities, JTAG,
   UART, safe generator state and deterministic DAC midpoint.
2. M3-LAB-B: measure AN9767 DAC1 on DS1102E CH1 in FIXED_MID, all three
   TWO_LEVEL presets, SINE_LUT and RAMP; then verify STOP, force-mid and
   destination soft-reset behavior.
3. M3-LAB-C: hold DAC1 at `0x2000`, select three safe DG4162 amplitudes at
   100 kHz, then acquire at least 54 independent 8192-sample records across
   100 kHz, 1 MHz, 5 MHz, 10 MHz, 15 MHz and 18 MHz.
4. M3-LAB-D: freeze raw evidence, update status documents and create local
   commits only.

## Safety invariant

Before any dynamic action, DG4162 CH1 is OFF with 0 V offset, DAC1 is at
`0x2000`, and both fatal and DAC error status are zero. Every exceptional exit
attempts, in order, DG4162 OFF, DAC_FORCE_MID, state capture and temporary
hw_server shutdown.

No QSPI or Flash command is present in the automation.
