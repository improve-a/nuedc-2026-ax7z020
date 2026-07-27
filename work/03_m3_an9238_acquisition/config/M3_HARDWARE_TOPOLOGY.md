# M3 Hardware Topology Contract

## Planned path

```text
AD9361_TX1 analog output
-> coax cable / required adapter or attenuator
-> AN9238 AD1 analog input
-> AN9238 AD1 parallel DATA and FPGA-provided CLK on J21
-> XC7Z020 PL
```

The physical output port, coax/adapter, attenuation and safe first stimulus are
`UNAVAILABLE` until the user supplies them. Codex has not enabled or adjusted
AD9361_TX1.

## J21 candidate mapping

The AX7Z020 vendor example 13 maps its first logical ADC channel (`adc_ch0`) to
J21 candidate pins. The M3 implementation names that physical input AN9238
AD1 and records the mapping in `reports/M3_HARDWARE_REVIEW.md`; the XDC remains
candidate-only until schematic/connector direction and user PREPOWER checks
are complete.

The example connects 12 data pins and one FPGA output clock using LVCMOS33 and
places data input registers in IOBs. It does not connect OTR. Bank identity,
actual VCCO, module 5 V, pin-1 orientation, one-row offset and physical timing
remain hardware gates.

## Safety boundary

Before the first forwarded ADC clock or real external capture, the user must
confirm installation, connector alignment, measured Bank VCCO, measured module
5 V, no output-output conflict, correct coax path, and AD9361_TX1 OFF or at
maximum attenuation. Fixed connector 3.3 V is not Bank VCCO evidence.
