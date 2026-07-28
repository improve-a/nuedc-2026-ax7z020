"""Validate the A0 platform-profile schema and REQUIRED-gap rules."""

from __future__ import annotations

import argparse
from pathlib import Path

from deterministic_json import load_json


REQUIRED_KEYS = {
    "requirement_class",
    "resolution_status",
    "resolved_value",
    "unit",
    "semantic_definition",
    "document_evidence",
    "implementation_evidence",
    "source_commit",
    "extraction_tool_version",
    "notes",
}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("profile", type=Path)
    args = parser.parse_args()
    data = load_json(args.profile)
    errors: list[str] = []
    for name, item in sorted(data.get("fields", {}).items()):
        missing = REQUIRED_KEYS - set(item)
        if missing:
            errors.append(f"{name}: missing {sorted(missing)}")
            continue
        req = item["requirement_class"]
        state = item["resolution_status"]
        if req not in {"REQUIRED", "OPTIONAL", "NOT_APPLICABLE"}:
            errors.append(f"{name}: invalid requirement_class={req}")
        if state not in {"RESOLVED", "UNRESOLVED", "NOT_APPLICABLE"}:
            errors.append(f"{name}: invalid resolution_status={state}")
        if req == "REQUIRED" and state != "RESOLVED":
            errors.append(f"{name}: REQUIRED field is not RESOLVED")
        if req == "NOT_APPLICABLE" and (state != "NOT_APPLICABLE" or not item["notes"]):
            errors.append(f"{name}: NOT_APPLICABLE needs status and reason")
        if req == "REQUIRED" and (not item["document_evidence"] or not item["implementation_evidence"]):
            errors.append(f"{name}: REQUIRED field lacks dual evidence")
    if errors:
        print("M4_PLATFORM_PROFILE_FAIL")
        print("\n".join(errors))
        return 1
    print(f"M4_PLATFORM_PROFILE_PASS fields={len(data['fields'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
