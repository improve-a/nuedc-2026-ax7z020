# M2 Memory Map

## PL control address state

| Object | Expected selection | State | Confirmation | Failure gate |
|---|---|---|---|---|
| M2 control | 0x43C00000 / 64 KiB | TOOL_CONFIRMED | M2-C Tcl assigned/read back `0x43C00000/0x00010000` | any mismatch/overlap |
| AXI DMA S_AXI_LITE | 0x40400000 / 64 KiB | TOOL_CONFIRMED | M2-C Tcl assigned/read back `0x40400000/0x00010000` | any mismatch/overlap |
| DMA -> DDR | M_AXI_S2MM -> S_AXI_HP0 | TOOL_CONFIRMED | M2-C BD validate and 1 GiB HP0 segment readback | missing/wrong direction |

The formal BD does not instantiate the M0 control IP. M2 control and AXI DMA
control are parallel slaves of PS M_AXI_GP0.

## OCM software

M2 reuses the M0 OCM link model. `.vectors`, text, rodata, data, bss, heap,
all exception stacks, and the MMU table must lie in the current BSP's OCM
range. The link map is authoritative. No 16 KiB payload, slot, or expected
array is statically allocated in OCM.

## DDR runtime test window

DDR base/high are TOOL_CONFIRMED from the current-run BSP as
`XPAR_PS7_DDR_0_S_AXI_BASEADDR=0x00100000` and
`XPAR_PS7_DDR_0_S_AXI_HIGHADDR=0x3FFFFFFF`. M2-E confirms
the selected range by full CPU read/write testing before DMA initialization.

Constants:

```text
CACHE_ALIGNMENT   = 64 bytes
GUARD_BYTES       = 64 bytes front + 64 bytes rear
MAX_PAYLOAD_BYTES = 4096 * 4 = 16384 bytes
SLOT_BYTES        = align64(64 + 16384 + 64) = 16512 bytes
SLOT_COUNT        = 3 (A, B, sacrificial)
DDR_TOP_MARGIN    = 1 MiB minimum
```

At runtime, align down `(DDR_HIGH + 1 - DDR_TOP_MARGIN - 3*SLOT_BYTES)` to
64 bytes, using checked `uintptr_t` arithmetic. Consecutive aligned slots are
BUFFER_A, BUFFER_B, and SACRIFICIAL_SLOT. Every computed start/end must remain
within generated DDR base/high, not wrap, and not overlap another slot.

Each slot is front guard, maximum payload storage, rear guard, and any final
alignment padding. Cache maintenance always covers SLOT_BYTES, independent of
the current packet length. The sacrificial slot is never used for a normal
accepted result and is the only permitted error-injection target.

The frozen runtime calculation yields BUFFER_A `0x3FEF3E80`, BUFFER_B
`0x3FEF7F00`, and SACRIFICIAL_SLOT `0x3FEFBF80`, ending at `0x3FEFFFFF`.
These are TOOL_CONFIRMED by M2-D and were BOARD_CONFIRMED in DEV by M2-E's
five-pattern full-slot CPU test. FINAL must independently reproduce them.
