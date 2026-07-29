# G 题需求追踪矩阵

状态只使用 `PASS`、`DIGITAL_PASS`、`IMPLEMENTED_PENDING_BUILD`、`NOT_RUN`、`BLOCKED`。`DIGITAL_PASS` 不代表板测。

| 需求 | 实现/证据 | 当前状态 | 关闭条件 |
|---|---|---|---|
| 单通道 AN9238 ADC | M3 AD1@J21，50 MHz，12-bit offset binary | `IMPLEMENTED_PENDING_BUILD` | 新 bitstream 上板 smoke |
| 2.5 MS/s、≤500 Hz | R20 + 8192 FFT，bin 305.176 Hz | `DIGITAL_PASS` | 低/中/高频 500 Hz 步进板测 |
| 10–500 kHz 分析 | FFT 候选 + PS C 精修 | `DIGITAL_PASS` | 要求 1/2 全矩阵板测 |
| 谐波可强于基波 | 峰值除以 1…32 生成候选，要求基波自身存在，按可解释能量评分 | `DIGITAL_PASS` | 强三/四次谐波板测 |
| 不限定二/三次谐波 | `Hmax=floor(500k/f1)`；只输出能量最大的 1/2 个实际谐波 | `DIGITAL_PASS` | 高次及非连续谐波板测 |
| 峰值幅度 | 联合最小二乘的正弦/余弦系数模 | `DIGITAL_PASS` | 有效标定后误差 ≤5 mV |
| Upp | 估计分量按相位 4096 点/周期重建，另与原始帧 max-min 交叉检查 | `DIGITAL_PASS` | 有效标定后误差 ≤5 mV |
| 真有效值 | 同帧样本平方均值与模型分量法并算；差异 >2 mV 告警 | `DIGITAL_PASS` | 有效标定后误差 ≤5 mV |
| 1/3 完整周期 | 固定相位的模型重建；KEY2 短按或 UART 切换 | `IMPLEMENTED_PENDING_BUILD` | HDMI 实屏确认 |
| 正频率频谱 | 0–500 kHz 离散柱状谱，只画实际分量 | `IMPLEMENTED_PENDING_BUILD` | HDMI 实屏确认 |
| 抗 1 MHz+、200 mVpp 干扰 | 321 taps、Q1.17、R20 FIR；1 MHz 量化响应 62.824 dB | `DIGITAL_PASS` | 要求 3 实物矩阵，特别是 50+200 mVpp |
| 同帧关联 | 单一在途帧；三 DMA 全部先武装；`capture_id + packet_sequence(frame_id) + active_config_version` | `IMPLEMENTED_PENDING_BUILD` | 新 bitstream 连续捕获/恢复板测 |
| HDMI ≥6 英寸 | 官方 VDMA/VTC/dynclk/rgb2dvi，1280×720，双帧缓冲 | `IMPLEMENTED_PENDING_BUILD` | 实屏尺寸、无闪屏/重连证据 |
| 按键选择 | 官方 XDC 确认 KEY1=M15、KEY2=M14；短/长按映射并软件消抖 | `IMPLEMENTED_PENDING_BUILD` | 两键实物 smoke；未核验另外两键 |
| 每项 <2 s | `XTime` 从测量开始到新结果完成；自动脚本至少 30 次 | `NOT_RUN` | min/mean/P95/max，所有值 <2 s |
| ADC/频响标定 | 零偏、mV/code、8 频点线性插值；无有效表时强制 `UNCALIBRATED` | `BLOCKED` | 实验室标定表、CRC、版本与时间 |
| 50 Ω/BNC | 当前 AN9238 资料确认 SMA 与 -5…+5 V 前端，未确认输入端已有 50 Ω 端接 | `BLOCKED` | 原理图/实测输入阻抗，必要时加外部 50 Ω 端接与牢固 BNC |
| 单路 5 V | 开发板与 AN9238 资料均有 5 V 供电依据；屏幕/整机电流未测 | `BLOCKED` | 同一 5 V 电源、各支路电流与裕量实测 |
| 完整 bit/HDF/ELF | 构建脚本和软件工程已建立 | `IMPLEMENTED_PENDING_BUILD` | synthesis/implementation/timing/DRC/CDC/bit/HDF/ELF 全门禁 |

测试用例全集在 `work/06_g_topic_completion/config/G_ACCEPTANCE_MATRIX.csv`。在所有 `BLOCKED/NOT_RUN` 项关闭前，最终状态不得超过 `G_TOPIC_PARTIAL_PASS`。
