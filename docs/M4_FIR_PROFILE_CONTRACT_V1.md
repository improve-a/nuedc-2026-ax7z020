# M4 FIR Profile Contract V1

## Reference profile

```text
PROFILE = REFERENCE_LPF_63_V1
FILTER_TYPE = LOWPASS
FIR_TAPS = 63
SYMMETRY_TYPE = TYPE_I
COEF_W = 18
COEF_FRAC_W = 17
FREQ_NORM_TYPE = F_OVER_FS
PASSBAND_EDGE = 0.10 Fs = 5,000,000 Hz
STOPBAND_EDGE = 0.20 Fs = 10,000,000 Hz
TARGET_GAIN = 1.0
```

设计由 SciPy 1.16.0 `signal.remez` 完成，固定 `maxiter=100`、`grid_density=32`、权重 `[1,10]` 和随机种子 0。量化显式采用 nearest/ties-away-from-zero；禁止语言默认 `round()`。

## 量化与对称

63 个 Q1.17 整数系数由 `gen_coeffs.py` 生成。中心抽头索引为 31；独立量化后只调整中心抽头，使：

```text
COEF_SUM_INT = 131072
ACTUAL_QUANTIZED_GAIN = 1.0
```

补偿后重新检查系数范围和 Type-I 对称。冻结结果：

```text
COEF_L1_NORM_INT = 216736
integer coefficients SHA-256 =
799BD32BB8C74E21D34B410ACF06214862FB3911E2DF23FAC9BC943141F994EB
```

## 量化响应

`check_response.py` 使用量化整数系数而非浮点原型验收：

```text
passband ripple = 0.000775407594 dB <= 0.05 dB
stopband attenuation = 80.383161210 dB >= 60 dB
Type-I symmetry = PASS
```

reference profile 不代表最终赛题滤波器；比赛指标到位后应替换 profile 并重走 A2→A4、模型、RTL 与系统门禁。

## 实现约束

- single channel、single rate、每输入一采样对应一输出采样；稳态吞吐 1 sample/clock。
- 正式实现使用 Vivado 2019.1 FIR Compiler full-precision 输出、自研 wrapper 和 post-scale quantizer。
- `FIR_OUTPUT_SHIFT=0`，总小数点恢复右移为 17 位。
- 不实现抽取、插值、运行时系数重载或运行时抽头数变化。
- `fir_unsettled` 对清状态后前 62 个 enabled `fir_in_fire` 样本置 1，不抑制 valid；bypass 时为 0。
