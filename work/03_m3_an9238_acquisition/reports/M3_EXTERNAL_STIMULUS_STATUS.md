# M3 External Stimulus Status

Status: **M3_AN9767_STIMULUS_CAPTURE_PASS / M3_LAB_PENDING_CLOSED**.

```text
STIMULUS_SOURCE=AN9767_DAC1
DAC_CONNECTOR=J20
ACTIVE_ADC_INPUT=AN9238_AD1
ADC_CONNECTOR=J21
```

Installation, DAC1/AD1 selection, coax and module power remain
`USER_CONFIRMED`. JTAG/UART, deterministic DAC control and the bounded
AN9767-DAC1 to AN9238-AD1 capture response are now `TOOL_VERIFIED` by final
hardware RUN_IDs recorded in `M3_BOARD_STATUS.md`.

Fixed midpoint, three increasing TWO_LEVEL presets, safe SINE_LUT and safe
RAMP were executed in order. Every stage returned to `0x2000`, and all
accepted captures had zero drops, overflow and DMA errors with intact guards.
This establishes the bounded M3 stimulus/capture path, not calibrated analog
performance.

Independent instrument supplement RUN_ID
`m3_lab_20260728_230258_616c74f` then verified the two fixed physical
connections without changing cables:

```text
TX-only: AX7Z020 -> J20 -> AN9767 DAC1 -> DS1102E CH1
RX-only: DG4162 CH1 -> AN9238 AD1 -> J21 -> AX7Z020 -> DMA/DDR
```

The TX scope sequence passed FIXED_MID, all three TWO_LEVEL stages,
SINE_LUT, RAMP, STOP, force-mid and recovery. The RX matrix passed 54/54
formal 8192-sample captures across 100 kHz, 1, 5, 10, 15 and 18 MHz at 20,
100 and 200 mVpp. This closes `M3_LAB_PENDING` as:

```text
M3_CONTEST_BAND_ANALOG_FUNCTIONAL_PASS
M3_PHYSICAL_IO_FUNCTIONAL_PASS
M3_LAB_PENDING_CLOSED
```

The lab supplement did not rerun the AN9767-to-AN9238 loopback. It does not
claim calibrated full-device performance. The retained limitations are:

```text
FULL_DEVICE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```
