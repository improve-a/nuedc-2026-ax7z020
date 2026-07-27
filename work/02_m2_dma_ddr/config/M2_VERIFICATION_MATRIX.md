# M2 Verification Matrix

## M2-A

Six nonempty, internally consistent contracts; no M0/M1 edits; maximum BTT is
16384 bytes; all tool/board-derived values are explicitly PLANNED.
Marker: `M2A_CONTRACT_PASS`.

## M2-B RTL

Control cases cover reset, AW/W order, simultaneous channels, B/R stalls,
WSTRB, partial writes, unmapped/misaligned SLVERR, W1P once-only behavior,
shadow persistence, live status, W1C hardware priority, soft reset, atomic
snapshot/no tearing, stop event, read/write concurrency, reset interruption,
and at least 500 randomized transactions for four fixed seeds plus a repeated
seed signature.

Stream cases cover four modes and lengths
`1,2,3,4,15,16,17,255,256,257,4095,4096`, ready/periodic/random/long stalls,
constant TKEEP, exact data/TLAST, continuous counter/PRBS state, per-packet
impulse, config/start/stop, and source-reset/recommit. Assertions and scoreboard
must report zero. OOC synthesis targets xc7z020clg400-2.

Markers: `M2B_CTRL_REGS_PASS`, `M2B_AXIS_ADAPTER_PASS`,
`M2B_RANDOM_REGRESSION_PASS`, `M2B_OOC_SYNTHESIS_PASS`, `M2B_ALL_PASS`.

## M2-C/D

M2-C packages IP, creates a fresh Vivado 2019.1 project, imports and audits the
M0 PS7 preset, enables HP0, connects the two parallel GP0 slaves, validates
DMA Simple S2MM configuration and length width >=15, explicitly assigns and
reads addresses, and validates clock/reset/IRQ. M2-D runs full implementation,
nonnegative timing, zero DRC errors, bit/HDF export, fresh BSP/app build, ELF
and map creation, OCM section audit, and generated DDR-range audit.

Only FINAL M2-B/C/D from one frozen snapshot may emit
`M2_OFFLINE_ALL_PASS`.

## M2-E polling

Before DMA, each of A/B/sacrificial is fully tested with zero, ones, AA, 55,
and address-derived patterns under enabled cache. Polling is 4 modes x 12
lengths = 48 cases and exactly 36068 compared words, alternating A/B. Every
case checks complete fixed-slot cache maintenance, front/rear guards, unused
poison, all payload words, DMA status, and atomic M1 snapshot.

## M2-F IRQ

IOC IRQ matrix is 4 modes x lengths 1/17/257/4096 = 16 cases and 17484 words.
IRQ decode helper separately covers IOC, ERR, IOC+ERR, unknown, ack mask, and
ERR priority without claiming physical error injection.

## M2-G system

- PRBS31 continuous ping-pong: 100 x 257 = 25700 words.
- Counter maximum stress: 16 x 4096 = 65536 words.
- Stop/restart: continuous counter 4096, stop after observed busy; completion
  must be exactly baseline+1. Completion before accepted stop is INVALID.
- Timeout: legal armed S2MM with no source start, bounded DMA reset, source
  reset, slot recovery, and later normal transfer.
- Physical ERR IRQ: sacrificial aligned DDR only, BTT shorter than packet;
  at most three proven-safe length combinations and three attempts each.

Real ERR IRQ plus DMASR/ack/GIC/ISR/DMA reset/source reset/slot recovery and a
later word-perfect transfer is mandatory for full PASS. If all other core
tests pass but ERR IRQ is not safely observed, emit only
`M2G_DMA_ERROR_IRQ_NOT_OBSERVED`, `M2_BOARD_CORE_PASS`, and `M2_PARTIAL`.

## M2-H snapshot rules

Only `run_m2.ps1 -Final` creates a FINAL RUN_ID. Start/end normalized source
manifests cover frozen M2 inputs, `.gitignore`, referenced M1 RTL, and other
handwritten build inputs. Any functional frozen-input change invalidates the
entire FINAL run. FINAL never imports DEV bit/HDF/BSP/ELF/UART/sentinels.

`M2_ALL_PASS` requires one FINAL source manifest with M2_OFFLINE_ALL_PASS and
M2_BOARD_PASS, exact provenance, zero mismatch/guard corruption, and identical
start/end manifests. Evidence states that M2 sources are uncommitted.
