"""Bit-exact Python reference model for the 16-tap symmetric FIR.

The RTL uses Q1.14 coefficients (``FRAC_BITS = 14``), 16-bit signed samples and
16-bit saturated output.  This module mirrors that integer arithmetic exactly so
the Verilog testbench can compare against golden vectors.
"""

from __future__ import annotations

from pathlib import Path
from typing import Iterable, List, Sequence, Tuple

import numpy as np

DATA_WIDTH = 16
OUT_WIDTH = 16
FRAC_BITS = 14
TAPS = 16
HALF_TAPS = TAPS // 2

# Unique half of the symmetric 16-tap low-pass, Q1.14.
# Full coefficients: c0..c7, c7..c0; sum(full) == 2**14 (DC gain = 1).
COEFFS_Q14 = np.array([-57, -79, -70, 146, 725, 1642, 2623, 3262], dtype=np.int64)
FULL_COEFFS_Q14 = np.concatenate([COEFFS_Q14, COEFFS_Q14[::-1]])
FULL_COEFFS = FULL_COEFFS_Q14.astype(float) / (1 << FRAC_BITS)

MIN_SAMPLE = -(1 << (DATA_WIDTH - 1))
MAX_SAMPLE = (1 << (DATA_WIDTH - 1)) - 1
MIN_OUT = -(1 << (OUT_WIDTH - 1))
MAX_OUT = (1 << (OUT_WIDTH - 1)) - 1


def saturate(value: int, width: int) -> int:
    """Clamp an integer to a signed ``width``-bit range."""

    minimum = -(1 << (width - 1))
    maximum = (1 << (width - 1)) - 1
    if value < minimum:
        return minimum
    if value > maximum:
        return maximum
    return int(value)


def clip_sample(value: int) -> int:
    """Clamp an input sample to the 16-bit signed input range."""

    return saturate(int(value), DATA_WIDTH)


def fir_fixed_point(samples: Iterable[int]) -> np.ndarray:
    """Run the exact integer FIR used by the RTL.

    The history is shifted before the multiply-accumulate, so ``samples[0]`` is
    the newest sample for the first output.  Python's right shift on negative
    integers is arithmetic, matching Verilog ``>>>``.
    """

    history: List[int] = [0] * TAPS
    output: List[int] = []
    for sample in samples:
        value = clip_sample(int(sample))
        history = [value] + history[:-1]
        accumulator = 0
        for index in range(HALF_TAPS):
            pair_sum = history[index] + history[TAPS - 1 - index]
            accumulator += pair_sum * int(COEFFS_Q14[index])
        scaled = accumulator >> FRAC_BITS
        output.append(saturate(scaled, OUT_WIDTH))
    return np.asarray(output, dtype=np.int64)


def impulse_response() -> np.ndarray:
    """Response to an impulse of amplitude 2**FRAC_BITS (unity in Q1.14)."""

    samples = [1 << FRAC_BITS] + [0] * (TAPS - 1)
    return fir_fixed_point(samples)


def frequency_response(n_points: int = 4096) -> Tuple[np.ndarray, np.ndarray]:
    """Normalised magnitude response ``(freq_normalised, magnitude_db)``."""

    if n_points < 16:
        raise ValueError("n_points must be >= 16")
    spectrum = np.fft.rfft(FULL_COEFFS, n=n_points)
    frequency = np.fft.rfftfreq(n_points) * 2.0  # 0 .. 1 (1 = Nyquist)
    magnitude_db = 20.0 * np.log10(np.maximum(np.abs(spectrum), 1e-15))
    return frequency, magnitude_db


def make_test_vectors(n_sweep: int = 240) -> Tuple[np.ndarray, np.ndarray]:
    """Return ``(inputs, expected)`` for the RTL testbench.

    The sequence is a unity impulse followed by a chirp from 0.01*pi to 0.45*pi
    with a mid-sequence step.  The expected output is the exact fixed-point
    model, including the impulse tail.
    """

    if n_sweep < 32:
        raise ValueError("n_sweep must be >= 32")

    impulse = [1 << FRAC_BITS] + [0] * 15
    n = np.arange(n_sweep, dtype=float)
    f0, f1 = 0.01 * np.pi, 0.45 * np.pi
    phase = f0 * n + 0.5 * (f1 - f0) / max(1, n_sweep - 1) * n**2
    chirp = np.rint(12000.0 * np.sin(phase)).astype(np.int64)
    chirp[n >= n_sweep // 2] += 4000
    inputs = np.concatenate([np.asarray(impulse, dtype=np.int64), chirp])
    expected = fir_fixed_point(inputs)
    return inputs, expected


def write_hex(path: Path, values: Sequence[int]) -> None:
    """Write signed 16-bit values as 4-digit two's-complement hex lines."""

    path.parent.mkdir(parents=True, exist_ok=True)
    lines = [f"{int(value) & 0xFFFF:04x}" for value in values]
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_results(output_dir: Path, n_sweep: int = 240) -> None:
    """Generate vectors and CSV results used by the README and the RTL test."""

    output_dir = Path(output_dir)
    vectors_dir = output_dir.parent / "vectors"
    inputs, expected = make_test_vectors(n_sweep)
    write_hex(vectors_dir / "fir_input.hex", inputs)
    write_hex(vectors_dir / "fir_expected.hex", expected)

    rows = ["tap,coefficient_q14,coefficient"]
    for index, value in enumerate(FULL_COEFFS_Q14):
        rows.append(f"{index},{int(value)},{float(FULL_COEFFS[index]):.8f}")
    (output_dir / "fir_coefficients.csv").write_text("\n".join(rows) + "\n", encoding="utf-8")

    frequency, magnitude = frequency_response()
    response_rows = ["freq_normalized,magnitude_db"]
    for freq, value in zip(frequency, magnitude):
        response_rows.append(f"{float(freq):.6f},{float(value):.4f}")
    (output_dir / "fir_response.csv").write_text(
        "\n".join(response_rows) + "\n", encoding="utf-8"
    )
