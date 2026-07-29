# G 题抗干扰滤波器设计

## 选择

采用单级直接 R20 多相抽取 FIR，而不是串接现有 R4+新增 R5。理由是 M4 现有 R4 只是 50 MS/s 单率算法路径，并非可直接复用的抽取接口；直接 R20 能以一份量化系数和一个 FIR Compiler 明确冻结端到端响应，减少赛时 profile 组合风险。

## 冻结规格与实测脚本结果

| 参数 | 数值 |
|---|---:|
| 输入/输出采样率 | 50 MS/s / 2.5 MS/s |
| 抽取倍率 | 20 |
| taps / 阶数 | 321 / 320 |
| 设计方法 | Parks–McClellan (`remez`) |
| 通带 / 阻带 | 0–500 kHz / 1–25 MHz |
| 权重 | 1:3 |
| 系数格式 | signed Q1.17，18 bit，对称 |
| 量化后通带纹波 | 0.036784 dB |
| 量化后最差阻带衰减 | 61.887834 dB |
| 1 MHz 衰减 | 62.823544 dB |
| 5 MHz 衰减 | 63.8498 dB |
| 群延迟 | 160 输入样点 = 3.2 µs |

权威生成物：

- `work/06_g_topic_completion/model/design_filter.py`
- `work/06_g_topic_completion/coeffs/g_r20_q17.txt`
- `work/06_g_topic_completion/reports/G_FILTER_DESIGN_RESULT.json`
- `work/06_g_topic_completion/reports/G_FILTER_RESPONSE_Q17.csv`

FIR 全精度输出按 Q1.17 系数缩放右移，先加半 LSB，再饱和到 signed 24 bit。帧首丢弃 16 个 R20 输出；后续 8192 点同时送滤波 DMA 与 FFT。两分支各自有 pending 位，避免一条 ready 分支重复消费同一 beat。

## 模拟前端边界

数字滤波无法挽救 ADC 前过载或采样前混叠。资料确认 AN9238 为 SMA 单端、标称 -5…+5 V，前端约 1/5.02 缩放后差分驱动 AD9238（`AN9238用户手册REV1.0.pdf`，PDF 第 6–8 页；模块原理图 PDF 第 1–2 页）。当前没有“输入端已为 50 Ω”的确认，也没有 1–5 MHz、200 mVpp 干扰叠加时的过载/混叠测量。因此保留 `ANALOG_FRONTEND_BLOCKER`，直至 50 Ω、输入余量和要求 3 实测完成。
