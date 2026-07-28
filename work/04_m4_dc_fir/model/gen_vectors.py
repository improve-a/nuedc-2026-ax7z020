"""Generate deterministic M4 model vectors for later RTL scoreboards."""

from __future__ import annotations

import argparse
import json
import math
import random
from pathlib import Path

from pipeline_model import InputSample, Mode, SamplePipelineModel


def load_build(root: Path) -> dict[str, object]:
    path = root / "work/04_m4_dc_fir/config/m4_build_profile_v1.json"
    return json.loads(path.read_text(encoding="utf-8"))


def source_vectors() -> dict[str, list[int]]:
    rng = random.Random(0x4D34)
    count = 256
    return {
        "zero": [0] * count,
        "positive_dc": [1536] * count,
        "negative_dc": [-1536] * count,
        "step": [0] * 64 + [2047] * 192,
        "impulse": [2047] + [0] * (count - 1),
        "passband_tone": [int(round(1400 * math.sin(2 * math.pi * 0.05 * n))) for n in range(count)],
        "stopband_tone": [int(round(1400 * math.sin(2 * math.pi * 0.30 * n))) for n in range(count)],
        "multitone": [int(round(700 * math.sin(2 * math.pi * 0.03 * n) + 500 * math.sin(2 * math.pi * 0.27 * n))) for n in range(count)],
        "noise": [rng.randint(-2048, 2047) for _ in range(count)],
        "positive_limit": [2047] * count,
        "negative_limit": [-2048] * count,
        "limit_toggle": [2047 if n % 2 == 0 else -2048 for n in range(count)],
    }


def generate(root: Path) -> dict[str, object]:
    build = load_build(root)
    cases: dict[str, object] = {}
    for mode in Mode:
        for vector_name, vector in source_vectors().items():
            model = SamplePipelineModel(build, mode)
            outputs = []
            for index, value in enumerate(vector):
                result = model.process(InputSample(value, index, index & 3, 7))
                outputs.append(
                    {
                        "data": result.data,
                        "dc_unsettled": int(result.dc_unsettled),
                        "fir_unsettled": int(result.fir_unsettled),
                        "sample_index": result.sample_index,
                    }
                )
            cases[f"{mode.name}:{vector_name}"] = {"input": vector, "output": outputs}
    return {"format_version": 1, "seed": 0x4D34, "cases": cases}


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=root / "work/04_m4_dc_fir/vectors/m4_model_vectors.json")
    args = parser.parse_args()
    payload = generate(root)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(f"M4_VECTOR_GENERATION_PASS cases={len(payload['cases'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
