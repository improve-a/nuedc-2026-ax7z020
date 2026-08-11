# KEY3 短按重采集版本 QSPI 烧写记录

- 状态：`QSPI_FLASH_AND_COLD_BOOT_PASS`
- 冷启动状态：`PASS`（SW1：1=OFF、2=ON）
- 产品提交：`9cab27a02af9737d09a1dc3119531700cf9f35a5`
- Flash：Winbond W25Q256，32 MiB
- 模式：`qspi-x4-single`
- 偏移：`0x00000000`
- BOOT.bin：4,300,260 字节
- BOOT.bin SHA-256：`86c35155521e4e2cc2d149d9131cf99ee9a1be4de2d8ce4d23f1d08bec4b9c74`
- 分区：FSBL → 当前 KEY3 BIT → 当前产品源码的 DDR 应用
- 烧写结果：擦除、空白检查、写入和全区域 Verify 均通过

QSPI 专用应用仅把链接入口移至 DDR `0x00100000`；按键映射、测量算法、5 mV 判据、标定和 HDMI 功能与已验收版本一致。写入前，该应用已通过 JTAG 临时运行，串口确认产品提交、标定、HDMI、KEY3 合同和 `G_READY`。

冷启动已在完全断电、SW1 设置为 `1=OFF、2=ON` 后实测。过程中未执行 JTAG 下载，UART 回报运行标识 `g_qspi_key3_20260731`、产品提交 `9cab27a...`、正确标定、`G_HDMI_INIT_PASS`、KEY3 短按重采集合同和 `G_READY`。
