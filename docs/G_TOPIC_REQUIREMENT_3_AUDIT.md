# G题第三问 R3-B 固定能力与安全审计

结论：`R3-B AUDIT PASS`。固定 BIT/HDF/ELF 不需要修改；真实输出仍受 `R3-H0` 与 10%/50% raw 分级预检约束。

## 固定产品身份

- 基线提交：`345a3f00554993ffea9974d0aa8a992d68c16dce`。
- BIT：`68338115ea1c3c8c6a6ab94a481821d61d7a3c4332b3f88d333bf5bdcd8f11b9`。
- HDF：`a49cfe847e0990cb88a8f9c5c3f67fe638cee7865ebf58c2fb07ea2669ff8ee2`。
- ELF：`42667ba91da76ecb1f4ff0f89ad249af5c0bfc0d886d377bee85a4f9e005e3a2`。
- 标定：`DGSET-700AE106` / `AB6EB214`。

## 诊断能力

固定 ELF 的 `G_RESULT`/`G_COMPONENT` 直接提供官方判定所需的数值、帧身份、标定身份与算法时间。`G_COMMAND_PASS command=MEASURE` 在 `redraw()` 返回后才输出，因此作为显示完成等价事件；完整响应时间由主机取 `max(G_RESULT完成, G_COMMAND_PASS接收)-MEASURE最后字节发出`。

RAW 与 filtered 没有 UART 输出，但成功捕获后分别位于 DDR `0x10000000`（164160 个 s32）和 `0x10100000`（8192 个 s32）。本机 XSCT 2019.1 的 `mrd -bin -file` 是只读内存操作，可在不改 ELF 的情况下保存帧并计算 ADC min/max。成功路径在输出 `G_COMMAND_PASS` 前已经拒绝 DMA、fatal、drop、FIFO overflow、M4 overflow/drop 和样本数不一致。

高频 raw 幅度仅标定到 500 kHz，没有 1–5 MHz 可追溯增益；filtered 路径也没有冻结的频率增益与噪声底合同。因此 `suppression_db=UNAVAILABLE`，不从 `G_RESULT` 反推，不影响题面数值验收。

逐项机器可读结论见 `work/06_g_topic_completion/config/G_REQUIREMENT_3_DIAGNOSTIC_AUDIT.json`。

## DG4162 任意波形能力

RIGOL 官方 DG4000 User Guide 给出 DG4162 500 MSa/s、14 bit、2～16384 点和 50 Ω 下低于 20 MHz 时 1 mVpp～10 Vpp。官方 Programming Guide 明确定义 `:TRACE:DATA:DAC`、`DATA:POINTS?`、插值设置/查询和 ARB 频率设置/查询。

`FUNCtion:ARB:STEP` 会在 16384 点时固定使用 500 MSa/s，重复频率为 30.517578125 kHz，不能闭合本矩阵全部频率。因此正式工具使用 normal ARB：上传完整 16384 点闭合表，设置表重复频率，并以 `N × FREQ?` 得到/核验等效表采样率。回读点数、重复频率、插值、幅度、offset、负载和 OUTPUT 状态；任一不一致即关断并阻断。

机器可读能力合同见 `work/06_g_topic_completion/config/G_REQUIREMENT_3_AWG_CAPABILITY.json`。官方资料链接和 Programming Guide CHM 的 SHA-256 已写入合同。

## ADC 硬安全合同

AN9238/AD9238 为 12-bit offset binary，固定 RTL 实现 `centered = unsigned_code - 2048`，原始有符号码域为 `[-2048, 2047]`。安全域每侧保留 256 code，冻结为 `[-1792, 1791]`。用正式标定 `offset=11.2525146482 code`、`1.1912841691073512 mV/code` 换算，输入端硬安全边界为负向 `-2148.186 mV`、正向 `+2120.185 mV`。

预测门再采用 2 倍未标定高频增益保护与每侧 16 code 附加保护。历史 1/2 问正式最大输入仅 250 mVpp，27/27 通过且 DMA/fatal/timeout 为零；历史 UART 未记录 raw min/max，不能把它表述为历史削顶测量。第三问最危险案例仍必须按 10% → raw 只读抓取 → OFF、50% → raw 只读抓取 → OFF、100% 正式测试执行；任何 raw 超出安全域或错误计数非零立即停止。

机器可读安全合同见 `work/06_g_topic_completion/config/G_REQUIREMENT_3_ADC_SAFETY.json`。

## 资料定位

- `docs/MODULE_FACTS.md`，AN9238 用户手册 PDF 第 6～10 页、AD9238 datasheet PDF 第 6、16、19 页。
- `work/03_m3_an9238_acquisition/rtl/sample_format.sv:11`。
- `work/06_g_topic_completion/sw/src/main.c:93-180,200,237-238`。
- RIGOL DG4000 User Guide：<https://www.rigol.com/dam/global/downloads/brochures/en/user-manual/waveform-generators/DG4000_UserGuide_EN.pdf>，PDF 第 18、19、69、71、78、222、224、225 页。
- RIGOL DG4000 Programming Guide 官方下载：<https://beyondmeasure.rigoltech.com/acton/attachment/1579/f-00b8/0/-/-/-/-/file.zip>。
