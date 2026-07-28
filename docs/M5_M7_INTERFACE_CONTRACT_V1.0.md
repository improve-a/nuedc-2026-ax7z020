# M5-M7 接口与结果契约 V1.0

## M4_TO_M5

入口字段为 `data[17:0] signed, valid, ready, sample_index[63:0], source_id[1:0],
m3_config_version[31:0], m4_config_version[31:0], capture_id[63:0]`。adapter 按 active
`frame_length` 产生 `last` 和单调 `frame_id`，并附加 `profile_id/config_version/error_flags`。
`capture_id` 来自 M3 packet sequence/DDR ownership；PS 用 `(capture_id, frame_id)` 找同一原始帧。

该入口为有界、已缓冲、可背压流；adapter 不丢弃 accepted sample。上游 overflow/drop 作为事件输入，
drop counter 饱和到 `0xFFFFFFFF`，sticky error 跟随输出；禁止静默丢失/覆盖。

## 配置原子性

控制面写 160-bit shadow record；`m5m7_config_bank` 仅在 idle 或 accepted frame boundary
复制到 active，并递增 32-bit config version。忙时 apply 明确 reject。一帧内 phase increment/offset、
window、decimator、FFT profile、search band、DC mask、amplitude scale、record version 和 DAC source 不变。

## Result record V1.0（little-endian，128 bytes）

| byte | size | field | 格式/无效值 |
|---:|---:|---|---|
| 0 | 4 | magic | `0x4D353752` (`M57R`) |
| 4 | 2 | version | `0x0100` |
| 6 | 2 | record_bytes | 128 |
| 8 | 8 | frame_id | unsigned；始终存在 |
| 16 | 2 | profile_id | unsigned；始终存在 |
| 20 | 4 | config_version | unsigned；始终存在 |
| 24 | 4 | status_flags | bit mask |
| 28 | 4 | error_flags | bit mask |
| 32 | 8 | Fs_effective | Hz unsigned |
| 40 | 8 | fundamental_frequency | mHz；invalid=`UINT64_MAX` |
| 48 | 4 | fundamental_amplitude | signed Q1.31；invalid=`INT32_MIN` |
| 52 | 4 | fundamental_phase | signed radians Q3.29；invalid=`INT32_MIN` |
| 56 | 4 | rms | signed Q1.31；invalid=`INT32_MIN` |
| 60 | 4 | dc | signed Q1.31；invalid=`INT32_MIN` |
| 64 | 20 | A1..A5 | 5 × signed Q1.31；invalid=`INT32_MIN` |
| 84 | 4 | thd | ppm；invalid=`UINT32_MAX` |
| 88 | 4 | decision | enum + confidence bits；invalid=`UINT32_MAX` |
| 92 | 8 | sample_counter | last accepted source sample index |
| 100 | 8 | buffer_or_capture_id | M3 packet/DDR identity |
| 108 | 4 | valid_sample_count | unsigned |
| 112 | 4 | drop_count snapshot | saturating unsigned |
| 116 | 1 | FFT block exponent | unsigned |
| 117 | 2 | FFT scaling schedule | unsigned |
| 119 | 1 | window mode | 0 rect, 1 Hann |
| 120 | 1 | decimation profile | 0 R1, 1 FIR31_R4 |
| 121 | 7 | reserved | zero |

所有 Q 值先饱和；不存在回卷。记录握手期间 `valid && !ready` 时 1024-bit payload 保持稳定。

