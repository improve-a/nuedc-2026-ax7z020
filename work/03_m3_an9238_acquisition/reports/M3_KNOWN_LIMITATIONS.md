# M3 Known Limitations

- `M3_LAB_PENDING`.
- `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`.
- `PHYSICAL_IO_MARGIN_UNVERIFIED`.
- AN9238 installation, Bank/VCCO, 5 V rail, actual input timing, OTR and
  physical capture behavior are unverified.
- OTR is not routed by the reviewed candidate interface and is recorded as zero
  in the current 16-bit sample container.
- `AD9361_TX1` physical port and safe controlled settings are unavailable.
- External joint capture will not prove absolute power, gain, frequency
  response, THD, SNR, SFDR, or device linearity.
- Five methodology LUTAR-1 warnings remain inside the frozen M2/AXI
  interconnect hierarchy; no final violation names the M3 hierarchy.
- The approved route document filename remains `M3_ROUTE_FREEZE_V1.0.md` while
  its internal revision is V1.1; this is tracked naming debt, not a baseline
  blocker.
