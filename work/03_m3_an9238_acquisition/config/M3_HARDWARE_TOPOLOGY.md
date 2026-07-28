# M3 Hardware Topology Contract

## Canonical physical route

```text
XC7Z020 Bank 34 -> J20 -> AN9767 DAC1 -> coax -> AN9238 AD1 -> J21
-> XC7Z020 Bank 35 -> M3 acquisition -> M2 Simple S2MM -> DDR
```

The user confirms module installation, DAC1/AD1 channel selection, coax,
module power, JTAG and UART availability. These facts are `USER_CONFIRMED`,
not measured or tool-verified evidence.

Board manual pages 45-46 and schematic pages 2/13 establish J20 as the Bank 34
IO1 connector. R68 (0 ohm) connects VCC3V3 to VCCIO_34. J20 Pin 1 is GND,
Pin 2 is +5 V, Pins 37/38 are GND, and Pins 39/40 are +3.3 V on the carrier.
AN9767 manual pages 8-9 assign module Pins 3-18 to DAC1 and Pins 19-34 to
DAC2. The exact signal/package map is frozen in
`reports/M3_J20_AN9767_PIN_AUDIT.md`.

Both J20 and J21 interfaces use `LVCMOS33`; J20 and J21 are separate Bank 34
and Bank 35 routes and have no identified PS, JTAG, UART, or mutual pin
conflict. DAC2 inputs are physically routed, so M3 drives its data at `0x2000`
and supplies continuous aligned CLK/WRT without dynamic waveform generation.

No programming or J20 clock drive is authorized before the explicit hardware
gate. `PHYSICAL_IO_MARGIN_UNVERIFIED` and
`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED` remain mandatory.
