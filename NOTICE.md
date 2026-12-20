# 第三方组件与工具说明

本仓库的自有 RTL、testbench 和 Python 参考模型以 [MIT + NO CLAUDE License (MITNC-1.0)](LICENSE)（`LicenseRef-MITNC-1.0`）发布。以下工具不随仓库打包，由用户/CI 自行安装。

## Python 依赖

| 组件 | 用途 | 许可证 | 链接 |
|---|---|---|---|
| NumPy | 参考模型、FFT 频响、向量生成 | BSD-3-Clause | https://numpy.org/ |
| pytest | Python 参考模型测试 | MIT | https://pytest.org/ |
| Ruff | Python 静态检查 | MIT | https://docs.astral.sh/ruff/ |

## HDL 工具（仅 CI / 本地验证）

| 工具 | 用途 | 许可证 | 链接 |
|---|---|---|---|
| Icarus Verilog | RTL 仿真 + 自检测试 | GPL-2.0 | https://github.com/steveicarus/iverilog |
| Yosys | 通用综合与资源统计 | ISC | https://github.com/YosysHQ/yosys |
| Verilator（本地 lint） | RTL 语法/位宽检查 | LGPL-3.0 / Artistic-2.0 | https://www.veripool.org/verilator/ |

这些工具不包含在本仓库中；CI 通过 `apt-get` 安装 Icarus 和 Yosys。若再分发工具本身，请遵守其许可证。

## 代码与文献

- RTL 为独立实现，未复制第三方 RTL。
- FIR 系数由 Python `numpy`/`scipy` 设计的窗函数低通量化而来；仓库只保存量化后的 Q1.14 整数系数。
- UART 为常规 8N1 结构，无第三方 IP。
- 不包含任何厂商 FPGA 原语、约束文件或 Bitstream。

## 商标

文中出现的工具与厂商名称仅用于技术说明，商标归各自权利人所有。本项目与 Xilinx、Intel/Altera、Lattice、Icarus、Yosys、Verilator 等无关联。
