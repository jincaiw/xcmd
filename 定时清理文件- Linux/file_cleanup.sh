#!/bin/bash
#
# 文件清理脚本 V1.0
# ==========================================
# 功能：根据指定条件清理目录中的文件
# 特性：支持预览模式、配置文件、日志记录、安全检查
# 作者：jason.wa
# 版本：V1.0
# 仓库地址：https://github.com/jincaiw/xcmd
# 更新：2025年1月14日
# ==========================================
#
# 使用说明：
#   ./file_cleanup.sh [选项]
#   
# 主要功能：
#   - 按文件修改时间清理过期文件
#   - 支持文件名模式匹配和排除
#   - 预览模式确保安全操作
#   - 详细的日志记录和错误处理
#   - 配置文件支持批量操作
#   - 内置安全路径检查机制
#

# ==========================================
# 全局配置和常量定义
# ==========================================
# 本节定义脚本运行所需的所有默认参数、
# 安全路径配置、颜色定义和运行时变量

# 默认配置参数
readonly DEFAULT_TARGET_DIR="$PWD"
readonly DEFAULT_DAYS_OLD=7
readonly DEFAULT_CONFIG_FILE="$HOME/.file_cleanup.conf"
readonly DEFAULT_LOG_DIR="$HOME/.local/share/file_cleanup/logs"
readonly DEFAULT_LOG_ARCHIVE_DAYS=30

# 安全路径白名单
readonly SAFE_PATHS=(
    "$HOME/Downloads" "$HOME/tmp" "$HOME/temp" "/tmp" "/private/tmp" "/var/tmp"
    "$HOME/Documents/temp" "$HOME/.cache" "$HOME/logs" "$PWD/logs"
)

# 危险路径黑名单
readonly DANGEROUS_PATHS=("/" "/bin" "/sbin" "/usr" "/etc" "/boot" "/sys" "/proc" "/dev")

# 颜色定义
readonly RED='\033[0;31m' GREEN='\033[0;32m' YELLOW='\033[1;33m' BLUE='\033[0;34m' NC='\033[0m'

# 运行时变量
TARGET_DIR=""
DAYS_OLD=""
FILE_PATTERN=""
EXCLUDE_PATTERN=""
CONFIG_FILE=""
LOG_FILE=""
LOG_DIR=""
LOG_ARCHIVE_DAYS=""
DRY_RUN=false
VERBOSE=false
FILES_ONLY_MODE=false

# ==========================================
# 核心工具函数
# ==========================================
# 提供基础的时间戳、文件信息获取、
# 目录创建等通用功能函数

# 获取当前时间戳
# 返回格式化的当前时间，用于日志记录
get_timestamp() { date '+%Y-%m-%d %H:%M:%S'; }

# 获取文件大小
# 参数：$1 - 文件路径
# 返回：文件大小（字节），文件不存在时返回0
get_file_size() {
    local file="$1"
    stat -f%z "$file" 2>/dev/null || stat -c%s "$file" 2>/dev/null || echo "0"
}

# 格式化文件大小
# 参数：$1 - 文件大小（字节）
# 返回：人类可读的文件大小格式（B/KB/MB/GB）
format_file_size() {
    local size="$1"
    if command -v numfmt >/dev/null 2>&1; then
        numfmt --to=iec "$size" 2>/dev/null || echo "${size}B"
    else
        [ "$size" -ge 1073741824 ] && { echo "$((size / 1073741824))GB"; return; }
        [ "$size" -ge 1048576 ] && { echo "$((size / 1048576))MB"; return; }
        [ "$size" -ge 1024 ] && { echo "$((size / 1024))KB"; return; }
        echo "${size}B"
    fi
}

# 创建目录
# 参数：$1 - 目录路径
# 功能：如果目录不存在则创建，包括父目录
ensure_directory() {
    local dir="$1"
    [ -d "$dir" ] && return 0
    mkdir -p "$dir" || { log_message "ERROR" "无法创建目录: $dir"; return 1; }
    log_message "INFO" "创建目录: $dir"
}

