# M4-M3 Handoff Contract V1

## 结论

M3 产品/证据双提交关系和 evidence-only 差异已通过审计。M4 平台事实由 `work/04_m4_dc_fir/tools/extract_m3_handoff.py` 从最终文档与 RTL/Tcl 双证据提取，机器可读结果为：

- `work/04_m4_dc_fir/config/m4_platform_profile_v1.json`
- `work/04_m4_dc_fir/config/m4_m3_handoff_manifest.json`

## 冻结摘要

| 项目 | 值 |
|---|---|
| canonical container | signed 16-bit integer ADC code |
| ADC effective width | 12 bit, raw bits 11:0 |
| zero | raw `0x800` -> canonical `0` |
| channel | AN9238 AD1 only, no interleave |
| ADC/proc clock | 50 MHz / 50 MHz, treated asynchronous |
| effective Fs | 50 MS/s while bounded capture is active |
| data CDC | 8192-depth, 16-bit, FWFT `xpm_fifo_async` |
| sample index | 64-bit global ADC-clock counter |
| source id | 2-bit EXTERNAL/COUNTER12/FIXED12/PRBS31 |
| M3 config version | 32 bit, increments on acknowledged capture commit |
| readiness | explicit FIFO read enable; physical ADC is not pausable |
| digital injection | available through M3 internal counter/fixed/PRBS producers |

## 集成桥接约束

当前 M3 top 内部可找到 data、valid/ready、sample counter、source mode 与 config version，但这些字段尚未捆成一个外部 canonical port。该结构差异不是未知语义：每个来源、位宽、复位和更新规则均已解析。

M4-F 必须通过 integration whitelist 中的 `m3_top.sv` 和新增 `work/04_m4_dc_fir/**` 实现逐样本绑定。建议在 ADC FIFO 写入时同时绑定 `sample_index` 与 `source_id`，在处理域锁存稳定的 active M3 config version；若采用加宽 FIFO，必须复用现有 write/read fire、复位和 FWFT 语义，并增加对齐仿真。不得修改 `adc_input_capture.sv`、`adc_async_fifo.sv`、`sample_format.sv` 或 M3 最终 evidence。

## 控制与安全

- Start 只在已提交有效配置、ADC DMA source 和全路径 idle 时接受。
- Stop/abort 不伪造 TLAST；soft reset 清空数据路径并保持 AXI shadow 配置。
- DAC force-mid 不属于 M4 数值流，但任何 M4 板测和异常退出必须保留该安全动作。
- M4 主路径不得依赖 DMA；debug 只复制并允许有标记地丢弃。

当 profile validator、文件范围 validator 和双提交审计全部通过时，本契约允许产生 `M4_M3_HANDOFF_PASS`；该标记不等价于 `M4 RTL IMPLEMENTATION READY`。
