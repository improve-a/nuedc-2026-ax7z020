# M2 Design

## Implemented architecture

The formal path is `M1 m1_top -> transparent 32-bit AXI-Stream adapter -> AXI
DMA Simple S2MM -> PS S_AXI_HP0 -> DDR`. The adapter passes TDATA, TVALID,
TREADY and TLAST directly and fixes TKEEP to `4'b1111`; it adds no FIFO or
packetizer.

PS M_AXI_GP0 drives two parallel control slaves: M2 control at `0x43C00000`
and AXI DMA control at `0x40400000`, each with a 64 KiB window. The M0 control
IP is absent. M0 contributes only the board-proven PS7 preset and build/reset
methods; M1 RTL is referenced directly from its committed files and was not
modified.

AXI DMA 7.1 is configured with SG=0, MM2S=0, S2MM=1, stream width 32, DRE=0
and BTT width 23. DMA S2MM IRQ is connected through `xlconcat` to PS IRQ_F2P
and BSP interrupt ID 61. FCLK0 is the sole PL/AXI clock at 50 MHz; all related
interfaces share its reset domain, so M2 adds no data CDC.

The AXI-Lite register block uses independent AW/W capture, locked read/write
responses, WSTRB, SLVERR for illegal access, W1P commands, W1C status with
hardware-set priority, shadow/commit configuration, source-only soft reset,
and an atomic status snapshot. The exact map is frozen in
`config/M2_REGISTER_MAP.md`.

## Memory and ownership

All application sections, heap, stack and MMU table link into OCM. DMA storage
uses three runtime DDR slots derived from generated BSP DDR bounds
`0x00100000..0x3FFFFFFF`. Each 16512-byte, 64-byte-aligned slot contains a
front guard, 16384-byte maximum payload area and rear guard. FINAL reproduced:

- A: `0x3FEF3E80`
- B: `0x3FEF7F00`
- sacrificial: `0x3FEFBF80`

D-cache stays enabled. Software flushes and invalidates the entire fixed slot
for every transfer, even for short packets. A/B ownership follows
`FREE -> DMA_OWNED -> CPU_OWNED -> FREE`; error recovery first resets DMA and
the source, validates the slot and only then releases ownership.

Simple mode submits the next transfer only after the current transfer
completes. M1 can legally hold a stalled beat while TREADY is low. Therefore
the implementation is a deterministic contest baseline for a backpressurable
source, not a hardware descriptor queue or a gapless real-ADC capture path.

M2 sources are uncommitted.
Validated source snapshot SHA-256: `966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`.
