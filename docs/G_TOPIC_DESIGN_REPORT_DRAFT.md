# 2026 G 题周期信号测量分析装置设计报告（草稿）

> 本文只填入脚本、源码和报告可追溯的数据。板测误差、物理显示与功耗表在实验室运行前保持空缺。

## 方案与总体结构

主线采用 PL 确定性采集/滤波/FFT，PS 进行同帧精修和绘图，避免在 PL 实现 atan2、开方和通用优化器。与“最大 FFT 峰作基波”及“低速样本 max-min 作 Upp”相比，该方案支持强谐波、非连续谐波和高频稀疏采样。

```text
AN9238 AD1 50 MS/s
  -> M3 offset-binary 标准化/FIFO
  -> M4 packet/元数据
  -> R20 321-tap FIR
  -> 2.5 MS/s, 8192 samples
  +-> filtered S2MM
  +-> 8192 XFFT -> FFT S2MM
  -> PS 基频候选/相关精修/联合拟合
  -> Upp/Urms/分量峰值
  -> 1280x720 双缓冲 HDMI
```

三路采集 DMA 位于 HP0；视频 VDMA 独立位于 HP1。控制器使用 GP0 AXI-Lite。原始诊断帧、滤波帧和 FFT 帧由一个在途捕获状态机绑定。

## 主要参数

- 输入 50 MS/s，R20 后 2.5 MS/s。
- 8192 FFT，bin 305.176 Hz，单分析帧 3.277 ms。
- 输入捕获 164160 点，包含 16 个抽取输出暖机余量。
- FIR 321 taps，Q1.17，量化后通带纹波 0.0368 dB，1 MHz 衰减 62.824 dB。
- PS 搜索 1…32 次谐波候选，联合拟合最多 3 个分量。

算法、滤波、标定和测试细节分别见同目录专项文档。

## 显示与操作

显示复用匹配 AX7Z020 官方例程的 VDMA、VTC、动态像素时钟与 rgb2dvi，选择 1280×720@60。TIME PAGE 按固定重建相位绘制 1/3 完整周期；SPECTRUM PAGE 仅画 0–500 kHz 实际谱线。两个 DDR 帧缓冲交替绘制/parking。

匹配 AX7Z020 的官方工程 XDC 确认 KEY1=M15、KEY2=M14。KEY1 短按切换时域/频域、长按重测；KEY2 短按切换 1/3 周期、长按进入诊断页，均由软件消抖并单次触发；同时提供 UART 自动测试命令。未找到另外两个可核验 PL 按键管脚，因此不虚构四键 XDC。

## 完整构建和数字板测结果

最终源码提交为 `916b025922ccd3daae03bc8748e4d69bf2a58d3b`。与该提交身份绑定的完整构建 `g_final_916b025_20260729` 已通过 synthesis、implementation、timing、DRC、CDC、bitstream 和 HDF 门禁；软件构建 `g_sw_20260729_122304` 已生成对应 ELF。

| 项目 | 最终值 |
|---|---:|
| LUT | 14701 / 53200（27.63%） |
| FF | 26603 / 106400（25.00%） |
| BRAM Tile | 32 / 140（22.86%） |
| DSP48 | 60 / 220（27.27%） |
| BUFG | 4 / 32 |
| MMCM | 2 / 4 |
| IOB | 55 / 125 |
| WNS | +1.045 ns |
| WHS | +0.051 ns |
| DRC error | 0 |

CDC 报告为 CDC-3 Info 55、CDC-6 Warning 1；唯一 warning 位于 Xilinx VTC AXI-Lite IP。DRC 有 43 个 warning 和 8 个 advisory，集中在 Xilinx AXI/VDMA/FIFO RAM 的异步控制检查、无可路由负载和 BRAM WRITE_FIRST 建议，没有 DRC error。

bitstream 的 SHA-256 为 `ce10d81c481eb806b1df7ee4b532b7c2bce564c5e35bd39ea1eed55be0a6a336`；ELF 的 SHA-256 为 `a8c8f918fdff2874eaea24d019d727ab350b8b560fead78788a9fc95fee9d4e5`。证据清单位于 `work/06_g_topic_completion/evidence/final_916b025922cc/manifest.json`。

易失性 JTAG 运行 `g_board_smoke_20260729_042407_utc` 验证了软件启动、1280x720 HDMI 数字初始化、两页面和 1/3 周期 UART 控制，以及两次真实 PL→DMA→PS 测量。两次测量耗时为 60.404 ms 和 60.503 ms，M3/M4 精确计数一致、drop/overflow 为 0；7052 个 stall cycle 为无损 AXI 背压。该运行没有写 QSPI 或 Flash。

## 当前空缺

数字模型 23 例、PS C 6 例和选定 RTL 回归 7/7 均通过，但标定状态仍是 `UNCALIBRATED`。因此板上 UART 数值只证明数字链可运行，不能填入题目要求的 mV 和 Hz 实物误差表。

以下仍无合格物理证据：ADC 零点/幅度/频响标定，要求 1/2/3 板测，30 次端到端响应时间，HDMI 屏实拍及 ≥6 英寸尺寸，按键实物 smoke 和 HDMI 重连，50 ohm/BNC，单路 5 V 功耗及模拟前端余量。报告结论固定为 `G_TOPIC_PARTIAL_PASS`。
