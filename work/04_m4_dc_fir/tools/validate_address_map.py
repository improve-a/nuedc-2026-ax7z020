"""Validate M4 address allocations against M3 reserved windows."""

from __future__ import annotations

import argparse
from pathlib import Path

from deterministic_json import load_json


def as_int(value: int | str) -> int:
    return int(value, 0) if isinstance(value, str) else value


def overlaps(a_base: int, a_size: int, b_base: int, b_size: int) -> bool:
    return a_base < b_base + b_size and b_base < a_base + a_size


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("platform", type=Path)
    parser.add_argument("plan", type=Path)
    args = parser.parse_args()
    platform = load_json(args.platform)
    plan = load_json(args.plan)
    reserved = platform["fields"]["M3_RESERVED_ADDRESS_RANGES"]["resolved_value"]
    control_base = as_int(plan["address_plan"]["m4_control_base_addr"])
    control_size = as_int(plan["address_plan"]["m4_control_addr_range"])
    debug_base = as_int(plan["address_plan"]["m4_debug_base_addr"])
    errors = []
    for item in reserved:
        if overlaps(control_base, control_size, as_int(item["base"]), as_int(item["range_bytes"])):
            errors.append(f"M4 control overlaps reserved {item}")
    if not (control_base <= debug_base < control_base + control_size):
        errors.append("debug base must be a subwindow of the M4 control segment")
    if errors:
        print("M4_ADDRESS_MAP_FAIL")
        print("\n".join(errors))
        return 1
    print("M4_ADDRESS_MAP_PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
