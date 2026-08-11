# G Multitone Component Validation

RUN_ID: `g_adc_20260729_091527_6dc23e9`

Command source: DG4000 Programming Guide PGB04108-1110, `APPLy:HARMonic`, `HARMonic`, `TRACe:DATA` and `APPLy:USER` subsystems. Firmware: `00.01.14`. Qualification was performed once with CH1 OFF; each command returned `0,"No error"` and required readback matched. Existing single-tone controls were inherited and not re-qualified. Final M1/M2/M3 evidence uses host-normalized volatile ARB so each programmed component is preserved without the harmonic mode's composite-Vpp normalization.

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

Result: `PASS`. Component peak, Vpp, RMS, phase and FFT frequency evidence is retained in each per-capture JSON. The formal 5 mV component gate is applied to peak amplitude.