# ============================================================================
# 日志管理函数
# ============================================================================
# 提供统一的日志记录功能，支持不同级别的
# 日志输出和文件记录，包含颜色显示

# 日志记录函数
# 参数：$1 - 日志级别（ERROR/WARN/INFO/DEBUG）
#       $2 - 日志消息内容
# 功能：根据级别输出带颜色的日志到控制台和文件
log_message() {
    local level="$1" message="$2"
    local timestamp log_entry color
    
    timestamp=$(get_timestamp)
    log_entry="[$timestamp] [$level] $message"
    
    # 设置颜色并输出到控制台
    case "$level" in
        "ERROR") color="$RED"; echo -e "${color}$log_entry${NC}" >&2 ;;
        "WARN") color="$YELLOW"; echo -e "${color}$log_entry${NC}" >&2 ;;
        "INFO") [ "$VERBOSE" = "true" ] && echo -e "${GREEN}$log_entry${NC}" ;;
        "DEBUG") [ "$VERBOSE" = "true" ] && echo -e "${BLUE}$log_entry${NC}" ;;
    esac
    
    # 写入日志文件（批量写入优化）
    [ -n "$LOG_FILE" ] && printf '%s\n' "$log_entry" >> "$LOG_FILE"
}

# ============================================================================
# 安全检查函数
# ============================================================================
# 提供路径安全验证功能，防止误删除系统
# 重要目录和文件，确保操作安全性

# 检查危险路径
# 参数：$1 - 待检查的路径
# 返回：0表示危险路径，1表示安全路径
# 功能：检查路径是否为系统关键目录，防止误删除
is_dangerous_path() {
    local path="$1"
    local real_path
    real_path=$(realpath "$path" 2>/dev/null) || real_path="$path"
    
    case "$real_path" in
        "/"|/bin*|/sbin*|/usr*|/etc*|/boot*|/sys*|/proc*|/dev*) return 0 ;;
        *) return 1 ;;
    esac
}

# 验证安全路径
# 参数：$1 - 待验证的路径
# 返回：0表示安全，1表示不安全
# 功能：综合检查路径安全性，包括危险路径和白名单验证
validate_safe_path() {
    local path="$1"
    local real_path
    real_path=$(realpath "$path" 2>/dev/null) || real_path="$path"
    
    [ -z "$real_path" ] && { log_message "ERROR" "无法解析路径: $path"; return 1; }
    
    # 检查危险路径
    is_dangerous_path "$real_path" && {
        log_message "ERROR" "危险路径，禁止操作: $real_path"
        return 1
    }
    
    # 检查安全白名单
    local safe_path
    for safe_path in "${SAFE_PATHS[@]}"; do
        [[ "$real_path" == "$safe_path"* ]] && return 0
    done
    
    log_message "ERROR" "路径不在安全列表中: $real_path"
    log_message "INFO" "允许的安全路径: ${SAFE_PATHS[*]}"
    return 1
}

# 验证目录
# 参数：$1 - 目录路径
# 返回：0表示目录有效，1表示目录无效
# 功能：检查目录存在性、可读性和安全性
validate_directory() {
    local dir="$1"
    [ ! -d "$dir" ] && { log_message "ERROR" "目录不存在: $dir"; return 1; }
    [ ! -r "$dir" ] && { log_message "ERROR" "目录不可读: $dir"; return 1; }
    validate_safe_path "$dir"
}

# ============================================================================
# 配置管理函数
# ============================================================================
# 提供配置文件读取、默认值设置和参数验证
# 功能，支持灵活的配置管理

