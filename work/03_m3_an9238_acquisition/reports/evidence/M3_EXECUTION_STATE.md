# M3 Execution State

```text
CANONICAL_ROUTE = docs/M3_ROUTE_FREEZE_V1.2.md
STIMULUS_SOURCE = AN9767_DAC1
ACTIVE_ADC_INPUT = AN9238_AD1
DAC_CONNECTOR = J20
ADC_CONNECTOR = J21
FINAL_RUN_ID = m3_final_20260728_1138_87df871
FINAL_GIT_HEAD = 87df871fc972f174f4e4065060ecc0bb4677c124
FINAL_SOURCE_MANIFEST_SHA256 = D0F1B087B2FAFFFAB9F69816200FEB971034E8E0322D54D2142DDB8EC17C3FB3
M3_ENTER_M4_PASS
M3_LAB_PENDING
ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```

The final run includes 26 simulations, ten OOC synthesis tops, full
implementation, timing/DRC/CDC/IO/methodology audits, bit/HDF, SDK/ELF,
artifact hashes, ordered safe board stimulus/capture, stability and recovery
tests, and fresh M0-M2 regressions.

The prior recovery failure was traced to asymmetric destination-only reset of
a toggle CDC and is resolved by commit
`87df871fc972f174f4e4065060ecc0bb4677c124`. Directed simulation and the full
board recovery sequence pass after the fix.

Final board state: DAC1 stopped at `0x2000`, fatal `0`, DAC error `0`, OTR `0`,
drops `0`, overflow `0`, no DMA error and guards intact.
