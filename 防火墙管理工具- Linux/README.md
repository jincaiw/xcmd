# 防火墙管理脚本 V1.0

一个功能强大的Linux防火墙管理工具，支持iptables和UFW两种主流防火墙系统。

## 功能特性
- 🛡️ **双防火墙支持**: 自动检测并支持iptables和UFW
- 🎯 **精确控制**: 端口管理、IP访问控制、策略设置
- 💻 **双模式操作**: 命令行参数模式和交互式菜单模式
- 🎨 **友好界面**: 彩色日志输出，清晰的操作提示
- 💾 **规则持久化**: 保存/恢复防火墙规则，支持自动备份和自定义备份

## 系统要求

- Linux操作系统
- 已安装iptables或UFW防火墙工具
- root权限（使用sudo运行）
- Bash 4.0+ 支持

## 版本信息

- **版本**: V1.0
- **作者**: jason.wa
- **脚本名称**: fw_cmd.sh
- **仓库地址**: https://github.com/jincaiw/xcmd

## 安装使用

1. 下载脚本文件：
```bash
wget https://raw.githubusercontent.com/jincaiw/xcmd/main/xcmd/防火墙管理工具-%20Linux/fw_cmd.sh
# 或者
curl -O https://raw.githubusercontent.com/jincaiw/xcmd/main/xcmd/防火墙管理工具-%20Linux/fw_cmd.sh
```

2. 设置可执行权限：
```bash
chmod +x fw_cmd.sh
```

3. 运行脚本：
```bash
sudo ./fw_cmd.sh --help
```

## 使用方法

### 命令行模式

脚本支持完整的命令行参数，提供快速的防火墙管理功能：

```bash
# 查看帮助信息
sudo ./fw_cmd.sh --help
sudo ./fw_cmd.sh -h

# 查看防火墙状态
sudo ./fw_cmd.sh --status
sudo ./fw_cmd.sh -s

# 防火墙控制
sudo ./fw_cmd.sh --start          # 启动防火墙
sudo ./fw_cmd.sh --stop           # 停止防火墙
sudo ./fw_cmd.sh --restart        # 重启防火墙
sudo ./fw_cmd.sh --reset          # 重置防火墙规则

# 端口管理
sudo ./fw_cmd.sh --allow-port 80                    # 开放端口
sudo ./fw_cmd.sh --allow-port 443 tcp               # 开放指定协议端口
sudo ./fw_cmd.sh --deny-port 80                     # 关闭端口
sudo ./fw_cmd.sh --deny-port 443 tcp                # 关闭指定协议端口

# IP访问控制
sudo ./fw_cmd.sh --allow-ip 192.168.1.100           # 允许IP访问
sudo ./fw_cmd.sh --deny-ip 192.168.1.100            # 阻止IP访问

# IP端口精确控制
sudo ./fw_cmd.sh --allow-ip-port 192.168.1.100 22 tcp   # 允许特定IP访问指定端口
sudo ./fw_cmd.sh --deny-ip-port 192.168.1.100 22 tcp    # 阻止特定IP访问指定端口

# 规则持久化
sudo ./fw_cmd.sh --save-rules my_backup          # 保存规则到自定义文件
sudo ./fw_cmd.sh --save-rules                    # 保存规则到默认文件
sudo ./fw_cmd.sh --restore-rules my_backup       # 从指定文件恢复规则
sudo ./fw_cmd.sh --list-backups                  # 列出所有备份文件

# 防火墙策略设置
sudo ./fw_cmd.sh --set-policy INPUT DROP            # 设置链策略
sudo ./fw_cmd.sh --set-policy FORWARD ACCEPT

# 快速操作
sudo ./fw_cmd.sh --quick-ssh                        # 快速开放SSH端口
sudo ./fw_cmd.sh --restore-defaults                 # 恢复默认配置
```

### 交互式模式

```bash
# 启动交互式菜单
sudo ./fw_cmd.sh --interactive
# 或者
sudo ./fw_cmd.sh -i
```

交互式模式提供完整的13个功能选项的友好菜单界面：

```
==================== 防火墙管理菜单 ====================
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
```

交互式模式特性：
- 输入验证和错误提示
- 操作确认机制
- 彩色状态显示
- 超时控制（30秒）
- 快速模式支持

## 支持的防火墙

### UFW (Uncomplicated Firewall)
- Ubuntu、Debian等系统的默认防火墙

### iptables
- 传统的Linux防火墙工具

## 规则持久化功能

### 自动备份
脚本在执行任何修改操作前会自动备份当前规则(可通过环境变量控制):

```bash
# 禁用自动备份
export FIREWALL_AUTO_BACKUP=false
sudo ./fw_cmd.sh --allow-port 80
```

### 备份文件管理
- **默认备份目录**: `/etc/firewall-backup` (生产环境) 或 `/tmp/firewall-backup-test` (测试模式)
- **自动备份文件**: `auto_backup_YYYYMMDD_HHMMSS`
- **默认规则文件**: `ufw.rules` 或 `iptables.rules`
- **自定义备份**: 用户指定的文件名

### 恢复规则
```bash
# 从默认备份恢复
sudo ./fw_cmd.sh --restore-rules

# 从指定备份恢复
sudo ./fw_cmd.sh --restore-rules my_backup

# 查看所有备份
sudo ./fw_cmd.sh --list-backups
```

## 环境变量

- `FIREWALL_TEST_MODE=true`: 启用测试模式，不执行实际的防火墙命令
- `FIREWALL_AUTO_BACKUP=false`: 禁用自动备份功能(默认启用)