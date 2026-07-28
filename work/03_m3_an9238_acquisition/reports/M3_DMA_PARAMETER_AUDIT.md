# M3 DMA Parameter Audit

Result: **PASS**. Four independent tracked M2 sources agree and all M3 limit
inequalities pass.

| Parameter | Audited value |
|---|---:|
| DMA length width | 23 bits |
| DMA maximum BTT | 8388607 bytes |
| M2 slot payload | 16384 bytes |
| M2 maximum packet | 4096 32-bit words |
| M2 stream width | 32 bits |
| M2 S2MM DRE | 0 (disabled) |
| M3 header words | 0 |
| M3 maximum samples | 8192 |
| Maximum packet words | 4096 |
| Maximum BTT | 16384 bytes |

Checks:

- M3 maximum sample count is even: PASS.
- BTT <= DMA maximum bytes: PASS.
- BTT <= M2 slot payload: PASS.
- Packet words <= M2 maximum packet words: PASS.
- Stream width is 32 and DRE remains disabled: PASS.

## Source hashes

| Tracked source | SHA-256 |
|---|---|
| `work/02_m2_dma_ddr/tcl/create_m2_bd.tcl` | `2F56209CCF9C72E4A2ABC3D543E4DD42CF2573F4C07199D2289AE7BC193A79ED` |
| `work/02_m2_dma_ddr/config/M2_INTERFACE_CONTRACT.md` | `D0CD5F0E17485CCF61F73C8EDDC012B8D9C1B416E0EDC7FE0F3784D9127855B7` |
| `work/02_m2_dma_ddr/config/M2_MEMORY_MAP.md` | `6DB7849C90EE2E8D054FD2D9CC1F881893EBC87E3A1263359C42B2B122723D2C` |
| `work/02_m2_dma_ddr/sw/src/main.c` | `9EB9E79B33835F147DFB2A7AC5FBFD14BADF9CA1B68857D915C3C79923DF88B5` |

No value was taken only from the implementation prompt.
