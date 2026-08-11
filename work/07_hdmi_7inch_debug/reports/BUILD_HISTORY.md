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

9. G 题实际链第一次集成尝试将 `axi_dynclk` 参考时钟改为 100 MHz；综合虽完成，但旧动态时钟 IP 的静态 MMCM 参数会形成 2 GHz VCO Critical Warning。该实现进程被精确终止，未生成或下载测试镜像。
10. 第二次集成尝试恢复 `axi_dynclk` 原 50 MHz 参考并保持其 AXI/软件合同不变；固定 HDMI 时钟单独使用 FCLK1=100 MHz。布线后 WNS=-0.675 ns，失败路径来自未缓冲 FCLK1 的高扇出时钟偏差。构建门禁判 FAIL，未下载。
11. 第三次集成尝试在 FCLK1 后加入显式单一 BUFG，统一驱动 VDMA、视频 FIFO 与固定 HDMI MMCM。2026-07-30 15:32（Asia/Shanghai）完整构建通过：WNS=2.163 ns、WHS=0.007 ns、DRC Error=0、Critical Warning=0。实际时钟报告为像素周期 13.468 ns（74.25 MHz）、TMDS 串行周期 2.694 ns（371.25 MHz）；BIT SHA-256=`c66a08477a30a93ab47328940e64b1be683a562badc6187d93276eae0ff9d87a`，HDF SHA-256=`dc1f38e5f4246d712812aba91594169ae5a59f8d6e85ab82fea764bc73c1b688`。此记录形成时尚未下载。
12. 2026-07-30 15:36（Asia/Shanghai），通过 JTAG 易失性装载第三次集成 BIT 与冻结正式 ELF（SHA-256=`42667ba91da76ecb1f4ff0f89ad249af5c0bfc0d886d377bee85a4f9e005e3a2`）。UART 自动门禁全部通过：软件提交身份 `a2517f442151e53b37b0c4aefd79d0649d681fdc`、正式标定 `DGSET-700AE106/AB6EB214`、`G_HDMI_INIT_PASS mode=1280x720 buffers=2`、`G_READY`、DMA 启动无错误。未发送 UART 命令，未访问仪器，QSPI/Flash 写入为 0。实际 7 寸屏 G 题界面仍待用户观察，不在此步宣称人工 PASS。
13. 用户断电并重新上电后，于 2026-07-30 15:44（Asia/Shanghai）再次核验并装载同一 BIT `c66a08477a30a93ab47328940e64b1be683a562badc6187d93276eae0ff9d87a` 与同一冻结正式 ELF。第二次 JTAG 易失性启动自动门禁全部通过：`G_HDMI_INIT_PASS`、`G_READY`、DMA 启动无错误；UART 命令发送、仪器访问及 QSPI/Flash 写入均为 0。
14. 用户再次上电后，于 2026-07-30 16:55（Asia/Shanghai）第三次核验并装载同一锁定 BIT 与冻结正式 ELF。JTAG 易失性启动自动门禁再次全部通过，正式标定、`G_HDMI_INIT_PASS`、`G_READY` 与 DMA 无丢失状态均正常；UART 命令发送、仪器访问及 QSPI/Flash 写入仍为 0。
15. 用户又一次上电后，于 2026-07-30 17:09（Asia/Shanghai）第四次核验并装载同一锁定 BIT 与冻结正式 ELF。JTAG 易失性启动自动门禁全部通过，正式标定、`G_HDMI_INIT_PASS`、`G_READY` 与 DMA 无丢失状态正常；UART 命令发送、仪器访问及 QSPI/Flash 写入均为 0。
16. 用户再次上电后，于 2026-07-30 17:59～18:00（Asia/Shanghai）执行第五次恢复。前两次 XSCT 尝试均在下载前报告 `available targets: none`，其中一次已重启旧 `hw_server`，确认并非 BIT/ELF 或 HDMI 失败；Windows 随后枚举出 FTDI JTAG `VID_0403:PID_6014`。第三次使用同一锁定 BIT 与冻结正式 ELF 成功，正式标定、`G_HDMI_INIT_PASS`、`G_READY` 与 DMA 无丢失状态全部通过。三次尝试均未发送 UART 命令、未访问仪器、未写 QSPI/Flash。
17. 增加标定后 `5.000 mVpk` 分量下限并形成源码提交 `d0c05fc39934c79744545273310dd2baa45873de`。2026-07-30 19:12（Asia/Shanghai）保持 HDMI BIT `c66a08477a30a93ab47328940e64b1be683a562badc6187d93276eae0ff9d87a` 不变，仅将新 ELF `448e81467fe2106a9506bf08f32b7fe768a9f37331853cab9bcf9db24d88ddca` 通过 JTAG 易失性装载。UART 门禁全部通过，启动背景采样被判定为 `G_NO_SIGNAL threshold_mvpk=5.000`，耗时 609.764 ms；未访问仪器、未写 QSPI/Flash。
18. 用户断电后，于 2026-07-30 21:52（Asia/Shanghai）重新加载同一 HDMI BIT 与新版 5 mV 门限 ELF。JTAG 易失性启动、正式标定、HDMI、DMA 与 `G_READY` 门禁全部通过；背景采样再次输出 `G_NO_SIGNAL threshold_mvpk=5.000`，耗时 609.710 ms。未发送 UART 命令、未访问仪器、未写 QSPI/Flash。
