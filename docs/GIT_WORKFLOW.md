# Git Workflow

## 长期分支

`main` 只保存已经验证的稳定里程碑。不直接在 `main` 上开发，功能分支通过 Pull Request 合并。

M0 合并后，所有后续功能分支都从最新稳定 `main` 创建；不要从已经合并的旧功能分支继续叠加开发。

## 功能分支

功能分支按里程碑命名，例如：

- `feat/m0-base`（M0 历史分支）
- `feat/m1-axis-source`
- `feat/m2-dma-ddr-path`
- `feat/m3-adc-interface`
- `feat/m4-signal-processing`

## 提交原则

- 一个阶段的重要可验证改动形成一个提交。
- 不提交 build、SDK workspace 或大型日志。
- 不提交官方课程资料和第三方文件。
- 提交前检查 `git diff --cached`。
- 每个 M 阶段通过规定的仿真或板测门禁后再进入 `main`。

## 里程碑标签

M0 合并到 `main` 后，建议创建 `m0-board-pass` 标签。本标签不得在合并前提前创建。
