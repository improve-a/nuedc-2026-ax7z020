# G 题整机测试计划

## 数字门禁

1. R20 系数、量化响应、1 MHz/5 MHz 衰减。
2. AXIS 适配器：随机 backpressure、TLAST、双分支单次消费。
3. M3 扩展计数：旧 8192 和新 164160 的 AXI 寄存、CDC、capture/packetizer 边界。
4. Python 23 例与正式 PS C 6 例一致性。
5. 完整 synthesis、implementation、WNS/WHS、DRC、CDC、bit/HDF、BSP/ELF。

## 上板数字与恢复

- 内部 counter 先验证 164160 原始 DMA、8192 滤波 DMA、8192 FFT DMA 的精确 BTT。
- 外部 ADC 小规模 smoke，核验 cache invalidate、三 DMA 所有权、ID 三元组和无 drop/overflow。
- start/stop/reset/timeout；故意一次短 BTT 或 abort 后执行 DMA recovery，并证明下一帧成功。
- 连续 30 次测量，记录 min/mean/P95/max；计时覆盖采集至新结果完成。

## 赛题矩阵

完整用例见 `work/06_g_topic_completion/config/G_ACCEPTANCE_MATRIX.csv`：要求 1 为 12 例，要求 2 为 15 例，要求 3 为 12 例，500 Hz 步进为 9 例。每例保存仪器设置、负载、实际参考、UART 原文、页面照片/人工确认、误差和哈希。

第1、2问 runner 已实现：H1 使用内置正弦；多分量使用 DG4162 易失性任意波形，逐例保存各分量频率、峰值幅度和相位。DS1102E 给出输入节点实际 Vpp/真有效值；UART 返回同帧 `G_RESULT/G_COMPONENT`。工具输出逐例 CSV、分量 CSV、完整 JSON、SCPI JSONL 和 UART 原文。标定未完成或 CRC 不一致时 runner 拒绝启动。

硬门限：Upp、Urms、每个有效分量峰值绝对误差均 ≤5 mV；f1 误差 ≤1 kHz；响应最大值 <2 s。任一有效例失败则对应 requirement 不 PASS。

## HDMI/按键/物理

- 1280×720 TIME/SPECTRUM 页面，双缓冲无明显撕裂；拔插 HDMI 可恢复。
- KEY1(M15)：短按页面、长按重测；KEY2(M14)：短按 1/3 周期、长按诊断；逐项观察消抖和单次触发。
- 屏幕有效尺寸 ≥6 英寸；同一 5 V 总电源；BNC/SMA 固定；确认 50 Ω；记录各支路电流、温升和余量。

历史 M0–M4 全量、M4 128/128、116 次 stress 不重跑；只扩大本轮实际触碰的 M3 计数/CDC、DMA/DDR、时钟复位、XDC 和完整系统门禁。
