# M4 DC Blocker Contract V1

## 冻结结论

M4 V1 使用 V1.0 定义的 leaky mean estimator。当前平台 reference profile 为：

```text
CANONICAL_DATA_W = 16
CANONICAL_EFFECTIVE_SAMPLE_RATE_HZ = 50,000,000
DC_SHIFT_K = 16
DC_FRAC_W = 16
DC_GUARD_W = 2
DC_WARMUP_RESIDUAL_PPM = 1000
```

该 profile 是算法基础设施参考值，不是最终赛题参数。

## 精确更新顺序

仅在 `dc_in_fire = dc_in_valid && dc_in_ready` 时：

```text
x_fixed = sign_extend(x, STATE_W) <<< DC_FRAC_W
error = x_fixed - old_mean
y = round_shift(error, DC_FRAC_W)
delta = round_shift(error, DC_SHIFT_K)
new_mean = saturate(old_mean + delta, STATE_W)
```

输出必须使用 `old_mean`。所有 `round_shift` 都先扩展一位，采用 nearest/ties-away-from-zero；最小负数不得先在原宽度内取绝对值。

## 派生位宽与范围

由 `calc_fixed_widths.py` 自动得到：

```text
STATE_W = 34
ERROR_W = 35
DELTA_W = 35
DC_UPDATE_W = 36
DC_OUT_W = 17
```

- 参考截止频率约 `121.425585245 Hz`。
- 1000 ppm 理想残差目标对应 `452704` 个被 DC 接受且 enable 的样本。
- `DC_FRAC_W=DC_SHIFT_K` 时冻结的定点残差边界为 `<0.5 ADC code`；测试要求逐样本匹配整数模型，不要求恒定输入严格归零。

## warmup、旁路和清除

- 清状态后的第一个 enabled `dc_in_fire` 样本编号为 `n=0`。
- `0 <= n < 452704` 时该样本 `dc_unsettled=1`；之后为 0。该标志不改变 valid。
- bypass 数值无损、状态和 warmup 计数均不推进，`dc_unsettled=0`。
- `dc_enable` 只能在 `m4_idle` 成功 commit；发生变化时自动 `algorithm_state_clear`。
- `algorithm_state_clear` 清均值、warmup 和算法流水 valid；`status_clear` 只清 sticky/计数，不改变均值。

## 事件和饱和

均值更新用 36 位临时值，超出 34 位时对状态饱和并记录一次 state-overflow 事件。DC 输出缩到 17 位时采用二补码饱和。事件随样本传到唯一提交点计数，stall 保持期间不得重复累计。
