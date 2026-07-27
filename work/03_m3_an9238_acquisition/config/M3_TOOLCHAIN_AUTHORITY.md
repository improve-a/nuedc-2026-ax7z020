# M3 Toolchain Authority

```text
TOOLCHAIN_VERSION = Vivado/SDK/XSCT 2019.1
VIVADO_ROOT = E:\vivado\Vivado\2019.1
SDK_ROOT = E:\vivado\SDK\2019.1
XSCT = E:\vivado\SDK\2019.1\bin\xsct.bat
```

```text
CURRENT_TASK_AUTHORIZATION =
  simulation, OOC synthesis, full synthesis/implementation, bitstream,
  HDF export, SDK/BSP/OCM application build, and board automation are
  authorized only in the independent M3 workspace.

HISTORICAL_NO_RUN_RULE =
  the no-run text in docs/TOOLCHAIN_STATUS.md applied to the earlier source
  inventory stage and is overridden for this M3 workspace by the current task.
```

Allowed write roots are `work/03_m3_an9238_acquisition/` and its ignored
generated trees. Vendor examples, module source folders, M0/M1/M2 source trees
and `main` remain read-only.
