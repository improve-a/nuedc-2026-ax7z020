# G题程序 QSPI 烧写记录

- 状态：`QSPI_FLASH_PROGRAM_VERIFY_PASS`
- 冷启动状态：等待切换 QSPI 拨码并重新上电验证
- Flash：Winbond W25Q256，32 MiB
- 烧写模式：`qspi-x4-single`
- 烧写偏移：`0x00000000`
- BOOT.bin：4,300,260 字节，SHA-256 `0bfa932ea0d47d0352e4fd5b2e558066c3af86ba75a912274e0d0f0cbefa52ef`
- 分区顺序：FSBL → 固定 BIT → 同产品源码的 DDR 链接应用
- 写入结果：擦除、空白检查、写入、全区域 Verify 均通过

当前应用的易失性验收 ELF 链接在 OCM `0x00000000`，不能与 FSBL 同时作为启动分区。QSPI 专用应用仅将链接地址移至 DDR `0x00100000`，并把可用区限制在产品数据缓冲起点 `0x10000000` 以下；程序源码、5 mV 判据、BIT、标定均未改变。该应用在写 Flash 前已通过一次 JTAG 易失性 UART 自检。

冷启动验收必须在完全断电后将 SW1 设置为 `1=OFF、2=ON`，再重新上电。验收期间不得执行 JTAG 下载；UART 必须回报 `g_qspi_floor5mv_20260730`、产品提交 `d0c05fc39934c79744545273310dd2baa45873de`、`G_HDMI_INIT_PASS` 和 `G_READY`，并由操作者确认 HDMI 页面正常。

依据：`AX7Z020开发板用户手册.pdf` PDF 第16–17页；`ALINX_ZYNQ(AX7Z010_AX7Z020)开发平台基础教程V1.04.pdf` PDF 第117–119页。
