#!/usr/bin/env python3
"""Generate golden FIR vectors and CSV results.

Usage
-----
    python scripts/gen_vectors.py

Writes:
    vectors/fir_input.hex
    vectors/fir_expected.hex
    results/fir_coefficients.csv
    results/fir_response.csv

The vectors are consumed by tb/tb_fir.v; the CSVs are the evidence for the
README's coefficient and frequency-response tables.
"""

from __future__ import annotations

from pathlib import Path

from verilog_fir_uart import write_results

ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    results = ROOT / "results"
    results.mkdir(parents=True, exist_ok=True)
    write_results(results, n_sweep=240)

    input_lines = (ROOT / "vectors" / "fir_input.hex").read_text(encoding="utf-8").splitlines()
    expected_text = (ROOT / "vectors" / "fir_expected.hex").read_text(encoding="utf-8")
    expected_lines = expected_text.splitlines()
    print("verilog-fir-uart v0.1.0")
    print(f"  input vectors:  {len(input_lines)}")
    print(f"  expected vectors: {len(expected_lines)}")
    print(f"  coefficients:   {results / 'fir_coefficients.csv'}")
    print(f"  response:       {results / 'fir_response.csv'}")
    print("next: iverilog -g2012 -o sim_fir rtl/fir_filter.v tb/tb_fir.v && vvp sim_fir")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
