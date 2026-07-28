# M3 Hardware Review

Status: **offline source review complete; hardware execution not authorized**.

## Confirmed source evidence

- AX7Z020 manual PDF pages 45-48: J20/J21 connector tables and J20 power/ground
  pins.
- AX7Z020 schematic PDF pages 2, 13, 14: J20 `IO1_*` to PL Bank 34 and R68
  0-ohm connection from VCC3V3 to VCCIO_34; J21 is the separate Bank 35 path.
- AN9767 manual PDF pages 8-9 and module schematic page 1: DAC1 Pins 3-18,
  DAC2 Pins 19-34, 3.3 V digital interface.
- AD9767 datasheet pages 11-13: 14-bit straight binary, midpoint `0x2000`,
  WRT/CLK rising load edges, DATA setup >=2.0 ns, hold >=1.5 ns, maximum
  125 MSPS.
- AX7Z020 vendor example 13: AN9238 AD1 J21 data/clock mapping and direction.
- Vendor example 16 and merchant examples: timing/LUT cross-reference only;
  none of their pins, XCI, project settings, SG/MM2S, or DDR playback were
  copied.

The complete J20 table and evidence classifications are in
`M3_J20_AN9767_PIN_AUDIT.md`. All 32 J20 digital ports are Bank 34,
`LVCMOS33`, with no package-pin overlap with J21, PS, JTAG, or UART found.

## User-confirmed facts

AN9767@J20 DAC1, AN9238@J21 AD1, their coax connection, module power, JTAG,
and UART availability are `USER_CONFIRMED`. No LED criterion is used. These
facts are not promoted to measured evidence.

## Offline timing boundary

DATA launches on the opposite edge from the aligned CLK/WRT rising load edge.
The XDC uses a generated 50 MHz clock and `+2.5/-2.0 ns` output delays derived
from datasheet setup/hold plus the declared +/-0.5 ns unmeasured board-skew
assumption. Simulation checks setup, hold, phase, initialization, first code,
stop, glitches, and X/Z. Final implementation reports must prove all DAC1 DATA
registers occupy OLOGIC/IOB sites.

No offline evidence measures VCCO on the physical unit, connector seating,
clock/data eye margin, DAC voltage, ADC gain, or analog quality. Hardware
authorization remains mandatory.
