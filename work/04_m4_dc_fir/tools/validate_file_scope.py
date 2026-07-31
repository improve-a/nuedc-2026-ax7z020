"""Machine-check M4 changed paths against the A0 scope manifest."""

from __future__ import annotations

import argparse
import subprocess
from pathlib import Path

from deterministic_json import load_json


def root_from_script() -> Path:
    return Path(__file__).resolve().parents[3]


def allowed(path: str, entries: list[str]) -> bool:
    path = path.replace("\\", "/")
    return any(path == item or path.startswith(item.rstrip("/") + "/") for item in entries)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", default="036f896e0ddc9231d8d84299cae80edc4e972e6a")
    parser.add_argument("--manifest", type=Path)
    args = parser.parse_args()
    root = root_from_script()
    manifest_path = args.manifest or root / "work/04_m4_dc_fir/config/M4_FILE_SCOPE_MANIFEST.json"
    manifest = load_json(manifest_path)
    whitelist = manifest["integration_whitelist_paths"] + manifest["new_m4_paths"]
    committed = subprocess.check_output(
        ["git", "diff", "--name-only", f"{args.base}..HEAD"], cwd=root, text=True, encoding="utf-8"
    ).splitlines()
    worktree = subprocess.check_output(
        ["git", "status", "--porcelain", "--untracked-files=all"], cwd=root, text=True, encoding="utf-8"
    ).splitlines()
    changed = set(committed)
    for line in worktree:
        if len(line) >= 4:
            path = line[3:]
            if " -> " in path:
                path = path.split(" -> ", 1)[1]
            changed.add(path)
    bad = sorted(path for path in changed if not allowed(path, whitelist))
    if bad:
        print("M4_FILE_SCOPE_FAIL")
        print("\n".join(bad))
        return 1
    print(f"M4_FILE_SCOPE_PASS changed_paths={len(changed)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
