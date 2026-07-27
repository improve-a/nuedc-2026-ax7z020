# M3 Capture Protocol

## One Simple S2MM transaction

```text
one bounded capture
= one S2MM arm
= one DDR slot
= one AXI4-Stream packet
= one TLAST
= one IOC or error result
```

`PACKET_COUNT` means repeated independent transactions. Simple S2MM is never
armed once for multiple TLAST packets.

Normal software sequence:

1. Confirm M3, M1 and DMA idle.
2. Select a FREE A/B slot.
3. Commit ADC as the DMA source while both sources and DMA are idle.
4. Clear M3 and DMA errors.
5. Initialize guard and poison; flush the complete fixed slot.
6. Program exact BTT and arm S2MM.
7. Confirm DMA accepted the transaction.
8. Commit capture configuration and start capture.
9. Wait concurrently for DMA IOC, DMA ERR, M3 fatal or timeout.
10. Request a coherent snapshot and wait for `SNAPSHOT_GENERATION` to change.
11. On success, invalidate the complete slot and verify payload, poison,
    guards, counters and packet sequence.
12. Release CPU-owned slot to FREE.

The A/B ownership sequence is `FREE -> DMA_OWNED -> CPU_OWNED -> FREE`.
Negative physical tests use only the sacrificial slot.

## Counter semantics

| Counter | Meaning |
|---|---|
| `samples_seen` | ADC-domain sample events inside the capture window |
| `samples_enqueued` | samples successfully written to the async FIFO |
| `samples_sent` | samples contained in AXIS words that completed real handshakes |
| `samples_dropped` | capture-window samples not enqueued because input integrity was unavailable |

Positive PASS requires all first three equal requested samples and dropped=0.
The snapshot also records first error sample, capture start/end sample counters,
FIFO level/high watermark, FIFO write/read counts and overflow count.

## Fatal conditions

Fatal includes FIFO overflow/drop, any counter exceeding the request,
producer_done with missing enqueued or sent samples, incomplete final pair,
packetizer inconsistency, CDC timeout, or no progress after completion proves
the packet cannot finish. Transient empty during an active producer is not
fatal.

## Abort and recovery

On fatal, latch error and first index, stop accepting input, suppress normal
done, and never fabricate TLAST. Software issues stop/abort, resets DMA, FIFO,
packetizer and capture control, waits for DMA reset and both FIFO reset-busy
signals, clears sticky state, cleans the affected slot, then proves the first
normal recovery packet word-for-word.
