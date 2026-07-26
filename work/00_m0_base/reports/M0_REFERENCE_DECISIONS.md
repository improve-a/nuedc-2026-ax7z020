# M0 Reference Decisions

- 唯一官方来源：`course_s1/course_s1/07_ps_axi_gpio`。
- 选择原因：它是用户固定指定的 AX7Z020 PS 配置来源，工程 part 明确为 `xc7z020clg400-2`，且已有 `design_1_bd.tcl` 可无写入地提取全部显式 PS7 属性。
- 原始 PS7 实例：`processing_system7_0`。
- 新工程 PS7 实例：`processing_system7_0`。
- 新工程应用由该来源导出的全部显式 `CONFIG.PCW_*` 属性；未参考学长工程，未混合其他官方例程。
- Vivado 2017.4→2019.1 边界：只把显式属性应用于同为 PS7 v5.5 的新实例；板级关键白名单逐项复核。GUI、自动推导和版本默认差异只分类记录，不反向修改原工程。
