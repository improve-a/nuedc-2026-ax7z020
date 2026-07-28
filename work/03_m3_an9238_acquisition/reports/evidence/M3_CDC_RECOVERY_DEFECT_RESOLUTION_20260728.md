# M3 CDC Recovery Defect Resolution

The first final-artifact recovery run reached its post-soft-reset FIXED capture
and failed at capture stage 5 with `fatal=0x00000010`. The emergency
`DAC_FORCE_MID` command succeeded, and the board remained at code `0x2000`.
There was no OTR, clipping, dropped sample, FIFO overflow, DMA guard corruption,
JTAG failure or UART failure.

Root cause: command pulses use toggle CDC. The prior implementation reset the
destination-side synchronizer during soft reset while leaving the source toggle
unchanged. If the source history was high, reset release could be interpreted
as a new command. The software recovery test also issued two consecutive soft
resets and could accept an idle snapshot before the reset window was complete.

Commit `87df871fc972f174f4e4065060ecc0bb4677c124`:

- rearms `cdc_toggle_sync` by adopting the synchronized source level after a destination reset before accepting edges;
- adds directed asymmetric-reset simulation coverage;
- exposes the soft-reset-active status bit;
- requires reset inactive and fatal clear in the software idle gate;
- requires two stable recovery checks and removes the duplicate soft reset;
- records last-error and status fields on any future capture failure.

Verification:

- Directed sentinel: `M3_CDC_TOGGLE_ASYMMETRIC_RESET_PASS`.
- Full simulation: 26/26 PASS.
- OOC and full implementation PASS.
- Hardware recovery sentinel: `M3_RECOVERY_PASS odd_reject=1 start_busy=1 commit_active=1 abort=1 short_btt=1 soft_reset=1 post_fatal=1`.
- Three external captures after recovery PASS.
- Final DAC code `0x2000`, fatal `0`, DAC error `0`.

```text
M3_CDC_RECOVERY_DEFECT_RESOLVED
```
