# M5-M7 Combined DSP Baseline

基线：M4 product commit `c7544770051f6262123e689548f7a7dcf5d17dd3`；器件
`xc7z020clg400-2`；Vivado/XSim 2019.1；Python 3.12 + NumPy。

目录：`model` 黄金模型，`rtl` P0 模块，`tb` XSim checker，`vectors` ROM/逐码向量，`ip/tcl`
固定 FFT IP 配置，`integration` 新 harness，`scripts` 自动入口，`reports/evidence` 原始结果。

入口：

```powershell
python work/05_m5_m7_combined/model/run_all_model_tests.py
python work/05_m5_m7_combined/scripts/run_rtl.py --suite all
python work/05_m5_m7_combined/scripts/run_fft_ip.py
python work/05_m5_m7_combined/scripts/run_ooc.py
```

集成/关键 smoke 使用 `run_rtl.py --suite io`（M4 adapter/result/DAC）和 `--suite ddc`。
最终证据由上述 runner 的唯一 RUN_ID JSON/TXT、Git hash 和 `M5_M7_CURRENT_STATUS.md` 绑定。

改接口或数值格式前必须阅读根目录 `docs/M5_M7_*.md`。禁止把 FFT mock suite 当作 FFT IP 数学证明，
也禁止把数字 DAC code PASS 当作模拟性能或物理裕量证明。
