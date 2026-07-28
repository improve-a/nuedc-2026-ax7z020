# M3 Final Status

Status: **M3_ENTER_M4_PASS**.

Final build RUN_ID `m3_final_20260728_1138_87df871` is bound to Git commit
`87df871fc972f174f4e4065060ecc0bb4677c124` and source manifest
`D0F1B087B2FAFFFAB9F69816200FEB971034E8E0322D54D2142DDB8EC17C3FB3`.

Offline results:

- 26/26 simulations passed, including asymmetric toggle-CDC reset recovery.
- All ten OOC synthesis tops passed.
- Full implementation passed with WNS 3.884 ns, TNS 0, WHS 0.050 ns and THS 0.
- DRC errors, unconstrained paths and no-clock paths are zero; the CDC gate passed.
- AN9767 has 32 J20 ports in Bank 34 at LVCMOS33, 14 DAC1 IOB launch registers, zero fabric DSP48 use and 14/14 max/min DAC1 data delays.
- Software and OCM-link audits passed.

Hardware results:

- Fixed mid, three TWO_LEVEL amplitudes, SINE_LUT and RAMP passed their ordered safety gates.
- Raw external acquisition, exact internal sources, repeated capture, start/stop, force-mid priority, DMA error recovery, controller error recovery and soft reset recovery passed.
- The final hardware state is deterministic safe mid `0x2000` with no fatal, DAC error, OTR, drop, overflow, DMA error or guard failure.
- Fresh M0, M1 and M2 regression RUN_IDs passed.

Final sentinels:

```text
M3_HARDWARE_READY_PASS
M3_DIGITAL_PASS
M3_RAW_CAPTURE_PASS
M3_AN9767_STIMULUS_CAPTURE_PASS
M3_STABILITY_PASS
M3_M0_M2_REGRESSION_PASS
M3_ENTER_M4_PASS
```

The board evidence proves the bounded M3 AN9767-DAC1 to AN9238-AD1 loopback
path and its recovery behavior. It does not prove calibrated amplitude,
frequency response, SNR/ENOB/SFDR, phase margin over process/temperature, or
the unused DAC2 analog output. Therefore these labels remain mandatory:

```text
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```
