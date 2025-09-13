# 定时文件清理工具 V1.0

**作者**: jason.wa  
**仓库地址**: https://github.com/jincaiw/xcmd

一个功能强大、安全可靠的Linux Shell文件清理脚本，支持智能清理过期文件、预览模式、配置文件管理和详细日志记录。

## 📋 目录

- [功能特性](#功能特性)
- [安装说明](#安装说明)
- [快速开始](#快速开始)
- [详细用法](#详细用法)
- [配置文件](#配置文件)
- [安全机制](#安全机制)
- [日志管理](#日志管理)
- [使用示例](#使用示例)
- [故障排除](#故障排除)
- [版本信息](#版本信息)

## ✨ 功能特性

### 🎯 核心功能
- **智能文件清理**: 根据文件修改时间自动清理过期文件
- **预览模式**: `--dry-run` 安全预览将被删除的文件
- **文件模式匹配**: 支持通配符模式匹配和排除规则
- **配置文件支持**: 支持外部配置文件批量管理清理任务
- **详细日志记录**: 完整的操作日志和错误追踪

### 🛡️ 安全特性
- **路径安全检查**: 内置危险路径黑名单，防止误删系统文件
- **安全路径白名单**: 仅允许在预定义的安全目录中操作
- **危险操作确认**: DAYS_OLD=0时需要用户明确确认
- **实时路径验证**: 使用realpath解析符号链接，确保路径安全

### 📊 高级特性
- **多种输出模式**: 支持详细输出和静默模式
- **仅文件模式**: `--files-only` 只删除文件，保留目录结构
- **日志自动归档**: 自动清理过期日志文件
- **信号处理**: 优雅处理中断信号，确保操作完整性

## 🚀 安装说明

### 系统要求
- Linux/macOS 系统
- Bash 4.0+ 
- 标准Unix工具: `find`, `stat`, `realpath`

### 安装步骤

1. **下载脚本**
```bash
wget https://example.com/file_cleanup.sh
# 或
curl -O https://example.com/file_cleanup.sh
```

2. **设置执行权限**
```bash
chmod +x file_cleanup.sh
```

3. **验证安装**
```bash
./file_cleanup.sh --help
```

## 🏃 快速开始

### 基础使用
```bash
# 预览模式 - 查看7天前的文件
./file_cleanup.sh --dry-run

# 清理当前目录中7天前的文件
./file_cleanup.sh

# 清理指定目录中3天前的文件
./file_cleanup.sh -d /tmp -t 3
```

### 常用场景
```bash
# 清理日志文件
./file_cleanup.sh -d /var/log -p "*.log" -t 30 --dry-run

# 清理临时文件，排除重要文件
./file_cleanup.sh -d /tmp -e "important*" -t 1 -v

# 使用配置文件批量清理
./file_cleanup.sh -c cleanup.conf
```

## 📖 详细用法

### 命令行参数

| 参数 | 长参数 | 描述 | 默认值 |
|------|--------|------|--------|
| `-d` | `--directory DIR` | 目标清理目录 | 当前目录 |
| `-t` | `--days DAYS` | 文件保留天数 | 7天 |
| `-p` | `--pattern PATTERN` | 文件名匹配模式 | 无 |
| `-e` | `--exclude PATTERN` | 排除文件名模式 | 无 |
| `-c` | `--config FILE` | 配置文件路径 | 无 |
| | `--log-dir DIR` | 日志目录路径 | 无 |
| | `--dry-run` | 预览模式 | false |
| | `--files-only` | 仅文件模式 | false |
| `-v` | `--verbose` | 详细输出 | false |
| `-h` | `--help` | 显示帮助信息 | - |

### 参数详解

#### 目录和时间参数
- **`-d, --directory`**: 指定要清理的目标目录
- **`-t, --days`**: 设置文件保留天数，超过此天数的文件将被删除
  - 设置为0将删除所有文件（需要确认）
  - 必须为非负整数

#### 文件过滤参数
- **`-p, --pattern`**: 文件名匹配模式，支持shell通配符
  - 例如: `"*.log"`, `"temp_*"`, `"*.tmp"`
- **`-e, --exclude`**: 排除文件名模式，匹配的文件不会被删除
  - 例如: `"important*"`, `"*.keep"`

#### 运行模式参数
- **`--dry-run`**: 预览模式，只显示将被删除的文件，不执行实际删除
- **`--files-only`**: 仅删除文件，保留目录结构
- **`-v, --verbose`**: 启用详细输出，显示每个操作的详细信息

## ⚙️ 配置文件

### 配置文件格式

创建配置文件 `cleanup.conf`：

```bash
# 文件清理配置
# 支持的配置项和示例值

# 基础配置
TARGET_DIR=/home/user/temp
DAYS_OLD=7
FILE_PATTERN=*.log
EXCLUDE_PATTERN=important*

# 日志配置
LOG_DIR=/var/log/cleanup
LOG_ARCHIVE_DAYS=30

# 运行模式
DRY_RUN=false
FILES_ONLY_MODE=false
VERBOSE=true
```

### 支持的配置项

| 配置项 | 别名 | 描述 | 示例值 |
|--------|------|------|--------|
| `TARGET_DIR` | `TARGET_DIRECTORY` | 目标目录 | `/tmp` |
| `DAYS_OLD` | `RETENTION_DAYS` | 保留天数 | `7` |
| `FILE_PATTERN` | - | 文件模式 | `"*.log"` |
| `EXCLUDE_PATTERN` | - | 排除模式 | `"important*"` |
| `LOG_DIR` | - | 日志目录 | `/var/log/cleanup` |
| `LOG_ARCHIVE_DAYS` | - | 日志保留天数 | `30` |
| `DRY_RUN` | - | 预览模式 | `true/false` |
| `FILES_ONLY_MODE` | - | 仅文件模式 | `true/false` |
| `VERBOSE` | - | 详细输出 | `true/false` |

### 使用配置文件

```bash
# 使用指定配置文件
./file_cleanup.sh -c /path/to/cleanup.conf

# 使用默认配置文件位置
./file_cleanup.sh -c ~/.file_cleanup.conf
```

## 🛡️ 安全机制

### 路径安全检查

#### 安全路径白名单
脚本只允许在以下路径中操作：
- `$HOME/Downloads`
- `$HOME/tmp`, `$HOME/temp`
- `/tmp`, `/private/tmp`, `/var/tmp`
- `$HOME/Documents/temp`
- `$HOME/.cache`
- `$HOME/logs`, `$PWD/logs`

#### 危险路径黑名单
以下路径被严格禁止操作：
- `/` (根目录)
- `/bin`, `/sbin`, `/usr`
- `/etc`, `/boot`
- `/sys`, `/proc`, `/dev`

### 危险操作保护

当 `DAYS_OLD=0` 时，脚本会：
1. 显示警告信息
2. 要求用户输入确认字符串 `DELETE_ALL_FILES`
3. 在预览模式下跳过确认

### 实时验证
- 使用 `realpath` 解析符号链接
- 验证目录存在性和可读性
- 检查路径权限

## 📝 日志管理

### 日志功能
- **自动日志记录**: 所有操作都会记录到日志文件
- **分级日志**: 支持 ERROR、WARN、INFO、DEBUG 四个级别
- **彩色输出**: 控制台输出支持颜色区分
- **日志轮转**: 按日期自动创建日志文件

### 日志文件位置
```bash
# 默认日志目录（如果指定了LOG_DIR）
$LOG_DIR/file_cleanup_YYYYMMDD.log

# 示例
/var/log/cleanup/file_cleanup_20250114.log
```

### 日志格式
```
[2025-01-14 10:30:15] [INFO] 开始清理操作
[2025-01-14 10:30:15] [INFO] 目标目录: /tmp, 保留天数: 7 天
[2025-01-14 10:30:16] [INFO] 已删除文件: /tmp/old_file.txt (大小: 1.2KB)
[2025-01-14 10:30:17] [INFO] 清理完成，共处理 5 个文件
```

## 💡 使用示例

### 示例1: 清理下载目录
```bash
# 预览30天前的下载文件
./file_cleanup.sh -d ~/Downloads -t 30 --dry-run -v

# 实际清理
./file_cleanup.sh -d ~/Downloads -t 30 -v
```

### 示例2: 清理日志文件
```bash
# 清理系统日志，保留重要日志
./file_cleanup.sh -d /var/log -p "*.log" -e "*important*" -t 7 --dry-run
```

### 示例3: 批量清理配置
创建配置文件 `server_cleanup.conf`：
```bash
TARGET_DIR=/var/tmp
DAYS_OLD=3
FILE_PATTERN=*.tmp
LOG_DIR=/var/log/cleanup
VERBOSE=true
```

执行清理：
```bash
./file_cleanup.sh -c server_cleanup.conf
```

### 示例4: 定时任务
添加到crontab：
```bash
# 每天凌晨2点清理临时文件
0 2 * * * /path/to/file_cleanup.sh -d /tmp -t 7 -c /etc/cleanup.conf

# 每周日清理下载目录
0 3 * * 0 /path/to/file_cleanup.sh -d /home/user/Downloads -t 30
```

## 🔧 故障排除

### 常见问题

#### 1. 权限错误
```bash
错误: 目录不可读: /some/directory
```
**解决方案**: 检查目录权限，确保脚本有读取权限
```bash
ls -la /some/directory
chmod 755 /some/directory  # 如果需要
```

#### 2. 路径安全检查失败
```bash
错误: 路径不在安全列表中: /unsafe/path
```
**解决方案**: 确保目标路径在安全白名单中，或修改脚本的安全路径配置

#### 3. 配置文件错误
```bash
警告: 未知配置项: INVALID_KEY
```
**解决方案**: 检查配置文件语法，确保使用正确的配置项名称

#### 4. 数字参数错误
```bash
错误: 无效的天数参数: abc
```
**解决方案**: 确保DAYS_OLD和LOG_ARCHIVE_DAYS为非负整数

### 调试技巧

1. **启用详细输出**
```bash
./file_cleanup.sh -v --dry-run
```

2. **检查配置**
```bash
# 使用预览模式验证配置
./file_cleanup.sh -c config.conf --dry-run -v
```

3. **测试路径安全**
```bash
# 先在安全目录测试
./file_cleanup.sh -d /tmp --dry-run
```

## 📊 版本信息

### 当前版本: V1.0

#### 主要特性
- 全面重构的代码架构
- 优化的性能和内存使用
- 增强的安全检查机制
- 改进的错误处理和日志记录
- 统一的命名规范和代码风格

#### 技术改进
- 消除了重复函数定义
- 简化了配置验证逻辑
- 优化了文件操作性能
- 改进了信号处理机制
- 增强了代码可维护性

### 更新日志

#### V1.0 (2025-01-14)
- ✨ 全面代码重构和优化
- 🛡️ 增强安全检查机制
- 📝 改进日志记录功能
- 🚀 优化性能和内存使用
- 🔧 统一命名规范
- 📚 完善文档和注释
- 🎯 添加预览模式支持
- ⚙️ 配置文件功能
- 📊 详细日志记录
- 🛡️ 安全路径检查
- 🎨 彩色输出支持

---

## 📞 支持

如果您遇到问题或有改进建议，请：
1. 检查本文档的故障排除部分
2. 使用 `--dry-run -v` 模式进行调试
3. 查看日志文件获取详细错误信息

---

**⚠️ 重要提醒**: 在生产环境中使用前，请务必先使用 `--dry-run` 模式进行测试！