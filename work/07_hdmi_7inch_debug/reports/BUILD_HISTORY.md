# HDMI 720p60 调试构建记录

所有失败尝试均停在构建门禁前，没有下载到板卡。

1. 初版附加了 AXI 状态读取通路；自动协议转换模块未进入顶层综合，构建失败。为保持测试链最小，移除非必需 AXI 状态通路。
2. module-reference wrapper 未以 `-import` 导入，顶层找不到 OOC 模块，构建失败；修正工程生成脚本。
3. 长生成路径导致 Windows 无法写 OOC DCP；RTL 综合本身为 0 error。生成根改到 worktree 内短路径 `hb/p`。
4. `hb/p` 构建完成，但 DRC 给出 MMCM 反馈 BUFG 与 BUFIO 输出类型不一致警告。该镜像未下载。
5. 同一已完成 run 的直接重启被 Vivado 拒绝；没有使用破坏性清理，改在全新短路径 `hb/q` 重建。
6. `hb/q` 使用与 Digilent `axi_dynclk` 一致的 MMCM 反馈直连拓扑：综合完成、实现完成、WNS=8.795 ns、WHS=0.121 ns、DRC 违规=0、bit/HDF 生成成功。
7. 最小 UART ELF 构建成功；2026-07-30 14:29（Asia/Shanghai）通过 JTAG 易失性下载。UART 捕获到 `HDMI_720P60_RUNTIME_REPORT_PASS`；QSPI/Flash 写入为 0。

8. 2026-07-30 14:34:26（Asia/Shanghai），用户在 7 寸屏上观察并回复“彩条正常”。标准 1280×720@60 Hz 最小彩条链人工可见验收通过；不再构建 800×600 回退版本。

当前人工状态：`HDMI_7INCH_COLORBAR_PASS`。该结论仅覆盖最小彩条链，实际 G 题显示链仍需在同一精确时钟方案下单独验证。