# 读取配置文件
# 参数：$1 - 配置文件路径
# 返回：0表示成功，1表示文件不存在
# 功能：解析配置文件并设置相应的全局变量
read_config_file() {
    local config_file="$1"
    
    [ ! -f "$config_file" ] && { log_message "WARN" "配置文件不存在: $config_file"; return 1; }
    
    log_message "INFO" "读取配置文件: $config_file"
    
    while IFS='=' read -r key value || [ -n "$key" ]; do
        # 跳过空行和注释
        [[ "$key" =~ ^[[:space:]]*$ || "$key" =~ ^[[:space:]]*# ]] && continue
        
        # 清理值的前后空格和引号
        value=${value#"${value%%[![:space:]]*}"}
        value=${value%"${value##*[![:space:]]}"}
        value=${value#[\'\"]} value=${value%[\'\"]} 
        
        case "$key" in
            TARGET_DIR|TARGET_DIRECTORY) TARGET_DIR="$value" ;;
            DAYS_OLD|RETENTION_DAYS) DAYS_OLD="$value" ;;
            FILE_PATTERN) FILE_PATTERN="$value" ;;
            EXCLUDE_PATTERN) EXCLUDE_PATTERN="$value" ;;
            LOG_DIR) LOG_DIR="$value" ;;
            LOG_FILE) LOG_FILE="$value" ;;
            LOG_ARCHIVE_DAYS) LOG_ARCHIVE_DAYS="$value" ;;
            DRY_RUN) DRY_RUN="$value" ;;
            FILES_ONLY_MODE) FILES_ONLY_MODE="$value" ;;
            VERBOSE) VERBOSE="$value" ;;
            *) log_message "WARN" "未知配置项: $key" ;;
        esac
    done < "$config_file"
}

# 设置默认配置
# 功能：为所有配置变量设置默认值，确保脚本正常运行
# 注意：使用参数扩展语法优化性能
set_default_config() {
    : "${TARGET_DIR:=$DEFAULT_TARGET_DIR}"
    : "${DAYS_OLD:=$DEFAULT_DAYS_OLD}"
    : "${LOG_ARCHIVE_DAYS:=$DEFAULT_LOG_ARCHIVE_DAYS}"
    : "${DRY_RUN:=false}"
    : "${FILES_ONLY_MODE:=false}"
    : "${VERBOSE:=false}"
}

# 验证数字参数
validate_numeric() {
    local value="$1" name="$2" min="$3"
    [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge "$min" ]
}

# 处理危险操作确认
confirm_dangerous_operation() {
    log_message "WARNING" "${RED}⚠️  危险操作警告 ⚠️${NC}"
    log_message "WARNING" "${RED}DAYS_OLD=0将删除目标目录中的所有文件！${NC}"
    log_message "WARNING" "${RED}目标目录: $TARGET_DIR${NC}"
    
    if [ "$DRY_RUN" = "true" ]; then
        log_message "INFO" "${GREEN}预览模式：将显示所有会被删除的文件${NC}"
        return 0
    fi
    
    log_message "WARNING" "${YELLOW}请输入 'DELETE_ALL_FILES' 确认:${NC}"
    read -r confirmation
    if [ "$confirmation" != "DELETE_ALL_FILES" ]; then
        log_message "ERROR" "操作已取消"
        log_message "INFO" "建议: 使用 --dry-run 参数先预览"
        exit 1
    fi
    log_message "WARNING" "${RED}用户已确认删除所有文件操作${NC}"
}

# 验证配置参数
validate_config() {
    local errors=0
    
    # 验证天数参数
    if ! validate_numeric "$DAYS_OLD" "DAYS_OLD" 0; then
        log_message "ERROR" "无效的天数参数: $DAYS_OLD"
        errors=$((errors + 1))
    fi
    
    # 处理DAYS_OLD=0的危险情况
    [ "$DAYS_OLD" -eq 0 ] && confirm_dangerous_operation
    
    # 验证日志归档天数
    if ! validate_numeric "$LOG_ARCHIVE_DAYS" "LOG_ARCHIVE_DAYS" 1; then
        log_message "ERROR" "无效的日志归档天数: $LOG_ARCHIVE_DAYS"
        errors=$((errors + 1))
    fi
    
    # 验证目标目录
    validate_directory "$TARGET_DIR" || errors=$((errors + 1))
    
    return $errors
}

