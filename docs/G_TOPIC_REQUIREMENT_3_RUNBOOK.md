# G题第三问冻结执行手册

本手册对应 `feat/g-requirement-3` 的冻结产品工具。任何真实执行必须以 `R3_PRODUCT_SOURCE_COMMIT` 为当前 clean HEAD，并先收到完全一致的 `R3-H0` 确认短语。配置样例必须复制到仓库外填写，避免破坏冻结工作树。

## 安全执行顺序

1. 不打开资源的 dry-run：`run_g_requirement_3.py --dry-run --output <repo外目录>`。
2. 可选的只读 VISA 枚举：`--discover-read-only` 只列举资源，不打开、不查询、不写入。
3. 收到 R3-H0 确认后，第一阶段选择 `R3_001`，且不得带 `--skip-adc-precheck`。工具会先对预测最危险的 `R3_005` 做 10%/50% raw 预检，每级完成都关断并回读 OFF；随后把 `R3_001` 作为 100% 正式案例。完成并确认 OFF 后停在 R3-H1。
4. R3-H1 通过后，以新证据子目录执行 `R3_007,R3_009`，带 `--skip-adc-precheck`；完成后停在 R3-H2。
5. R3-H2 通过后执行 `R3_004`，完成后停在 R3-H3。
6. R3-H3 通过后自动执行其余 8 例。不得重复已通过案例。
7. 每个手工门用 `--record-manual-gate R3-H1|R3-H2|R3-H3 --manual-verdict PASS|FAIL` 写入证据根目录；该操作不访问仪器。
8. 12 例、H0～H3、10%/50%预检和至少三张代表照片齐全后，使用 `--finalize-real` 与显式 `--input` 阶段目录生成最终 CSV/JSON/JSONL/manifest。缺例、重复例、产品提交不一致、照片不足或人工门不全都会阻断。

## 关断语义

每次配置前、每次捕获后、异常、SCPI错误、UART错误、raw安全失败、数值失败、Ctrl+C 和关闭资源时均执行 `:OUTP1 OFF` 并回读 `:OUTP1?`。无法确认 OFF 是最高优先级失败，禁止继续下一阶段。

## 固定分阶段案例

- H1 前：`R3_001`（含一次全局 10%/50% ADC 分级预检）。
- H2 前：`R3_007,R3_009`。
- H3 前：`R3_004`。
- H3 后：`R3_002,R3_003,R3_005,R3_006,R3_008,R3_010,R3_011,R3_012`。

正式数值首测失败时最多再测两次，首测失败而复测通过记为 `PASS_AFTER_RETEST`；通信、DMA、timeout、fatal、drop、overflow、ADC安全或关断失败不作为普通数值复测，立即停止并保留部分证据。
