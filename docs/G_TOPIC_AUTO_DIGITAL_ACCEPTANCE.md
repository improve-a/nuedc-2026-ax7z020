# G 题自动数字验收

运行时间：2026-07-29

## 判定

- `G_AUTO_DIGITAL_PASS`
- `G_MEASUREMENT_CHAIN_PASS`
- `G_ACCEPTANCE_AUTOMATION_NOT_READY`

第三项为 `NOT_READY` 不影响本轮数字链 PASS；它表示正式标定和第1、2问物理自动数值验收脚本仍有缺口，不能在人工接线后直接启动。

> 历史状态说明：本文件记录 `g_auto_digital_20260729_053955_utc` 当时的结论。后续工具实现和 dry-run 证据已将自动化状态推进为 `G_ACCEPTANCE_AUTOMATION_READY`；见 `G_TOPIC_ACCEPTANCE_AUTOMATION.md`。本文件中的 `NOT_READY` 不得改写成当时已 READY。

## 身份和构建

- G_TOPIC_SOURCE_COMMIT：`916b025922ccd3daae03bc8748e4d69bf2a58d3b`
- 进入本轮时的 G_TOPIC_EVIDENCE_COMMIT：`a2c1f281427639621d2e7ae36ab9ce3b9b3738d4`
- 源码树：`46a6eb7176184a35d871752347534a379728dff4`
- 严格构建工作树：`D:/FPGA/AX7Z020_g_auto_digital_916b025`，构建前 clean
- Vivado RUN_ID：`g_auto_digital_916b025_20260729`
- 软件 RUN_ID：`g_sw_20260729_133713`
- WNS：`+1.045 ns`
- WHS：`+0.051 ns`
- DRC error：`0`
- bit SHA-256：`e2de11f34838fbd8f9508e372abdea09e78f8a8cf85a1fa7f0b30f049b92d105`
- HDF SHA-256：`17833618ff15d9ba30b3cbb12008647930f0d3e4be64ad14087800d0b8ea61db`
- ELF SHA-256：`618721d6b9096455a21c98192256a5d0d1c33acf8225c0351d5c8191aeb5b491`

## 自动回归

| 门禁 | 结果 |
|---|---|
| 选择性 RTL | 7/7 PASS |
| Python 模型 | 23/23 PASS；最大频差 0.421524 Hz，Upp 误差 0.301250 mV，分量幅值误差 0.113827 mV |
| PS C 一致性 | 6/6 PASS；最大频差 0.158946 Hz，幅值差 0.302256 code |
| 完整 Vivado | PASS |
| PS ELF | PASS；运行映像 169868 B |

## JTAG/UART 数字测量

RUN_ID：`g_auto_digital_20260729_053955_utc`

- 只执行易失性 FPGA/ELF 下载；未写 QSPI/Flash。
- 未导入 PyVISA、未打开 DG4162、未发送任何信号源 SCPI 命令。
- 固件启动、1280x720 HDMI 数字初始化、TIME/SPECTRUM、PERIOD 1/3 命令全部通过。
- 30 次 `MEASURE` 全部输出 `G_RESULT`；三路 DMA 每次完成，无 `G_CAPTURE_FAIL`。
- success=30/30，DMA error=0，timeout=0，fatal=0，command fail=0。
- 响应时间：min 60.167 ms，mean 60.444767 ms，P95（nearest-rank）60.674 ms，max 60.702 ms。
- 当前输入未标定，UART 中的频率/幅值不作为第1、2问模拟精度证据。

## 标定和第1、2问脚本审计

只读发现成功：

- DS1102E：`USB0::0x1AB1::0x0588::DS1ET180501223::INSTR`
- DG4162：`USB0::0x1AB1::0x0641::DG4E204903179::INSTR`
- UART：`ASRL4::INSTR`；30 次数字验收已证明通信正常

已具备：

- VISA 发现；UART 测量；异常/正常退出的 `:OUTP1 OFF`；标定 CSV、响应时间 JSON 和运行 manifest。
- 第1、2问用例矩阵分别为 12、15 例，当前均保持 `NOT_RUN`。

阻止 `G_ACCEPTANCE_AUTOMATION_READY` 的缺口：

1. 标定流程没有自动读取 DS1102E 参考 Upp，`reference_upp_mv` 仍故意留空。
2. 没有执行第1、2问矩阵的 runner；当前矩阵标记为 `MANUAL_ARBITRARY`。
3. 没有实现 DG4162 复合谐波/任意波配置及其实际输出回读。
4. 5 mV 和 1 kHz 门限未固化到物理验收脚本；只有响应时间 2 s 门限已固化。
5. 没有生成第1、2问逐例误差 CSV/JSON 和最终判定。

因此本轮不执行标定，不运行第1问12例或第2问15例，不声明任何 HDMI实屏、按键实物、BNC/50 ohm、单路5 V或模拟精度 PASS。

证据目录：`work/06_g_topic_completion/evidence/auto_digital/g_auto_digital_20260729_053955_utc/`。
