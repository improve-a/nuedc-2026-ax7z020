# M4 Development Run Disposition

- 本目录中 M4-H 产品提交之前的 A0～G 日志和 sentinel 仅用于开发定位与阶段门禁。
- `m4_contracts_20260728_061600_utc` 被暂停中断，明确无效。
- `m4_board_20260728_091746_utc` 失败，不能计为 PASS；该运行定位并修复了 debug packetizer 同周期 consume/refill 问题。
- 产品提交之前的 integration、board 与其他 PASS 不得替代 M4-H 全新 FINAL RUN。
- M4-H 最终结论只绑定统一脚本生成一次的 `M4_FINAL_RUN_ID`、产品提交和随后创建的 evidence commit。
