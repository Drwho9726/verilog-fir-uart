"""Python reference model and vector generator for verilog-fir-uart."""

from .fir_reference import (
    COEFFS_Q14,
    FULL_COEFFS,
    FULL_COEFFS_Q14,
    TAPS,
    fir_fixed_point,
    frequency_response,
    impulse_response,
    make_test_vectors,
    saturate,
    write_hex,
    write_results,
)

__all__ = [
    "COEFFS_Q14",
    "FULL_COEFFS",
    "FULL_COEFFS_Q14",
    "TAPS",
    "fir_fixed_point",
    "frequency_response",
    "impulse_response",
    "make_test_vectors",
    "saturate",
    "write_hex",
    "write_results",
]

__version__ = "0.1.0"
