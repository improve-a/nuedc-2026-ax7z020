# G题第三问强干扰最终验收状态

当前判定：

```text
G_REQUIREMENT_3_PASS
G_REQUIREMENTS_1_2_3_PASS
```

本结论不等同于 `G_TOPIC_FINAL_PASS`；单路 5 V、BNC/50 Ω整机确认、显示尺寸、整机形式和设计报告等总门禁不在本次第三问验收范围内。

## 冻结身份

- R3 基线证据提交：`345a3f00554993ffea9974d0aa8a992d68c16dce`
- R3 产品源码提交 V2：`97645f450c2dc48671fd584eaa3dfc8d6f5f2ade`
- R3 产品源码 tree：`31c3b297dcccd760a776b32c28a92149d5d1ccac`
- R3 数值证据提交 V2：`4388f26f5cee947f5a808bb3fe023ad49ca4d63b`
- 固定 bit SHA-256：`68338115ea1c3c8c6a6ab94a481821d61d7a3c4332b3f88d333bf5bdcd8f11b9`
- 固定 HDF SHA-256：`a49cfe847e0990cb88a8f9c5c3f67fe638cee7865ebf58c2fb07ea2669ff8ee2`
- 固定 ELF SHA-256：`42667ba91da76ecb1f4ff0f89ad249af5c0bfc0d886d377bee85a4f9e005e3a2`
- 标定版本 / CRC：`DGSET-700AE106` / `AB6EB214`
- BIT/HDF/ELF 均未重建；未写 QSPI/Flash。

## 数值验收

- 正式矩阵 `R3_001`～`R3_012`：12/12 PASS。
- 首测 PASS：12；PASS_AFTER_RETEST：0；FAIL：0；数值复测：0。
- 强干扰频率实测覆盖：1 MHz～5 MHz，范围依据为冻结的 12 例正式矩阵。
- 最大 Upp 绝对误差：2.402000882 mV（R3_010）。
- 最大 Urms 绝对误差：0.837783248 mV（R3_010）。
- 最大 f1 绝对误差：0.556 Hz（R3_006/R3_010）。
- 最大分量峰值绝对误差：1.160645265 mV（R3_010）。
- 最大开启/关闭差值：Upp 0.353 mV、Urms 0.136 mV、f1 0.397 Hz、分量峰值 0.168 mV。
- 最坏响应时间：250 ms。
- ADC 实测码范围：-203～220；最小负/正安全余量分别为 1589/1571 codes；26 次 ADC 安全捕获全部通过。
- DMA error、timeout、fatal、drop、overflow 均为 0；未触发 ADC 削顶/饱和安全门。
- suppression dB 仅为附加表征，因缺少可追溯的 1～5 MHz 原始幅度标定和冻结的滤波增益/噪底合同，状态保持 `R3_SUPPRESSION_CHARACTERIZATION_UNAVAILABLE`，不影响官方门限判定。

## 人工显示门

- R3-H1：PASS。低幅 1 MHz 干扰下，时间页稳定清晰，无可见高频毛刺；频谱仅显示有效低频分量。
- R3-H2：PASS。2 MHz 混叠危险案例未见 500 kHz 伪峰或 DC 抬升，时间页无可见 2 MHz 纹波。
- R3-H3：PASS。100/200/500 kHz 分量清晰，500 kHz 有效边界正确显示，无 1 MHz 残留；用户明确确认页面稳定。
- 三个人工阶段采集后均立即执行 DG4162 `OUTPUT OFF` 并回读 `OFF`；H3 最终回读时间为 `2026-07-30T03:26:11.986959+00:00`。

## 证据

- 数值证据：`work/06_g_topic_completion/evidence/requirement_3/g_r3_numeric_v2_20260729_165935_utc_97645f4/`
- 最终人工与汇总证据：`work/06_g_topic_completion/evidence/requirement_3/g_r3_final_20260730_033009_utc_97645f4/`
- 最终 manifest 共绑定 52 个文件；全部 SHA-256、文件大小、JSON 和 JSONL 已复核通过。
