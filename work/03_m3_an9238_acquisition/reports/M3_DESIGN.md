# M3 Design

Status: **OFFLINE IMPLEMENTATION COMPLETE**.

M3 adds an AN9238 AD1 acquisition source beside the frozen M1 stream source and
reuses the frozen M2 Simple S2MM DMA/DDR path. The stream mux changes source
only while idle and locks the selected source for the complete packet.

## Data path

1. A 50 MHz FCLK0-driven MMCM and ODDR generate the candidate AN9238 sampling
   clock on the reviewed AD1 pin.
2. Twelve ADC data inputs are captured in IOB registers. The candidate mapping
   follows the matching AX7Z020 AN9238 example and remains PREPOWER-gated.
3. RAW format preserves offset-binary bits `[11:0]`; container bit 12 is the
   OTR field and is tied low because the module route does not expose OTR.
4. SIGNED format computes `raw - 0x800` and sign-extends to 16 bits.
5. An 8192-entry XPM asynchronous FIFO crosses into the 50 MHz AXI domain.
6. Two 16-bit samples form one 32-bit AXI beat, earlier sample in `[15:0]`,
   later sample in `[31:16]`, with `TKEEP=4'hF` and exact final-beat `TLAST`.

Only even capture lengths from 2 through 8192 samples are accepted. FIFO
overflow, fatal underflow, invalid configuration and active-transfer conflicts
are sticky, observable and recoverable through the defined software sequence.

## Clock, reset and CDC contracts

The ADC and AXI domains are treated as asynchronous even when both are
nominally 50 MHz. Configuration uses `xpm_cdc_handshake`; start and abort use
toggle synchronizers; status counters use an atomic request/acknowledge
snapshot. The snapshot generation register lets software prove that a new
coherent image was returned. Software reset crosses through `xpm_cdc_single`.
ADC reset release is synchronous after three locked ADC clock edges.

## Control and software

M3 AXI-Lite control is mapped at `0x43C10000`; the frozen M2 controller remains
at `0x43C00000` and AXI DMA at `0x40400000`. The standalone OCM application
arms S2MM before asserting M3 start, maintains two DDR capture slots, handles
cache coherency, interrupt/timeout/error recovery, and exposes self-test, RAW,
external-stimulus, stress, recovery, dump and status commands over UART. It
does not program or alter `AD9361_TX1`.
