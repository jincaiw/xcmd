# SuperPing - 高性能批量ICMP Ping工具

## 项目简介

SuperPing 是一个功能强大的批量ICMP Ping工具，专为网络管理员和系统管理员设计。它支持多种输入格式，提供高性能的并发扫描能力，并生成详细的统计报告。该工具采用面向对象的设计架构，具有良好的可维护性和扩展性。

## 主要特性

### 🚀 多样化输入支持
- **单个IP地址**: `192.168.1.1`
- **IP范围**: `192.168.1.1-192.168.1.10` 或 `192.168.1.1-10`
- **CIDR网络**: `192.168.1.0/24`
- **域名解析**: `google.com`, `github.com`
- **文件批量导入**: 支持从文件读取主机列表

### ⚡ 高性能特性
- **多线程并发扫描**: 可配置线程数量，显著提升扫描速度
- **智能进度显示**: 集成tqdm进度条，实时显示扫描进度
- **内存优化**: 采用生成器和数据类，减少内存占用
- **异步处理**: 使用ThreadPoolExecutor实现高效并发

### 📊 详细统计信息
- **实时结果显示**: 即时显示ping测试结果
- **响应时间统计**: 精确到毫秒的响应时间测量
- **成功率计算**: 自动计算网络可达性统计
- **结果导出**: 支持将结果保存到文件

### 🔧 跨平台兼容
- **Windows**: 完全支持Windows ping命令
- **Linux/Unix**: 支持标准Unix ping命令
- **macOS**: 原生支持macOS环境
- **自动适配**: 智能检测操作系统并调整命令参数

## 安装要求

### 系统要求
- Python 3.7 或更高版本
- 操作系统: Windows, Linux, macOS
- 网络权限: 需要ICMP ping权限

### 依赖库

#### 必需依赖（标准库）
```python
import argparse
import ipaddress
import logging
import os
import platform
import re
import socket
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime
from dataclasses import dataclass
from typing import List, Optional, Tuple, Dict, Any
```

#### 可选依赖
```bash
# 安装进度条支持（推荐）
pip install tqdm
```

### 安装方法

1. **直接下载使用**
```bash
# 下载脚本
wget https://raw.githubusercontent.com/your-repo/superping.py
# 或
curl -O https://raw.githubusercontent.com/your-repo/superping.py

# 添加执行权限
chmod +x superping.py
```

2. **克隆仓库**
```bash
git clone https://github.com/your-repo/superping.git
cd superping
```

## 详细使用说明

### 基本语法
```bash
python superping.py [选项] [主机列表]
```

### 命令行参数

| 参数 | 长参数 | 类型 | 默认值 | 说明 |
|------|--------|------|--------|------|
| `-f` | `--file` | 字符串 | 无 | 从文件读取主机列表 |
| `-t` | `--threads` | 整数 | 50 | 并发线程数量 |
| `-c` | `--count` | 整数 | 1 | 每个主机的ping次数 |
| `-w` | `--timeout` | 整数 | 1 | 超时时间（秒） |
| `-o` | `--output` | 字符串 | 无 | 输出结果到文件 |
| `-v` | `--verbose` | 标志 | False | 启用详细日志输出 |
| `-q` | `--quiet` | 标志 | False | 静默模式，只输出结果 |
| `-h` | `--help` | 标志 | - | 显示帮助信息 |

### 使用示例

#### 1. 基本用法
```bash
# 测试单个IP
python superping.py 192.168.1.1

# 测试多个IP
python superping.py 192.168.1.1 192.168.1.2 8.8.8.8

# 测试域名
python superping.py google.com github.com
```

#### 2. IP范围扫描
```bash
# 完整IP范围
python superping.py 192.168.1.1-192.168.1.10

# 简化范围格式
python superping.py 192.168.1.1-10

# 多个范围
python superping.py 192.168.1.1-10 192.168.2.1-5
```

#### 3. CIDR网络扫描
```bash
# 扫描整个子网
python superping.py 192.168.1.0/24

# 扫描多个子网
python superping.py 192.168.1.0/24 10.0.0.0/16
```

#### 4. 文件批量扫描
```bash
# 从文件读取主机列表
python superping.py -f hosts.txt

# 文件内容示例 (hosts.txt)
192.168.1.1
192.168.1.1-10
192.168.2.0/24
google.com
github.com
# 这是注释行，会被忽略
```

#### 5. 高级配置
```bash
# 自定义线程数和超时时间
python superping.py -t 100 -w 2 192.168.1.0/24

# 多次ping测试
python superping.py -c 3 -w 5 8.8.8.8

# 保存结果到文件
python superping.py -o results.txt 192.168.1.0/24

# 详细日志输出
python superping.py -v 192.168.1.1-10

# 静默模式
python superping.py -q 192.168.1.1
```

#### 6. 组合使用
```bash
# 文件输入 + 命令行输入 + 自定义配置
python superping.py -f hosts.txt -t 200 -c 2 -o scan_results.txt 8.8.8.8 1.1.1.1
```

## 输出格式说明

### 控制台输出

#### 实时进度显示
```
SuperPing扫描进度: 100%|██████████| 254/254 [00:05<00:00, 50.80hosts/s]
```

#### 详细结果
```
=== Ping测试结果 ===
192.168.1.1: ✓ 可达 - 平均响应时间: 1.23ms
192.168.1.2: ✗ 不可达
google.com (172.217.160.78): ✓ 可达 - 平均响应时间: 15.67ms
192.168.1.0/24: ✓ 可达 - 平均响应时间: 2.45ms
```

#### 统计信息
```
=== 统计信息 ===
总主机数: 256
可达主机: 128
不可达主机: 128
成功率: 50.0%
平均响应时间: 12.34ms
```

