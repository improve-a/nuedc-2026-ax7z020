#!/usr/bin/env python3
"""Probe DG4162 SCPI compatibility while CH1 remains unconditionally OFF."""

from __future__ import annotations

import json
import time

import pyvisa


RESOURCE = "USB0::0x1AB1::0x0641::DG4E204903179::INSTR"


def drain_errors(session: object) -> list[str]:
    responses: list[str] = []
    for _ in range(16):
        response = str(session.query(":SYST:ERR?")).strip()
        responses.append(response)
        time.sleep(0.5)
        if response.startswith("0,") or response.startswith("+0,"):
            break
    return responses


def main() -> int:
    manager = pyvisa.ResourceManager()
    session = manager.open_resource(RESOURCE)
    session.timeout = 5000
    # DG4162 USBTMC responses rely on USB EOM.  Forcing an LF terminator leaves
    # a second terminator unread after OUTP?, causing the next query to return
    # an empty string and the following retry to raise -410 Query INTERRUPTED.
    session.read_termination = None
    session.write_termination = "\n"
    session.query_delay = 0.25
    records: list[dict[str, object]] = []
    try:
        session.write(":OUTP1 OFF")
        time.sleep(0.5)
        records.append({"operation": "initial_safe_off", "errors": drain_errors(session)})
        operations = (
            ("write", ":SOUR1:VOLT:OFFS 0"),
            ("write", ":SOUR1:FUNC SIN"),
            ("write", ":SOUR1:FREQ 100000"),
            ("write", ":SOUR1:VOLT 0.02"),
            ("write", ":SOUR1:PHAS 0"),
            ("write", ":OUTP1:LOAD INF"),
            ("query", ":SOUR1:FUNC?"),
            ("query", ":SOUR1:FREQ?"),
            ("query", ":SOUR1:VOLT?"),
            ("query", ":SOUR1:VOLT:OFFS?"),
            ("query", ":OUTP1:LOAD?"),
            ("query", ":SOUR1:PHAS?"),
            ("query", ":OUTP1?"),
        )
        for kind, command in operations:
            response = None
            if kind == "query":
                response = str(session.query(command)).strip()
            else:
                session.write(command)
            time.sleep(0.5)
            records.append(
                {
                    "kind": kind,
                    "command": command,
                    "response": response,
                    "errors": drain_errors(session),
                }
            )
    finally:
        session.write(":OUTP1 OFF")
        session.write(":SOUR1:VOLT:OFFS 0")
        time.sleep(0.5)
        final_output = str(session.query(":OUTP1?")).strip()
        final_errors = drain_errors(session)
        session.close()
        manager.close()
    print(
        json.dumps(
            {"resource": RESOURCE, "records": records, "final_output": final_output, "final_errors": final_errors},
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
