# 技术报告：16 阶对称 FIR 与 UART TX/RX

- **范围**：16 阶对称定点 FIR 与 8N1 UART TX/RX 的可综合 RTL、testbench 与综合。
- **结果级别**：RTL 仿真（Icarus）+ 通用综合（Yosys）；**没有上板、没有实测、没有时序收敛**。
- **复现**：`python scripts/gen_vectors.py` → `iverilog`/`vvp` → `yosys`；CI 自动执行同样流程。

---

## 0. 摘要

本报告记录两个独立的可综合模块：

1. **16 阶对称定点 FIR**：Q1.14 系数、8 个乘法器、36 位累加器、16 位饱和输出、1 周期延迟。256 点冲激 + 扫频向量与 Python 位精确模型逐样本一致。
2. **UART TX/RX**：8N1、可参数化 `CLKS_PER_BIT`、2 级同步、中心采样、帧错误标志。6 字节环回在 0% 和 +2% 波特率误差下均通过。

本地验证：Icarus Verilog 11.0 仿真通过；Verilator 5.48 lint 无 warning；Yosys 0.71（YoWASP）通用综合得到 cell/DFF 计数。CI 在 Ubuntu 上重复 Icarus/Yosys 并把 `results/` 作为 artifact。

---

## 1. FIR 设计

### 1.1 差分方程与对称性

16 阶线性相位 FIR：

\[
y[n]=\sum_{k=0}^{15} c_k x[n-k],\qquad c_k=c_{15-k}
\]

把对称项合并：

\[
y[n]=\sum_{k=0}^{7} c_k\left(x[n-k]+x[n-(15-k)]\right)
\]

这样只需要 8 个乘法器；加法器/寄存器数量不变，但乘法器是 FPGA DSP 的主要资源，因此这是有意义的优化。

### 1.2 系数与定点格式

用 16 阶 Hamming 窗低通（截止 0.2×Nyquist）设计浮点系数，量化为 Q1.14：

\[
c_k^{Q}=\operatorname{round}(c_k\cdot 2^{14})
\]

然后强制对称，并调整中心系数使 `sum(c_k^Q) = 16384`，即 DC 增益精确为 1。最终系数：

```text
tap:   0   1   2   3    4     5     6     7     8     9    10   11   12  13  14  15
Q14: -57 -79 -70 146  725  1642  2623  3262  3262  2623 1642 725 146 -70 -79 -57
```

- 数据：16 位有符号（−32768..32767）。
- 系数：16 位有符号，Q1.14。
- 对称预加：17 位有符号。
- 乘积：33 位有符号。
- 8 个乘积相加：36 位有符号（+3 位）。
- 右移 14 位（算术），饱和到 16 位输出。

### 1.3 频响

对量化系数做 FFT（频率归一化到 Nyquist）：

| 指标 | 数值 |
|---|---:|
| 通带（0–0.15）最大偏差 | 0.00 dB |
| −3 dB 截止 | 0.152 |
| 阻带（≥0.30）最大增益 | −16.52 dB |

这不是高性能滤波器（16 阶、固定系数），但足以展示对称优化、定点位宽和位精确验证。

### 1.4 RTL 结构

- `history[0..15]` 移位寄存器；`sample_valid` 时左移并写入新样本。
- 生成块对 `k=0..7` 计算 `pair_sum[k] = history[k] + history[15-k]`，乘 `coefficient(k)`。
- 组合逻辑累加 8 个乘积；`scaled = accumulator >>> 14`。
- `sample_valid_d` 延迟一拍；在下一拍把 `scaled` 饱和后写入 `sample_out`，同时拉高 `sample_out_valid`。
- 异步复位清零 history、输出和 valid。

### 1.5 延迟与吞吐

- 延迟：1 个时钟（`sample_valid` 到 `sample_out_valid`）。
- 吞吐：1 样本/时钟；`sample_valid` 可连续为高。

---

## 2. UART 设计

### 2.1 帧格式

8N1：空闲高；起始位 0；8 个数据位 LSB first；停止位 1。

位时间：

\[
T_{\mathrm{bit}}=\texttt{CLKS\_PER\_BIT}\cdot T_{\mathrm{clk}}
\]

例如 50 MHz、115200 baud：`CLKS_PER_BIT = 434`。

### 2.2 TX 状态机

```text
IDLE --valid--> START --CPB--> DATA(bit0..bit7, 每 bit CPB) --> STOP --CPB--> IDLE
```

- IDLE：`tx=1`、`busy=0`；`valid` 时锁存 `data`，进入 START。
- START：`tx=0`，保持 CPB 个时钟。
- DATA：`tx=data_reg[bit_index]`，每 CPB 个时钟切换下一位。
- STOP：`tx=1`，保持 CPB 个时钟；结束后 `busy=0`。

### 2.3 RX 状态机

```text
IDLE --rx 低--> START --CPB/2--> DATA(每位 CPB 中心采样) --> STOP --CPB--> IDLE
```

- `rx` 先经过 2 级同步器，降低亚稳态风险。
- 检测到起始位后等待 `CPB/2` 到起始位中心；若不是低电平则判为假起始，回 IDLE。
- 之后每 `CPB` 个时钟采样一次，正好落在每位中心。
- 停止位采样为高：`data_out` 更新，`valid` 拉高一拍；为低：`frame_error=1`，`valid=0`。

### 2.4 波特率误差

测试同时跑两对环回：

- 标称：TX 50、RX 50；
- 误差：TX 50、RX 51（+2%）。

6 个字节 `55 A3 00 FF 7E 81` 均通过。2% 误差在 10 位帧内累积约 0.2 位，仍在中心采样容限内；这不是完整的波特率容限分析。

---

## 3. 验证

