# M3 Regression Status

Status: **M3_M0_M2_REGRESSION_PASS**.

Fresh regression runs completed on 2026-07-28:

| Milestone | RUN_ID | Result | Evidence SHA-256 |
|---|---|---|---|
| M0 | `m0_20260728_100405` | Phases A-F PASS; UART `M0 RESULT : PASS` | status `9FA92008FE22F04CDD9265A72912C42E9C0C026E618C64FF36C772E705B8E5EB`; UART `F335A1B6C1EF0CD88992790ED1F53A8B88EECF64CEBEE36D1B39E8454FFC2D9F` |
| M1 | `m1_20260728_101523_502_f9c89bd4` | 75/75 simulation cases and formal-top OOC synthesis PASS | `26731EA4ABB388FC255F59FA5B3CFFD258426FA08D6766E01D7E318E101549EF` |
| M2 | `m2_final_20260728_105506_764_08314559` | `M2D_OFFLINE_PASS`, `M2_BOARD_PASS`, `M2_ALL_PASS` | `2FAAC036EB8094673B0BA2941810C71CBE62023C97118B342D5DD9C58D1BE32D` |

The M1 and M2 regressions ran in isolated working copies so their frozen source
states did not modify the formal M3 branch. M2 used source-manifest
`FE20EEA72804CACD08DD9FC6C7FB54A5442C4D1B430C795CD34AC763F4A7E233`
and UART SHA-256
`C21667C735C9FE541BA11FFC8F0468EC0338061957FBEF1D1159DDEF160FA033`.

The M0 run preceded the final M3 recovery commit. The diff from its M3 host
commit `b6913ecccf672ef39d4f6fb1592689f1b2d32507` to final commit
`87df871fc972f174f4e4065060ecc0bb4677c124` contains only M3 RTL, M3 software,
one M3 testbench and the M3 simulation runner; no M0, M1 or M2 source changed.

```text
M3_M0_M2_REGRESSION_PASS
```
