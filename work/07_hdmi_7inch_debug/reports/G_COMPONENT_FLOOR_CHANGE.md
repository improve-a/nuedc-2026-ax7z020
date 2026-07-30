# G 题 5 mVpk 频谱分量下限变更

## 规则

- 阈值域：正式标定后的分量峰值 `peak_mv`，单位 mVpk；
- `< 5.000 mVpk`：一律视为杂波；
- `>= 5.000 mVpk`：允许作为有效频谱分量；
- 低于阈值的候选 H1 必须淘汰并重新选择基波，不能只在显示层隐藏；
- 低于阈值的其他分量不进入分量列表、合成波形、Upp 和模型 RMS；
- 全部分量均低于阈值时返回 `G_MEASURE_NO_SIGNAL`，界面状态为 `NO SIGNAL <5MV`，不报告错误基波。

## 未修改范围

- HDMI BIT/HDF、RTL、BD、XDC；
- ADC、DMA、FFT、FIR 链路；
- 正式标定表、版本 `DGSET-700AE106` 和 CRC `AB6EB214`；
- 既有第一至第三问验收证据。

## 本地验证

- 精确边界单测：`4.999999999` 拒绝，`5.000000000` 接受；
- 低频小杂波不会抢占 50 kHz 有效基波；
- 小于阈值的弱谐波不会出现在输出分量中；
- 单一低于阈值的输入返回 `G_MEASURE_NO_SIGNAL`；
- 原有 6 组 PS C 算法一致性回归通过，最大频率误差 0.158946 Hz，最大幅值误差 0.302256 codepk。

硬件加载仅允许使用原 HDMI BIT 配合本次新构建 ELF，通过 JTAG 易失性下载；不写 QSPI/Flash。

## 构建身份

- 产品源码提交：`d0c05fc39934c79744545273310dd2baa45873de`；
- HDMI BIT SHA-256（保持不变）：`c66a08477a30a93ab47328940e64b1be683a562badc6187d93276eae0ff9d87a`；
- HDF SHA-256（保持不变）：`dc1f38e5f4246d712812aba91594169ae5a59f8d6e85ab82fea764bc73c1b688`；
- 新 ELF SHA-256：`448e81467fe2106a9506bf08f32b7fe768a9f37331853cab9bcf9db24d88ddca`；
- 新 ELF 内嵌源码提交与 run ID 已核验：`d0c05fc39934c79744545273310dd2baa45873de` / `g_floor5mv_20260730`。

## 板上易失性启动

- 2026-07-30 19:12（Asia/Shanghai）通过 JTAG 易失性装载原 HDMI BIT 与新 ELF；
- UART 源码身份、正式标定、HDMI 初始化、DMA 和 `G_READY` 门禁全部通过；
- 启动背景采样输出 `G_NO_SIGNAL threshold_mvpk=5.000 elapsed_ms=609.764`，没有生成错误基波；
- UART 命令发送、仪器访问及 QSPI/Flash 写入均为 0。
