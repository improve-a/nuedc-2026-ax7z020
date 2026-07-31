#!/usr/bin/env python3
"""Offline targeted checks for DG4162 ARB decimal readback quantization."""

from __future__ import annotations

import copy
import sys
import unittest
from pathlib import Path


TOOLS = Path(__file__).resolve().parents[1] / "tools"
sys.path.insert(0, str(TOOLS))

import g_requirement_3 as r3  # noqa: E402


class ScriptedTransport(r3.VirtualDGTransport):
    def __init__(self, *args: object, frequency_raw: str | None = None,
                 points_raw: str | None = None,
                 interpolation_raw: str | None = None,
                 function_raw: str | None = None, **kwargs: object) -> None:
        super().__init__(*args, **kwargs)
        self.frequency_raw = frequency_raw
        self.points_raw = points_raw
        self.interpolation_raw = interpolation_raw
        self.function_raw = function_raw

    def query(self, command: str) -> str:
        overrides = {
            ":SOUR1:FREQ?": self.frequency_raw,
            ":TRACE:DATA:POINTS? VOLATILE": self.points_raw,
            ":TRACE:DATA:POINTS:INTERPOLATE?": self.interpolation_raw,
            ":SOUR1:FUNC?": self.function_raw,
        }
        value = overrides.get(command.strip().upper())
        if value is None:
            return super().query(command)
        self.log.add_scpi("QUERY", command, value)
        return value


class DG4162ReadbackTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cases, contracts = r3.build_all_contracts()
        cls.contract = copy.deepcopy(dict(zip(
            [case.case_id for case in cases], contracts
        ))["R3_010"])

    def configure(self, transport: ScriptedTransport,
                  contract: dict[str, object] | None = None) -> dict[str, object]:
        selected = contract or self.contract
        generator = r3.DG4162(transport, transport.log)
        return generator.configure(selected["baseline_codes"], selected)

    def frequency_contract(self, target_hz: float) -> dict[str, object]:
        selected = copy.deepcopy(self.contract)
        selected["buffer_repetition_frequency_hz"] = target_hz
        selected["actual_sample_rate_hz"] = int(selected["N"]) * target_hz
        return selected

    def test_r3_010_quantized_readback_passes(self) -> None:
        transport = ScriptedTransport(frequency_raw="27777.78")
        before = r3.sha256_bytes(self.contract["baseline_codes"].tobytes())
        result = self.configure(transport)
        after = r3.sha256_bytes(self.contract["baseline_codes"].tobytes())
        self.assertEqual(result["repetition_frequency_hz_readback_raw"], "27777.78")
        self.assertAlmostEqual(result["repetition_frequency_resolution_hz"], 0.01)
        self.assertAlmostEqual(result["actual_sample_rate_tolerance_hz"], 81.92, places=5)
        self.assertLess(result["actual_sample_rate_error_hz"], 81.92)
        self.assertEqual(before, after)
        self.assertTrue(result["waveform_contract_hash_match"])

    def test_half_lsb_boundary_passes(self) -> None:
        contract = self.frequency_contract(1000.005)
        result = self.configure(
            ScriptedTransport(frequency_raw="1000.00"), contract
        )
        self.assertLessEqual(
            result["repetition_frequency_error_hz"],
            result["repetition_frequency_tolerance_hz"],
        )

    def test_beyond_half_lsb_fails(self) -> None:
        contract = self.frequency_contract(1000.0050001)
        with self.assertRaises(r3.InstrumentError):
            self.configure(ScriptedTransport(frequency_raw="1000.00"), contract)

    def test_wrong_point_count_fails(self) -> None:
        with self.assertRaises(r3.InstrumentError):
            self.configure(ScriptedTransport(points_raw="16383"))

    def test_wrong_interpolation_fails(self) -> None:
        with self.assertRaises(r3.InstrumentError):
            self.configure(ScriptedTransport(interpolation_raw="OFF"))

    def test_wrong_function_mode_fails(self) -> None:
        with self.assertRaises(r3.InstrumentError):
            self.configure(ScriptedTransport(function_raw="SIN"))

    def test_dg4162_user_readback_verifies_arb_mode(self) -> None:
        result = self.configure(ScriptedTransport(
            function_raw="USER", frequency_raw="2.777778E+4"
        ))
        self.assertEqual(result["function_readback_raw"], "USER")
        self.assertTrue(result["function_arb_mode_verified"])

    def test_invalid_nonpositive_or_nonfinite_frequency_fails(self) -> None:
        for raw in ("invalid", "NaN", "+NaN", "INF", "0", "-1"):
            with self.subTest(raw=raw), self.assertRaises(r3.InstrumentError):
                self.configure(ScriptedTransport(frequency_raw=raw))

    def test_scientific_notation_uses_mantissa_lsb(self) -> None:
        parsed = r3.parse_scpi_frequency_readback(
            "2.777778E+4", 27777.777777777777
        )
        self.assertEqual(parsed["raw"], "2.777778E+4")
        self.assertAlmostEqual(parsed["resolution_hz"], 0.01)
        self.assertTrue(parsed["within_tolerance"])

    def test_exception_path_confirms_output_off(self) -> None:
        log = r3.EvidenceLog()
        transport = ScriptedTransport(log, frequency_raw="NaN")
        generator = r3.DG4162(transport, log)
        transport.output = True
        with self.assertRaises(r3.InstrumentError):
            try:
                generator.configure(self.contract["baseline_codes"], self.contract)
            finally:
                generator.safe_off()
        self.assertFalse(transport.output)
        off_events = [item for item in log.events
                      if item["event"] == "OUTPUT_OFF_READBACK"]
        self.assertTrue(off_events)
        self.assertIn(off_events[-1]["response"], {"0", "OFF"})


if __name__ == "__main__":
    unittest.main(verbosity=2)
