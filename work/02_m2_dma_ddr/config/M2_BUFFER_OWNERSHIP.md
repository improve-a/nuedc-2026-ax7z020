# M2 Buffer Ownership

States are exactly `FREE`, `DMA_OWNED`, and `CPU_OWNED`.

| Transition | Required event and actions |
|---|---|
| FREE -> DMA_OWNED | CPU initializes guard/payload poison, flushes the entire fixed slot, then successfully submits S2MM |
| DMA_OWNED -> CPU_OWNED | polling or ISR-observed IOC proves DMA completion |
| CPU_OWNED -> FREE | CPU invalidates the entire slot, checks both guards, all valid words and all unused poison, then records the result |

CPU never reads or writes DMA_OWNED memory. DMA is never submitted to a slot
that is not FREE. Simple DMA has no queued descriptor: only after completion
may software submit the next A/B slot. M1 may stall safely on TREADY low; this
does not prove a non-backpressured ADC path.

An error never transitions directly to FREE. Software first performs bounded
DMA reset, M1 source soft reset, whole-slot invalidate, guard inspection,
software-state cleanup, poison reinitialization, and whole-slot flush. Only
then may the slot become FREE.

Ping-pong tests alternate A/B. Each reuse must complete the preceding
invalidate, guard, unused poison, full payload comparison, repoison, and flush.
The sacrificial slot follows the same rules but is isolated from accepted data.
