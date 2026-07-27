# M1 AXI-Stream Reference Decisions

## 1. Scope and authority

This note records the bounded M1-REF review performed before M1 RTL was created. Only AXI-Stream-related handwritten RTL, interface metadata, and Block Design connection Tcl were inspected under:

- `course_s2_sdk/course_s2_sdk/10_dma_loopback/`
- `course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/`
- `course_s2_sdk/course_s2_sdk/16_ad9767_sg_dma/`

The implementation authority order is:

1. `M1_INTERFACE_CONTRACT.md`
2. `M1_VERIFICATION_MATRIX.md`
3. AMD/Xilinx AXI4-Stream rules
4. Correct official-template handshake structures
5. ALINX examples as interface/connection references only

No Vivado template was generated and no broad Vivado installation scan was performed.

## 2. `10_dma_loopback`

Inspected source:

- `dma_test.srcs/sources_1/bd/top/hw_handoff/top_bd.tcl`

Confirmed organization:

```text
AXI DMA M_AXIS_MM2S
  -> AXI4-Stream Data FIFO S_AXIS
  -> AXI4-Stream Data FIFO M_AXIS
  -> AXI DMA S_AXIS_S2MM
```

System ILA observes both stream interfaces. DMA, FIFO, ILA, HP0 and their AXI-side logic use the same FCLK0-derived clock in this example.

Decision:

- Adopt the interface-level idea that a complete AXI-Stream interface is connected as a unit and observed at the producer and consumer boundaries.
- In M2, use the M1 source as the S2MM producer and put any required elasticity/CDC in an explicit AXI-Stream FIFO or register slice.
- Do not copy the entire loopback BD, MM2S path, DDR configuration, or DMA software into M1.
- M1 contains no FIFO or DMA.

## 3. `13_ad9238_dma_hdmi`

Inspected sources:

- `repo/ad9238_sample_1.0/src/ad9238_sample.v`
- `repo/ad9238_sample_1.0/component.xml`
- `ad9238_dma_hdmi.srcs/sources_1/bd/design_1/hw_handoff/design_1_bd.tcl`

Confirmed interface/connection facts:

- The custom master exposes 16-bit `TDATA`, 2-bit `TKEEP`, `TLAST`, `TVALID` and `TREADY`.
- Each ADC stream passes through an AXI4-Stream register slice before a Simple S2MM DMA input.
- The register slice is configured for two data bytes; one path explicitly enables `TKEEP` and `TLAST`.

Protocol problems found in the handwritten master:

1. `M_AXIS_tvalid` is assigned as `M_AXIS_tready & (...)`. This makes `TVALID` depend combinationally on `TREADY` and violates the frozen M1 contract.
2. FIFO read enable is `M_AXIS_tready & ~empty`. A read can be launched merely because the sink was ready before a registered output slot has accepted and retained the returned standard-read FIFO word.
3. The design uses a one-cycle standard-read FIFO but does not implement a conventional output-valid holding register. Its `tvalid_en` workaround still gates visible `TVALID` with current `TREADY`.
4. `TDATA`, `TVALID` and `TLAST` are not expressed as one stable registered payload under stall.
5. The packet counter advances on `M_AXIS_tvalid`, not on an independently written `TVALID && TREADY` fire expression. In this example `TVALID` already includes `TREADY`, but that coupling is itself noncompliant.
6. `sample_len` is copied across clock domains through ordinary per-bit registers rather than an atomic request/ack transfer.
7. FIFO `full`, `overflow`, reset-busy and data-valid status are left unobserved.

Decision:

- Reuse only the outward interface direction, the idea of an optional downstream register slice, and the later S2MM connection form.
- Do not copy its FIFO read control, `TVALID`, `TLAST`, packet count, reset, or CDC implementation.
- M1 is a clean rewrite with registered payload/valid/last and state advance only on `TVALID && TREADY`.

## 4. `16_ad9767_sg_dma`

Inspected sources:

- `ip_repo/ad9767_send_1.0/src/ad9767_sender.v`
- `ip_repo/ad9767_send_1.0/component.xml`
- `dma_da.srcs/sources_1/bd/top/hw_handoff/top_bd.tcl`

Confirmed organization:

- The custom block is a 16-bit AXI-Stream slave with 2-bit `TKEEP`, `TLAST`, `TVALID` and `TREADY`.
- AXI DMA MM2S connects directly to each DAC sender stream input.
- The slave asserts `TREADY` from FIFO space and records data only when `TREADY && TVALID` is true.

Decision:

- Adopt only the sink-side handshake idea: an input word is accepted exclusively on `TVALID && TREADY`.
- The example ignores `TKEEP` and `TLAST`, does not expose complete overflow/underflow handling, and is dedicated to DAC playback; it is not an M1 packet checker or source.
- Its SG DMA, DAC clocks, FIFOs, AXI-Lite control and physical output path remain outside M1.

## 5. Frozen M1 reference boundary

M1 will provide a parameterized 32-bit master with `TDATA`, `TVALID`, `TREADY` and `TLAST`. It intentionally omits `TKEEP` because every transfer is a complete word. A future M2 wrapper may add all-ones `TKEEP` when required by the selected DMA interface configuration.

The ALINX examples are not evidence that their custom stream RTL is protocol-correct. The formal M1 contract and self-checking simulation are the implementation source of truth.
