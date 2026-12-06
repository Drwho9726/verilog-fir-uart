# Contributing

这个仓库是一个小型数字设计实验，优先保证“RTL 可仿真、testbench 自检、综合可复现”。

## 环境

- Python 3.9+（参考模型/向量生成）
- Icarus Verilog 11+（仿真）
- Yosys 0.30+（综合）
- 可选：Verilator 5+（lint）

```bash
python -m venv .venv
# Windows: .venv\Scripts\activate
# macOS/Linux: source .venv/bin/activate
python -m pip install -e ".[dev]"
python scripts/gen_vectors.py
```

## 仿真与综合

```bash
iverilog -g2012 -o build/sim_fir rtl/fir_filter.v tb/tb_fir.v
vvp build/sim_fir

iverilog -g2012 -o build/sim_uart rtl/uart_tx.v rtl/uart_rx.v tb/tb_uart.v
vvp build/sim_uart

yosys -p "read_verilog -sv rtl/fir_filter.v; synth -top fir_filter; stat"
```

## 代码风格

- Verilog-2001/2005，`default_nettype none`；
- 时钟域只在 `posedge clk`，异步复位只在 `posedge rst`；
- 组合逻辑用 `always @*`，时序逻辑用非阻塞赋值；
- 位宽显式扩展，避免隐式截断；新增逻辑请先用 Verilator `--lint-only -Wall`；
- testbench 必须自检（`$fatal` 失败），不能只打印波形。

## 证据红线

1. 仿真结果必须由 testbench 真实运行产出；不能手改 log 或 vectors。
2. 不得声称已上板/实测；没有硬件就写 `simulated`。
3. Yosys `stat` 只是通用单元计数，不等于目标 FPGA 的时序/资源结果；不要把它包装成时序收敛。
4. 不写未实现的功能；局限必须写进 README 或技术报告。
5. 不回填 commit 日期、不刷 star、不买 commit。

## 隐私

- 不提交真实姓名、电话、邮箱、学号、申请号等个人数据。
- 不提交本机绝对路径、用户名、主机名、Cookie、token、API key。
- 公开前可运行：

```bash
grep -rInE 'C:\\\\Users\\\\|/home/|@|api[_-]?key|secret|password|Bearer ' . \
  --exclude-dir=.git --exclude-dir=.venv --exclude-dir=build
git status --ignored
git ls-files
```

## Pull request 检查清单

- [ ] `ruff check .` 通过
- [ ] `pytest` 全绿
- [ ] FIR testbench 打印 `FIR TEST PASSED`
- [ ] UART testbench 打印 `UART TEST PASSED`
- [ ] Yosys 综合无错误
- [ ] README / 技术报告数字同步
- [ ] 脱敏扫描无命中
