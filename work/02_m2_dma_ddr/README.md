# M2 AXI DMA / DDR Capture

M2 integrates the committed M1 AXI4-Stream source with an AXI DMA Simple
S2MM channel, PS HP0 DDR access, and a standalone Cortex-A9 application that
compares every received word. M0 and M1 are read-only inputs.

The formal data path is:

```text
M1 m1_top -> m2_axis_dma_adapter -> AXI DMA S2MM -> PS HP0 -> DDR
```

The GP0 control interconnect has two parallel slaves only: M2 control and the
AXI DMA S_AXI_LITE interface. The M0 control IP is not instantiated.

Generated output is isolated by a top-level RUN_ID under `build/runs`,
`sdk_workspace/runs`, and `reports/logs/generated`. Only `tcl/run_m2.ps1`
may create a RUN_ID. DEV and FINAL runs never share generated artifacts.

Final status: `M2_ALL_PASS` on the independent FINAL run
`m2_final_20260727_013956_248_0d3b7800`. The same run rebuilt RTL simulation,
OOC synthesis, IP/BD, implementation, bit/HDF, BSP/ELF/map and then passed the
DDR, polling, IRQ, cache, guard, ping-pong, maximum-packet, stop/restart,
timeout and real DMA ERR IRQ recovery tests on the AX7Z020 board. See
`reports/M2_BUILD_STATUS.md` and the small evidence file under
`reports/evidence/`.

This result proves Simple S2MM transfers from the backpressurable M1 test
source. It does not prove a real ADC, asynchronous ADC CDC, an
unbackpressurable input, gapless DMA, SG, MM2S, or any DSP algorithm.

M2 sources are uncommitted.
Validated source snapshot SHA-256: `966F686E204A089FC413A6BA11E788734DE225E0B55A916BC944C95970854930`.
