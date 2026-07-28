# M3 AN9767-to-AN9238 Acquisition

This directory contains the reproducible M3 implementation for the canonical
loopback route:

```text
AN9767 DAC1@J20 -> coax -> AN9238 AD1@J21
-> capture/FIFO/packetizer/mux -> frozen M2 Simple S2MM -> DDR
```

The AN9767 block is a minimal independent safe stimulus source. It does not
add MM2S, SG, DDR waveform playback, a DAC FIFO, or the full M7 DAC path.
Reset and software boot hold both DAC channels at `0x2000`; dynamic output is
commanded only. M0, M1, and M2 remain frozen dependencies.

Generated Vivado/SDK artifacts stay under ignored directories. Tracked
evidence distinguishes the historical AN9238-only baseline from the corrected
AN9767-inclusive build. No offline artifact implies a board or analog PASS.

Current safety boundaries remain `M3_LAB_PENDING`,
`ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`, and
`PHYSICAL_IO_MARGIN_UNVERIFIED`.
