#!/usr/bin/env python3
"""Reference G-topic filter, fundamental search and same-frame estimator."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import numpy as np
from scipy.signal import find_peaks, lfilter

FS_IN = 50_000_000.0
DECIMATION = 20
FS = FS_IN / DECIMATION
FFT_N = 8192
WARMUP = 16
INPUT_SAMPLES = (FFT_N + WARMUP) * DECIMATION
MAX_HARMONIC = 50


@dataclass(frozen=True)
class FrameIdentity:
    capture_id: int
    frame_id: int
    config_version: int


@dataclass
class Component:
    harmonic: int
    frequency_hz: float
    peak_mv: float
    phase_rad: float


@dataclass
class Measurement:
    identity: FrameIdentity
    f1_hz: float
    upp_mv: float
    urms_sample_mv: float
    urms_model_mv: float
    dc_mv: float
    components: list[Component]
    residual_rms_mv: float
    model_residual_warning: bool


def load_coefficients() -> np.ndarray:
    path = Path(__file__).resolve().parents[1] / "coeffs" / "g_r20_q17.txt"
    values = np.loadtxt(path, dtype=np.int64)
    if values.size != 321:
        raise ValueError("frozen FIR must contain 321 coefficients")
    return values.astype(np.float64) / (1 << 17)


def filter_decimate(samples: np.ndarray) -> np.ndarray:
    """Match the direct R20 FIR frame convention used by the PL adapter."""
    if samples.size != INPUT_SAMPLES:
        raise ValueError(f"expected {INPUT_SAMPLES} input samples")
    y = lfilter(load_coefficients(), [1.0], samples.astype(np.float64))
    decimated = y[DECIMATION - 1 :: DECIMATION]
    if decimated.size != FFT_N + WARMUP:
        raise RuntimeError("unexpected decimated frame length")
    return decimated[WARMUP:].copy()


def _coarse_spectrum(x: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    centered = x - np.mean(x)
    window = np.hanning(x.size)
    spec = np.fft.rfft(centered * window)
    amp = 2.0 * np.abs(spec) / np.sum(window)
    freq = np.fft.rfftfreq(x.size, 1.0 / FS)
    return freq, amp


def fundamental_candidate(x: np.ndarray) -> tuple[float, list[int]]:
    freq, amp = _coarse_spectrum(x)
    band = (freq >= 10_000.0) & (freq <= 500_000.0)
    indexes = np.flatnonzero(band)
    local_peaks, _ = find_peaks(amp[indexes])
    peaks = indexes[local_peaks]
    endpoint_peaks: list[int] = []
    if indexes.size >= 2 and amp[indexes[0]] >= amp[indexes[1]]:
        endpoint_peaks.append(int(indexes[0]))
    if indexes.size >= 2 and amp[indexes[-1]] >= amp[indexes[-2]]:
        endpoint_peaks.append(int(indexes[-1]))
    if endpoint_peaks:
        peaks = np.unique(np.concatenate((peaks, np.asarray(endpoint_peaks, dtype=int))))
    if peaks.size == 0:
        peaks = indexes[np.argsort(amp[indexes])[-8:]]
    peaks = peaks[np.argsort(amp[peaks])[-12:]]
    strongest = max(float(amp[peaks].max()), 1e-12)
    peaks = np.asarray([p for p in peaks if amp[p] >= strongest * 0.01], dtype=int)

    candidates: list[float] = []
    bin_hz = FS / FFT_N
    for p in peaks:
        fp = freq[p]
        # Do not truncate the maximum candidate harmonic from a bin-centre
        # estimate.  A 30 kHz component can occupy the 29.9 kHz bin; integer
        # floor division would then omit h=3 and lose the 10 kHz fundamental.
        for h in range(1, MAX_HARMONIC + 1):
            f0 = fp / h
            if 10_000.0 - bin_hz <= f0 <= 500_000.0 + bin_hz:
                candidates.append(float(np.clip(f0, 10_000.0, 500_000.0)))
    if not candidates:
        raise ValueError("no fundamental candidate")

    best_f = candidates[0]
    best_score = -np.inf
    best_harmonics: list[int] = [1]
    for f0 in candidates:
        k1 = int(round(f0 / bin_hz))
        if k1 <= 0 or k1 >= amp.size or amp[k1] < strongest * 0.008:
            continue
        explained = 0.0
        harmonic_energy: list[tuple[float, int]] = []
        hmax = min(int(500_000.0 // f0), MAX_HARMONIC)
        for h in range(1, hmax + 1):
            k = int(round(h * f0 / bin_hz))
            if 1 <= k < amp.size:
                value = float(np.max(amp[max(1, k - 1) : min(amp.size, k + 2)]))
                if value >= strongest * 0.008:
                    energy = value * value
                    explained += energy
                    harmonic_energy.append((energy, h))
        # A valid lower fundamental is allowed to have many absent harmonics.  The
        # contest signal contains only one or two harmonics, so penalising every
        # absent integer multiple would incorrectly promote a stronger 3rd/4th
        # harmonic to the fundamental.
        score = explained
        # Adjacent low-frequency candidates can explain the same bins because
        # each prediction searches a three-bin neighbourhood.  Break an energy
        # tie toward the lower candidate so a weak real fundamental is retained
        # when a much stronger high-order harmonic is also present.
        tied = np.isclose(score, best_score, rtol=1e-12, atol=1e-12)
        if (score > best_score and not tied) or (tied and f0 < best_f):
            best_score = score
            best_f = f0
            ordered = sorted(harmonic_energy, reverse=True)
            chosen = [1]
            for _, harmonic in ordered:
                if harmonic not in chosen:
                    chosen.append(harmonic)
                if len(chosen) == 3:
                    break
            best_harmonics = sorted(chosen)
    if 1 not in best_harmonics:
        best_harmonics.insert(0, 1)
    return best_f, best_harmonics[:3]


def _correlation_score(x: np.ndarray, f0: float, harmonics: list[int]) -> float:
    n = np.arange(x.size, dtype=np.float64)
    centered = x - np.mean(x)
    score = 0.0
    for h in harmonics:
        phase = 2.0 * np.pi * h * f0 * n / FS
        c = float(centered @ np.cos(phase))
        s = float(centered @ np.sin(phase))
        score += c * c + s * s
    return score


def refine_frequency(x: np.ndarray, coarse_hz: float, harmonics: list[int]) -> float:
    # Near the 500 kHz search-band boundary the largest in-band FFT bin may be
    # almost two bins below the true tone.  Start with a two-bin bracket so the
    # fine search is not artificially clipped by the display/search boundary.
    span = 2.0 * FS / FFT_N
    center = coarse_hz
    for points in (33, 25, 17):
        grid = np.linspace(center - span, center + span, points)
        scores = np.asarray([_correlation_score(x, f, harmonics) for f in grid])
        idx = int(np.argmax(scores))
        center = float(grid[idx])
        span = float(grid[1] - grid[0])
    return center


def joint_fit(x: np.ndarray, f1_hz: float, harmonics: list[int]) -> tuple[float, list[Component], np.ndarray]:
    n = np.arange(x.size, dtype=np.float64)
    columns = [np.ones(x.size, dtype=np.float64)]
    for h in harmonics:
        phase = 2.0 * np.pi * h * f1_hz * n / FS
        columns.extend((np.sin(phase), np.cos(phase)))
    matrix = np.column_stack(columns)
    coeff, _, _, _ = np.linalg.lstsq(matrix, x, rcond=None)
    fitted = matrix @ coeff
    components: list[Component] = []
    for i, h in enumerate(harmonics):
        sin_c = float(coeff[1 + 2 * i])
        cos_c = float(coeff[2 + 2 * i])
        components.append(
            Component(
                harmonic=h,
                frequency_hz=h * f1_hz,
                peak_mv=float(np.hypot(sin_c, cos_c)),
                phase_rad=float(np.arctan2(cos_c, sin_c)),
            )
        )
    return float(coeff[0]), components, fitted


def measure(x_mv: np.ndarray, identity: FrameIdentity) -> Measurement:
    if x_mv.size != FFT_N:
        raise ValueError("analysis frame must contain 8192 samples")
    coarse, harmonics = fundamental_candidate(x_mv)
    refined = refine_frequency(x_mv, coarse, harmonics)
    dc, components, fitted = joint_fit(x_mv, refined, harmonics)
    residual = x_mv - fitted

    phase = np.linspace(0.0, 2.0 * np.pi, 4096, endpoint=False)
    reconstructed = np.full(phase.size, dc, dtype=np.float64)
    for component in components:
        reconstructed += component.peak_mv * np.sin(component.harmonic * phase + component.phase_rad)
    upp = float(np.max(reconstructed) - np.min(reconstructed))
    urms_sample = float(np.sqrt(np.mean(x_mv * x_mv)))
    urms_model = float(np.sqrt(dc * dc + sum(c.peak_mv * c.peak_mv / 2.0 for c in components)))
    residual_rms = float(np.sqrt(np.mean(residual * residual)))
    return Measurement(
        identity=identity,
        f1_hz=refined,
        upp_mv=upp,
        urms_sample_mv=urms_sample,
        urms_model_mv=urms_model,
        dc_mv=dc,
        components=components,
        residual_rms_mv=residual_rms,
        model_residual_warning=abs(urms_sample - urms_model) > 2.0,
    )
