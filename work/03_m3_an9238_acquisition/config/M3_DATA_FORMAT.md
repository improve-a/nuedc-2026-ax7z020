# M3 Data Format

## FIFO container

The asynchronous FIFO is 16 bits wide:

```text
bit 11:0  = AN9238 offset-binary raw code
bit 12    = OTR; 0 when the physical OTR pin is unavailable
bit 15:13 = 0 (reserved)
```

`OTR_AVAILABLE=0` is the initial single-channel build because the vendor J21
XDC does not connect OTR. Reports must write OTR as `UNAVAILABLE`; the stored
bit remains zero.

## Formatting

| Mode | 16-bit output |
|---|---|
| `RAW` | unchanged 16-bit FIFO container |
| `SIGNED` | sign-extended `signed(raw[11:0]) - 16'sh0800`; OTR and reserved bits do not enter the sample |

Required exhaustive mapping:

```text
0x000 -> -2048 -> 0xF800
0x800 ->     0 -> 0x0000
0xFFF -> +2047 -> 0x07FF
```

All 4096 raw codes are checked in simulation.

## DMA packing

Each 32-bit AXIS beat contains exactly two samples:

```text
TDATA[15:0]  = earlier sample
TDATA[31:16] = later sample
TKEEP        = 4'b1111
```

Only even sample counts are legal. TLAST is attached to the final output word
and is consumed only on `TVALID && TREADY`. Metadata never enters the sample
payload or future FIR/DDC/CIC/FFT inputs. `HEADER_WORDS=0`.
