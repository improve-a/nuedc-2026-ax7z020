# M3 Verification Matrix

## Corrected offline suite

The unified Vivado Simulator 2019.1 runner executes 25 tests and checks tool
exit code, fatal/error text, a unique PASS sentinel, per-tool timeout, residual
simulation processes, and source SHA-256.

- AN9767: safe source modes/negative cases, interface setup/hold/phase/init,
  atomic control CDC, and concurrent DAC/ADC/source-mux integration.
- Original M3: exhaustive format, packet-safe mux, packetizer positive and
  negative recovery, ADC input capture, AXI-Lite, capture-controller negative,
  and coherent snapshot.
- All legal packet lengths: 2, 4, 16, 258, 1024, 4096, 8192.
- FIFO clocks: 47, 49, 50, 51, 53 MHz against 50 MHz AXI.
- End-to-end 258-sample internal COUNTER12 capture with randomized backpressure.

No assertion, checker, negative case, or existing test may be removed to gain
PASS. Final evidence must use one fresh correction RUN_ID after all tracked
sources are frozen.

## Build gates

OOC covers the three AN9767 modules plus all acquisition/control tops. The
full Tcl rebuild must repackage IP, regenerate/validate BD, read back addresses,
DMA parameters and ports, synthesize, implement, write bit/HDF, and verify:
WNS/TNS/WHS/THS nonnegative, DRC errors zero, unconstrained/no-clock zero,
actual critical warnings/errors zero, CDC safe, all J20/J21 I/O present,
expected DATA IOB registers, generated clocks and output delays.

SDK/XSCT must build a standalone OCM ELF from the new HDF, audit generated
address/IRQ macros, and hash the bit, HDF, ELF, source manifest, and reports.

## Hardware sequence (not yet authorized)

After `ALLOW_M3_AN9767_FIXED_MID_0X2000`, start with fixed midpoint and a short
real AD1 capture. Only after that passes may preset 1 (`1FF0/2010`) run, then
presets 2/3, sine, and ramp. Any persistent OTR, rails, clipping, dropped
sample, FIFO/DMA/guard, thermal, or power fault forces midpoint and abort.
