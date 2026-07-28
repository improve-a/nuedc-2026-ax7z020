"""Generate cycle-exact vectors for the dc_blocker RTL scoreboard."""

from __future__ import annotations

import argparse
import random
from dataclasses import dataclass
from pathlib import Path

from deterministic_json import load_json

import sys

MODEL_DIR = Path(__file__).resolve().parents[1] / "model"
sys.path.insert(0, str(MODEL_DIR))
from fixed_point import round_shift, saturate  # noqa: E402


@dataclass
class ExpectedOutput:
    valid: int = 0
    data: int = 0
    sample_index: int = 0
    source_id: int = 0
    m3_version: int = 0
    m4_version: int = 0
    unsettled: int = 0
    state_overflow: int = 0
    sat_pos: int = 0
    sat_neg: int = 0


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=root / "work/04_m4_dc_fir/vectors/dc_rtl_vectors.txt")
    args = parser.parse_args()
    fixed = load_json(root / "work/04_m4_dc_fir/config/m4_fixed_point_v1.json")
    warmup_samples = 8
    rng = random.Random(0xDCB10C)
    mean = 0
    warmup = 0
    output = ExpectedOutput()
    pending: tuple[int, int, int, int, int] | None = None
    next_index = 0
    rows: list[str] = []

    directed = [0, 2047, -2048, 1, -1, 2047, -2048, 1000, -1000]
    for cycle in range(1200):
        rst_n = int(cycle >= 4)
        clear = int(cycle in (310, 770))
        status_clear = int(cycle in (225, 611))
        enable = int(not (120 <= cycle < 190 or 530 <= cycle < 590))
        out_ready = int(not (80 <= cycle < 91 or 400 <= cycle < 409) and rng.random() > 0.18)
        pre_ready = int(not output.valid or out_ready)

        if pending is None and rst_n and rng.random() > 0.24:
            if next_index < len(directed):
                value = directed[next_index]
            else:
                value = rng.randint(-2048, 2047)
            pending = (value, next_index, next_index & 3, (17 + next_index) & 0xFFFFFFFF, (33 + next_index // 37) & 0xFFFFFFFF)
            next_index += 1
        in_valid = int(pending is not None)
        data, sample_index, source_id, m3_version, m4_version = pending or (0, 0, 0, 0, 0)
        in_fire = bool(in_valid and pre_ready)

        if not rst_n:
            mean = 0
            warmup = 0
            output = ExpectedOutput()
        elif clear:
            mean = 0
            warmup = 0
            output.valid = 0
            output.unsettled = 0
            output.state_overflow = 0
            output.sat_pos = 0
            output.sat_neg = 0
        elif pre_ready:
            output.valid = in_valid
            if in_fire:
                output.sample_index = sample_index
                output.source_id = source_id
                output.m3_version = m3_version
                output.m4_version = m4_version
                if enable:
                    error = (data << int(fixed["dc_frac_w"])) - mean
                    unbounded = round_shift(error, int(fixed["dc_frac_w"]))
                    output.data, pos, neg = saturate(unbounded, int(fixed["dc_out_w"]))
                    delta = round_shift(error, 16)
                    mean, mean_pos, mean_neg = saturate(mean + delta, int(fixed["dc_state_w"]))
                    output.unsettled = int(warmup < warmup_samples)
                    warmup = min(warmup_samples, warmup + 1)
                    output.state_overflow = int(mean_pos or mean_neg)
                    output.sat_pos = int(pos)
                    output.sat_neg = int(neg)
                else:
                    output.data = data
                    output.unsettled = 0
                    output.state_overflow = 0
                    output.sat_pos = 0
                    output.sat_neg = 0
        if in_fire:
            pending = None

        post_ready = int(not output.valid or out_ready)
        fields = [
            rst_n, clear, status_clear, enable, in_valid, out_ready, data, sample_index,
            source_id, m3_version, m4_version, post_ready, output.valid, output.data,
            output.sample_index, output.source_id, output.m3_version, output.m4_version,
            output.unsettled, output.state_overflow, output.sat_pos, output.sat_neg,
        ]
        rows.append(" ".join(str(value) for value in fields))

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("\n".join(rows) + "\n", encoding="ascii", newline="\n")
    print(f"M4_DC_VECTOR_PASS cycles={len(rows)} accepted={next_index}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
