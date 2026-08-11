# M3-LAB Execution State

```text
M3_LAB_RUN_ID=m3_lab_20260728_230258_616c74f
M3_LAB_BASE_MODE=LATEST_MAIN_CONTAINING_M3
M3_LAB_BASE_SHA=616c74f45f9bd567b5eeafe58e76c29b956eaba1
M3_FORMAL_EVIDENCE_SHA=036f896e0ddc9231d8d84299cae80edc4e972e6a
M3_ARTIFACT_SOURCE_SHA=87df871fc972f174f4e4065060ecc0bb4677c124
M3_LAB_FRAMEWORK_SHA=1ef2e908a9d746fc79b7b7fb797585f6195281ec
CURRENT_STAGE=M3_LAB_D_EVIDENCE_COMPLETE
FINAL_RESULT=M3_LAB_FUNCTIONAL_PASS
```

The completed execution used a linked worktree so the pre-existing M4
working directory remained untouched and clean. The accepted evidence is
stored under `lab/runs/m3_lab_20260728_230258_616c74f/` and contains one
coherent RUN_ID from equipment discovery through final cleanup.

Earlier development and diagnostic runs remain preserved under `lab/runs/`
and are marked `INVALID_FOR_PASS`. They were not used to build the accepted
result. The final run contains all 54 formal RX captures and the complete TX
scope sequence.

Final safe state:

```text
DG4162 CH1 OUTPUT=OFF
DAC1 ACTIVE CODE=0x2000
fatal=0
DAC error=0
OTR=0
FIFO overflow=0
samples_dropped=0
DMA error=0
guard=PASS
```
