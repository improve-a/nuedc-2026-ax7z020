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

The original board evidence proves the bounded M3 AN9767-DAC1 to AN9238-AD1
loopback path and its recovery behavior. The independent automated instrument
supplement RUN_ID `m3_lab_20260728_230258_616c74f` additionally passed:

```text
M3_LAB_EQUIPMENT_BASELINE_PASS
M3_TX_SCOPE_FUNCTIONAL_PASS
M3_RX_GENERATOR_CAPTURE_PASS
M3_LAB_FUNCTIONAL_PASS
M3_CONTEST_BAND_ANALOG_FUNCTIONAL_PASS
M3_PHYSICAL_IO_FUNCTIONAL_PASS
M3_LAB_PENDING_CLOSED
```

This supplement used the frozen M3 BIT/HDF/ELF artifacts, verified AN9767
DAC1 independently with the DS1102E, and completed 54 independent AN9238
captures driven by the DG4162 from 100 kHz through 18 MHz at 20, 100 and
200 mVpp. Every formal capture contained 8192 samples and passed frequency,
OTR, drop, overflow, DMA, guard, endpoint-code and packet-accounting gates.
It did not rerun the AN9767-to-AN9238 loopback and does not replace or alter
`M3_ENTER_M4_PASS`.

The completed functional laboratory checks do not establish calibrated
full-device performance, datasheet-grade SNR/ENOB/SFDR/THD, full PVT margin,
or absolute physical-I/O timing margin. These limitations remain mandatory:

```text
FULL_DEVICE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```

Detailed accepted evidence is recorded in `M3_LAB_VALIDATION.md` and under
`lab/runs/m3_lab_20260728_230258_616c74f/`.
