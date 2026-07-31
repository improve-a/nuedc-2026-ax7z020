"""Hash only sorted Git-tracked files for a selected M4 path set."""

from __future__ import annotations

import argparse
import hashlib
import subprocess
from pathlib import Path

from deterministic_json import dump_json, sha256_file


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("paths", nargs="+")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[3]
    tracked = subprocess.check_output(
        ["git", "ls-files", "--", *args.paths], cwd=root, text=True, encoding="utf-8"
    ).splitlines()
    entries = [{"path": path.replace("\\", "/"), "sha256": sha256_file(root / path)} for path in sorted(tracked)]
    aggregate = hashlib.sha256()
    for item in entries:
        aggregate.update(f"{item['sha256']}  {item['path']}\n".encode("utf-8"))
    dump_json(args.output, {"aggregate_sha256": aggregate.hexdigest().upper(), "files": entries})
    print(f"TRACKED_HASH_MANIFEST_PASS files={len(entries)} sha256={aggregate.hexdigest().upper()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
