# Changelog

所有重要变更记录在此文件。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。

## [0.1.0] - 2026-12-05

### Added

- 16 阶对称定点 FIR（Q1.14，8 个乘法器，1 周期延迟，输出饱和）。
- UART TX/RX（8N1，可参数化 `CLKS_PER_BIT`，2 级同步、中心采样、帧错误标志）。
- 自检测试：FIR 256 点冲激 + 扫频向量逐样本比对；UART 6 字节环回 + 2% 波特率误差。
- Python 位精确参考模型、golden vector 生成、系数与频响 CSV。
- GitHub Actions CI：Ruff + pytest + Icarus 仿真 + Yosys 综合，上传结果 artifact。
- 双语 README、技术报告、范围说明、MIT LICENSE、CITATION、Zenodo 元数据。

### Notes

- 全部为 RTL 仿真/综合结果；没有上板、没有实测、没有时序收敛或厂商 PDK 数据。
