# M3-LAB Automated Instrument Validation

Status: **M3_LAB_FUNCTIONAL_PASS**.

## Evidence binding

```text
M3_LAB_RUN_ID=m3_lab_20260728_230258_616c74f
M3_LAB_FRAMEWORK_GIT_HEAD=1ef2e908a9d746fc79b7b7fb797585f6195281ec
M3_FORMAL_EVIDENCE_SHA=036f896e0ddc9231d8d84299cae80edc4e972e6a
M3_ARTIFACT_SOURCE_SHA=87df871fc972f174f4e4065060ecc0bb4677c124
M3_LAB_BASE_SHA=616c74f45f9bd567b5eeafe58e76c29b956eaba1
```

The accepted run started at `2026-07-28T23:02:59.496+08:00` and completed
at `2026-07-28T23:18:42.834+08:00`. All accepted raw data, UART logs,
instrument settings, plots, analysis JSON and PASS sentinels are under:

```text
work/03_m3_an9238_acquisition/lab/runs/m3_lab_20260728_230258_616c74f/
```

Earlier development and diagnostic RUN_IDs are retained as
`INVALID_FOR_PASS`; none contributes data to this result.

## Equipment and frozen artifacts

| Role | VISA resource | Full identity |
| --- | --- | --- |
| Generator | `USB0::0x1AB1::0x0641::DG4E204903179::INSTR` | `Rigol Technologies,DG4162,DG4E204903179,00.01.14` |
| Scope | `USB0::0x1AB1::0x0588::DS1ET180501223::INSTR` | `Rigol Technologies,DS1102E,DS1ET180501223,00.04.02.01.00` |
| UART | `ASRL4::INSTR` / COM4 | 115200 baud, 8-N-1, no flow control |

The DG4162 operational session uses USBTMC EOM reads and LF writes. This
avoids the instrument firmware's `-410,"Query INTERRUPTED"` behavior caused
by forcing an LF read terminator. The accepted run returned
`0,"No error"` for every recorded DG4162 error-queue check.

| Artifact | Absolute path | SHA-256 |
| --- | --- | --- |
| BIT | `D:\FPGA\AX7Z020\work\03_m3_an9238_acquisition\generated\full\vivado_project\m3_an9238_acquisition.runs\impl_1\m3_system_wrapper.bit` | `E7A8295A3B2C334630257C9A56DB40864A7E32DBE513226CB6D33C4077DA2A24` |
| HDF | `D:\FPGA\AX7Z020\work\03_m3_an9238_acquisition\generated\full\hardware\m3_system.hdf` | `0A6972FB7EBCACA9D51C67E5A74E7073CD05FDC5C2F8578A916387F8BFA34404` |
| ELF | `D:\FPGA\AX7Z020\work\03_m3_an9238_acquisition\generated\sdk\m3_final_20260728_1138_87df871\m3_app\Debug\m3_app.elf` | `A3D0F14CEFD5B8C5F9C71B947C2F7824569B88A7E8724D1DD8553FA2158E23E0` |

The M3 load was volatile JTAG only. No QSPI or Flash write was performed.

## TX-only scope result

Topology:

```text
AX7Z020 -> J20 -> AN9767 DAC1 -> DS1102E CH1
```

DG4162 CH1 remained OFF throughout this stage. Values below are the accepted
aggregate readings recorded in `analysis/tx_scope_summary.json`.

| Mode | Expected frequency | Measured frequency | Vpp | Mean | Maximum | Minimum | DAC code difference |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| FIXED_MID | DC | 455 Hz noise detector indication | 7.12 mV | 2.070 mV | 5.280 mV | -0.800 mV | 0 |
| TWO_LEVEL_1 | 5.000 kHz | 5.000 kHz | 6.40 mV | 0.0788 mV | 2.880 mV | -4.160 mV | 32 |
| TWO_LEVEL_2 | 5.000 kHz | 5.000 kHz | 10.60 mV | 2.400 mV | 8.200 mV | -3.000 mV | 128 |
| TWO_LEVEL_3 | 5.000 kHz | 5.000 kHz | 36.80 mV | 2.400 mV | 20.800 mV | -16.400 mV | 512 |
| SINE_LUT | 1.000 kHz | 998.557 Hz | 4.00 mV | 0.221 mV | 2.400 mV | -0.800 mV | 512 |
| RAMP | 19.493177 Hz | 19.500 Hz | 34.80 mV | 2.450 mV | 19.600 mV | -15.200 mV | 512 |

The FIXED_MID frequency field is not interpreted as an output tone; it is an
automatic scope frequency indication on a fixed output plus noise. The three
TWO_LEVEL stages show the required monotonic analog Vpp trend:

```text
code difference: 32 -> 128 -> 512
measured Vpp:     6.40 mV -> 10.60 mV -> 36.80 mV
```

SINE_LUT showed a continuous periodic waveform at the configured functional
frequency. RAMP showed the expected stable periodic wrap. STOP,
`DAC_FORCE_MID`, soft-reset recovery and post-recovery force-mid all passed;
the native firmware recovery sentinel included odd-command rejection,
start-busy rejection, active-commit rejection, abort, short-BTT recovery,
soft reset and post-reset fatal checks. No SNR, SFDR, THD or ENOB claim is
made.

Result:

```text
M3_TX_SCOPE_FUNCTIONAL_PASS
```

## RX-only generator result

Topology:

