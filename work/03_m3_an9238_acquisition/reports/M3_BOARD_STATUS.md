# M3 Board Status

Status: **M3_BOARD_DIGITAL_PATH_PASS**.

Final artifact identity:

- Build RUN_ID: `m3_final_20260728_1138_87df871`
- Git HEAD: `87df871fc972f174f4e4065060ecc0bb4677c124`
- Source manifest SHA-256: `D0F1B087B2FAFFFAB9F69816200FEB971034E8E0322D54D2142DDB8EC17C3FB3`
- Bitstream SHA-256: `E7A8295A3B2C334630257C9A56DB40864A7E32DBE513226CB6D33C4077DA2A24`
- HDF SHA-256: `0A6972FB7EBCACA9D51C67E5A74E7073CD05FDC5C2F8578A916387F8BFA34404`
- ELF SHA-256: `A3D0F14CEFD5B8C5F9C71B947C2F7824569B88A7E8724D1DD8553FA2158E23E0`

Executed hardware gates:

- Fixed mid RUN_ID `m3_final_fixed_mid_20260728_115717_87df871`: three 4096-sample captures passed; peak-to-peak was 16, 17 and 16 codes.
- Dynamic RUN_ID `m3_final_dynamic_20260728_115717_87df871`: three captures at each TWO_LEVEL preset passed, with median peak-to-peak 15, 21 and 51 codes; safe SINE_LUT and RAMP also passed.
- Stability RUN_ID `m3_final_stability_20260728_115717_87df871`: ten start/stop cycles, force-mid priority, COUNTER/FIXED/PRBS self-tests, 116 internal stress captures, deliberate error recovery, soft reset, post-fatal capture and three post-recovery external captures passed.
- Every accepted external capture reported zero OTR, zero dropped samples, zero FIFO overflow, no DMA error and intact DDR guards.
- The final observed state was fatal `0`, DAC error `0`, DAC stopped at deterministic code `0x2000`.

The first recovery run exposed an asymmetric toggle-CDC reset defect. Commit
`87df871fc972f174f4e4065060ecc0bb4677c124` suppresses phantom commands after a
destination-only soft reset and makes software wait for reset release. The new
directed simulation and the complete hardware recovery sequence both pass.

Asserted:

```text
M3_PREPOWER_CHECK_PASS
M3_POWERON_CHECK_PASS
M3_HARDWARE_READY_PASS
M3_BOARD_DIGITAL_PATH_PASS
M3_RAW_PATH_SMOKE_PASS
M3_RAW_CAPTURE_PASS
M3_AN9767_STIMULUS_CAPTURE_PASS
M3_STABILITY_PASS
```

This is a digital loopback and bounded safe-stimulus result, not an absolute
analog-performance or physical timing-margin qualification. The following
limitations remain in force:

```text
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```
