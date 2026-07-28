# M5-M7 定点契约 V1.0

统一规则：signed two's-complement；缩位采用 nearest/ties-away-from-zero；先扩一位求绝对值和加
half-LSB，再算术右移；任何缩位先比较扩展值后饱和，禁止截高位回卷。overflow 随对应样本传播。

| 节点 | 位宽 | FRAC | 单位/范围 |
|---|---:|---:|---|
| M4 input | 18 | 0 | ADC code，`[-131072,131071]` |
| NCO sin/cos | 16 | 15 | Q1.15，`[-1,1)` |
| mixer product | 34 | 15 | ADC code |
| mixer I/Q | 20 | 0 | ADC code |
| decimator coefficient | 18 | 17 | Q1.17 |
| decimator accumulator | 44 | 17 | ADC code |
| decimator I/Q | 22 | 0 | ADC code |
| window coefficient | 16 | 15 | Q1.15 |
| window/FFT input | 24 | 0 | ADC code |
| FFT output | 24+8 metadata | IP BFP | ADC-code FFT sum + block exponent |
| magnitude squared | 49 | 0 | squared ADC-code FFT sum |
| frequency | 64 unsigned | 0 | mHz |
| amplitude/RMS/DC | 32 signed | 31 | normalized code Q1.31 |
| phase | 32 signed | 29 | radians Q3.29 |
| THD | 32 unsigned | 0 | ppm |
| DAC gain | 18 signed | 15 | Q2.15 |
| DAC signed target | 14 | 0 | `[-8192,8191]` |
| DAC code | 14 unsigned | 0 | straight/offset-binary，mid=`0x2000` |

幅度修正顺序：输入 code scale → window coherent gain → FFT BFP block exponent/scaling schedule →
real 单边谱规则。RMS 使用 peak/`sqrt(2)`（单音）或同帧时域平方和；THD 的所有谐波必须来自同一帧。

