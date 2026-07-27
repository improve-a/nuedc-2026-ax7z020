# M2 Verification

## Frozen FINAL result

FINAL RUN_ID `m2_final_20260727_013956_248_0d3b7800` independently completed
M2-A through M2-H and emitted `M2_OFFLINE_ALL_PASS`, `M2_BOARD_PASS` and
`M2_ALL_PASS`. Start and end source manifests both hash to
`966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`.

## Offline verification

- AXI-Lite control: five simulations (four fixed seeds plus a repeated seed),
  500 randomized transactions per run, deterministic repeated signature, and
  all directed reset/order/backpressure/WSTRB/SLVERR/W1P/W1C/snapshot cases.
- Stream subsystem: four modes across 12 lengths and ready/periodic/random/long
  stalls; 58 packets and 36232 words checked with assertions and scoreboard.
- OOC synthesis: xc7z020clg400-2, 0 errors and 0 critical warnings.
- Fresh IP/BD: PS7 preset audit, HP0, parallel GP0 slaves, DMA property and
  address readback, clock/reset/IRQ checks and `validate_bd_design` all pass.
- Full build: WNS 12.250 ns, TNS 0.0 ns, WHS 0.058 ns, THS 0.0 ns; DRC error
  count 0, unconstrained pins 0, no-clock registers 0 and related critical
  warnings 0. Bitstream and HDF were generated.
- Fresh BSP/app: ELF size 79524 bytes; ELF/map section audit placed text,
  rodata, data, bss, heap, stack and MMU table in OCM. Generated DDR range and
  the three aligned/nonoverlapping fixed slots passed the machine audit.

## Board verification

- D-cache enabled DDR CPU precheck: A/B/sacrificial full slots passed zero,
  ones, AA, 55 and address-derived patterns; range and isolation checks pass.
- Polling: 48/48 cases, 36068/36068 words, four modes and all 12 required
  lengths; full-word compare, guards, unused poison, status and snapshot pass.
- IOC IRQ: 16/16 cases, 17484/17484 words; GIC/ISR/ack, cache maintenance,
  guards and IOC/ERR/both/unknown decode helper pass.
- Continuous PRBS ping-pong: 100/100 packets and 25700/25700 words with state
  preserved across packets and legal A/B ownership transitions.
- Continuous counter maximum packets: 16/16 packets and 65536/65536 words with
  state preserved across packets.
- Deterministic stop/restart and timeout -> DMA reset -> source soft reset ->
  normal transfer recovery pass.
- Safe physical error test used the aligned sacrificial DDR slot and a shorter
  BTT than the M1 packet. The first bounded combination/attempt produced real
  IOC+ERR status `0x00005000`, DMASR `0x00000011`, traversed
  s2mm_introut/IRQ_F2P/GIC/ISR, was acknowledged with ERR priority, and passed
  DMA/source reset, guard/ownership cleanup and later word-perfect transfer.
- Final mismatch count and guard corruption count are zero; UART terminates in
  `M2_BOARD_PASS`.

The cache-negative value (`0x22000000`) is an observation only, not a required
proof condition. Tool warnings retained in raw reports include vendor IP/path
length advisories and one AXI DMA BRAM WRITE_FIRST advisory; none is a DRC
error or a related critical warning.

Not verified: real ADC, ADC asynchronous CDC, unbackpressurable input,
gapless DMA, SG, MM2S, or DSP algorithms.

M2 sources are uncommitted.
Validated source snapshot SHA-256: `966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`.
