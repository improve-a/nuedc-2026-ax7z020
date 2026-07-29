# G 题第1、2问自动标定与数值验收工具

## 当前状态

`G_ACCEPTANCE_AUTOMATION_READY`

此状态只说明仪器控制、标定、27 例矩阵、固定门限和证据链已经通过确定性 dry-run。没有执行真实标定或题目用例，不声明 `G_REQUIREMENT_1_PASS` 或 `G_REQUIREMENT_2_PASS`。

## 已实现的闭环

- DG4162：CH1 50 Ω负载语义；H1 内置正弦；H1 加 1/2 个谐波走易失性任意波形；记录每分量频率、峰值幅度和相位；正常或异常退出均查询确认 `OUTPUT OFF`。DG4000 内置谐波模式最高 16 次，而矩阵含 H17，因此没有使用内置谐波模式冒充 H17。
- DS1102E：CHAN1 自动读取实际 Vpp、真有效值和频率；稳定等待后取 5 次平均；通信失败、非数、非正值和 `9.9E+37` 类超量程值均失败。
- UART：新增 `CAL ZERO`，在信号源输出关闭时采集 8192 个滤波后样本均值；`G_RESULT` 向后兼容地附加 `dc_code`；正式测量等待 `G_RESULT`、全部 `G_COMPONENT` 和命令完成标志。
- 标定：5 次零点；10/20/50/100/200/300/400/500 kHz，每频点 5 个幅度；生成 offset、mV/code、分段线性频响校正、版本和 CRC32。缺点或 CRC 不符时禁止验收。
- 第1问 12 例、第2问 15 例：逐例配置源、读取示波器、发起 UART 测量，计算 Upp、Urms、f1、各峰值幅度和端到端响应时间；保存逐例 CSV、分量 CSV、JSON、SCPI JSONL 和 UART 原文。
- 门限固定为 Upp/Urms/分量峰值绝对误差 ≤5 mV、f1 绝对误差 ≤1 kHz、响应时间严格 <2 s，没有自适应放宽路径。

## 安全门禁

`--discover` 只调用 VISA/串口资源枚举，不打开设备，不发送 SCPI。`--dry-run` 和 `--dry-run-self-test` 使用确定性虚拟响应，不导入真实配置。真实模式必须同时提供：

1. `--run-real`；
2. 完整配置、50 Ω语义、与当前 clean HEAD 一致的 source commit、可追溯 bit/ELF；
3. 配置内 `human_wiring_confirmed=true`；
4. 命令行逐字确认 `接线已完成，可以开始标定和第1、2问自动数值验收`。

缺少任意一项时不会打开仪器资源。

## Dry-run 验证范围

- 完整遍历 5 次零点、40 个标定点和 27 个题目用例；
- 复算校准 CRC，并验证未完成表会阻断验收；
- 注入 10 mV 分量错误，确认失败逐例 CSV/JSON 和原始日志仍保留；
- 在信号源输出已打开时注入异常，确认后续存在 `OUTPUT OFF` 且最终状态为 OFF；
- 注入 DS1102E 查询异常、非数、零值和超量程，确认全部拒绝；
- 校验 CSV/JSON 必填字段与 12/15 用例计数。

下一步仍是人工完成接线和安全确认。在收到约定回复前，不运行 `--run-real`。

本轮最终 dry-run 和只读发现证据位于 `work/06_g_topic_completion/evidence/acceptance_automation/g_acceptance_automation_20260729_final_v3/`。
