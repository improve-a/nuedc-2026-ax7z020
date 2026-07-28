# M5-M7 Throughput/Latency/Resource Budget V1.0

## 结论

P0 流在 `xc7z020clg400-2`、50 MHz 下满足 1 accepted sample/clock；真实 1024 点 FFT 仿真首入到
首出为 2177 cycles，并接受连续 1024-cycle 输入帧。R4 FIR 平均输出 0.25 sample/clock；流水化后
OOC WNS 从失败 RUN 的 -32.970 ns 改善到 13.151 ns。12/12 OOC 的最小 WNS=6.978 ns、
最小 WHS=0.212 ns、DRC error=0。

## 单元预算（development OOC RUN `m5m7_ooc_20260728_164304_utc`）

表中 LUT/FF/BRAM18/DSP 为综合后 primitive 计数；最终 JSON 的 Slice utilization 为权威值。
FFT shell 的一个 black box 是明确允许的 IP 边界，真实 IP 已单独生成、DCP 端口核对并综合。

| 单元 | in/out sample rate @50 MHz | 接收能力 | 固定延迟 | LUT | FF | BRAM18 | DSP48 | WNS ns |
|---|---|---|---:|---:|---:|---:|---:|---:|
| NCO | 50/50 MS/s | 1/cycle continuous | 1 | 82 | 65 | 2 | 0 | 15.636 |
| I/Q mixer | 50/50 | 1/cycle | 1 | 309 | 43 | 0 | 4 | 18.300 |
| bypass | 50/50 | 1/cycle elastic | 1 | 4 | 180 | 0 | 0 | 18.027 |
| FIR31_R4 | 50/12.5 | 1 input/cycle | 6 | 1129 | 1122 | 0 | 80 | 13.151 |
| Hann/rect window | 50/50 | 1/cycle | 1 | 348 | 71 | 1 | 4 | 6.978 |
| FFT wrapper shell | 50/50 | AXIS 1/cycle | IP | 19 | 12 | 0 | 0 | 18.066 |
| magnitude squared | 50/50 | 1/cycle | 1 | 52 | 61 | 0 | 4 | 18.291 |
| peak capture | 50/frame record | 1 bin/cycle | last+1 | 997 | 517 | 0 | 0 | 10.488 |
| result record | frame/frame | 1 record buffer | 1 | 4 | 890 | 0 | 0 | 18.074 |
| DAC formatter | 50/50 | 1/cycle | 1 | 379 | 17 | 0 | 3 | n/a* |
| source mux | 50/50 | combinational | 0 | 29 | 0 | 0 | 0 | n/a* |
| M4 adapter | 50/50 | 1/cycle elastic | 1 | 88 | 473 | 0 | 0 | 16.016 |

`n/a*` 表示 OOC 顶层不存在受约束的 register-to-register path，不表示未经综合；两者均综合/DRC PASS。

真实 FFT IP 的 development synth 估计约 3603 LUT primitives、6627 FF、12 RAMB18 等价、32 DSP48；
它不是 shell utilization 的一部分。最坏同时启用 DDC+window+FFT+magnitude+DAC 约使用 127 DSP48，
低于 XC7Z020 的 220 DSP48；仍须在正式整机实现时以 routed utilization/timing 为准。

## Profile 吞吐

| 评估点 | 输入 | R1 输出 | R4 输出 | 稳态结论 |
|---|---:|---:|---:|---|
| LOW | 12.5 MS/s | 12.5 | 3.125 | PASS，4× clock headroom |
| MEDIUM | 25 MS/s | 25 | 6.25 | PASS，2× clock headroom |
| MAX_EXPECTED | 50 MS/s | 50 | 12.5 | PASS，所有 P0 输入级 1/cycle |

真实 FFT actual XSim 的 1024 个输入握手跨度必须为 1024 cycles，证明没有帧内输入气泡；首输出延迟
2177 cycles。Profile A 从第一输入到结果记录的结构上界小于 3300 cycles（66 us @50 MHz）；
Profile B 单个被保留样本的 NCO+mixer+R4 FIR 固定流水约 8 cycles，另加 FFT 2177 cycles。

## Backpressure/连续源

M4 输出为 bounded、buffered、backpressure-capable，所有新流单元在 `valid&&!ready` 保持 payload。
物理 ADC 不可暂停，仍由 M3 8192-sample async FIFO 解耦；50 MS/s 时其瞬时容量为 163.84 us。
该容量不是允许长期降吞吐的理由：MAX profile 稳态必须 1/cycle。任何上游 FIFO overflow/drop 都置 sticky
error 并饱和计数，不能静默丢样。正式整机 routed build 仍需验证 FFT/M4 arbitration 不制造长期 stall。

