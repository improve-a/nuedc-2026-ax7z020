# M3 Board Status

Status: **HARDWARE_ACTION_REQUIRED**.

- `M3_PREPOWER_CHECK_PASS`: not asserted.
- `M3_POWERON_CHECK_PASS`: not asserted.
- `M3_HARDWARE_READY_PASS`: not asserted.
- `M3_BOARD_DIGITAL_PATH_PASS`: not asserted.
- `M3_RAW_PATH_SMOKE_PASS`: not asserted.

No M3 bitstream has been programmed and no AN9238 clock or real capture has
been started by this task.

The next gate is the physical `M3_PREPOWER_CHECK_PASS` review. Programming the
current image would begin driving the candidate 50 MHz AN9238 clock, so no
download is permitted until connector orientation, Bank VCCO, module 5 V,
output-driver conflicts and the intended AD1 analog input are confirmed on the
actual hardware.
