# M5-M7 Verification Plan V1.0

## 模型

固定 seed `0x57A57`。`run_all_model_tests.py` 自动检查 NCO 正/负频率、相位/长累加、DDC 符号、
R4 通阻带、Hann gain、FFT/tone/幅相/RMS/DC、1..5 谐波/THD、统一量化和 DAC 逐码；输出 JSON，
任何首个失败均保留 RUN_ID。

## RTL

- core：NCO、mixer、bypass stall、R1/R4 decimator 与 warm-up。
- fft：Hann endpoint/center、FFT wrapper config/natural index、49-bit magnitude、peak neighbors/flags。
- io：adapter order/frame/metadata/stall/drop、shadow apply、result record、source mux、DAC safe/saturation。
- ddc：代表性 NCO→mixer→R1/R4 FIR，含 backpressure、I/Q 均值、TLAST。

FFT unit suite 的 `xfft` 为协议 mock，只验证 shell；真实 FFT IP 必须另行 `generate_target + synth_ip`，
以 XCI hash、DCP port width 和非 black-box 综合作为门禁。不得将 mock 结果表述为 FFT 数学 IP 仿真。

## 集成与历史兼容

M4→M5 门禁覆盖 reset、0/正负/近满幅向量、连续/间歇 valid、ready stall、frame boundary、
profile/config/capture identity、overflow/drop。bypass 与 DDC 各有数字链 checker。

不运行 M0-M4 full regression。只有实际修改/使用的历史面才补 smoke：本轮不新增公共寄存器、不修改
M1/M2/M3 RTL、BD、XDC 或软件；同帧 DMA 关系通过既有 M4 FINAL M2 critical evidence 与 adapter
`capture_id` 数字门禁继承。若后续把新 result channel 接入正式 BD/软件，必须再执行 M0 control、
M2 DMA/cache/ownership 和 M3 DAC 小规模 smoke。

