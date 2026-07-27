# M2 Reference Decisions

- AXI DMA uses Simple S2MM because M2 needs bounded receive transfers and a
  transparent error/recovery baseline. MM2S and SG are disabled.
- M1 emits full 32-bit words; TKEEP is therefore constant 1111.
- No FIFO is added because FCLK0 is shared and M1 is legally backpressured.
- M0 is used only for the PS7 preset, reset, Tcl, OCM, SDK/XSCT, UART, and
  evidence methods. The M0 control IP is absent from the M2 BD.
- M2 control and DMA S_AXI_LITE are parallel GP0 slaves.
- Normal software sections remain in OCM so map auditing cleanly separates
  execution memory from runtime DDR DMA buffers.
- DDR buffers are computed runtime physical addresses rather than large static
  `.dma_rx` objects, preventing OCM exhaustion and stale linker assumptions.
- A/B slots establish explicit ping-pong ownership. A sacrificial slot bounds
  frame-length mismatch experiments away from accepted data and software.
- Cache maintenance covers the complete fixed slot because partial ranges can
  hide guard corruption or preserve dirty cache lines around a short packet.
- Source soft reset restores M1 from a stalled/incomplete packet without
  resetting its AXI-Lite control interface or pretending to reset DMA.
- STATUS_SNAPSHOT atomically captures multiword and concurrently changing M1
  status; unprotected LO/HI live reads are not used as an atomic value.
- Short BTT versus a longer legal M1 packet is only a candidate safe physical
  DMA error stimulus. Its actual IRQ/DMASR behavior must be observed, bounded
  to three safe combinations with three attempts each, and never inferred.
- A real DMA ERR IRQ through s2mm_introut/GIC/ISR/ack/reset/recovery is required
  for M2_BOARD_PASS and M2_ALL_PASS. Logic injection cannot replace it.
- Simple DMA reload gaps can stall M1, so M2 proves repeatable transfers from a
  backpressurable source, not lossless continuous ADC acquisition.

DEV discovery TOOL_CONFIRMED AXI DMA 7.1 as Simple S2MM with SG=0, MM2S=0,
S2MM=1, stream width=32, DRE=0, and BTT length width=23. The current-run BSP
macros are `XPAR_M2_STREAM_SUBSYSTEM_0_BASEADDR`,
`XPAR_AXIDMA_0_DEVICE_ID`, and
`XPAR_FABRIC_AXI_DMA_0_S2MM_INTROUT_INTR` (generated value 61U). M2-G also
BOARD_CONFIRMED the safe short-BTT stimulus: real IOC+ERR IRQ status
`0x00005000`, DMASR `0x00000011`, ERR-priority decode, ack, DMA/source reset,
and a later word-perfect transfer. FINAL must reproduce all facts from its own
HDF/BSP/bit/ELF; DEV values are not imported as generated artifacts.
