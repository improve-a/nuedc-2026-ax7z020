# AX7Z020 项目当前状态

## 当前基线

- M0 已于 2026-07-25 完成 RTL 仿真、IP 打包、BD 创建、综合、实现、bitstream、HDF、OCM ELF 和 xc7z020 板测。
- M0 控制面 `PS → M_AXI_GP0 → AXI-Lite 寄存器` 已通过，板上串口结果为 `M0 RESULT : PASS`。
- 当前正在进行合并前自动验收与可复现性加固；不改变已板测通过的 M0 功能语义。

## 已完成

- Vivado、Xilinx SDK、XSCT 2019.1 工具链确认及可重复 M0 入口。
- reset/ready/CDC 定向仿真、AXI-Lite 定向测试、地址镜像测试和 250 笔随机 AXI 测试。
- `xc7z020clg400-2` 工程的综合、实现、DRC、时序收敛和 bitstream 生成。
- 裸机程序链接到 OCM，通过 XSCT 下载运行；COM4 原始输出已保存为小型板测证据。
- 原厂资料、AN9238 与 AN9767 模块资料的只读索引和关键接口分析。

## 尚未完成

- 未接入 AN9238 ADC、AN9767 DAC、AXI DMA 或任何 DSP 数据链路。
- 未执行 DDR 数据完整性、全地址范围、持续访问压力或 DMA 吞吐验证。
- 未确认外接模块实物修订、相关 Bank VCCO、最终板级 I/O 时序和模拟校准。

## DDR 边界

- `PS7_SOURCE_FIDELITY_PASS`：M0 完整保留指定官方板级 PS/MIO preset。
- `PS7_DDR_INIT_SEQUENCE_EXECUTED`：M0 上板流程执行了 `ps7_init` 和 `ps7_post_config`。
- `DDR_READ_WRITE_INTEGRITY_NOT_VERIFIED`。
- `DDR_SUSTAINED_ACCESS_NOT_VERIFIED`。

该边界不阻塞 M0 控制面合并；接入 DMA/DDR 数据路径前必须建立独立 DDR 读写测试门禁。

## 下一目标

M0 合并稳定 `main` 后，从 `main` 创建下一功能分支，先完成内部 AXI-Stream 测试源与协议自检，再推进 DMA/DDR 数据路径。
