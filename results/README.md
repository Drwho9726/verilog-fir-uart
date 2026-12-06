# Results

本目录的记录由以下流程真实运行产出：

```bash
python scripts/gen_vectors.py
iverilog -g2012 -o build/sim_fir rtl/fir_filter.v tb/tb_fir.v && vvp build/sim_fir
iverilog -g2012 -o build/sim_uart rtl/uart_tx.v rtl/uart_rx.v tb/tb_uart.v && vvp build/sim_uart
yosys -p "read_verilog -sv rtl/fir_filter.v; synth -top fir_filter -noabc; stat"
yosys -p "read_verilog -sv rtl/uart_tx.v; synth -top uart_tx -noabc; stat"
yosys -p "read_verilog -sv rtl/uart_rx.v; synth -top uart_rx -noabc; stat"
```

## 级别

- **simulated**：Icarus RTL 仿真，自检测试与 Python 位精确参考逐样本比对。
- **generic synthesis**：Yosys `synth -noabc; stat`，通用单元计数；不是目标 FPGA 的 LUT/FF，也没有时序收敛。
- **无硬件**：没有上板、没有实测、没有功耗/温度数据。

## 文件

| 文件 | 内容 |
|---|---|
| `fir_coefficients.csv` | 16 个 Q1.14 系数与归一化值 |
| `fir_response.csv` | 量化系数的频响（归一化频率 / dB） |
| `sim_fir.txt` | FIR testbench 输出（应包含 `FIR TEST PASSED`） |
| `sim_uart.txt` | UART testbench 输出（应包含 `UART TEST PASSED`） |
| `synth_fir.txt` | Yosys FIR 综合日志与 `stat` |
| `synth_uart_tx.txt` | Yosys UART TX 综合日志与 `stat` |
| `synth_uart_rx.txt` | Yosys UART RX 综合日志与 `stat` |

CI（`.github/workflows/ci.yml`）在 Ubuntu 上重新生成同样的文件并上传为 artifact。不要手工修改这些日志或 CSV；改动 RTL/系数后请重新运行脚本。
