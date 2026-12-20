# verilog-fir-uart

[简体中文](README.md) | English

[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-red.svg)](LICENSE)
[![Language: Verilog](https://img.shields.io/badge/Language-Verilog-blue.svg)](rtl/)
[![CI](https://github.com/Drwho9726/verilog-fir-uart/actions/workflows/ci.yml/badge.svg)](https://github.com/Drwho9726/verilog-fir-uart/actions/workflows/ci.yml)

A reproducible release of a synthesizable 16-tap symmetric fixed-point FIR and an 8N1 UART TX/RX, with self-checking tests, Icarus simulation, Yosys synthesis and CI. RTL simulation/synthesis only; no board bring-up or measurement.

Two independent synthesizable modules:

- **16-tap symmetric fixed-point FIR**: Q1.14 coefficients, 8 multipliers (symmetric pre-add), 36-bit accumulator, saturated output, 1-cycle latency.
- **UART TX/RX**: 8N1, parameterisable `CLKS_PER_BIT`, 2-flop synchroniser, mid-bit sampling, framing-error flag.

Plus a bit-exact Python reference model, golden vectors, self-checking testbenches, Icarus simulation, Yosys synthesis and a CI artifact.

## Quick start

Requires Python 3.9+, Icarus Verilog 11+, Yosys 0.30+.

```bash
git clone https://github.com/Drwho9726/verilog-fir-uart.git
cd verilog-fir-uart

python -m venv .venv
# Windows PowerShell: .venv\Scripts\Activate.ps1
# macOS / Linux: source .venv/bin/activate
python -m pip install -e ".[dev]"
python scripts/gen_vectors.py
python -m pytest -q

mkdir -p build
iverilog -g2012 -o build/sim_fir rtl/fir_filter.v tb/tb_fir.v
vvp build/sim_fir

iverilog -g2012 -o build/sim_uart rtl/uart_tx.v rtl/uart_rx.v tb/tb_uart.v
vvp build/sim_uart

yosys -p "read_verilog -sv rtl/fir_filter.v; synth -top fir_filter -noabc; stat"
```

CI installs Icarus/Yosys on Ubuntu, runs the same simulations and synthesis, and uploads `results/` as an artifact.

## FIR design

- 16 taps, linear phase, symmetric coefficients: `c0..c7, c7..c0`.
- Q1.14 coefficients; `sum(c) = 16384`, so DC gain = 1.
- Symmetric pre-add: compute `x[n-k] + x[n-(15-k)]` before multiplication; 8 multipliers instead of 16.
- 16-bit signed data; 36-bit accumulator; arithmetic right shift by 14; saturate to 16-bit output.
- 1-cycle latency; one sample per clock after `sample_valid`.

### Coefficients

| Tap | Q1.14 | Normalised |
|---:|---:|---:|
| 0 | -57 | -0.003479 |
| 1 | -79 | -0.004821 |
| 2 | -70 | -0.004272 |
| 3 | 146 | 0.008911 |
| 4 | 725 | 0.044250 |
| 5 | 1642 | 0.100220 |
| 6 | 2623 | 0.160095 |
| 7 | 3262 | 0.199097 |
| 8 | 3262 | 0.199097 |
| 9 | 2623 | 0.160095 |
| 10 | 1642 | 0.100220 |
| 11 | 725 | 0.044250 |
| 12 | 146 | 0.008911 |
| 13 | -70 | -0.004272 |
| 14 | -79 | -0.004821 |
| 15 | -57 | -0.003479 |

Frequency response (Python FFT of the quantised coefficients; frequency normalised to Nyquist):

| Metric | Value |
|---|---:|
| Passband (0–0.15) max deviation | 0.00 dB |
| −3 dB cutoff | 0.152 |
| Stopband (≥0.30) max gain | −16.52 dB |

Full curve: `results/fir_response.csv`.

## UART design

- 8N1: 1 start bit, 8 data bits (LSB first), 1 stop bit.
- `CLKS_PER_BIT = clk_frequency / baud_rate`; independent TX/RX parameters.
- TX: IDLE→START→DATA→STOP; new `valid` is ignored while `busy`.
- RX: 2-flop synchroniser; waits half a bit to the start-bit centre, then samples every bit at its centre; a low stop bit sets `frame_error`.
- No parity, flow control or FIFO; these are explicitly not implemented.

## Verification results

Local environment: Icarus Verilog 11.0, Yosys 0.71 (YoWASP build), Verilator 5.48 (lint only), Python 3.14.2.

| Item | Result |
|---|---|
| FIR self-check | **FIR TEST PASSED (256 samples)** |
| UART self-check | **UART TEST PASSED (6 bytes, nominal CPB=50/50, error CPB=50/51)** |
| Python reference model | 9 pytest tests pass |
| Verilator lint | RTL and testbenches: no warnings |
| Yosys synthesis | see table below (`synth -noabc`, generic cell counts) |

FIR vectors: 16-point unit impulse + 240-point chirp (0.01π–0.45π with a mid-sequence step), 256 samples total; every output is compared bit-exactly with the Python model.

UART test: six bytes `55 A3 00 FF 7E 81`; runs both 0% error (50/50) and +2% error (50/51) loopback pairs.

### Yosys generic synthesis

| Module | Cells | DFF | Note |
|---|---:|---:|---|
| `fir_filter` | 6,660 | 274 | 272 DFFE + 2 DFF; the 8 multipliers are mapped to generic logic |
| `uart_tx` | 177 | 33 | 12 DFFE + 19 DFF + 2 DFF (set) |
| `uart_rx` | 300 | 43 | 21 DFFE + 19 DFF + 3 DFF (set) |

These are `synth -noabc` generic cell counts, **not** target-FPGA LUT/FF counts and **not** timing closure. Full logs: `results/synth_*.txt`.

## Result files

| File | Content |
|---|---|
| `results/fir_coefficients.csv` | 16 Q1.14 coefficients and normalised values |
| `results/fir_response.csv` | Quantised-coefficient frequency response (normalised frequency / dB) |
| `results/sim_fir.txt` | FIR testbench run |
| `results/sim_uart.txt` | UART testbench run |
| `results/synth_fir.txt` | Yosys FIR synthesis log and `stat` |
| `results/synth_uart_tx.txt` | Yosys UART TX synthesis log and `stat` |
| `results/synth_uart_rx.txt` | Yosys UART RX synthesis log and `stat` |
| `vectors/fir_input.hex` / `fir_expected.hex` | testbench golden vectors |

## Repository layout

```text
verilog-fir-uart/
├── .github/workflows/ci.yml
├── docs/
│   ├── SCOPE.md
│   └── technical-report.md
├── rtl/
│   ├── fir_filter.v
│   ├── uart_tx.v
│   └── uart_rx.v
├── tb/
│   ├── tb_fir.v
│   └── tb_uart.v
├── scripts/gen_vectors.py
├── src/verilog_fir_uart/
│   ├── __init__.py
│   └── fir_reference.py
├── tests/test_fir_reference.py
├── vectors/
├── results/
├── CITATION.cff
├── CONTRIBUTING.md
├── LICENSE
├── NOTICE.md
├── README.md / README_EN.md
├── pyproject.toml
└── .zenodo.json
```

## Boundaries

1. RTL simulation and generic synthesis only; **no FPGA board, no measurement, no power/temperature data**.
2. No vendor synthesis/place-and-route/timing constraints; `stat` cell counts are not target-device resources or timing.
3. FIR coefficients are fixed at 16 taps / Q1.14; widths and fractional bits are parameterisable, but the coefficient set is fixed.
4. UART is 8N1 only; no parity, flow control, FIFO, DMA or multi-byte framing.
5. The 2-flop synchroniser reduces metastability risk, but no full CDC/MTBF analysis is included.
6. This release contains RTL simulation and generic synthesis only; no board bring-up or measurements are included.

Detailed formulas, width derivation and verification protocol: [`docs/technical-report.md`](docs/technical-report.md).

## License and citation

- First-party code and documentation: MIT + NO CLAUDE License (MITNC-1.0) (`LicenseRef-MITNC-1.0`), see [LICENSE](LICENSE).
- Third-party tools and references: see [NOTICE.md](NOTICE.md).
- Citation metadata: [CITATION.cff](CITATION.cff); `.zenodo.json` is ready for a Zenodo DOI after release.
- Changelog: [CHANGELOG.md](CHANGELOG.md).
- Scope: [docs/SCOPE.md](docs/SCOPE.md).

## References

1. IEEE Std 1364-2005, *IEEE Standard for Verilog Hardware Description Language*.
2. A. V. Oppenheim and R. W. Schafer, *Discrete-Time Signal Processing*, 3rd ed., Pearson, 2010.
3. Yosys Open SYnthesis Suite documentation: https://yosyshq.readthedocs.io/
4. Icarus Verilog documentation: https://steveicarus.github.io/iverilog/
