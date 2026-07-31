# M4 Fixed-Point Report

- `CANONICAL_DATA_W=16`; `INPUT_FRAC_W=0`.
- DC: `STATE_W=34`, `ERROR_W=35`, `DELTA_W=35`, `DC_UPDATE_W=36`, `DC_OUT_W=17`.
- Reference DC cutoff: `121.425585245 Hz` at `Fs=50000000 Hz`.
- DC warmup: `452704` accepted enabled samples for `1000 ppm` residual target.
- DC fixed residual bound: `< 0.500000000 ADC code`.
- FIR: `FIR_IN_W=17`, `COEF_W=18`, `COEF_FRAC_W=17`.
- `COEF_L1_NORM_INT=216736`, `ACC_ABS_BOUND=14204010496`, `ACC_W_MIN=35`, `ACC_W=35` (Vivado FIR Compiler full precision).
- Frozen `M4_OUT_W=18`; RAW and DC_ONLY are lossless sign extensions.
- All discarded fractional bits use nearest/ties-away-from-zero; all narrowing uses signed two's-complement saturation.
