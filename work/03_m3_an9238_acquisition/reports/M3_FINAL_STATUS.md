# M3 Final Status

Status: **M3_AUTOMATABLE_WORK_COMPLETE; HARDWARE_ACTION_REQUIRED**.

Offline evidence RUN_ID: `dev_m3_offline_20260727_211518_final`.

Asserted:

- `M3_AUTOMATABLE_WORK_COMPLETE`
- `M3_OFFLINE_DIGITAL_PASS`

Not asserted:

- `M3_PREPOWER_CHECK_PASS`
- `M3_POWERON_CHECK_PASS`
- `M3_HARDWARE_READY_PASS`
- `M3_BOARD_DIGITAL_PATH_PASS`
- `M3_DIGITAL_PASS`
- `M3_EXTERNAL_STIMULUS_CAPTURE_PASS`
- `M3_M0_M2_REGRESSION_PASS`
- `M3_ENTER_M4_PASS`

The task is intentionally stopped before the first real hardware action. No
bitstream or ELF was downloaded, no ADC clock was driven, no real capture was
started, and `AD9361_TX1_STATE` remains `UNTOUCHED_BY_CODEX`.
