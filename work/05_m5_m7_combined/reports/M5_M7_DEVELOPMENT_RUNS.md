# M5-M7 Development Run History

本文件保留 FINAL 前的失败/修正轨迹；这些 RUN 不可作为最终 PASS 证据。

## Python model

- `m5m7_model_20260728_155640_utc` FAIL：动态 NCO checker 使用理想频率而非量化 phase increment。
- `m5m7_model_20260728_155713_utc` FAIL：低通前实数 DDC 的和频镜像被误当作目标峰。
- `m5m7_model_20260728_155747_utc` FAIL：仅三点频率造成帧起点相位偏差；增加同帧复相关精修。
- `m5m7_model_20260728_155843_utc`、`155920_utc` FAIL：固定 DDC checker 的非整数周期泄漏；
  改用可被 32-bit NCO 精确表示的 6.25 MHz 逐码向量。
- `m5m7_model_20260728_155954_utc` development PASS：28 float + 46 fixed。

早期 model runner 只更新 latest status，未为上述 FAIL 生成独立 JSON；本缺口如实记录，FINAL runner
已修正为每个 RUN_ID 永久写 `evidence/*_MODEL_RESULTS.json`，不回填或伪造旧原始文件。

## RTL/XSim

- `m5m7_rtl_20260728_160952_utc` FAIL：Vivado 2019.1 拒绝组合/时序共享 loop integer。
- `20260728_161054` 附近一次 RUN 被人工终止：testbench 单周期等待点卡住，无 PASS sentinel；
  随后加入全局 timeout/阶段标记。
- 后续 core/fft/io/ddc/bypass development suites 分别 PASS；流水化 FIR 后 core/DDC 重新 PASS。

## FFT IP

- `m5m7_fft_ip_20260728_162035_utc` FAIL：IP synth 成功，但证据脚本未找到临时 Verilog stub。
- `m5m7_fft_ip_20260728_162525_utc` FAIL：IP synth 成功，但 DCP 总线用 base-name 查询失败。
- `m5m7_fft_ip_20260728_162946_utc` PASS：按 bit 统计端口宽度 8/48/48/8。

## OOC

- `m5m7_ooc_20260728_163347_utc` FAIL：NCO 实际时序/DRC PASS，证据正则未接受字段下划线。
- `m5m7_ooc_20260728_163645_utc` 有效 FAIL：R4 FIR 串行 DSP 累加 WNS `-32.970 ns`。
- 修正：31 taps 补零为 32，改为 5 层逐层寄存平衡树；development 12/12 PASS，FIR WNS
  `13.151 ns`。失败证据 JSON 均保留在 `evidence/`。

