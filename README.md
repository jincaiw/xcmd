# xcmd - Linux系统管理工具集合

一个功能强大的Linux系统管理工具集合，包含定时文件清理和防火墙管理两个核心工具，旨在简化日常系统维护工作。

## 📦 项目信息

- **作者**: jason.wa
- **仓库地址**: https://github.com/jincaiw/xcmd
- **版本**: V1.0

## 📋 项目概述

本项目提供了两个专业的Linux系统管理工具：
- **定时清理文件工具** - 智能化的文件清理解决方案
- **防火墙管理工具** - 统一的防火墙配置管理界面

每个工具都经过精心设计，具备完善的安全检查、日志记录和错误处理机制。

## 🛠️ 工具列表

### 1. 定时清理文件工具 (file_cleanup.sh)

**位置**: `定时清理文件- Linux/`

#### 功能特性
- ✅ **智能文件清理** - 按修改时间自动清理过期文件
- ✅ **安全路径检查** - 内置安全白名单，防止误删系统文件
- ✅ **预览模式** - 支持预览模式，确保操作安全
- ✅ **灵活过滤** - 支持文件名模式匹配和排除规则
- ✅ **详细日志** - 完整的操作日志和错误记录
- ✅ **配置文件支持** - 通过配置文件批量管理清理任务
- ✅ **日志归档** - 自动管理和清理历史日志文件

#### 配置文件 (cleanup.conf)
```bash
# 目标清理目录
TARGET_DIR=/tmp/test_cleanup/test_files

# 文件保留天数
DAYS_OLD=7

# 文件匹配模式（可选）
FILE_PATTERN=

# 排除文件模式（可选）
EXCLUDE_PATTERN=important_*

# 日志配置
LOG_DIR=logs
LOG_FILE=cleanup.log
LOG_ARCHIVE_DAYS=30
```

#### 使用方法
```bash
# 基本使用
./file_cleanup.sh

# 预览模式（推荐首次使用）
./file_cleanup.sh --dry-run

# 详细输出
./file_cleanup.sh --verbose

# 使用自定义配置文件
./file_cleanup.sh --config /path/to/config.conf

# 仅清理文件（不清理目录）
./file_cleanup.sh --files-only

# 显示帮助信息
./file_cleanup.sh --help
```

#### 安全特性
- **路径白名单验证** - 仅允许在安全路径下操作
- **危险路径检测** - 自动阻止对系统关键目录的操作
- **DAYS_OLD=0 确认机制** - 删除所有文件时需要特殊确认
- **预览模式** - 默认启用预览模式，防止意外删除

### 2. 防火墙管理工具 (fw_cmd.sh)

**位置**: `防火墙管理工具- Linux/`

#### 功能特性
- 🛡️ **双防火墙支持** - 自动检测并支持iptables和UFW
- 🎯 **精确控制** - 端口管理、IP访问控制、策略设置
- 💻 **双模式操作** - 命令行参数模式和交互式菜单模式
- 🎨 **友好界面** - 彩色日志输出，清晰的操作提示
- 💾 **规则持久化** - 保存/恢复防火墙规则，支持自动备份
- 🧪 **测试模式** - 支持测试模式，安全验证配置

#### 命令行模式使用
```bash
# 查看防火墙状态
sudo ./fw_cmd.sh --status

# 防火墙控制
sudo ./fw_cmd.sh --start          # 启动防火墙
sudo ./fw_cmd.sh --stop           # 停止防火墙
sudo ./fw_cmd.sh --restart        # 重启防火墙
sudo ./fw_cmd.sh --reset          # 重置防火墙规则

# 端口管理
sudo ./fw_cmd.sh --allow-port 80                    # 开放端口
sudo ./fw_cmd.sh --allow-port 443 tcp               # 开放指定协议端口
sudo ./fw_cmd.sh --deny-port 80                     # 关闭端口

# IP访问控制
sudo ./fw_cmd.sh --allow-ip 192.168.1.100           # 允许IP访问
sudo ./fw_cmd.sh --deny-ip 192.168.1.100            # 阻止IP访问

# IP端口精确控制
sudo ./fw_cmd.sh --allow-ip-port 192.168.1.100 22 tcp   # 允许特定IP访问指定端口
sudo ./fw_cmd.sh --deny-ip-port 192.168.1.100 22 tcp    # 阻止特定IP访问指定端口

# 规则持久化
sudo ./fw_cmd.sh --save-rules my_backup          # 保存规则到自定义文件
sudo ./fw_cmd.sh --restore-rules my_backup       # 从指定文件恢复规则
sudo ./fw_cmd.sh --list-backups                  # 列出所有备份文件

# 快速操作
sudo ./fw_cmd.sh --quick-ssh                     # 快速开放SSH端口
```