```text
DG4162 CH1 -> AN9238 AD1 -> J21 -> AX7Z020 -> DMA/DDR
```

The amplitude search tested 20, 50, 100 and 200 mVpp at 100 kHz and froze
20, 100 and 200 mVpp as the formal safe levels. Each matrix entry below is
the median of three independent 8192-sample captures. `FFT max error` and
`fit max relative error` are the worst values among those three captures.

| Frequency | Generator Vpp | ADC median Vpp (codes) | ADC median RMS (codes) | FFT max error | Sine-fit max relative error |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 100 kHz | 20 mV | 13 | 2.9173 | 197.289 Hz | 0.066695% |
| 100 kHz | 100 mV | 46 | 14.4331 | 103.429 Hz | 0.003860% |
| 100 kHz | 200 mV | 86 | 29.0852 | 93.936 Hz | 0.004645% |
| 1 MHz | 20 mV | 13 | 2.9978 | 78.357 Hz | 0.000755% |
| 1 MHz | 100 mV | 46 | 14.6543 | 69.936 Hz | 0.000710% |
| 1 MHz | 200 mV | 87 | 29.3874 | 70.767 Hz | 0.000151% |
| 5 MHz | 20 mV | 17 | 2.9430 | 119.932 Hz | 0.000116% |
| 5 MHz | 100 mV | 46 | 14.6046 | 99.850 Hz | 0.000388% |
| 5 MHz | 200 mV | 86 | 29.1791 | 95.805 Hz | 0.000307% |
| 10 MHz | 20 mV | 15 | 2.8408 | 103.302 Hz | 0.000318% |
| 10 MHz | 100 mV | 49 | 14.3151 | 95.874 Hz | 0.000243% |
| 10 MHz | 200 mV | 85 | 28.2034 | 95.237 Hz | 0.000237% |
| 15 MHz | 20 mV | 12 | 2.7272 | 50.922 Hz | 0.000222% |
| 15 MHz | 100 mV | 45 | 13.3375 | 46.789 Hz | 0.000266% |
| 15 MHz | 200 mV | 80 | 26.6744 | 45.318 Hz | 0.000258% |
| 18 MHz | 20 mV | 12 | 2.6791 | 91.379 Hz | 0.000247% |
| 18 MHz | 100 mV | 40 | 12.7743 | 103.264 Hz | 0.000241% |
| 18 MHz | 200 mV | 80 | 25.7398 | 102.109 Hz | 0.000220% |

All 54 formal captures passed both the Hann-window RFFT with local
three-point parabolic interpolation and the independent sine least-squares
fit. Across all captures, the maximum FFT absolute error was 197.289 Hz,
the maximum FFT relative error was 0.197289%, and the maximum fit relative
error was 0.066695%.

At every frequency, median ADC RMS and Vpp increased with the three generator
levels. The 18 MHz to 100 kHz RMS ratios were 0.9184, 0.8851 and 0.8850 for
20, 100 and 200 mVpp respectively. This moderate high-frequency decrease is
recorded as `M3_ANALOG_CALIBRATION_OBSERVATION`; frequency mapping and digital
integrity remained correct.

Formal capture integrity aggregate:

```text
formal captures=54/54 PASS
sample count=8192 for every capture
OTR sum=0
samples_dropped sum=0
FIFO overflow=0
DMA error=0
guard=PASS for every capture
seen=enqueued=sent=8192 for every capture
endpoint code 0 count=0
endpoint code 4095 count=0
global observed minimum=2011
global observed maximum=2102
DG4162 error queue=0,"No error"
DG4162 output after every capture=OFF
```

The final UART status retains cumulative `errors=4 last=8` counters from the
deliberately injected controller/DMA recovery cases. They are historical
recovery evidence, not an active fault: final `dma=0`, `fatal=0`, DAC error is
zero, the full `M3_RECOVERY_PASS` sentinel is present, and the post-recovery
formal capture gates pass.

Result:

```text
M3_RX_GENERATOR_CAPTURE_PASS
```

## Final state and scope of conclusion

```text
M3_LAB_EQUIPMENT_BASELINE_PASS
M3_TX_SCOPE_FUNCTIONAL_PASS
M3_RX_GENERATOR_CAPTURE_PASS
M3_LAB_FUNCTIONAL_PASS
M3_CONTEST_BAND_ANALOG_FUNCTIONAL_PASS
M3_PHYSICAL_IO_FUNCTIONAL_PASS
M3_LAB_PENDING_CLOSED
```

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

DAC2 was not dynamically used in this test. Its frozen safety basis remains
`reports/evidence/M3_m3_final_20260728_1138_87df871_METHODOLOGY_AUDIT.md`:
DAC2 data is constant `14'h2000`, CLK/WRT use deterministic continuous
aligned ODDR forwarding, and `DAC2_UNUSED_CHANNEL_SAFE_PASS` is asserted.

This independent TX-only and RX-only supplement did not rerun the historical
AN9767-to-AN9238 loopback. It does not change or invalidate
`M3_ENTER_M4_PASS`. Core RTL, XDC, implementation Tcl and board software were
not modified.

Retained limitations:

```text
FULL_DEVICE_ANALOG_PERFORMANCE_UNVERIFIED
PHYSICAL_IO_MARGIN_UNVERIFIED
```

The result does not assert full-device bandwidth, calibrated gain/phase,
datasheet-grade SNR/SFDR/THD/ENOB, full PVT performance, digital eye margin or
absolute physical-I/O timing margin.
