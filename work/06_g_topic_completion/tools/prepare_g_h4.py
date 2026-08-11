#!/usr/bin/env python3
"""Configure the H4 50 kHz/50 mVpp sine while proving DG4162 CH1 stays OFF."""
from __future__ import annotations

import argparse
import datetime as dt
import json
from pathlib import Path

import pyvisa

from g_acceptance_automation import DG4162, EvidenceLog, VisaTransport, sine_signal


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--resource", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)

    manager = None
    resource = None
    generator = None
    evidence = None
    failure = ""
    readback: dict[str, str] = {}
    try:
        manager = pyvisa.ResourceManager()
        resource = manager.open_resource(args.resource)
        resource.timeout = 5000
        evidence = EvidenceLog(args.output)
        generator = DG4162(VisaTransport(resource), evidence)
        resource = None
        generator.configure(sine_signal("H4_SAFE_PREP", 50_000.0, 50.0))
        readback = {
            "idn": generator.idn,
            "output": generator._query(":OUTP1?"),
            "load_ohm": generator._query(":OUTP1:LOAD?"),
            "function": generator._query(":SOUR1:FUNC?"),
            "frequency_hz": generator._query(":SOUR1:FREQ?"),
            "amplitude_vpp_v": generator._query(":SOUR1:VOLT?"),
            "offset_v": generator._query(":SOUR1:VOLT:OFFS?"),
            "system_error": generator._query(":SYST:ERR?"),
        }
        if readback["output"].strip().upper() not in {"0", "OFF"}:
            raise RuntimeError("DG4162 output is not OFF after H4 preparation")
        if abs(float(readback["load_ohm"]) - 50.0) > 0.01:
            raise RuntimeError("DG4162 load readback is not 50 ohm")
        if abs(float(readback["frequency_hz"]) - 50_000.0) > 0.1:
            raise RuntimeError("DG4162 frequency readback mismatch")
        if abs(float(readback["amplitude_vpp_v"]) - 0.050) > 1e-6:
            raise RuntimeError("DG4162 amplitude readback mismatch")
        if abs(float(readback["offset_v"])) > 1e-6:
            raise RuntimeError("DG4162 offset readback mismatch")
        if not readback["system_error"].lstrip().startswith("0"):
            raise RuntimeError(f"DG4162 SCPI error: {readback['system_error']}")
    except Exception as exc:
        failure = f"{type(exc).__name__}: {exc}"
    finally:
        if generator is not None:
            try:
                generator.close()
            except Exception as exc:
                if not failure:
                    failure = f"DG4162 close/OFF failure: {exc}"
        elif resource is not None:
            try:
                resource.write(":OUTP1 OFF")
            finally:
                resource.close()
        if evidence is not None:
            evidence.close()
        if manager is not None:
            manager.close()

    summary = {
        "utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "resource": args.resource,
        "requested": {
            "function": "SIN",
            "frequency_hz": 50_000.0,
            "amplitude_vpp_mv": 50.0,
            "offset_v": 0.0,
            "load_ohm": 50.0,
            "output": "OFF",
        },
        "readback": readback,
        "output_on_command_sent": False,
        "final_output": "OFF" if not failure else "OFF_COMMAND_ATTEMPTED",
        "oscilloscope_io_performed": False,
        "failure": failure,
        "verdict": "PASS" if not failure else "FAIL",
    }
    (args.output / "summary.json").write_text(
        json.dumps(summary, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n"
    )
    print("G_H4_PREP_PASS" if not failure else "G_H4_PREP_FAIL")
    print(json.dumps(summary, sort_keys=True))
    return 0 if not failure else 1


if __name__ == "__main__":
    raise SystemExit(main())
