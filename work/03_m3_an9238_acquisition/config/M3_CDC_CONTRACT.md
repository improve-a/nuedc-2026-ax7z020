# M3 CDC and FIFO Contract

## XPM FIFO selection

```text
DATA_WIDTH = 16
FIFO_WRITE_DEPTH = 8192
FIFO_MEMORY_TYPE = block
READ_MODE = fwft
FIFO_READ_LATENCY = 0
RELATED_CLOCKS = 0
CDC_SYNC_STAGES = 2
USE_ADV_FEATURES = 170F
```

Vivado 2019.1 simulation and synthesis must confirm this configuration. The
implementation does not treat the parameter names as evidence.

Vivado 2019.1 `170F` explicitly enables overflow, programmable full, write
count, almost-full, underflow, programmable empty, read count, and bit-12
`data_valid`. The `0707` default does not expose `data_valid` or almost-full
and is therefore not used. In FWFT mode `data_valid` is a level describing the
current output; a consumed sample is `rd_en && data_valid`.

Connected observability includes `full`, `empty`, `almost_full`, `overflow`,
`underflow`, `wr_rst_busy`, `rd_rst_busy`, `wr_data_count`, `rd_data_count`,
and a maintained high watermark.

## Read semantics

In FWFT mode, FIFO output is consumed only when `fifo_data_valid && rd_en`.
The packetizer pipeline is explicitly:

```text
FIFO read outlet
-> 16-bit sample holding register
-> two-sample assembly register
-> 32-bit AXIS output register
```

The following are distinct events:

1. FIFO read request/accept.
2. FIFO sample is truly valid and captured in the holding register.
3. AXIS output word handshake completes.

Only event 2 advances half-word assembly. Only event 3 advances
`samples_sent`, releases the output register and completes TLAST. While
`TVALID && !TREADY`, `TDATA`, `TKEEP` and `TLAST` remain stable.

Temporary FIFO empty while `producer_active=1` is normal. It preserves all
partial state and does not raise fatal. A starvation fatal is possible only
after producer completion or another condition proves that completion cannot
occur.

## Control and snapshots

- AXI shadow configuration is held stable until ADC-domain commit ack.
- Toggle synchronizers transport commit/start/abort/reset/snapshot events.
- Multi-bit changing status crosses through an atomic snapshot, never through
  independent bit synchronizers.
- Every request has a bounded timeout and one matching acknowledgment.
