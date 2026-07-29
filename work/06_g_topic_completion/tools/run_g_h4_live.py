#!/usr/bin/env python3
"""Watchdog-controlled H4 low-amplitude output and DS1102E reference read."""
from __future__ import annotations

import argparse
import datetime as dt
import json
import time
from dataclasses import asdict
from pathlib import Path

import pyvisa

from g_acceptance_automation import (
    DG4162,
    DS1102E,
    EvidenceLog,
    VisaTransport,
    sine_signal,
)


def write_json(path: Path, value: object) -> None:
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--generator", required=True)
    parser.add_argument("--scope", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--watchdog", type=float, default=600.0)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    stop_file = args.output / "stop.request"

    manager = None
    generator = None
    scope = None
    evidence = None
    failure = ""
    reference = None
    stop_reason = ""
    output_was_on = False
    started = dt.datetime.now(dt.timezone.utc)
    try:
        manager = pyvisa.ResourceManager()
        evidence = EvidenceLog(args.output)
        dg_resource = manager.open_resource(args.generator)
        dg_resource.timeout = 5000
        generator = DG4162(VisaTransport(dg_resource), evidence)
        scope_resource = manager.open_resource(args.scope)
        scope_resource.timeout = 5000
        scope = DS1102E(VisaTransport(scope_resource), evidence, settle_s=1.0, interval_s=0.10)

        generator.configure(sine_signal("H4_SAFE_OBSERVATION", 50_000.0, 50.0))
        generator.output_on()
        output_was_on = True
        reference = scope.reference(samples=5)
        live = {
            "utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "state": "OUTPUT_ON_AWAITING_HUMAN_OBSERVATION",
            "generator_id": generator.idn,
            "scope_id": scope.idn,
            "signal": {"function": "SIN", "frequency_hz": 50000.0, "vpp_mv": 50.0,
                       "offset_v": 0.0, "load_ohm": 50.0},
            "scope_reference": asdict(reference),
            "watchdog_seconds": args.watchdog,
            "stop_file": stop_file.name,
        }
        write_json(args.output / "live_state.json", live)
        print("G_H4_OUTPUT_ON_READY " + json.dumps(live, sort_keys=True), flush=True)

        deadline = time.monotonic() + args.watchdog
        while time.monotonic() < deadline:
            if stop_file.exists():
                stop_reason = stop_file.read_text(encoding="utf-8", errors="replace").strip() or "STOP_REQUESTED"
                break
            time.sleep(0.1)
        else:
            stop_reason = "WATCHDOG_TIMEOUT"
    except Exception as exc:
        failure = f"{type(exc).__name__}: {exc}"
        stop_reason = "EXCEPTION"
    finally:
        if generator is not None:
            try:
                generator.output_off()
            except Exception as exc:
                if not failure:
                    failure = f"DG4162 OUTPUT OFF failure: {exc}"
        if scope is not None:
            scope.close()
        if generator is not None:
            generator.transport.close()
        if evidence is not None:
            evidence.close()
        if manager is not None:
            manager.close()

    summary = {
        "started_utc": started.isoformat(),
        "completed_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "output_was_on": output_was_on,
        "final_output": "OFF" if generator is not None else "OFF_COMMAND_NOT_CONFIRMED",
        "stop_reason": stop_reason,
        "scope_reference": asdict(reference) if reference is not None else None,
        "failure": failure,
        "verdict": "PASS" if output_was_on and reference is not None and not failure else "FAIL",
    }
    write_json(args.output / "summary.json", summary)
    print("G_H4_LIVE_COMPLETE " + json.dumps(summary, sort_keys=True), flush=True)
    return 0 if summary["verdict"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
