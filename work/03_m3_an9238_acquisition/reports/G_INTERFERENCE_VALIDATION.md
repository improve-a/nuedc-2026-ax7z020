# G Interference Validation

RUN_ID: `g_adc_20260729_091527_6dc23e9`

I2 and I3 use documented DG4162 internal harmonic output. I1 uses a host-generated, normalized 2000-point volatile ARB with a 10 kHz repetition rate (logical 20 MS/s), uploaded by `TRACe:DATA VOLATILE` and selected by `APPLy:USER`. The ARB data SHA-256, normalization scale, total Vpp and component programming values are retained in the run evidence.

| Case | Repeats | Desired Vpp before separation | Desired Vpp after separation | Max desired Vpp error | Max desired RMS error | Interference Vpp | Min attenuation | Status |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| I1 | 12 | 50.762-54.208 mV | 50.786-54.186 mV | 0.380 mV | 0.134 mV | 196.389-196.789 mV | 25.039 dB | CAPTURED |
| I2 | 3 | 51.071-51.645 mV | 51.071-51.645 mV | 0.732 mV | 0.259 mV | 202.517-202.591 mV | 58.822 dB | CAPTURED |
| I3 | 3 | 50.789-50.815 mV | 50.789-50.815 mV | 0.788 mV | 0.278 mV | 202.652-202.680 mV | 61.052 dB | CAPTURED |

Dynamic-range result: `PASS`. Offline desired-component recovery result: `PASS`. No M5 hardware-filter PASS is claimed.
