# M0 裸机软件

`create_workspace.tcl` 必须由 XSCT 2019.1 执行，并显式继承统一入口设置的 `M0_RUN_ID`。应用、堆和栈链接到 PS OCM；基地址只从生成 BSP 的 `xparameters.h` 取得。

板上下载使用 `tcl/program_and_run.tcl`，同样由 XSCT 执行。COM4 串口采集是独立步骤，参数为 115200-8-N-1。
