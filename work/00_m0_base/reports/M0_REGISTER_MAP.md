# M0 Register Map

基地址 `0x43C00000`，范围 64 KiB；Slave 使用全部 16 位本地偏移。只有字对齐且精确匹配下表的地址才合法。

| 偏移 | 名称 | 属性 | 复位值 / 位定义 |
|---:|---|---|---|
| 0x0000 | VERSION | RO，写返回 OKAY 且无副作用 | 0x4D300001 |
| 0x0004 | STATUS | RO，写返回 OKAY 且无副作用 | bit2 adc_ready_sync；bit1 proc_ready_sync；bit0 axi_ready |
| 0x0008 | CONTROL | RW | 0；四个 WSTRB 字节独立更新 |
| 0x000C | HEARTBEAT | RO 快照 | axi_clk 自由运行计数器 |
| 0x0010 | TEST_FLAGS | sticky/W1C | bit0 test_event；WSTRB[0] 有效且 WDATA[0]=1 才清除；同周期硬件置位优先 |

非对齐或未映射读返回 `RDATA=0, RRESP=SLVERR`；对应写返回 `BRESP=SLVERR` 且无副作用。完整译码防止 0x0100、0x1000 等高位地址镜像。
