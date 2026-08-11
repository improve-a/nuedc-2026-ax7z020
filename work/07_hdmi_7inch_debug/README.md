# AX7Z020 7-inch HDMI compatibility debug

This directory is an isolated, JTAG-only HDMI diagnosis path. It does not
modify the accepted G-topic BIT/HDF/ELF, measurement algorithms, ADC path,
calibration data, or physical-acceptance evidence.

The first image is a direct PL color-bar generator:

`fixed MMCM -> CEA-861 timing/color bars -> rgb2dvi -> TMDS`

VDMA, VTC, DDR frame buffers, and UI drawing software are intentionally absent
from the video path. The PS application only reports the compiled timing and
read-only runtime status over UART.

Only volatile JTAG loading is supported by the scripts in this directory.
There is no QSPI/Flash programming command.
