# M0 最小工程工作目录

这是 AX7Z020 电赛项目的 M0 工作目录。入口不绑定功能分支名称；合并到 `main` 后或从稳定 `main` 创建后续回归分支时仍可运行：

```powershell
powershell -ExecutionPolicy Bypass -File work\00_m0_base\tcl\run_m0.ps1
```

入口生成一次且仅一次 `M0_RUN_ID`，并在对应的 `build/runs`、`sdk_workspace/runs` 和 `reports/logs/generated` 目录下保存全部生成物。

`reports/M0_BUILD_STATUS.md` 是 2026-07-25 已验收 M0 的冻结里程碑摘要，普通构建不会覆盖它。每次运行的动态状态写入 `reports/logs/generated/<RUN_ID>/M0_BUILD_STATUS.generated.md`；命令输出的 `M0_BUILD_STATUS=` 指向该动态文件。

## 工作规则

- 所有原厂资料和原厂工程目录保持只读。
- 不直接复制、打开、升级或修改原厂工程。
- 后续只从原厂资料中提取当前工程确实需要的 PS 配置、XDC 和参考源码，并记录来源与修改边界。
- Vivado、SDK 的生成目录和构建输出不纳入 Git。
- 手写 RTL、XDC、Tcl、C 源码、仿真文件、测试向量和测试脚本必须纳入 Git。
- 未经硬件资料确认，不填写 ADC/DAC 管脚、IOSTANDARD、时钟频率或接口电气参数。

## 目录用途

- `rtl/`：手写 RTL 与可审查的模块封装。
- `sim/`：testbench、断言、测试向量和仿真辅助文件。
- `xdc/`：经过硬件证据确认的手写约束。
- `tcl/`：可重复创建或检查工程的 Tcl 脚本。
- `sw/src/`：PS 裸机 C 源码。
- `reports/`：人工整理且需要版本控制的检查记录；工具生成报告应按需筛选，避免提交大体积生成物。

M0 是“最小 PL 控制面，完整保留官方板级 PS/MIO preset”。软件主要使用 UART1、FCLK0、FCLK_RESET0_N、M_AXI_GP0 和 OCM；preset 中其他已启用 PS 外设未被 M0 软件使用。

手写源与生成物严格分离；AXI IP 的唯一 RTL 源位于 `ip_src/`，RTL 仿真直接编译该处源码。
