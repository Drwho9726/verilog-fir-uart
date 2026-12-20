# verilog-fir-uart

[简体中文](README.md) | [English](README_EN.md)

[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-red.svg)](LICENSE)
[![Language: Verilog](https://img.shields.io/badge/Language-Verilog-blue.svg)](rtl/)
[![CI](https://github.com/Drwho9726/verilog-fir-uart/actions/workflows/ci.yml/badge.svg)](https://github.com/Drwho9726/verilog-fir-uart/actions/workflows/ci.yml)

本仓库发布一个 16 阶对称定点 FIR 与 8N1 UART TX/RX 的可综合 Verilog 实现；RTL 仿真与综合在本地 Icarus/Yosys 和 GitHub Actions 中真实运行，无上板、无实测。

两个独立的可综合模块：

- **16 阶对称定点 FIR**：Q1.14 系数、8 个乘法器（对称预加）、36 位累加器、输出饱和、1 周期延迟。
- **UART TX/RX**：8N1、可参数化 `CLKS_PER_BIT`、2 级同步、中心采样、帧错误标志。

配套：位精确 Python 参考模型、golden vectors、自检测试、Icarus 仿真、Yosys 综合、CI artifact。

## 快速开始

要求：Python 3.9+；Icarus Verilog 11+；Yosys 0.30+。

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

CI 在 Ubuntu 上安装 Icarus/Yosys，运行同样的仿真与综合，并把 `results/` 作为 artifact 上传。

## FIR 设计

- 16 阶、线性相位、对称系数：`c0..c7, c7..c0`。
- 系数 Q1.14；`sum(c) = 16384`，DC 增益 = 1。
- 对称预加：先算 `x[n-k] + x[n-(15-k)]`，再乘一个系数；8 个乘法器而不是 16 个。
- 数据 16 位有符号；累加器 36 位；右移 14 位后饱和到 16 位输出。
- 1 周期延迟；`sample_valid` 后可连续每周期输入一个样本。

### 系数

| tap | Q1.14 | 归一化 |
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

频响（Python FFT，量化系数；频率归一化到 Nyquist）：

| 指标 | 数值 |
|---|---:|
| 通带（0–0.15）最大偏差 | 0.00 dB |
| −3 dB 截止 | 0.152 |
| 阻带（≥0.30）最大增益 | −16.52 dB |

更完整的曲线见 `results/fir_response.csv`。

## UART 设计

- 8N1：1 个起始位、8 个数据位（LSB first）、1 个停止位。
- `CLKS_PER_BIT = clk_frequency / baud_rate`；发送/接收独立参数。
- TX：IDLE→START→DATA→STOP；`busy` 期间忽略新的 `valid`。
- RX：2 级同步器；检测起始位后等待半位到中心，之后每位中心采样；停止位为低时置 `frame_error`。
- 没有校验位、流控、FIFO；这些是明确的未实现功能。

## 验证结果

本地运行环境：Icarus Verilog 11.0、Yosys 0.71（YoWASP 构建）、Verilator 5.48（仅 lint）、Python 3.14.2。

| 项目 | 结果 |
|---|---|
| FIR 自检 | **FIR TEST PASSED (256 samples)** |
| UART 自检 | **UART TEST PASSED (6 bytes, nominal CPB=50/50, error CPB=50/51)** |
| Python 参考模型 | 9 项 pytest 全过 |
| Verilator lint | RTL 与 testbench 无 warning |
| Yosys 综合 | 见下表（`synth -noabc`，通用单元计数） |

FIR 测试向量：16 点单位冲激 + 240 点 chirp（0.01π–0.45π，含中段阶跃），共 256 点；每个输出与 Python 位精确模型逐样本比对。

UART 测试：6 个字节 `55 A3 00 FF 7E 81`；同时跑 0% 误差（50/50）和 +2% 误差（50/51）两对环回。

### Yosys 通用综合

| 模块 | cells | DFF | 说明 |
|---|---:|---:|---|
| `fir_filter` | 6,660 | 274 | 272 DFFE + 2 DFF；8 乘法器已映射为通用逻辑 |
| `uart_tx` | 177 | 33 | 12 DFFE + 19 DFF + 2 DFF（置位） |
| `uart_rx` | 300 | 43 | 21 DFFE + 19 DFF + 3 DFF（置位） |

这些是 `synth -noabc` 的通用单元计数，**不是**目标 FPGA 的 LUT/FF 数量，也不是时序收敛结果。完整日志见 `results/synth_*.txt`。

## 结果文件

| 文件 | 内容 |
|---|---|
| `results/fir_coefficients.csv` | 16 个 Q1.14 系数与归一化值 |
| `results/fir_response.csv` | 量化系数的频响（归一化频率 / dB） |
| `results/sim_fir.txt` | FIR testbench 的运行结果 |
| `results/sim_uart.txt` | UART testbench 的运行结果 |
| `results/synth_fir.txt` | Yosys FIR 综合日志与 `stat` |
| `results/synth_uart_tx.txt` | Yosys UART TX 综合日志与 `stat` |
| `results/synth_uart_rx.txt` | Yosys UART RX 综合日志与 `stat` |
| `vectors/fir_input.hex` / `fir_expected.hex` | testbench golden vectors |

## 仓库结构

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

## 边界

1. 只有 RTL 仿真与通用综合；**没有 FPGA 上板、没有实测、没有功耗/温度数据**。
2. 没有厂商综合/布局布线/时序约束；`stat` 的 cell 数不等于目标器件资源或时序。
3. FIR 系数固定为 16 阶、Q1.14；位宽/小数位可参数化，但系数集合固定。
4. UART 只有 8N1；没有校验、流控、FIFO、DMA 或多字节帧。
5. 2 级同步器降低亚稳态风险，但没有做完整的 CDC/MTBF 分析。
6. 本项目只包含 RTL 仿真与通用综合，不包含上板或实测数据；不得把仿真数字写成实测。

更详细的公式、位宽推导和验证协议见 [`docs/technical-report.md`](docs/technical-report.md)。

## 许可与引用

- 自有代码与文档：MIT + NO CLAUDE License (MITNC-1.0)（`LicenseRef-MITNC-1.0`），见 [LICENSE](LICENSE)。
- 第三方工具与文献：见 [NOTICE.md](NOTICE.md)。
- 引用信息：[CITATION.cff](CITATION.cff)；发布后可用 `.zenodo.json` 在 Zenodo 获取 DOI。
- 版本记录：[CHANGELOG.md](CHANGELOG.md)。
- 范围说明：[docs/SCOPE.md](docs/SCOPE.md)。

## 参考

1. IEEE Std 1364-2005, *IEEE Standard for Verilog Hardware Description Language*.
2. A. V. Oppenheim and R. W. Schafer, *Discrete-Time Signal Processing*, 3rd ed., Pearson, 2010.
3. Yosys Open SYnthesis Suite documentation: https://yosyshq.readthedocs.io/
4. Icarus Verilog documentation: https://steveicarus.github.io/iverilog/
