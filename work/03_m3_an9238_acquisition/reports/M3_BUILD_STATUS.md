# M3 Corrected Build Status

Status: **M3_AUTOMATABLE_WORK_COMPLETE**.

Final corrected run `topology_v2_20260727_235800_final_r2` was built from
source commit `5a82c625e26720a94804cb7fe8ecd401ac121b14` with source manifest
SHA-256 `6CD4344D2B18E41ED6ACB4D2CA5BCC5A3BA2B0D0CB73E6D84136CA25745CFF18`.

- Unified simulation: 25/25 PASS.
- OOC synthesis: 10/10 tops PASS.
- Synthesis/implementation/bitstream/HDF: PASS.
- WNS/TNS/WHS/THS: `3.497/0.0/0.058/0.0 ns`.
- DRC errors, unconstrained pins, no-clock registers: `0/0/0`.
- CDC: all paths safely timed.
- J20: 32 unique Bank 34 LVCMOS33 ports; DAC1 has 14 unique OLOGIC BELs.
- DAC source DSP48 count: 0; DAC1 max/min output-delay coverage: 14/14.
- SDK/BSP/ELF build and OCM link audit: PASS.
- Actual final build-console critical-warning/error count: 0/0.

Historical results at commit `83aa8c8` remain valid only for the AN9238
acquisition subsystem. They were not reused as corrected-topology evidence.
