# G ADC Targeted Validation

## Result scope

- NEW_G_TARGETED_RUN: `g_adc_20260729_091527_6dc23e9`
- INHERITED_BASELINE_RUN: `m3_lab_20260728_230258_616c74f`
- Formal source: `C:\Users\52760\Desktop\89c69fc8a2af6da202d5c5fa375dd8da_5475001357905650626_m\2026电赛命题（北京赛区）\G题_周期信号测量分析装置.pdf`，PDF 第 1-3 页，SHA-256 `0058142AD484F92A0DF2020DAFA18BBE8C3E12816DCCC8E4E212D4724733773F`
- New capture scope: single-channel multi-tone and strong-interference only

The formal G problem defines `ua` as 100-250 mVpp with all components in 10-200 kHz, and `ub` as 50-250 mVpp with all components in 10-500 kHz. Vpp and true-RMS absolute errors are each limited to 5 mV; fundamental-frequency error is limited to 1 kHz. The spectrum target is 500 Hz resolution. The example sine expression defines each component amplitude as the sine coefficient (peak amplitude), not component Vpp or RMS. The interferer is 200 mVpp at at least 1 MHz. Signals contain a fundamental plus one or two harmonics.

## Calibration

- nominal_lsb_mv: `2.441406250`
- empirical_lsb_mv: `2.438478828`
- calibration_source: `m3_lab_20260728_230258_616c74f` (100 kHz, 100/200 mVpp only)
- validation_source: `INHERITED_SINGLE_TONE_NOT_RERUN_BY_USER_INSTRUCTION`

## Scope correction

The inherited run `m3_lab_20260728_230258_616c74f` already completed formal DG4162 single-tone control and board capture testing. Per the explicit continuation instruction, frequency, amplitude, offset, OUTPUT and USBTMC EOM were not re-qualified and no new single-tone capture was run. Only the previously missing single-channel multi-tone capability was qualified.

## New multi-tone result

| Case | Generator | Component | Frequency | Expected peak | Joint-fit peak range | Joint-fit Vpp range | Joint-fit RMS range | Phase range | Max peak error | Max FFT frequency error |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| M1 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 1 | 50.000 kHz | 50.000 mV | 50.060-50.238 mV | 100.120-100.476 mV | 35.398-35.524 mV | -108.820-143.741 deg | 0.238 mV | 112.793 Hz |
| M1 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 2 | 150.000 kHz | 15.000 mV | 14.934-15.114 mV | 29.867-30.228 mV | 10.560-10.687 mV | -9.439-70.565 deg | 0.114 mV | 97.375 Hz |
| M2 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 1 | 80.000 kHz | 50.000 mV | 49.688-50.085 mV | 99.376-100.170 mV | 35.135-35.415 mV | -37.798-89.586 deg | 0.312 mV | 84.881 Hz |
| M2 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 2 | 160.000 kHz | 15.000 mV | 14.929-15.032 mV | 29.858-30.063 mV | 10.556-10.629 mV | -95.509-13.958 deg | 0.071 mV | 162.819 Hz |
| M2 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 3 | 240.000 kHz | 10.000 mV | 9.937-9.975 mV | 19.875-19.951 mV | 7.027-7.054 mV | 67.233-88.030 deg | 0.063 mV | 134.413 Hz |
| M3 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 1 | 100.000 kHz | 50.000 mV | 49.576-49.977 mV | 99.152-99.955 mV | 35.056-35.339 mV | 42.132-145.334 deg | 0.424 mV | 99.439 Hz |
| M3 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 2 | 300.000 kHz | 15.000 mV | 14.890-15.050 mV | 29.779-30.099 mV | 10.529-10.642 mV | -84.734-125.867 deg | 0.110 mV | 92.891 Hz |
| M3 | DG4162_VOLATILE_ARB_EXACT_COMPOSITE | 3 | 400.000 kHz | 10.000 mV | 9.959-9.996 mV | 19.917-19.992 mV | 7.042-7.068 mV | -102.934-96.810 deg | 0.041 mV | 24.431 Hz |

## New strong-interference result

| Case | Repeats | Desired Vpp before separation | Desired Vpp after separation | Max desired Vpp error | Max desired RMS error | Interference Vpp | Min attenuation | Status |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| I1 | 12 | 50.762-54.208 mV | 50.786-54.186 mV | 0.380 mV | 0.134 mV | 196.389-196.789 mV | 25.039 dB | CAPTURED |
| I2 | 3 | 51.071-51.645 mV | 51.071-51.645 mV | 0.732 mV | 0.259 mV | 202.517-202.591 mV | 58.822 dB | CAPTURED |
| I3 | 3 | 50.789-50.815 mV | 50.789-50.815 mV | 0.788 mV | 0.278 mV | 202.652-202.680 mV | 61.052 dB | CAPTURED |

The combined evidence contains 27 captures: 9 current M1/M2/M3 captures and 18 hash-verified I1/I2/I3 captures from the immediately preceding targeted run. Every capture contains 8192 samples. OTR, FIFO overflow, samples dropped and DMA error are zero; guard is PASS; seen=enqueued=sent=8192; endpoint codes 0 and 4095 were never observed.

## Engineering conclusion

- Recommended component-amplitude algorithm: joint multi-sine least squares, with FFT used for spectrum display and component initialization.
- DG4162 firmware `00.01.14` accepted the documented harmonic command family with CH1 OFF and zero error queue.
- The final M1/M2/M3 amplitudes use the already-qualified volatile ARB path because the harmonic mode's main amplitude normalizes composite Vpp and uniformly scaled M2/M3. The superseded harmonic captures remain as attribution evidence but are not used for the component gate.
- M1/M2/M3 status: `PASS`.
- Strong-interference dynamic-range status: `PASS`.
- Strong-interference offline-recovery status: `PASS`.
- Within the tested multi-tone and strong-interference scope, AN9238 hardware capability is sufficient; replacement is not indicated.
- Do not change the AN9238 input range yet. M5/M6 should first quantify system-level noise, headroom and filtering margin.
- Raw max-min, 50/250 mVpp single-tone Vpp/RMS and boundary-frequency single-tone gates were not rerun or reclassified in this continuation, per the explicit instruction.
- The 500 Hz spectrum-axis requirement still needs the P1 decimation/longer-record path; frequency interpolation is not counted as FFT-bin resolution.

## Final safe state

- DG4162 CH1 output: `OFF`.
- DG4162 offset: `0 V`.
- DG4162 SCPI error queue: `0,"No error"`.
- DAC1 active code: `0x2000`.
- fatal status: `0`.
- DAC error status: `0`.
- no Vivado, XSCT or hw_server process remained; TCP port 3121 was not listening.

## States

- `G_COMPONENT_AMPLITUDE_OFFLINE_PASS`
- `G_INTERFERENCE_ADC_DYNAMIC_RANGE_PASS`
- `G_INTERFERENCE_OFFLINE_RECOVERY_PASS`
- `G_ADC_HARDWARE_CAPABILITY_PASS`
- `G_500HZ_SPECTRAL_RESOLUTION_REQUIRES_P1`
- `FULL_DEVICE_ANALOG_PERFORMANCE_UNVERIFIED`
- `PHYSICAL_IO_MARGIN_UNVERIFIED`
