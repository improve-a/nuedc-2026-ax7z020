# G 题测量算法设计

## 冻结参数

- ADC 输入：AN9238 AD1，50 MS/s，12-bit offset binary，经 M3 标准化为有符号样本。
- 主线不经过 DDC：`M4 raw standardized → R20 FIR → 2.5 MS/s`。
- 分析帧：8192 点；输入捕获 `164160=(8192+16)×20` 点；丢弃 16 个抽取输出作为帧首暖机裕量。
- FFT bin：`2.5 MHz / 8192 = 305.17578125 Hz`。

## 基频识别

1. 在 10–500 kHz 取最多 12 个局部谱峰，含边界峰。
2. 每个峰除以谐波次数 1…32 形成基频候选；候选裁在题目频带内。
3. 候选基波自身必须存在且超过相对门限。
4. 逐个检查至 `Hmax=floor(500 kHz/f1)` 的整数倍邻域，累加可解释能量。
5. 选择可解释能量最大的候选，不惩罚不存在的整数倍，避免把“稀疏三次+四次”误判。
6. 保留基波和能量最大的至多两个谐波。
7. 在粗值附近作三轮 33/25/17 点相关搜索，正余弦使用递推而非逐样本调用三角函数。

因此不使用“FFT 最大峰就是基频”的错误假设。

## 同帧联合估计

对 DC 以及每个选中谐波建立 `sin(2πhf1n/Fs)`、`cos(2πhf1n/Fs)` 列。正式 PS C 程序累计不超过 7×7 的正规方程并用带主元消去求解，得到 DC、同相、正交系数和残差。分量峰值定义为 `hypot(sin_coeff, cos_coeff)`，相位为 `atan2(cos_coeff, sin_coeff)`。

频率响应校正按每个分量的实际频率分段线性插值。未加载有效标定时算法仍可给出 code-domain 诊断量，但 UI 和 UART 状态固定为 `UNCALIBRATED`。

## Upp 与 Urms

- `Upp`：在一个基波周期内按已估计幅相重建 4096 个相位点，取最大值减最小值；原始 50 MS/s 帧的 max-min 仅作交叉检查。
- `Urms_sample`：滤波后同帧样本直接平方均值开方。
- `Urms_model`：`sqrt(DC² + ΣUh²/2)`，各 `Uh` 为校正后的峰值幅度。
- 两者相差超过 2 mV 时设置 `MODEL_RESIDUAL_WARNING`；阈值需在标定后复核。

## 帧身份与错误处理

三路 S2MM 在 M3 start 前全部武装，系统只允许一个在途捕获。成功帧必须同时满足：三 DMA 精确 BTT 完成、M3 `packet_sequence` 只增加 1、seen/sent 等于 164160、drop/overflow/fatal 为 0、M4 输入/输出计数相等。结果身份为：

`PS monotonic capture_id + M3 packet_sequence(frame_id) + M3 active_config_version`

任一条件失败即丢弃整帧，复位三 DMA 并执行 M3 abort/soft reset，不显示上一帧为新结果。

## 已完成数字证据

- Python 模型：23 例，最大基频误差 0.422 Hz、最大 Upp 误差 0.302 mV、最大分量幅值误差 0.114 mV。
- 正式 PS C 估计器宿主机交叉验证：6 例，最大基频误差 0.159 Hz、最大幅值误差 0.303 code。
- 这些结果只验证数字算法，不包含 ADC、模拟前端、标定与实物显示误差。
