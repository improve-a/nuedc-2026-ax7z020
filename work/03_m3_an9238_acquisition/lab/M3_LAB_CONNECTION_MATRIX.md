# M3-LAB Connection Matrix

| Function | Source | Path | Sink | Automated role |
|---|---|---|---|---|
| TX-only | AX7Z020 | J20 -> AN9767 DAC1 | DS1102E CH1 | Scope waveform and scalar measurements |
| RX-only | DG4162 CH1 | AN9238 AD1 -> J21 | AX7Z020 DMA/DDR | Generator stimulus and 8192-sample capture |
| Board control | Host | USB-JTAG | XC7Z020/APU/Cortex-A9 #0 | Volatile M3 load and read/control access |
| Application control | Host | COM4, 115200, 8-N-1 | M3 bare-metal application | Commands, status, raw sample dump |

The two analog cables stay in place for the whole run. DG4162 is never routed
through AN9767, and AN9767 DAC1 is not connected to AN9238 AD1 in this
supplement.
