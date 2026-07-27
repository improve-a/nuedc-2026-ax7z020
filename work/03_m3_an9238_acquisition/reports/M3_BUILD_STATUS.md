# M3 Build Status

Status: **M3_OFFLINE_DIGITAL_PASS**.

The final offline build was produced from a clean Tcl reconstruction with
Vivado 2019.1 for `xc7z020clg400-2`. No routed checkpoint was reused.

| Gate | RUN_ID | Result |
|---|---|---|
| RTL simulation | `dev_m3_sim_20260727_212500_syncresetfinal` | 21/21 PASS |
| OOC synthesis | `dev_m3_ooc_20260727_212500_syncresetfinal` | PASS |
| Full implementation | `dev_m3_full_20260727_210541_cleanfinal` | PASS |
| Standalone software | `dev_m3_sdk_20260727_211218_final` | PASS |

## Implementation results

- BD validation, address-map readback and frozen DMA-parameter readback: PASS.
- Timing: WNS `8.301 ns`, TNS `0`, WHS `0.051 ns`, THS `0`.
- DRC: 0 errors; one inherited AXI-interconnect `RTSTAT-10` warning and one
  AXI DMA `REQP-181` advisory.
- Constraints: 0 unconstrained paths and 0 no-clock paths.
- CDC: `All paths are Safely Timed`.
- Critical warnings and errors in package/create/build consoles: 0.
- Methodology: five inherited `LUTAR-1` warnings under the frozen M2/AXI
  interconnect hierarchy; no violation names an M3 hierarchy instance.

Hierarchical utilization is 3589 LUTs, 7073 FFs and five RAMB36 blocks for the
complete design. The M3 acquisition hierarchy uses 848 LUTs, 3604 FFs and four
RAMB36 blocks; no DSP48 is used.

## Generated artifacts

- Bitstream SHA-256:
  `A1F1253079798EB71FBE04310665C927AFA9FAAF861B78D6EE3482FDE029E92E`.
- HDF SHA-256:
  `1D1C3B7D49886146A76D2DB2A0A76245F06A3175ADBF02DB4DBEE118CC12691B`.
- ELF SHA-256:
  `10FD19CBCBE110F9BD5649C701D8FC263F0C9A75AE37525FC24DAC2094A72692`.

The artifacts are offline evidence only. The bitstream and ELF have not been
downloaded to hardware.
