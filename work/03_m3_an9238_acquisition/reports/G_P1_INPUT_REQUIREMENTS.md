# G P1 Input Requirements

RUN_ID: `g_adc_20260729_091527_6dc23e9`

## 500 Hz spectrum resolution

M3 raw capture has Fs=50 MHz, N=8192, observation time=163.84 us and bin spacing=6103.515625 Hz. Frequency interpolation and sine fitting are estimators and do not satisfy the 500 Hz spectrum-axis requirement.

One concrete P1 configuration is:

- effective Fs: 2.048 MHz
- FFT N: 4096
- observation time: 2.000 ms
- bin spacing: 500 Hz
- decimation from 50 MHz: implement a rational rate change to 2.048 MHz, or choose an integer-decimation alternative with N adjusted so Fs_eff/N <= 500 Hz

An integer-only alternative is decimation by 25 to Fs_eff=2 MHz with N=4096, giving 488.28125 Hz bins and 2.048 ms observation. The anti-alias filter must preserve 10-500 kHz and reject folded content before decimation.

## M5/M6 requirements

1. Add anti-alias filtering and decimation for the display/measurement path; keep the 50 MS/s raw path for diagnostics.
2. Use at least 4096 effective samples and complete acquisition, analysis and display within the formal 2 s limit.
3. Compute composite true RMS after DC removal over a sufficiently long observation interval.
4. Use FFT for display and initialization, then joint multi-sine least squares for component peak amplitudes and phases.
5. Preserve the qualified DG4162 harmonic/ARB sequences and USBTMC EOM handling for regression use.
6. Do not change ADC range until system-level filtering tests quantify headroom and noise margin.

State: `G_500HZ_SPECTRAL_RESOLUTION_REQUIRES_P1`.
