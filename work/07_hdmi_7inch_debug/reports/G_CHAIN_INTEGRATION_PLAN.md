# G 题实际显示链 HDMI 时钟集成说明

## 变更边界

本调试分支仅将 G 题实际显示链的 HDMI 像素/串行时钟替换为已经在 7 寸屏人工确认的固定 74.25/371.25 MHz 时钟源。

- VDMA、VTC、rgb2dvi、帧缓冲和绘图软件保持原结构；
- `axi_dynclk`、AXI 地址 `0x43C30000` 和中断/寄存器合同保持不变，正式 PS ELF 无需修改；
- `axi_dynclk` 的 50 MHz 参考、静态合法配置和既有软件启动行为保持不变，但其输出不再驱动视频；
- FCLK1=100 MHz 经单一 BUFG 后统一驱动 VDMA、视频 FIFO 和固定 HDMI MMCM，避免高扇出直连造成同域时钟偏差；
- ADC、DAC、RTL 测量算法、标定和第一至第三问证据均不修改；
- 新 BIT/HDF 只生成在独立 HDMI 调试 worktree，且只允许 JTAG 易失性下载。

## 预期实际参数

- Pixel clock：74.25 MHz；
- Serial clock：371.25 MHz；
- H：1280/110/40/220，总计 1650，正极性；
- V：720/5/5/20，总计 750，正极性；
- Refresh：60 Hz。

实际 G 题界面在 7 寸屏人工可见之前，不标记集成显示 PASS。

## 构建门禁结果

- Vivado：2019.1，器件：`xc7z020clg400-2`；
- 完整综合、实现和 bitstream 生成：PASS；
- WNS：2.163 ns；WHS：0.007 ns；
- DRC Error：0；Critical Warning：0；
- 完整时序报告 SHA-256：`2eee86b74cf73c216a4aa6466d1e80e86102029bbc7bc469a3cb8a69a8d8e83e`（原件位于本 worktree 忽略的 `hb/i/reports/timing_summary.rpt`）；
- BIT SHA-256：`c66a08477a30a93ab47328940e64b1be683a562badc6187d93276eae0ff9d87a`；
- HDF SHA-256：`dc1f38e5f4246d712812aba91594169ae5a59f8d6e85ab82fea764bc73c1b688`；
- JTAG 易失性装载与 UART 自动启动门禁：PASS；
- QSPI/Flash 写入：0；UART 命令发送：0；仪器访问：0；
- 待执行：由用户观察 7 寸屏实际 G 题界面。人工确认前状态保持 `HDMI_7INCH_G_UI_PENDING`。
