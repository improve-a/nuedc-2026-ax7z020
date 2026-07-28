# M3 Clock and Reset Contract

## Clock topology

```text
PS FCLK0 = 50 MHz
-> adc_clocking MMCM
   +-> adc_forward_clk = 50 MHz -> ODDR -> AN9238 AD1 CLK@J21
   +-> adc_capture_clk = 50 MHz
       +-> AN9238 capture logic
       +-> AN9767 test-source/control domain
       +-> ODDR -> AN9767 DAC1/DAC2 CLK and WRT@J20
```

The logical DAC update rate is `DAC_UPDATE_HZ=50,000,000`. DATA changes on
the falling edge and the DAC loads on the following rising CLK/WRT edge,
giving a nominal 10 ns half-cycle. AD9767 requires at least 2.0 ns setup and
1.5 ns hold. With the declared unmeasured board-skew assumption of +/-0.5 ns:

```text
output_delay_max = 2.0 + 0.5 = 2.5 ns
output_delay_min = -(1.5 + 0.5) = -2.0 ns
```

Generated clocks are attached to the two DAC CLK output ports and DATA output
delays are referenced to them. CLK and WRT use identical same-phase ODDR
structures; their alignment is checked independently in simulation and in the
implemented I/O paths. These constraints prove only closure under the
assumption; physical margin is not measured.

## Reset and deterministic midpoint

ADC/DAC reset is asserted while the MMCM is unlocked or software reset is
active, and released synchronously after three locked ADC-clock edges. During
reset both DAC data buses are `14'h2000`. After release, continuous CLK/WRT
produce four rising load edges with midpoint DATA before `DAC_INIT_DONE` is
asserted. Dynamic start is rejected until initialization completes.

`DAC_FORCE_MID` has priority over stop, commit, and start. Stop, force-mid,
soft reset, and any rejected unsafe configuration leave DAC1 at `0x2000`;
DAC2 is never dynamic and remains `0x2000`.

## CDC policy

ADC/DAC and AXI/FCLK0 are treated as asynchronous even though both are
nominally 50 MHz. ADC samples use `xpm_fifo_async`. ADC configuration and
status retain their existing handshakes/snapshots. DAC configuration uses one
atomic request/ack handshake; DAC commands use dedicated pulse synchronizers;
changing DAC status is included in the existing coherent snapshot.
