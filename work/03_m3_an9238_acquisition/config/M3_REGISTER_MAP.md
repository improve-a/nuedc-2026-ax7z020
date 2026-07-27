# M3 AXI-Lite Register Map

Planned base is `0x43C10000 / 64 KiB`; Tcl must assign/read back this address
and prove no overlap with M2 `0x43C00000` or DMA `0x40400000`.

| Offset | Name | Access | Reset / notes |
|---:|---|---|---|
| 0x0000 | VERSION | RO | implementation version |
| 0x0004 | CAPABILITY | RO | modes, format, FIFO, snapshot, IRQ |
| 0x0010 | SHADOW_SOURCE_MODE | RW | EXTERNAL/COUNTER/FIXED/PRBS |
| 0x0014 | SHADOW_CAPTURE_FORMAT | RW | RAW/SIGNED |
| 0x0018 | SHADOW_SAMPLE_COUNT | RW | even, 2..M3_MAX_SAMPLES |
| 0x001C | SHADOW_DISCARD_COUNT | RW | ADC startup discard |
| 0x0020 | SHADOW_FIXED_CODE | RW | low 12 bits |
| 0x0024 | SHADOW_PRBS_SEED | RW | nonzero low 31 bits |
| 0x0028 | SHADOW_DMA_SOURCE | RW | 0=M1, 1=ADC |
| 0x0030 | COMMAND | W1P | commit/start/stop-abort/soft-reset/snapshot |
| 0x0034 | ERROR_W1C | W1C | sticky errors; concurrent hardware event wins |
| 0x0040 | STATUS | RO | idle/busy/producer/FIFO/reset/commit/mux |
| 0x0044 | FATAL_STATUS | RO | sticky fatal bitmap |
| 0x0048 | ACTIVE_CONFIG_VERSION | RO | increments on acknowledged commit |
| 0x004C | ACTIVE_SOURCE_MODE | RO | atomic active field |
| 0x0050 | ACTIVE_CAPTURE_FORMAT | RO | atomic active field |
| 0x0054 | ACTIVE_SAMPLE_COUNT | RO | atomic active field |
| 0x0058 | ACTIVE_DMA_SOURCE | RO | packet-safe mux selection |
| 0x005C | PACKET_SEQUENCE | RO | completed ADC packets |
| 0x0060 | SAMPLES_SEEN | RO | snapshot |
| 0x0064 | SAMPLES_ENQUEUED | RO | snapshot |
| 0x0068 | SAMPLES_SENT | RO | snapshot |
| 0x006C | SAMPLES_DROPPED | RO | snapshot |
| 0x0070 | FIFO_LEVEL | RO | snapshot |
| 0x0074 | FIFO_HIGH_WATERMARK | RO | snapshot |
| 0x0078 | FIFO_WRITE_COUNT | RO | snapshot |
| 0x007C | FIFO_READ_COUNT | RO | snapshot |
| 0x0080 | FIFO_OVERFLOW_COUNT | RO | snapshot |
| 0x0084 | OTR_COUNT | RO | zero with OTR unavailable |
| 0x0088 | ERROR_COUNT | RO | sticky-event count |
| 0x008C | LAST_ERROR_CODE | RO | first/last classified error |
| 0x0090 | FIRST_ERROR_SAMPLE_LO | RO | snapshot low |
| 0x0094 | FIRST_ERROR_SAMPLE_HI | RO | snapshot high |
| 0x0098 | SAMPLE_COUNTER_LO | RO | snapshot low |
| 0x009C | SAMPLE_COUNTER_HI | RO | snapshot high |
| 0x00A0 | CAPTURE_START_COUNTER_LO | RO | snapshot low |
| 0x00A4 | CAPTURE_START_COUNTER_HI | RO | snapshot high |
| 0x00A8 | CAPTURE_END_COUNTER_LO | RO | snapshot low |
| 0x00AC | CAPTURE_END_COUNTER_HI | RO | snapshot high |
| 0x00B0 | SNAPSHOT_GENERATION | RO | increments after a coherent snapshot reaches AXI; software polls it after `COMMAND.snapshot` |

AXI-Lite supports independent AW/W arrival, WSTRB, stable B/R responses under
backpressure, SLVERR for unmapped or unaligned access, shadow/commit, W1P,
W1C, event-priority clear, and atomic snapshots.
