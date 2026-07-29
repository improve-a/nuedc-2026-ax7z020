# G 题当前最终状态

当前判定：`G_TOPIC_PARTIAL_PASS`

已完成：G0 基线核验与独立工作区；R20/8192 数字方案；321-tap 量化滤波器；Python 算法模型；正式 PS C 同帧估计器及宿主机一致性；三 DMA/FFT/HDMI/双按键完整工程源码；标定与验收脚本/矩阵；报告草稿；一次冻结前完整实现与软件预构建。

尚未关闭：与冻结源码提交绑定的最终 implementation/bit/HDF/ELF 和证据归档；新 bitstream 硬件加载；有效 ADC/频响标定；要求 1、2、3 实物矩阵；30 次响应时间；≥6 英寸 HDMI、按键、重连；50 Ω/BNC；单路 5 V 功耗；真实 setup/hold 与模拟余量。

持续限制：

- `M3_LAB_PENDING`
- `ABSOLUTE_ANALOG_PERFORMANCE_UNVERIFIED`
- `PHYSICAL_IO_MARGIN_UNVERIFIED`
- `ANALOG_FRONTEND_BLOCKER`
- `G_CALIBRATION_PENDING`
- `G_DISPLAY_PHYSICAL_PENDING`
- `G_POWER_BUDGET_PENDING`

禁止在这些限制关闭前发布 `G_TOPIC_FINAL_PASS`。
