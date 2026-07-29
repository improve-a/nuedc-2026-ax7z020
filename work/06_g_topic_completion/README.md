# G topic completion

This directory contains the contest-oriented `G_MEASURE_PROFILE` implementation.
It is derived only from `M5M7_SOURCE_COMMIT=5e701cd2ef2e4be7d9383324dd8257b4bcab48d0`.

Frozen measurement profile:

- ADC and M4 input: 50 MS/s, signed 18-bit normalized samples.
- Direct polyphase FIR decimation: R20.
- Effective sample rate: 2.5 MS/s.
- FIR: 321 taps, signed Q1.17 coefficients, 0--500 kHz passband, stopband from 1 MHz.
- Capture: 164160 input samples -> 8208 decimated outputs; discard 16 warm-up outputs -> 8192 analysis samples.
- FFT: 8192 points, natural order, block floating point.
- Formal fine measurement: same-frame PS harmonic fit using `(capture_id, frame_id, config_version)`.
- Display: 1280x720 HDMI through the ALINX-proven VDMA/dynamic-clock/rgb2dvi route.

Generated build and evidence artifacts are intentionally ignored until a source commit is frozen.

Reproducible gates (PowerShell from the repository root):

```powershell
& .\work\06_g_topic_completion\tools\run_targeted_regression.ps1
& .\work\06_g_topic_completion\tools\run_full_build.ps1
& .\work\06_g_topic_completion\tools\run_software_build.ps1
python .\work\06_g_topic_completion\tools\run_g_board_smoke.py
python .\work\06_g_topic_completion\tools\lab_acceptance.py --discover
python .\work\06_g_topic_completion\tools\lab_acceptance.py --dry-run-self-test --output .\work\06_g_topic_completion\evidence\acceptance_automation\<RUN_ID>
& .\work\06_g_topic_completion\tools\collect_final_evidence.ps1
```

`run_g_board_smoke.py` performs only volatile JTAG programming. It does not
write QSPI/Flash, and its digital HDMI initialization token is not a substitute
for physical display inspection. Formal calibration/acceptance requires an
explicit reviewed lab configuration and traceable oscilloscope references.
The acceptance tool's real mode is additionally locked by the exact human wiring
confirmation string. Discovery only enumerates VISA/serial resources and sends
zero SCPI commands. Dry-run calibration/results are simulation evidence and can
never be used as requirement 1 or requirement 2 physical PASS evidence.