### 3.1 Python 参考模型

`src/verilog_fir_uart/fir_reference.py` 位精确复现 RTL：

- 同样的 Q1.14 系数、17 位对称预加、33 位乘积、36 位累加、算术右移 14、16 位饱和。
- 生成 `vectors/fir_input.hex` 和 `vectors/fir_expected.hex`：16 点单位冲激 + 240 点 chirp（0.01π–0.45π，中段加阶跃），共 256 点。
- 9 项 pytest：对称性、DC 增益、冲激响应、常数输入、饱和、向量生成、频响形状、非法输入。

### 3.2 FIR testbench

`tb/tb_fir.v`：

- `$readmemh` 读取输入/期望向量；
- 复位后逐样本驱动 `sample_in`/`sample_valid`；
- 等待 `sample_out_valid`，与期望值逐样本比较；
- 任何不一致累计错误；错误 > 0 时 `$fatal` 使仿真失败。

本次运行：

```text
FIR TEST PASSED (256 samples)
```

### 3.3 UART testbench

`tb/tb_uart.v`：

- 同时实例化标称（50/50）和误差（50/51）两对 TX/RX；
- 同一组 6 个字节并行发送；
- 每个字节等待 `rx_valid`，检查数据和 `frame_error`；
- 任何不一致 `$fatal`。

本次运行：

```text
UART TEST PASSED (6 bytes, nominal CPB=50/50, error CPB=50/51)
```

### 3.4 Lint 与综合

Verilator 5.48：

```bash
verilator_bin --lint-only -Wall -Wno-fatal --top-module tb_fir rtl/fir_filter.v tb/tb_fir.v
verilator_bin --lint-only -Wall -Wno-fatal --top-module tb_uart rtl/uart_tx.v rtl/uart_rx.v tb/tb_uart.v
```

无 warning。

Yosys 0.71（`synth -noabc; stat`）：

| 模块 | cells | DFF | 主要构成 |
|---|---:|---:|---|
| `fir_filter` | 6,660 | 274 | 2747 AND、272 DFFE、2 DFF、32 MUX、56 NOT、1121 OR、2430 XOR |
| `uart_tx` | 177 | 33 | 37 AND、12 DFFE、19 DFF、2 DFF(set)、44 MUX、16 NOT、30 OR、17 XOR |
| `uart_rx` | 300 | 43 | 67 AND、21 DFFE、19 DFF、3 DFF(set)、85 MUX、31 NOT、55 OR、19 XOR |

FIR 综合时 Yosys 提示 `history` 被替换为寄存器列表（16 个寄存器），这是预期行为。

**重要**：`synth -noabc` 是通用单元计数，不是目标 FPGA 的 LUT/FF 数量；没有厂商时序库、约束或静态时序分析。CI 用原生 Yosys 重复同样的综合步骤。

### 3.5 CI

`.github/workflows/ci.yml` 在 Ubuntu 上：

1. 安装 Python 依赖，跑 Ruff + pytest；
2. 安装 `iverilog`/`yosys`；
3. 生成 vectors；
4. 跑 FIR/UART 仿真；
5. 跑三个 Yosys 综合；
6. 上传 `results/`（仿真 log、综合 log、系数/频响 CSV）。

CI 日志就是“脚本真实运行”的证据；本地运行结果已提交在 `results/`。

---

## 4. 局限

1. 只有 RTL 仿真和通用综合；没有上板、没有实测、没有功耗/温度数据。
2. 没有厂商综合/布局布线/时序约束；cell 数不等于目标器件资源或时序。
3. FIR 系数固定为 16 阶、Q1.14；位宽/小数位可参数化，但系数集合固定，不能在线重载。
4. UART 只有 8N1；没有校验、流控、FIFO、DMA 或多字节帧。
5. 2 级同步器降低亚稳态风险，但没有做完整的 CDC/MTBF 分析。
6. 波特率误差只测了 +2%；没有做全范围容限扫描或温度/时钟抖动分析。
7. 本项目只包含 RTL 仿真与通用综合，不包含上板或实测数据。

---

## 5. 复现

```bash
python -m venv .venv
# Windows: .venv\Scripts\activate
# macOS/Linux: source .venv/bin/activate
python -m pip install -e ".[dev]"
python scripts/gen_vectors.py
python -m pytest -q

mkdir -p build
iverilog -g2012 -o build/sim_fir rtl/fir_filter.v tb/tb_fir.v
vvp build/sim_fir | tee results/sim_fir.txt

iverilog -g2012 -o build/sim_uart rtl/uart_tx.v rtl/uart_rx.v tb/tb_uart.v
vvp build/sim_uart | tee results/sim_uart.txt

yosys -p "read_verilog -sv rtl/fir_filter.v; synth -top fir_filter -noabc; stat" \
  | tee results/synth_fir.txt
yosys -p "read_verilog -sv rtl/uart_tx.v; synth -top uart_tx -noabc; stat" \
  | tee results/synth_uart_tx.txt
yosys -p "read_verilog -sv rtl/uart_rx.v; synth -top uart_rx -noabc; stat" \
  | tee results/synth_uart_rx.txt
```

本地环境：Python 3.14.2、Icarus Verilog 11.0、Yosys 0.71（YoWASP）、Verilator 5.48。

---

## 6. 参考

1. IEEE Std 1364-2005, *IEEE Standard for Verilog Hardware Description Language*.
2. A. V. Oppenheim and R. W. Schafer, *Discrete-Time Signal Processing*, 3rd ed., Pearson, 2010.
3. Yosys Open SYnthesis Suite documentation: https://yosyshq.readthedocs.io/
4. Icarus Verilog documentation: https://steveicarus.github.io/iverilog/
5. Verilator documentation: https://www.veripool.org/verilator/
