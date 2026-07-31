# M5-M7 算法冻结 V1.0

## M5

- NCO：32-bit 相位累加器，256-entry 全周期 ROM，输出 Q1.15。`f = phase_inc*Fs/2^32`；
  ROM 选择优先于 CORDIC，理由是 50 MHz、确定性 1-sample/clock、资源和延迟可预测。
- DDC：`I=x*cos(theta)`，`Q=-x*sin(theta)`；18-bit M4 输入乘 Q1.15 后舍入、饱和到 signed 20-bit。
- bypass：一拍 elastic register，所有 payload/last/metadata 随握手对齐。
- 抽取：仅冻结 `BYPASS_R1` 和 `FIR31_R4`。R4 为 31-tap Hann-windowed sinc，Fs=50 MHz，
  设计 cutoff=3.75 MHz、目标通带至 2 MHz、阻带从输出 Nyquist 6.25 MHz 起；Q1.17 系数，
  量化后系数和严格等于 `2^17`。profile 切换清状态、抽取相位并产生 31 输入样本 warm-up invalid。

## M6

- 默认 `FFT_N=1024`；2048/4096 只作为同一 wrapper 的未来参数，不复制算法。
- 窗：rectangular 与对称 Hann `0.5*(1-cos(2*pi*n/(N-1)))`；系数 Q1.15。
  Rect RTL 用 `0x7FFF`，其 1 LSB coherent-gain 偏差由模型修正。
- FFT：Vivado 2019.1 FFT 9.1，1024 点、24-bit complex input/output、pipelined streaming I/O、
  natural order、block floating point、convergent rounding、non-realtime throttle、正变换。
  wrapper 自行产生逻辑自然序 `bin_index`，输出 block exponent。
- Real profile：只搜索 `1..N/2-1`，DC=0、Nyquist=N/2，非 DC/Nyquist 单边幅度乘 2。
- Complex-IQ profile：使用全 `0..N-1`；`k>N/2` 映射为 `(k-N)*Fs/N`，禁止单边倍增。
- 峰值比较只用完整 `real^2+imag^2`（24-bit 分量对应 49-bit metric），同时输出左右邻 bin、
  `a-c` 和 `a-2b+c`。边界、双峰/95% 次峰和近零分母均标记无效或低可信度。
- 三点模型比较 linear amplitude、log amplitude、magnitude-squared；PL 不做高精度除法。
- 精确测量采用方案 B：三点粗修后，PS/Python 对同一 `capture_id/frame_id` 原始帧最大化复相关，
  再计算峰值幅度、RMS、相位、DC、1..5 次谐波和 THD。
- 方案 A 升级：1024*18-bit ping-pong 每路约 36 Kib；写端按 frame ownership，首次 FFT 完成后
  只读回放给复相关器；若下一帧会覆盖未释放 bank，必须 backpressure（有界源）或置 overflow/drop。
  需要两个 BRAM36/实路（复数则翻倍）、独立 write/replay FSM 和 generation-tagged ownership。

## M7

- result record 固定为 little-endian 128-byte V1.0，硬件只打包整数/Q 格式，不使用浮点。
- source mux 支持 DDS、DUC/处理链、回放三源；无效选择和 safe mode 输出数字零。
- DAC formatter：signed sample × signed Q2.15 gain，随后可编程右移、ties-away 舍入、14-bit
  signed saturation，再加 `0x2000` 转 AN9767 straight/offset-binary code。
- reset、disable、safe mode 或 stream underrun 均输出 `0x2000`；不修改 M3 DAC 时钟/ODDR/XDC。

## P1/P2 边界

`P1_NOT_IMPLEMENTED`：CIC/补偿 FIR、Goertzel、2ASK/2FSK RTL、完整 DUC 插值链、PL 除法/atan2/THD。
`P2_MODEL_ONLY`：完整同步环、通用 BPSK 接收机、自动调制识别、AGC/SDR 框架不进入 P0。
`HARDWARE_OFFLOAD_NOT_IMPLEMENTED`：精确相关、相位和 THD 最终数学仍在 Python/后续 PS。

