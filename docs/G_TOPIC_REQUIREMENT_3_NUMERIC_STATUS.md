# G题第三问无人值守数值验收状态

本轮绑定 `R3_PRODUCT_SOURCE_COMMIT=e3b0055e41592deb1c6290ca3efc359ad835a3a9`。
R3_001 复用既有正式数值结果，未重新打开输出；R3_002～R3_009 均首次测量通过，
没有数值复测。R3_010 在 baseline 波形配置回读阶段报告实际采样率
`455111147.52 Hz`，与冻结合同 `455111111.1111111 Hz` 不一致，触发仪器硬故障停止。
失败段没有进入 OUTPUT ON，最终于 `2026-07-29T16:05:48.579780Z` 回读 `OFF`。

因此当前状态严格为：

```text
G_REQUIREMENT_3_AUTOMATION_ABORTED
G_REQUIREMENT_3_DISPLAY_PENDING
R3_H1_DEFERRED_UNTIL_MORNING
R3_H2_DEFERRED_UNTIL_MORNING
R3_H3_DEFERRED_UNTIL_MORNING
```

不得输出 `G_REQUIREMENT_3_PASS`。有效覆盖为 9/12，官方数值 PASS 为 9/12，
PASS_AFTER_RETEST 为 0，普通数值 FAIL 为 0；R3_010 无效，R3_011/R3_012 未运行。
原始证据和文件哈希位于
`work/06_g_topic_completion/evidence/requirement_3/g_r3_numeric_20260729_160438_utc_e3b0055/`。
明早人工清单位于对应 reports 目录的 `R3_MORNING_MANUAL_CHECKLIST.md`。