### 文件输出格式

当使用 `-o` 参数时，结果会保存到指定文件：

```
SuperPing测试结果
测试时间: 2024-01-15 14:30:25
==================================================

详细结果:
192.168.1.1: 可达 - 平均响应时间: 1.23ms
192.168.1.2: 不可达
google.com (172.217.160.78): 可达 - 平均响应时间: 15.67ms

统计信息:
总主机数: 3
可达主机: 2
不可达主机: 1
成功率: 66.7%
平均响应时间: 8.45ms
```

## 错误处理和故障排除

### 常见错误及解决方案

#### 1. 权限错误
```
错误: ping命令不可用
解决: 确保系统已安装ping命令，或以管理员权限运行
```

#### 2. 域名解析失败
```
错误: 域名解析失败 'invalid-domain.com'
解决: 检查域名拼写和网络连接
```

#### 3. 文件读取错误
```
错误: 输入文件不存在: 'hosts.txt'
解决: 确认文件路径正确且文件存在
```

#### 4. 网络超时
```
错误: ping命令执行超时
解决: 增加超时时间 (-w 参数) 或检查网络连接
```

### 调试技巧

1. **启用详细日志**
```bash
python superping.py -v 192.168.1.1
```

2. **检查输入格式**
```bash
# 测试单个主机确认工具正常工作
python superping.py 127.0.0.1
```

3. **逐步增加复杂度**
```bash
# 先测试简单情况
python superping.py 8.8.8.8
# 再测试复杂情况
python superping.py 192.168.1.0/24
```

## 性能特性说明

### 并发性能
- **默认线程数**: 50个并发线程
- **推荐配置**: 根据网络环境调整，通常50-200个线程效果最佳
- **内存使用**: 每个线程约占用1-2MB内存
- **扫描速度**: 在良好网络环境下可达到50-100 hosts/秒

### 性能优化建议

1. **调整线程数**
```bash
# 网络环境良好时
python superping.py -t 200 192.168.1.0/24

# 网络环境较差时
python superping.py -t 20 192.168.1.0/24
```

2. **批量处理**
```bash
# 使用文件批量处理大量主机
python superping.py -f large_hosts.txt -t 100
```

3. **合理设置超时**
```bash
# 内网扫描使用较短超时
python superping.py -w 1 192.168.1.0/24

# 外网扫描使用较长超时
python superping.py -w 5 8.8.8.8
```

### 资源使用
- **CPU使用率**: 通常保持在10-30%
- **内存占用**: 基础占用约10-50MB，随线程数线性增长
- **网络带宽**: ICMP包很小，带宽占用极低

## 兼容性信息

### 操作系统支持

| 操作系统 | 版本要求 | 测试状态 | 特殊说明 |
|----------|----------|----------|----------|
| Windows | 7/8/10/11 | ✅ 完全支持 | 需要管理员权限 |
| Linux | 内核 2.6+ | ✅ 完全支持 | 大多数发行版 |
| macOS | 10.12+ | ✅ 完全支持 | 原生支持 |
| FreeBSD | 11.0+ | ✅ 基本支持 | 需要测试 |

### Python版本支持

| Python版本 | 支持状态 | 说明 |
|------------|----------|------|
| 3.7 | ✅ 完全支持 | 最低要求版本 |
| 3.8 | ✅ 完全支持 | 推荐版本 |
| 3.9 | ✅ 完全支持 | 推荐版本 |
| 3.10+ | ✅ 完全支持 | 最新特性 |

### 依赖库兼容性

- **tqdm**: 可选依赖，版本 >= 4.0
- **标准库**: 使用Python标准库，无额外依赖

## 许可证

本项目采用 MIT 许可证。详细信息请参阅 [LICENSE](LICENSE) 文件。

```
MIT License

Copyright (c) 2024 SuperPing

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## 贡献指南

我们欢迎社区贡献！请遵循以下指南：

### 如何贡献

1. **Fork 项目**
```bash
git clone https://github.com/your-username/superping.git
cd superping
```

2. **创建功能分支**
```bash
git checkout -b feature/your-feature-name
```

3. **提交更改**
```bash
git add .
git commit -m "Add: 描述你的更改"
```

4. **推送分支**
```bash
git push origin feature/your-feature-name
```

5. **创建 Pull Request**

### 代码规范

- 遵循 PEP 8 Python 代码风格
- 添加适当的类型注解
- 编写清晰的文档字符串
- 添加单元测试

### 报告问题

请在 [GitHub Issues](https://github.com/your-repo/superping/issues) 中报告问题，包含：

- 操作系统和Python版本
- 完整的错误信息
- 重现步骤
- 期望的行为

### 功能请求

我们欢迎功能建议！请在Issues中描述：

- 功能的详细描述
- 使用场景
- 可能的实现方案

## 更新日志

### v2.0.0 (2024-01-15)
- 🎉 完全重构，采用面向对象设计
- ✨ 新增多种输入格式支持
- ⚡ 显著提升性能和并发能力
- 🔧 改进错误处理和异常管理
- 📊 增强统计信息和结果展示
- 🌐 完善跨平台兼容性

### v1.0.0 (2023-12-01)
- 🎉 初始版本发布
- ✨ 基本ping功能
- 📁 文件输入支持
- 🔄 多线程扫描

---

## 联系方式

- **项目主页**: https://github.com/your-repo/superping
- **问题反馈**: https://github.com/your-repo/superping/issues
- **邮箱**: your-email@example.com

---

**感谢使用 SuperPing！** 🚀

如果这个工具对你有帮助，请考虑给我们一个 ⭐ Star！