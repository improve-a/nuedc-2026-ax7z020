# M2 Interface Contract

## Scope and authority

M2 directly compiles the tracked M1 RTL in `work/01_m1_axis_source/rtl` and
does not copy or modify it. The M1 contract remains authoritative for pattern,
packet, commit, start, stop, continuous, error, and reset semantics.

M2 contains no ADC, DAC, DSP, MM2S, Scatter-Gather, Linux, or non-backpressured
continuous acquisition claim.

## Stream contract

`m2_axis_dma_adapter` is a wire-level adapter:

```text
dma_tdata  = m1_tdata       (32 bits)
dma_tvalid = m1_tvalid
m1_tready  = dma_tready
dma_tlast  = m1_tlast
dma_tkeep  = 4'b1111
```

The adapter does not packetize, buffer, transform, suppress, duplicate, or
generate beats. While `TVALID && !TREADY`, TDATA/TKEEP/TLAST/TVALID remain
stable. A beat and all M1 state advance only on `TVALID && TREADY`.

M1 legal `packet_words` is 1 through 4096. DMA BTT is exactly
`packet_words * 4`, so the AXI DMA length field must support at least 16384
bytes and therefore be at least 15 bits.

## Clock and reset

The baseline is a single FCLK0 domain for M1, M2 AXI-Lite, DMA stream,
DMA memory-map, DMA AXI-Lite, GP0 interconnect, and HP0 interconnect. No CDC
exists in this baseline. A later clock split requires an explicit supported
clock converter or AXI-Stream asynchronous FIFO plus domain-local reset.

Global reset uses the M0-proven FCLK_RESET0_N inverter and proc_sys_reset.
M2 AXI-Lite is reset only by the peripheral reset. `source_soft_reset` resets
M1 only and does not reset M2 AXI-Lite, DMA, GP0, or HP0.

The source reset controller asserts reset when either the global hard reset or
a W1P soft-reset request is active, holds the soft request for four clocks, and
uses asynchronous assertion with two-clock synchronous release. After reset,
M1 active configuration is invalid and software must recommit.

## M1 port mapping

All M1 widths are retained: mode 3, fixed/counter data 32, PRBS seed 31,
packet words 13, config version 32, packet sequence 32, total transfers 64,
last-completed words 13, sticky errors 10, error count 32, last code 8.

Shadow fields are persistent RW AXI-Lite registers. `cfg_commit`, `start`,
`stop`, `error_clear`, `source_soft_reset`, and `status_snapshot` are one-clock
W1P commands emitted once per successful AXI write, independent of BREADY.

## Snapshot

A successful STATUS_SNAPSHOT command captures total transfer count, packet
sequence, last completed words, M1 error state, active configuration version,
live status, and event flags in one clock event. Snapshot registers remain
stable until the next snapshot. Software never treats separate live LO/HI
reads as an atomic 64-bit value.

## Start, completion, and recovery

Normal order is shadow -> commit -> wait active version and idle -> initialize
and flush a complete DDR slot -> arm exact S2MM BTT -> confirm accepted ->
start M1 -> wait bounded completion -> invalidate the complete slot -> guard,
payload, poison, and status checks. Starting M1 before S2MM is forbidden.

On timeout or DMA frame error: stop accepting new work, reset DMA with a
bounded wait, soft-reset M1, invalidate and inspect the affected slot, restore
ownership only after cleanup, recommit, and prove a later legal transfer.