# ============================================================================
# 文件操作函数
# ============================================================================
# 提供文件查找、处理和清理的核心功能，
# 支持多种过滤条件和安全操作模式

# 查找目标文件
# 参数：$1 - 目标目录，$2 - 保留天数，$3 - 文件模式，$4 - 排除模式
# 返回：符合条件的文件列表
# 功能：根据指定条件查找需要处理的文件
find_target_files() {
    local target_dir="$1" days_old="$2" file_pattern="$3" exclude_pattern="$4"
    local find_args=("-type" "f")
    
    # 添加时间条件
    [ "$days_old" -gt 0 ] && find_args+=("-mtime" "+$days_old")
    
    # 添加文件名模式
    [ -n "$file_pattern" ] && find_args+=("-name" "$file_pattern")
    
    # 添加排除模式
    [ -n "$exclude_pattern" ] && find_args+=("!" "-name" "$exclude_pattern")
    
    log_message "DEBUG" "执行查找命令: find '$target_dir' ${find_args[*]}"
    find "$target_dir" "${find_args[@]}" 2>/dev/null
}

# 处理单个文件
# 参数：$1 - 文件路径
# 功能：根据运行模式删除或预览文件，记录操作结果
# 优化：仅在需要时获取文件大小信息
process_file() {
    local file="$1"
    local file_size
    
    # 获取文件大小（优化：只在需要时获取）
    if [ "$VERBOSE" = "true" ] || [ "$DRY_RUN" = "true" ]; then
        file_size=$(get_file_size "$file")
    fi
    
    if [ "$DRY_RUN" = "true" ]; then
        log_message "INFO" "[预览] 将删除文件: $file${file_size:+ (大小: $file_size)}"
        echo "[预览] $file${file_size:+ ($file_size)}"
    else
        if rm -f "$file" 2>/dev/null; then
            log_message "INFO" "已删除文件: $file${file_size:+ (大小: $file_size)}"
            [ "$VERBOSE" = "true" ] && echo "已删除: $file${file_size:+ ($file_size)}"
        else
            log_message "ERROR" "删除失败: $file"
            echo "删除失败: $file"
        fi
    fi
}

# 执行文件清理
execute_cleanup() {
    local target_dir="$TARGET_DIR" days_old="$DAYS_OLD"
    local file_pattern="$FILE_PATTERN" exclude_pattern="$EXCLUDE_PATTERN"
    
    log_message "INFO" "开始清理操作"
    log_message "INFO" "目标目录: $target_dir, 保留天数: $days_old 天"
    [ -n "$file_pattern" ] && log_message "INFO" "文件模式: $file_pattern"
    [ -n "$exclude_pattern" ] && log_message "INFO" "排除模式: $exclude_pattern"
    
    local processed_files=0
    
    while IFS= read -r file; do
        [ -f "$file" ] && {
            process_file "$file"
            ((processed_files++))
        }
    done < <(find_target_files "$target_dir" "$days_old" "$file_pattern" "$exclude_pattern")
    
    log_message "INFO" "清理完成，共处理 $processed_files 个文件"
    echo "清理完成，共处理 $processed_files 个文件"
}

# ============================================================================
# 用户界面函数
# ============================================================================

# 显示帮助信息
show_help() {
    cat << 'EOF'
定时文件清理工具 v4.1 - 终极优化版本

功能: 智能清理指定目录中的过期文件，支持多种清理模式和安全验证

用法: ./file_cleanup.sh [选项]

选项:
  -d, --directory DIR     目标清理目录 (默认: 当前目录)
  -t, --days DAYS         文件保留天数 (默认: 7天)
  -p, --pattern PATTERN   文件名匹配模式
  -e, --exclude PATTERN   排除文件名模式
  -c, --config FILE       配置文件路径
      --log-dir DIR       日志目录路径
      --dry-run           预览模式 - 仅显示将被删除的文件
      --files-only        仅文件模式 - 只删除文件，保留目录
  -v, --verbose           详细输出
  -h, --help              显示帮助信息

示例:
  ./file_cleanup.sh -d /tmp -t 3 --dry-run
  ./file_cleanup.sh --files-only -p "*.log" -e "important*"
  ./file_cleanup.sh -c cleanup.conf -v

EOF
}

