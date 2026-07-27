# M3 Known Limitations

- `M3_LAB_PENDING`.
- `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`.
- `PHYSICAL_IO_MARGIN_UNVERIFIED`.
- Module installation, channel selection, coax, power, JTAG and UART are
  user-confirmed but not measured by this task.
- AN9238 OTR is not routed by the reviewed interface and remains recorded as
  zero in the 16-bit sample container.
- M3 has no MM2S/SG, DDR waveform playback, DAC FIFO, arbitrary continuous
  waveform player, DUC, or dynamic DAC2; those remain M7 scope.
- The fixed-point sine LUT is a safe test stimulus, not a spectral-purity
  source. It does not establish THD, SNR, SFDR, absolute amplitude, gain,
  frequency response, noise, or module linearity.
- Five `LUTAR-1` methodology warnings remain in frozen M2/vendor AXI
  infrastructure. The 14 Vivado 2019.1 `TIMING-18` findings on DAC1 are a
  documented tool-report inconsistency: `check_timing` reports zero missing
  and zero partial output delays, while dedicated max/min timing reports show
  all 14 endpoints with `+2.500/-2.000 ns`; no M3 reset path is implicated.
