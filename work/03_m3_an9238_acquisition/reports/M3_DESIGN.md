# M3 Corrected Design

Status: **AN9767-inclusive implementation complete; final evidence rerun pending**.

## Topology and isolation

The corrected design adds an independent AN9767 DAC1 safe stimulus peripheral
to the existing AN9238 AD1 acquisition subsystem:

```text
AN9767 generator -> DAC1 DATA/CLK/WRT@J20 -> external coax
AN9238 AD1@J21 -> FIFO/packetizer -> packet-safe mux -> frozen M2 S2MM -> DDR
```

The DAC never enters the stream mux or DMA directly. M1 reset-default routing,
the AN9238 internal test sources, AXI-stream width, packet semantics, addresses,
and M2 DMA parameters remain unchanged.

## AN9767 datapath

`an9767_test_source` supports fixed midpoint, three software presets through a
general two-level mode, bounded ramp, and a 16-entry sine LUT. Configuration
outside `0x1F00..0x2100`, illegal modes, zero periods/dividers/phase step,
commit while running, repeated start, or start before initialization is
rejected and reported. Force-mid has highest priority.

DAC1 DATA is registered on the falling 50 MHz edge into output IOBs. DAC1
CLK/WRT are continuous same-phase ODDR outputs; the following rising edge is
the active load edge. DAC2 DATA is static `0x2000` and its aligned CLK/WRT run
continuously so physically connected inputs are neither floating nor unknown.
Four midpoint load edges precede `DAC_INIT_DONE`.

## Sine fixed-point contract

- LUT coefficient: signed Q1.8-style integer range `-256..+256` in 10 bits.
- Amplitude: unsigned 14-bit code delta, accepted range `0..0x0100`.
- Product: signed 25 bits; arithmetic right shift by 8 restores code units.
- Offset: signed 25-bit `8192`; output uses the safe 14-bit result.
- Quantization: LUT coefficients are fixed integer approximations of 256*sin;
  no run-time coefficient quantization or saturation is performed because
  commit validation proves the result stays within the safe window.
- Pipeline latency: combinational scale into the next source register update;
  output interface adds the falling-edge IOB launch boundary.
- Resource policy: `use_dsp=no` requests LUT fabric for this 50 MHz control-rate
  multiply; the final hierarchical utilization report is authoritative.

## Control, CDC, and software

The existing AXI-Lite slave gains DAC shadow registers at `0x0100..0x0128`
and snapshot status at `0x0140..0x0154`. A 197-bit XPM handshake transports
one atomic record; start/stop/force use reset-aware pulse CDC. DAC status joins
the existing 512-bit coherent snapshot.

Bare-metal boot prints embedded RUN_ID/Git/source-manifest identity, validates
M2/M3 hardware IDs, initializes DMA/IRQ, forces midpoint, proves init/safe
status, and only then enters the command loop. No dynamic waveform starts
automatically. Every loopback/failure exit returns the DAC to midpoint and
uses the existing capture/DMA recovery path.

No offline result proves analog output, external capture, or physical timing
margin.
