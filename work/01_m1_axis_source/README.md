# M1 Internal AXI-Stream Source

M1 core is complete through M1-G. The synthesizable `m1_top` provides a deterministic 32-bit AXI4-Stream packet source with counter, fixed, impulse and PRBS31 modes; exact `TLAST`; single/continuous operation; shadow/pending/active configuration commit; versioning; start/stop arbitration; packet/status counters; and sticky error status.

Final status:

- M1-A through M1-G: PASS
- M1 overall: PASS
- M1-H: NOT IMPLEMENTED / OPTIONAL
- Final RUN_ID: `m1_20260726_223056_514_ca9c6e5d`
- Final evidence: `reports/evidence/M1_m1_20260726_223056_514_ca9c6e5d_PASS.txt`

The implementation authority is:

1. `config/M1_INTERFACE_CONTRACT.md`
2. `config/M1_VERIFICATION_MATRIX.md`
3. `config/M1_REFERENCE_DECISIONS.md`

The production hierarchy is:

```text
m1_top
├── m1_packet_source
│   └── m1_pattern_engine
└── m1_status_error
```

`m1_packet_source` owns exactly one packed `active_config_q` and one optional packed `pending_config_q`. There is no parallel `run_config_q`. Packet completion, configuration apply, stop completion and sequence increment occur only on `TVALID && TREADY && TLAST`.

Run the complete simulation and synthesis gate with:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File work\01_m1_axis_source\tcl\run_m1g.ps1
```

The command creates one new RUN_ID, executes 75 independent xsim cases, compares a complete repeated-seed signature, OOC synthesizes `m1_top` for `xc7z020clg400-2`, audits warnings and structure, then writes `M1_ALL_PASS` only if every gate succeeds. It does not generate a bitstream or create a board project.

Generated projects and raw logs are Git-ignored under `build/runs/<RUN_ID>/` and `reports/logs/generated/<RUN_ID>/`. Small machine evidence under `reports/evidence/` is tracked. M1 contains no DMA, DDR path, FIFO, ADC/DAC interface, DSP chain, AXI-Lite control plane or test backdoor.
