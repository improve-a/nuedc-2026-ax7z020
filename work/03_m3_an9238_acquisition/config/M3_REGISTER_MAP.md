# M3 AXI-Lite Register Map

Base `0x43C10000 / 64 KiB`. M2 remains `0x43C00000`; AXI DMA remains
`0x40400000`. Version is `0x00030002`.

## ADC acquisition registers

| Offset | Name | Access | Reset / notes |
|---:|---|---|---|
| 0x0000 | VERSION | RO | `0x00030002` |
| 0x0004 | CAPABILITY | RO | modes, format, FIFO, snapshot, IRQ |
| 0x0010 | SHADOW_SOURCE_MODE | RW | EXTERNAL/COUNTER/FIXED/PRBS |
| 0x0014 | SHADOW_CAPTURE_FORMAT | RW | RAW/SIGNED |
| 0x0018 | SHADOW_SAMPLE_COUNT | RW | even, 2..8192 |
| 0x001C | SHADOW_DISCARD_COUNT | RW | startup discard |
| 0x0020 | SHADOW_FIXED_CODE | RW | low 12 bits |
| 0x0024 | SHADOW_PRBS_SEED | RW | nonzero low 31 bits |
| 0x0028 | SHADOW_DMA_SOURCE | RW | 0=M1, 1=ADC |
| 0x0030 | COMMAND | W1P | bits 0 commit, 1 start, 2 abort, 3 soft reset, 4 snapshot; bits 8 DAC commit, 9 DAC start, 10 DAC stop, 11 DAC force-mid |
| 0x0034 | ERROR_W1C | W1C | sticky aggregate errors; concurrent event wins |
| 0x0040..0x00B0 | ADC STATUS/SNAPSHOT | RO | unchanged acquisition status, counters, 64-bit timestamps and generation |

## AN9767 shadow and status registers

| Offset | Name | Access | Reset / semantics |
|---:|---|---|---|
| 0x0100 | SHADOW_DAC_MODE | RW | 0 fixed-mid, 1 two-level, 2 ramp, 3 sine-LUT |
| 0x0104 | SHADOW_DAC_FIXED_CODE | RW | `0x2000`; fixed mode accepts midpoint only |
| 0x0108 | SHADOW_DAC_LOW_CODE | RW | `0x1FF0` |
| 0x010C | SHADOW_DAC_HIGH_CODE | RW | `0x2010` |
| 0x0110 | SHADOW_DAC_HALF_PERIOD | RW | 5000 update clocks; 5 kHz square wave |
| 0x0114 | SHADOW_DAC_RAMP_MIN | RW | `0x1F00` |
| 0x0118 | SHADOW_DAC_RAMP_MAX | RW | `0x2100` |
| 0x011C | SHADOW_DAC_RAMP_STEP | RW | 1 code |
| 0x0120 | SHADOW_DAC_RAMP_DIVIDER | RW | 5000 update clocks |
| 0x0124 | SHADOW_DAC_SINE_AMPLITUDE | RW | `0x0010`, maximum `0x0100` |
| 0x0128 | SHADOW_DAC_PHASE_STEP | RW | 85899, approximately 1 kHz |
| 0x0140 | DAC_STATUS | RO snapshot | bit0 init_done, bit1 safe_mid, bit2 running, bit3 dynamic, bit4 commit_busy |
| 0x0144 | DAC_ACTIVE_MODE | RO snapshot | atomically committed mode |
| 0x0148 | DAC_ACTIVE_CODE | RO snapshot | current 14-bit DAC1 code |
| 0x014C | DAC_CONFIG_VERSION | RO snapshot | increments on accepted DAC-domain commit |
| 0x0150 | DAC_UPDATE_COUNTER | RO snapshot | updates since last start/stop/force |
| 0x0154 | DAC_ERROR_STATUS | RO snapshot | bits 0 bad config, 1 commit active, 2 start active, 3 start not ready |

All multi-byte writes honor `WSTRB`. Unmapped/unaligned access returns
`SLVERR`. Configuration is shadowed and atomically committed only while DAC
generation is stopped. Snapshot software must wait for
`SNAPSHOT_GENERATION` to change before consuming either ADC or DAC status.
