# M2 AXI-Lite Register Map

Base is PLANNED as `0x43C00000`, range 64 KiB. M2-C must explicitly assign,
read back, and assert the final address. Software uses generated BSP macros.

The bus is 32-bit byte-addressed AXI4-Lite with a 16-bit local address. AW and
W are buffered independently. Misaligned, unmapped, and writes to RO registers
return SLVERR. Reads are snapshotted at AR handshake and remain stable under
RREADY backpressure. RW writes honor WSTRB. W1P/W1C bits act only in strobed
lanes of a successful write and never repeat while BREADY is low.

| Offset | Name | Access | Reset | Definition |
|---:|---|---|---:|---|
| 0x0000 | ID | RO | 0x4D325A30 | ASCII-like M2/Z0 identity |
| 0x0004 | VERSION | RO | 0x00020001 | M2 register ABI 2.1 |
| 0x0008 | CAPABILITY | RO | 0x00001F1F | 32-bit stream, four modes, snapshot, soft reset, S2MM contract |
| 0x000C | COMMAND | W1P/read zero | 0 | bit0 commit, 1 start, 2 stop, 3 error_clear, 4 source_soft_reset, 5 status_snapshot |
| 0x0010 | SHADOW_MODE | RW | 0 | bits 2:0 |
| 0x0014 | SHADOW_FIXED | RW | 0 | 32 bits |
| 0x0018 | SHADOW_COUNTER_INIT | RW | 0 | 32 bits |
| 0x001C | SHADOW_PRBS_SEED | RW | 1 | bits 30:0 |
| 0x0020 | SHADOW_PACKET_WORDS | RW | 1 | bits 12:0, legal 1..4096 |
| 0x0024 | SHADOW_OPTIONS | RW | 0 | bit0 continuous |
| 0x0028 | SHADOW_CONFIG_VERSION | RW | 0 | all 32 bits |
| 0x002C | LIVE_STATUS | RO | 0 | bit0 busy, 1 idle, 2 pending, 3 active-valid, 4 stop-pending, 5 source-reset-busy |
| 0x0030 | EVENT_FLAGS | W1C/RO | 0 | bit0 commit-accept, 1 config-apply, 2 commit-conflict, 3 stop-request; hardware set wins |
| 0x0034 | LIVE_STICKY_ERROR | RO | 0 | bits 9:0 |
| 0x0038 | LIVE_ERROR_COUNT | RO | 0 | 32 bits |
| 0x003C | LIVE_LAST_ERROR_CODE | RO | 0 | bits 7:0 |
| 0x0040 | SNAP_STATUS | RO | 0 | atomic copy of LIVE_STATUS |
| 0x0044 | SNAP_ACTIVE_VERSION | RO | 0 | 32 bits |
| 0x0048 | SNAP_PACKET_SEQ | RO | 0 | 32 bits |
| 0x004C | SNAP_TOTAL_LO | RO | 0 | total_transfer_count[31:0] |
| 0x0050 | SNAP_TOTAL_HI | RO | 0 | total_transfer_count[63:32] |
| 0x0054 | SNAP_LAST_COMPLETED | RO | 0 | bits 12:0 |
| 0x0058 | SNAP_STICKY_ERROR | RO | 0 | bits 9:0 |
| 0x005C | SNAP_ERROR_COUNT | RO | 0 | 32 bits |
| 0x0060 | SNAP_LAST_ERROR_CODE | RO | 0 | bits 7:0 |
| 0x0064 | SNAP_EVENT_FLAGS | RO | 0 | atomic event-flag copy |
| 0x0068 | SNAP_META | RO | 0 | bit0 valid, bits31:1 snapshot sequence |

Hardware commit/apply/conflict pulses set EVENT_FLAGS. A successful stop W1P
sets the stop-request flag, providing deterministic observation even if M1
accepts stop on a tail and `stop_pending` never persists for a full cycle.
EVENT_FLAGS hardware events dominate a same-cycle W1C clear.
