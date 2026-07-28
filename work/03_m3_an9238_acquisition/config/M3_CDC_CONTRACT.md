# M3 CDC and FIFO Contract

## ADC data and control

The existing ADC path retains the audited `xpm_fifo_async` configuration:
16-bit, depth 8192, block RAM, FWFT, `FIFO_READ_LATENCY=0`,
`RELATED_CLOCKS=0`, two synchronizer stages, and `USE_ADV_FEATURES=170F`.
A sample is consumed only on `rd_en && data_valid`; AXIS data remains stable
through backpressure. ADC configuration uses held-bus request/ack and ADC
status uses the coherent snapshot handshake.

## AN9767 configuration

The complete 197-bit DAC shadow record crosses as one `xpm_cdc_handshake`:

```text
AXI shadow -> source-held bus + request -> DAC atomic record + one commit pulse
           <- acknowledge/busy ---------
```

The source bus is not changed while the handshake is busy. A second commit
while busy is rejected and reported as `ERR_DAC_CDC_BUSY`; individual
configuration bits are never synchronized independently.

Start, stop, and force-mid use separate `xpm_cdc_pulse` instances with reset
enabled. If commands coincide, DAC-domain priority is force-mid, stop, commit,
then start. Configuration validity and the running-state rule are evaluated in
the DAC domain.

## DAC status

`update_counter`, `config_version`, `error_status`, active code/mode, dynamic,
running, safe-mid, and init-done are packed into the existing 512-bit atomic
snapshot. DAC error code is held stable and crosses with an array
synchronizer; its event uses a pulse synchronizer. `report_cdc` must classify
all introduced paths as safely timed, with no unsafe or unknown path.