# 解析命令行参数
parse_arguments() {
    while [ $# -gt 0 ]; do
        case "$1" in
            -d|--directory) TARGET_DIR="$2"; shift 2 ;;
            -t|--days) DAYS_OLD="$2"; shift 2 ;;
            -p|--pattern) FILE_PATTERN="$2"; shift 2 ;;
            -e|--exclude) EXCLUDE_PATTERN="$2"; shift 2 ;;
            -c|--config) CONFIG_FILE="$2"; shift 2 ;;
            --log-dir) LOG_DIR="$2"; shift 2 ;;
            --dry-run) DRY_RUN="true"; shift ;;
            --files-only) FILES_ONLY_MODE="true"; shift ;;
            -v|--verbose) VERBOSE="true"; shift ;;
            -h|--help) show_help; exit 0 ;;
            *) echo "错误: 未知选项 '$1'" >&2; show_help; exit 1 ;;
        esac
    done
}

# ============================================================================
# 初始化和主程序
# ============================================================================

# 初始化系统配置
init_system_config() {
    log_message "INFO" "初始化配置..."
    
    set_default_config
    
    # 读取配置文件
    [ -n "$CONFIG_FILE" ] && read_config_file "$CONFIG_FILE"
    
    # 验证配置
    validate_config || { log_message "ERROR" "配置验证失败"; exit 1; }
    
    # 设置日志
    setup_logging
    
    log_message "INFO" "配置初始化完成 - 目标: $TARGET_DIR, 保留: ${DAYS_OLD}天"
}

# 设置日志系统
setup_logging() {
    [ -z "$LOG_DIR" ] && return 0
    
    if ensure_directory "$LOG_DIR"; then
        LOG_FILE="$LOG_DIR/file_cleanup_$(date '+%Y%m%d').log"
        log_message "DEBUG" "日志文件: $LOG_FILE"
    fi
}

# 信号处理
setup_signal_handlers() {
    trap 'log_message "WARNING" "收到中断信号，正在退出..."; exit 130' INT TERM
}

# 主程序入口
main_program() {
    setup_signal_handlers
    parse_arguments "$@"
    init_system_config
    
    log_message "INFO" "启动文件清理任务"
    [ "$DRY_RUN" = "true" ] && log_message "INFO" "预览模式已启用"
    [ "$FILES_ONLY_MODE" = "true" ] && log_message "INFO" "仅文件清理模式已启用"
    
    # 执行主要清理
    execute_cleanup "$TARGET_DIR" "$DAYS_OLD" "$FILE_PATTERN" "$EXCLUDE_PATTERN"
    
    # 清理日志文件
    cleanup_log_files
    
    log_message "INFO" "文件清理任务完成"
}

# 清理日志文件
cleanup_log_files() {
    [ -z "$LOG_DIR" ] || [ ! -d "$LOG_DIR" ] && return 0
    
    log_message "INFO" "开始清理日志文件"
    
    # 优化：使用单个find命令完成删除和计数
    local deleted_count=0
    while IFS= read -r -d '' logfile; do
        rm -f "$logfile" && ((deleted_count++))
    done < <(find "$LOG_DIR" -name "file_cleanup_*.log" -type f -mtime +"$LOG_ARCHIVE_DAYS" -print0 2>/dev/null)
    
    [ "$deleted_count" -gt 0 ] && log_message "INFO" "已删除 $deleted_count 个过期日志文件"
}

# 脚本入口点
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main_program "$@"
fi