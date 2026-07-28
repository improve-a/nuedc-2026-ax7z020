# M3-LAB Acceptance Criteria

## Frozen identities

- M3 evidence commit: `036f896e0ddc9231d8d84299cae80edc4e972e6a`
- M3 artifact source commit: `87df871fc972f174f4e4065060ecc0bb4677c124`
- BIT: `E7A8295A3B2C334630257C9A56DB40864A7E32DBE513226CB6D33C4077DA2A24`
- HDF: `0A6972FB7EBCACA9D51C67E5A74E7073CD05FDC5C2F8578A916387F8BFA34404`
- ELF: `A3D0F14CEFD5B8C5F9C71B947C2F7824569B88A7E8724D1DD8553FA2158E23E0`

## TX-only

- DG4162 CH1 remains OFF.
- FIXED_MID is stable and repeatable.
- All three TWO_LEVEL waveforms are repeatable at the configured frequency;
  analog Vpp grows monotonically with code difference 32, 128 and 512.
- SINE_LUT is continuous and periodic at 1 kHz without evident clipping.
- RAMP is periodic at 19 Hz with stable direction and wrap.
- Each dynamic stage returns to midpoint; STOP, force-mid and soft-reset leave
  fatal and DAC error status at zero.
- Frequency tolerance is frozen before measurement as the larger of 1% of the
  configured frequency and the one-screen-sample timing estimate.

## RX-only

- The safe amplitude search never exceeds 200 mVpp with the generator load
  display set to High-Z.
- Each formal record has exactly 8192 sequential samples, zero OTR, FIFO
  overflow, dropped samples and DMA error, intact guards, equal
  seen/enqueued/sent counts and a valid packet sequence.
- No endpoint codes occur. The selected high amplitude also has min > 256 and
  max < 3839 at 100 kHz.
- Frequency estimation uses a demeaned Hann RFFT with three-point parabolic
  interpolation and an independent interpolated rising zero-crossing estimate.
- FFT error is no larger than max(2*Fs/N, 0.5% of set frequency), and the time
  estimate error is no larger than 1%.
- Median RMS and Vpp increase with generator amplitude at each frequency.
- Three-repeat spread is no larger than max(10%, 10 ADC codes) after at most
  one recorded retry.

Only simultaneous TX and RX functional acceptance may assert
`M3_LAB_FUNCTIONAL_PASS`.
