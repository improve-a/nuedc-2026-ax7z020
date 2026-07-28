"""Generate four-mode file vectors for the full M4 pipeline."""

from __future__ import annotations

import argparse
import json
import random
import sys
from pathlib import Path

MODEL_DIR = Path(__file__).resolve().parents[1] / "model"
sys.path.insert(0, str(MODEL_DIR))
from pipeline_model import InputSample, Mode, SamplePipelineModel  # noqa: E402


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    m4 = root / "work/04_m4_dc_fir"
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=m4 / "vectors/pipeline_vectors.txt")
    args = parser.parse_args()
    build = json.loads((m4 / "config/m4_build_profile_v1.json").read_text(encoding="utf-8"))
    rng = random.Random(0x50495045)
    samples = [0, 2047, -2048, 1, -1] + [rng.randint(-2048, 2047) for _ in range(251)]
    rows: list[str] = []
    for mode in Mode:
        model = SamplePipelineModel(build, mode)
        model.dc.warmup_samples = 16
        for index, sample in enumerate(samples):
            result = model.process(InputSample(sample, index, index & 3, 0x40 + int(mode)))
            rows.append(
                f"{int(mode)} {sample} {result.data} {int(result.dc_unsettled)} "
                f"{int(result.fir_unsettled)} {int(result.output_sat_pos)} {int(result.output_sat_neg)}"
            )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("\n".join(rows) + "\n", encoding="ascii", newline="\n")
    print(f"M4_PIPELINE_VECTOR_PASS rows={len(rows)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
