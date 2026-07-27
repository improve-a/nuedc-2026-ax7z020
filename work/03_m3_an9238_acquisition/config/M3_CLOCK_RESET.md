# M3 Clock and Reset Contract

## Audited source

M2 configures PS `FCLK0` to 50 MHz and uses it for AXI-Lite, AXI DMA stream,
DMA memory map, GP0, HP0 and resets. M3 therefore freezes FCLK0 as the audited
input to `adc_clocking`; it does not guess or use the unrelated PL_GCLK1 pin.

```text
PS FCLK0 = 50 MHz
-> adc_clocking MMCM
   +-> adc_forward_clk = 50 MHz, phase 0 degrees
   +-> adc_capture_clk = 50 MHz, initial phase 0 degrees
-> ODDR forwards adc_forward_clk to AN9238 AD1 CLK
```

The first static capture phase is 0 degrees. Later 45/90/135/180-degree builds
are screening variants only. The physical clock/data flight time is not known,
so `PHYSICAL_IO_MARGIN_UNVERIFIED` remains asserted.

## CDC policy

The ADC capture domain and AXI/FCLK0 domain are treated as asynchronous for
all data and control crossings even though both nominally run at 50 MHz. Data
uses `xpm_fifo_async` with `RELATED_CLOCKS=0`. Configuration uses a held shadow
bus plus toggle request/ack. Status uses atomic snapshot handshakes.

## Reset release

The ADC reset qualification chain has FPGA INIT=`111`. Once the MMCM output
clock starts, `LOCKED=0` synchronously holds all three stages asserted and
three consecutive locked edges are required for release. PS reset resets the
MMCM; the 32-cycle software-reset level crosses into the ADC domain through
`xpm_cdc_single` and is applied synchronously. No ordinary LUT drives an
asynchronous preset/clear pin. M3 start is permitted only when:

```text
MMCM locked
AND adc reset released
AND axi reset released
AND wr_rst_busy = 0
AND rd_rst_busy = 0
AND configuration commit acknowledged
AND capture/packetizer idle
AND DMA source selection stable
```

No ordinary logic gates the ADC clock. `COMMAND_STOP_ABORT` closes the capture
window and resets state machines; reset sequencing, not clock gating, restores
the path.
