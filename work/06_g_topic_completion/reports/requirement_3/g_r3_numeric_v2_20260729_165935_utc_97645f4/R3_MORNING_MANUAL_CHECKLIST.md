# R3 人工显示门待办清单（V2）

当前自动数值状态为 `G_REQUIREMENT_3_NUMERIC_PASS`，显示状态为
`G_REQUIREMENT_3_DISPLAY_PENDING`。本轮 12/12 数值案例全部绑定
`R3_PRODUCT_SOURCE_COMMIT_V2=97645f450c2dc48671fd584eaa3dfc8d6f5f2ade`，均为首测 PASS，数值复测 0 次。

以下观察尚未执行，均保持 `DEFERRED`，不得据此宣称第三问或 G 题最终 PASS：

1. R3-H1：观察低幅 1 MHz 强干扰下的时间波形、有效低频谱线、F1/Upp/Urms/分量稳定性和页面稳定性。
2. R3-H2：观察 2.0 MHz 或 2.5 MHz 代表案例是否出现 500 kHz 伪谱、DC 抬升、时间波形失真或页面异常跳动。
3. R3-H3：观察含 500 kHz 有效分量的代表案例中，有效 500 kHz 谱线、显示数值和页面稳定性。

本轮每个已上电采集段均在采集后回读 `OUTPUT OFF`；最终回读为
`OFF`（`2026-07-29T17:01:21.560792+00:00`）。人工门执行前必须重新遵守安全门和 OUTPUT OFF 流程。