#### 交互式模式
```bash
# 启动交互式菜单
sudo ./fw_cmd.sh --interactive
# 或者
sudo ./fw_cmd.sh -i
```

交互式菜单提供13个功能选项：
1. 查看防火墙状态
2. 启动防火墙
3. 停止防火墙
4. 重启防火墙
5. 开放端口
6. 关闭端口
7. IP访问控制
8. 重置所有规则
9. 快速开放SSH
10. 保存防火墙规则
11. 恢复防火墙规则
12. 列出备份文件
0. 退出

#### 环境变量配置
```bash
# 启用测试模式（不执行实际命令）
export FIREWALL_TEST_MODE=true

# 禁用自动备份
export FIREWALL_AUTO_BACKUP=false
```

## 📁 目录结构

```
xcmd/
├── README.md                           # 项目说明文档
├── 定时清理文件- Linux/
│   ├── .gitkeep                        # Git目录保持文件
│   ├── README.md                       # 工具详细说明
│   ├── cleanup.conf                    # 配置文件
│   ├── file_cleanup.sh                 # 主程序脚本
│   └── logs/                           # 日志目录
│       ├── cleanup.log                 # 主日志文件
│       └── file_cleanup_20250913.log   # 按日期归档的日志
└── 防火墙管理工具- Linux/
    ├── .gitkeep                        # Git目录保持文件
    ├── README.md                       # 工具详细说明
    └── fw_cmd.sh                       # 主程序脚本
```

## 🚀 安装和使用指南

### 系统要求
- Linux操作系统
- Bash 4.0+ 支持
- root权限（使用sudo运行）
- 已安装iptables或UFW防火墙工具（防火墙管理工具）

### 安装步骤

1. **克隆或下载项目**
```bash
git clone https://github.com/jincaiw/xcmd
cd xcmd
```

2. **设置可执行权限**
```bash
# 为定时清理工具设置权限
chmod +x "定时清理文件- Linux/file_cleanup.sh"

# 为防火墙管理工具设置权限
chmod +x "防火墙管理工具- Linux/fw_cmd.sh"
```

3. **配置工具**
```bash
# 编辑定时清理工具配置
nano "定时清理文件- Linux/cleanup.conf"
```

4. **测试运行**
```bash
# 测试定时清理工具（预览模式）
cd "定时清理文件- Linux"
./file_cleanup.sh --dry-run

# 测试防火墙管理工具
cd "../防火墙管理工具- Linux"
sudo ./fw_cmd.sh --help
```

### 定时任务配置

可以通过crontab设置定时清理任务：

```bash
# 编辑crontab
crontab -e

# 添加定时任务（每天凌晨2点执行清理）
0 2 * * * /path/to/xcmd/定时清理文件-\ Linux/file_cleanup.sh

# 每周日凌晨3点执行清理
0 3 * * 0 /path/to/xcmd/定时清理文件-\ Linux/file_cleanup.sh
```

## ⚠️ 注意事项和安全提醒

### 通用安全提醒
1. **首次使用务必使用预览模式** - 确认操作结果后再执行实际操作
2. **定期备份重要数据** - 任何自动化工具都存在风险
3. **仔细检查配置文件** - 错误的配置可能导致意外结果
4. **使用sudo权限时要谨慎** - 确保了解每个命令的作用

### 定时清理工具安全提醒
- ⚠️ **路径安全**: 工具内置安全路径检查，但仍需谨慎配置TARGET_DIR
- ⚠️ **DAYS_OLD=0**: 设置为0将删除目标目录中的所有文件，需要特殊确认
- ⚠️ **排除模式**: 正确配置EXCLUDE_PATTERN以保护重要文件
- ⚠️ **权限检查**: 确保脚本对目标目录有适当的读写权限

### 防火墙管理工具安全提醒
- ⚠️ **网络连接**: 修改防火墙规则可能影响网络连接，建议在本地操作
- ⚠️ **SSH访问**: 谨慎修改SSH端口规则，避免失去远程访问能力
- ⚠️ **规则备份**: 重要操作前建议先备份当前规则
- ⚠️ **测试模式**: 生产环境使用前建议先在测试模式下验证

### 最佳实践
1. **渐进式部署** - 先在测试环境验证，再部署到生产环境
2. **监控日志** - 定期检查工具生成的日志文件
3. **版本控制** - 将配置文件纳入版本控制管理
4. **文档更新** - 根据实际使用情况更新配置和文档

## 📞 技术支持

如遇到问题，请检查：
1. 系统要求是否满足
2. 权限设置是否正确
3. 配置文件格式是否正确
4. 日志文件中的错误信息

---

**版本信息**:
- 定时清理文件工具: V1.0
- 防火墙管理工具: V1.0
- 项目版本: V1.0
- 文档更新: 2025年1月14日

**作者**: jason.wa