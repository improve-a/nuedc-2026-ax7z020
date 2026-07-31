# R3 Morning Manual Checklist

当前状态为 `G_REQUIREMENT_3_AUTOMATION_ABORTED` 和
`G_REQUIREMENT_3_DISPLAY_PENDING`。不得在完成以下人工门之前创建
`R3_FINAL_EVIDENCE_COMMIT` 或宣称第三问最终 PASS。

1. R3-H1：重新呈现 R3_001，完成测量并确认 DG4162 OUTPUT OFF 后，检查低幅 1 MHz
   干扰下的时间波形、有效低频谱线、F1/Upp/Urms/分量稳定性和页面稳定性。
2. R3-H2：重新运行一个 2.0 MHz 或 2.5 MHz 代表案例，完成测量并确认 OUTPUT OFF 后，
   检查 500 kHz 伪谱或 DC 抬升、时间波形失真和页面异常跳动。
3. R3-H3：重新运行含 500 kHz 有效分量的代表案例，完成测量并确认 OUTPUT OFF 后，
   检查有效 500 kHz 谱线、显示数值和页面稳定性。

此外，R3_010 因 DG4162 波形采样率回读与冻结合同不一致而触发硬停止；在继续 R3_010～R3_012
前必须单独审计该回读分辨率问题。今晚的 R3_010 运行已标记为无效，不得沿用。
