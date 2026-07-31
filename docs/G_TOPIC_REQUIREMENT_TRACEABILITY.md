# G 题需求追踪矩阵

状态只使用 `PASS`、`DIGITAL_PASS`、`NOT_RUN`、`BLOCKED`。`DIGITAL_PASS` 只表示数字实现或易失性 JTAG 数字链证据，不代表物理模拟/显示验收。

| 需求 | 实现/证据 | 当前状态 | 关闭条件 |
|---|---|---|---|
| 单通道 AN9238 ADC | M3 AD1@J21，50 MHz，12-bit offset binary；最终 JTAG smoke 每帧 164160 点，drop/overflow=0 | `DIGITAL_PASS` | 有标定信号源的模拟输入板测 |
| 2.5 MS/s、≤500 Hz | R20 + 8192 FFT，bin 305.176 Hz | `DIGITAL_PASS` | 低/中/高频 500 Hz 步进板测 |
| 10–500 kHz 分析 | FFT 候选 + PS C 精修 | `DIGITAL_PASS` | 要求 1/2 全矩阵板测 |
| 谐波可强于基波 | 峰值除以 1…32 生成候选，要求基波自身存在，按可解释能量评分 | `DIGITAL_PASS` | 强三/四次谐波板测 |
| 不限定二/三次谐波 | `Hmax=floor(500k/f1)`；只输出能量最大的 1/2 个实际谐波 | `DIGITAL_PASS` | 高次及非连续谐波板测 |
| 峰值幅度 | 联合最小二乘的正弦/余弦系数模 | `DIGITAL_PASS` | 有效标定后误差 ≤5 mV |
| Upp | 估计分量按相位 4096 点/周期重建，另与原始帧 max-min 交叉检查 | `DIGITAL_PASS` | 有效标定后误差 ≤5 mV |
| 真有效值 | 同帧样本平方均值与模型分量法并算；差异 >2 mV 告警 | `DIGITAL_PASS` | 有效标定后误差 ≤5 mV |
| 1/3 完整周期 | 固定相位模型重建；最终 UART `PERIOD_1/PERIOD_3` 通过 | `DIGITAL_PASS` | KEY2 和 HDMI 实屏确认 |
| 正频率频谱 | 0–500 kHz 离散柱状谱；最终 UART TIME/SPECTRUM 切换通过 | `DIGITAL_PASS` | HDMI 实屏确认 |
| 抗 1 MHz+、200 mVpp 干扰 | 321 taps、Q1.17、R20 FIR；1 MHz 量化响应 62.824 dB | `DIGITAL_PASS` | 要求 3 实物矩阵，特别是 50+200 mVpp |
| 同帧关联 | 单一在途帧；三 DMA 先武装；最终两帧均输出唯一 `capture_id + packet_sequence(frame_id) + active_config_version` | `DIGITAL_PASS` | 有效模拟输入下的连续/恢复板测 |
| HDMI ≥6 英寸 | 官方 VDMA/VTC/dynclk/rgb2dvi，1280×720，双帧缓冲；数字初始化通过 | `BLOCKED` | 实屏尺寸、图像、无闪屏/重连证据 |
| 按键选择 | 官方 XDC 确认 KEY1=M15、KEY2=M14；短/长按映射并软件消抖；UART 等价命令通过 | `BLOCKED` | 两键实物 smoke；未核验另外两键 |
| 每项 <2 s | 无正式模拟输入数字循环 30/30；min/mean/P95/max=60.167/60.444767/60.674/60.702 ms | `DIGITAL_PASS` | 有效标定输入并包含物理显示刷新条件的正式验收 |
| ADC/频响标定 | 零偏、mV/code、8 频点线性插值；无有效表时强制 `UNCALIBRATED` | `BLOCKED` | 实验室标定表、CRC、版本与时间 |
| 50 Ω/BNC | 当前 AN9238 资料确认 SMA 与 -5…+5 V 前端，未确认输入端已有 50 Ω 端接 | `BLOCKED` | 原理图/实测输入阻抗，必要时加外部 50 Ω 端接与牢固 BNC |
| 单路 5 V | 开发板与 AN9238 资料均有 5 V 供电依据；屏幕/整机电流未测 | `BLOCKED` | 同一 5 V 电源、各支路电流与裕量实测 |
| 完整 bit/HDF/ELF | 最终源码绑定构建完成；WNS=+1.045 ns、WHS=+0.051 ns、DRC error=0；最终 ELF 已 JTAG 运行 | `PASS` | 已关闭 |
| 要求 1 实物矩阵 | 计划 12 例 | `NOT_RUN` | 12/12 及全部误差门限通过 |
| 要求 2 实物矩阵 | 计划 15 例 | `NOT_RUN` | 15/15 及全部误差门限通过 |
| 要求 3 实物矩阵 | 计划 12 例，含 50 mVpp + 200 mVpp@1 MHz 边界 | `NOT_RUN` | 12/12 及全部误差门限通过 |
| 500 Hz 实物分辨矩阵 | 计划 9 例；FFT bin=305.176 Hz，模型已通过 | `NOT_RUN` | 9/9 实物单调、可分辨且频差合格 |

测试用例全集在 `work/06_g_topic_completion/config/G_ACCEPTANCE_MATRIX.csv`。在所有 `BLOCKED/NOT_RUN` 项关闭前，最终状态不得超过 `G_TOPIC_PARTIAL_PASS`。
