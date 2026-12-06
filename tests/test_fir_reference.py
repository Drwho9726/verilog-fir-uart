from pathlib import Path

import numpy as np
import pytest

from verilog_fir_uart.fir_reference import (
    COEFFS_Q14,
    FULL_COEFFS_Q14,
    TAPS,
    fir_fixed_point,
    frequency_response,
    make_test_vectors,
    saturate,
    write_hex,
    write_results,
)


def test_coefficients_are_symmetric_and_unity_dc_gain() -> None:
    assert len(COEFFS_Q14) == TAPS // 2
    assert np.array_equal(FULL_COEFFS_Q14, FULL_COEFFS_Q14[::-1])
    assert int(FULL_COEFFS_Q14.sum()) == 1 << 14


def test_impulse_response_equals_coefficients() -> None:
    samples = [1 << 14] + [0] * 31
    output = fir_fixed_point(samples)
    assert np.array_equal(output[:TAPS], FULL_COEFFS_Q14)


def test_constant_input_has_unity_gain() -> None:
    samples = [1000] * 64
    output = fir_fixed_point(samples)
    assert np.all(output[32:] == 1000)


def test_saturation_limits() -> None:
    assert saturate(40000, 16) == 32767
    assert saturate(-40000, 16) == -32768
    assert saturate(0, 16) == 0


def test_input_samples_are_clipped() -> None:
    output = fir_fixed_point([40000] * 32)
    assert np.all(output >= -32768)
    assert np.all(output <= 32767)


def test_vector_generation() -> None:
    inputs, expected = make_test_vectors(n_sweep=64)
    assert inputs.shape == expected.shape
    assert inputs.size == 16 + 64
    assert inputs[0] == 1 << 14


def test_write_hex_and_results(tmp_path: Path) -> None:
    hex_path = tmp_path / "values.hex"
    write_hex(hex_path, [0, 1, -1, 32767, -32768])
    assert hex_path.read_text(encoding="utf-8").splitlines() == [
        "0000",
        "0001",
        "ffff",
        "7fff",
        "8000",
    ]

    results = tmp_path / "results"
    results.mkdir()
    write_results(results, n_sweep=64)
    input_lines = (tmp_path / "vectors" / "fir_input.hex").read_text(encoding="utf-8")
    assert len(input_lines.splitlines()) == 80
    assert (results / "fir_coefficients.csv").exists()
    assert (results / "fir_response.csv").exists()


def test_frequency_response_shape() -> None:
    frequency, magnitude = frequency_response(1024)
    assert frequency.shape == magnitude.shape
    assert frequency[0] == 0.0
    assert abs(magnitude[0]) < 1e-9
    assert magnitude[-1] < -10.0


def test_invalid_inputs() -> None:
    with pytest.raises(ValueError):
        frequency_response(4)
    with pytest.raises(ValueError):
        make_test_vectors(8)
