# M3 Hardware Review

Status: **OFFLINE REVIEW COMPLETE; PREPOWER NOT STARTED**.

No FPGA image has been programmed by this task. No AN9238 clock has been
driven, no real ADC capture has been started, and `AD9361_TX1` remains
`UNTOUCHED_BY_CODEX`.

## Evidence classes

| Class | Meaning |
|---|---|
| `CONFIRMED_SOURCE` | Directly supported by the AX7Z020 vendor example or tracked project sources. |
| `CONFIRMED_SCHEMATIC` | Directly supported by the indexed board/module schematic. |
| `INFERRED` | Consistent engineering conclusion assembled from direct evidence. |
| `UNVERIFIED_ON_HARDWARE` | Requires inspection, measurement, or a controlled board test on the actual units. |

## AN9238 AD1 candidate interface

The AN9238 manual names the first physical ADC channel `CH1`; the AX7Z020
example names the matching first logical channel `adc_ch0`. M3 normalizes this
as `AN9238 AD1`. The following is a candidate implementation mapping, not yet
an authorization to program the board.

| M3 signal | Vendor example signal | XC7Z020 pin | Status |
|---|---|---|---|
| `adc_ad1_clk` | `adc_ch0_clk` | J16 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[0]` | `adc_ch0_data[0]` | F17 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[1]` | `adc_ch0_data[1]` | F16 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[2]` | `adc_ch0_data[2]` | J20 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[3]` | `adc_ch0_data[3]` | H20 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[4]` | `adc_ch0_data[4]` | G17 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[5]` | `adc_ch0_data[5]` | G18 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[6]` | `adc_ch0_data[6]` | H16 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[7]` | `adc_ch0_data[7]` | H17 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[8]` | `adc_ch0_data[8]` | H15 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[9]` | `adc_ch0_data[9]` | G15 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[10]` | `adc_ch0_data[10]` | K17 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |
| `adc_ad1_data[11]` | `adc_ch0_data[11]` | K18 | `CONFIRMED_SOURCE`, `UNVERIFIED_ON_HARDWARE` |

Source: `course_s2_sdk/course_s2_sdk/13_ad9238_dma_hdmi/.../ad9238.xdc`.
The source sets all listed signals to `LVCMOS33` and places the data ports in
input IOBs. `docs/MODULE_FACTS.md` cross-checks the logical J21 correspondence
against the AN9238 manual (PDF pages 9-10) and AX7Z020 manual (PDF pages
47-48).

## Electrical and timing review

| Item | Result | Evidence / boundary |
|---|---|---|
| ADC model and rating | `CONFIRMED_SCHEMATIC` | AN9238 contains AD9238-65, 12-bit dual ADC, maximum 65 MSPS. AN9238 manual pages 4-5; AD9238 datasheet pages 1 and 6. |
| Digital coding | `CONFIRMED_SCHEMATIC` | DFS is low: offset binary. AN9238 schematic page 1; AD9238 datasheet pages 9 and 19. |
| Digital voltage | `CONFIRMED_SCHEMATIC` | Module digital outputs use D3V3/3.3 V CMOS. AN9238 schematic page 1; manual pages 5 and 8. |
| FPGA I/O standard candidate | `CONFIRMED_SOURCE` | Vendor J21 example uses `LVCMOS33` for both ADC channels. |
| Sampling clock direction | `CONFIRMED_SCHEMATIC` | FPGA/host drives AN9238 CH1_CLK; the module has no sampling oscillator. Manual pages 8-10; schematic page 1. |
| M3 sampling frequency | `INFERRED` | 50 MHz is below the 65 MSPS limit and is derived from audited M2 FCLK0. The vendor approximately 66.667 MHz setting is rejected. |
| Conversion timing | `CONFIRMED_SCHEMATIC` | Rising-edge conversion, 7-cycle pipeline, output `tPD=2..6 ns`; AD9238 datasheet pages 6, 16, 18. |
| Capture phase | `INFERRED` | Initial 0-degree same-source rising-edge capture takes the prior stable word. Static timing/model tests are required; actual margin remains unverified. |
| OTR | `UNVERIFIED_ON_HARDWARE` | AN9238 exposes CH1_OTR at module pin 32, but the AX7Z020 example does not route it. M3 v1 fixes container bit 12 to zero and reports OTR unavailable. |
| Module 5 V path | `CONFIRMED_SCHEMATIC`, `UNVERIFIED_ON_HARDWARE` | Module connector pin 2 is +5 V and powers local rails; actual installed voltage is not measured. AN9238 manual pages 9-10; schematic page 3. |
| FPGA Bank identity and VCCO | `UNVERIFIED_ON_HARDWARE` | The actual board revision, jumper state, Bank identity, and measured VCCO are not yet proven. Fixed connector 3.3 V is not acceptable as VCCO evidence. |
| Connector orientation | `UNVERIFIED_ON_HARDWARE` | J21 Pin 1, module orientation, row alignment, and absence of a one-row offset require photographs/inspection. |
| Output-to-output conflict | `UNVERIFIED_ON_HARDWARE` | Must be checked physically before programming the clock output. |
| Physical I/O margin | `UNVERIFIED_ON_HARDWARE` | Board clock/data flight time and eye margin are not measured; `PHYSICAL_IO_MARGIN_UNVERIFIED` remains asserted. |

## External stimulus topology

The approved logical route is:

```text
AD9361_TX1 (external analog stimulus)
-> coax
-> AN9238 AD1 analog SMA input
-> AD9238 conversion
-> J21 parallel digital interface
-> M3 FIFO/packetizer/mux
-> M2 Simple S2MM
-> DDR
```

`AD9361_TX1_PHYSICAL_PORT`, connector type, coax type, impedance, loss,
frequency, attenuation, waveform/source, safe first amplitude, and actual
AN9238 input are all `UNAVAILABLE` or `UNVERIFIED_ON_HARDWARE`. No value is
guessed. TX must remain off or at maximum available attenuation until the raw
path gate is passed.

## PREPOWER evidence still required

- Module PCB revision and correct orientation, including Pin 1 and row alignment.
- J21 connection and the exact AN9238 AD1 SMA input.
- AD9361_TX1 physical output and coax connection; TX off or maximum attenuation.
- Measured FPGA Bank VCCO and measured AN9238 module 5 V rail.
- Confirmation that no known output-to-output conflict exists.

Until these are supplied, `M3_PREPOWER_CHECK_PASS`,
`M3_POWERON_CHECK_PASS`, and `M3_HARDWARE_READY_PASS` are not asserted.
