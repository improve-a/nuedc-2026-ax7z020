# M5-M7 Profile Matrix V1.0

| Profile | Fs in | DDC | decimation | Fs effective | window/FFT | 目的 |
|---|---:|---|---|---:|---|---|
| A_BYPASS_SPECTRUM | 50 MS/s | off | R1 | 50 MS/s | Hann/1024 real | 频谱、基波、谐波 |
| B_DDC_R1_DEBUG | 50 MS/s | on | R1 | 50 MS/s | complex/1024 | 符号与搬移调试 |
| B_DDC_R4 | 50 MS/s | on | FIR31_R4 | 12.5 MS/s | complex/1024 | 低速窄带测量 |
| C_DDS_DAC | 50 MS/s | DDS source | n/a | 50 MS/s DAC | n/a | 数字 DAC 自检 |

Low/medium/max 吞吐评估分别使用 12.5/25/50 MS/s 输入。所有 P0 流单元目标为 1 accepted
sample/clock；R4 平均输出 0.25 sample/clock。profile 只能在 idle/frame boundary 切换；切换清 FIR
history、phase 和 FFT config，更新 config version；前 31 个 R4 输入对应输出置 warm-up invalid。

