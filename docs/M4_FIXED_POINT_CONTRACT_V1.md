# M4 Fixed-Point Contract V1

## 全局格式

全部数值使用 signed two's-complement。冻结节点如下：

| 节点 | W | FRAC_W | 单位 |
|---|---:|---:|---|
| M3 canonical input | 16 | 0 | ADC code |
| DC state | 34 | 16 | ADC code |
| DC error/delta | 35 | 16 | ADC code |
| DC update temporary | 36 | 16 | ADC code |
| DC output / FIR input | 17 | 0 | ADC code |
| FIR coefficient | 18 | 17 | dimensionless |
| FIR product | 35 | 17 | ADC code |
| FIR accumulator | 35 | 17 | ADC code |
| M4 output | 18 | 0 | ADC code |

冻结：

```text
FIR_IN_W = DC_OUT_W = 17
M4_OUT_W = 18
```

因此 RAW 和 DC_ONLY 到最终输出均为无损符号扩展。

## FIR 范围证明

```text
X_MAX_ABS = 65536
COEF_L1_NORM_INT = 216736
ACC_ABS_BOUND = 14204010496
ACC_W_MIN = 35
FIR_ACC_GUARD_W = 0
ACC_W = 35
```

Vivado 2019.1 FIR Compiler 7.2 在 Integer Coefficients + Full Precision 模式下固定输出数学最小宽度 35 位；Q1.17 小数点由 wrapper 解释，IP 属性中的 `Coefficient_Fractional_Bits` 不启用。若正式 IP 不再报告 35 位，A4/F 门禁失败，不能通过手工改 profile 消除差异。

## 统一舍入

所有右移均为 nearest/ties-away-from-zero。有限宽 RTL 必须先把 W 位输入扩展到 W+1 位；负数等价实现为 `(wide_value + half - 1) >>> shift`，禁止对最小负数在原宽度内取负。

## 统一饱和

任何缩位都先比较扩展值，再饱和到目标的 `[-2^(W-1), 2^(W-1)-1]`；禁止截高位回卷。输出饱和事件必须随对应样本传到 `m4_out_fire` 只计一次。

M5 如需不同输入格式，只能在 M5 入口增加适配，不得回改本阶段冻结的 `M4_OUT_W=18`。
