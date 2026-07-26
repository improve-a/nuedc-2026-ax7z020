# Git Workflow

## 长期分支

`main` 只保存已经验证的稳定里程碑。不直接在 `main` 上开发，功能分支通过 Pull Request 合并。

## 功能分支

当前功能分支：`feat/m0-base`。

后续分支示例：

- `feat/m1-axis-source`
- `feat/m2-adc-interface`
- `feat/m3-capture-path`
- `feat/m4-signal-processing`

## 提交原则

- 一个阶段的重要可验证改动形成一个提交。
- 不提交 build、SDK workspace 或大型日志。
- 不提交官方课程资料和第三方文件。
- 提交前检查 `git diff --cached`。
- 每个 M 阶段通过仿真或板测后再进入 `main`。

## 里程碑标签

M0 合并到 `main` 后，建议创建 `m0-board-pass` 标签。本标签不得在合并前提前创建。
