#!/bin/bash

# 防火墙管理工具 - 极简单文件实现
# 支持iptables和UFW，提供命令行和交互式两种模式
# 作者: jason.wa
# 版本: V1.0
# 仓库地址: https://github.com/jincaiw/xcmd

set -euo pipefail

# ============================================================================
# 全局变量定义
# ============================================================================

# 脚本信息
SCRIPT_NAME="防火墙管理工具"
VERSION="V1.0"

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 状态符号
SUCCESS="✓"
ERROR="✗"
WARNING="⚠"

# 防火墙类型
FIREWALL_TYPE=""
USE_IPTABLES=false
USE_UFW=false

# 测试模式
TEST_MODE=${FIREWALL_TEST_MODE:-false}

# 规则持久化配置
if [[ "$TEST_MODE" == "true" ]]; then
    RULES_BACKUP_DIR="/tmp/firewall-backup-test"
else
    RULES_BACKUP_DIR="/etc/firewall-backup"
fi
IPTABLES_RULES_FILE="$RULES_BACKUP_DIR/iptables.rules"
UFW_RULES_FILE="$RULES_BACKUP_DIR/ufw.rules"
AUTO_BACKUP=${FIREWALL_AUTO_BACKUP:-true}

# ============================================================================
# 基础工具函数
# ============================================================================

# 打印成功信息
print_success() {
    echo -e "${GREEN}${SUCCESS}${NC} $1"
}

# 打印错误信息
print_error() {
    echo -e "${RED}${ERROR}${NC} $1" >&2
}

# 打印警告信息
print_warning() {
    echo -e "${YELLOW}${WARNING}${NC} $1"
}

# 打印信息
print_info() {
    echo -e "${BLUE}${1}${NC}"
}

# 检查root权限
check_root() {
    if [[ "$TEST_MODE" == "true" ]]; then
        print_warning "[测试模式] 跳过root权限检查"
        return 0
    fi
    
    if [[ $EUID -ne 0 ]]; then
        print_error "需要root权限，请使用sudo运行此脚本"
        exit 1
    fi
}

# 检测防火墙类型
detect_firewall() {
    if [[ "$TEST_MODE" == "true" ]]; then
        FIREWALL_TYPE="ufw"
        USE_UFW=true
        print_warning "[测试模式] 模拟UFW防火墙环境"
        return 0
    fi
    
    if command -v ufw >/dev/null 2>&1; then
        FIREWALL_TYPE="ufw"
        USE_UFW=true
        print_info "检测到UFW防火墙"
    elif command -v iptables >/dev/null 2>&1; then
        FIREWALL_TYPE="iptables"
        USE_IPTABLES=true
        print_info "检测到iptables防火墙"
    else
        print_error "未检测到支持的防火墙(iptables/ufw)"
        exit 1
    fi
}

# 执行命令(支持测试模式)
execute_command() {
    local cmd="$1"
    local description="$2"
    
    if [[ "$TEST_MODE" == "true" ]]; then
        print_warning "[测试模式] $description"
        print_info "[测试模式] 将执行: $cmd"
        
        # 在测试模式下，如果是保存规则的命令，创建一个测试文件
        if [[ "$cmd" =~ "ufw status numbered >" || "$cmd" =~ "iptables-save >" ]]; then
            local output_file=$(echo "$cmd" | sed -n "s/.*> *'\([^']*\)'.*/\1/p")
            if [[ -n "$output_file" ]]; then
                echo "# 测试模式生成的防火墙规则备份文件" > "$output_file"
                echo "# 生成时间: $(date)" >> "$output_file"
                echo "# 防火墙类型: $FIREWALL_TYPE" >> "$output_file"
                if [[ "$FIREWALL_TYPE" == "ufw" ]]; then
                    echo "Status: active" >> "$output_file"
                    echo "To                         Action      From" >> "$output_file"
                    echo "--                         ------      ----" >> "$output_file"
                    echo "22/tcp                     ALLOW       Anywhere" >> "$output_file"
                else
                    echo "*filter" >> "$output_file"
                    echo ":INPUT ACCEPT [0:0]" >> "$output_file"
                    echo ":FORWARD ACCEPT [0:0]" >> "$output_file"
                    echo ":OUTPUT ACCEPT [0:0]" >> "$output_file"
                    echo "COMMIT" >> "$output_file"
                fi
            fi
        fi
        return 0
    else
        print_info "$description"
        if eval "$cmd"; then
            print_success "操作成功"
            return 0
        else
            print_error "操作失败"
            return 1
        fi
    fi
}

# ============================================================================
# 规则持久化功能
# ============================================================================

# 创建备份目录
ensure_backup_dir() {
    if [[ ! -d "$RULES_BACKUP_DIR" ]]; then
        mkdir -p "$RULES_BACKUP_DIR"
        if [[ $? -eq 0 ]]; then
            if [[ "$TEST_MODE" == "true" ]]; then
                print_warning "[测试模式] 创建备份目录: $RULES_BACKUP_DIR"
            else
                print_success "创建备份目录: $RULES_BACKUP_DIR"
            fi
        else
            print_error "创建备份目录失败: $RULES_BACKUP_DIR"
            return 1
        fi
    fi
    return 0
}

# 保存当前防火墙规则
save_rules() {
    local backup_file="${1:-}"
    local timestamp=$(date +"%Y%m%d_%H%M%S")
    
    print_info "保存当前防火墙规则..."
    
    # 确保备份目录存在
    ensure_backup_dir || return 1
    
    if [[ "$USE_UFW" == "true" ]]; then
        local ufw_backup
        if [[ -n "$backup_file" ]]; then
            # 用户提供了自定义文件名，确保保存到备份目录
            ufw_backup="$RULES_BACKUP_DIR/$backup_file"
        else
            # 使用默认文件名
            ufw_backup="$UFW_RULES_FILE.$timestamp"
        fi
        execute_command "ufw status numbered > '$ufw_backup'" "保存UFW规则到 $ufw_backup"
        if [[ $? -eq 0 && -z "$backup_file" ]]; then
            # 创建最新规则的符号链接
            execute_command "ln -sf '$ufw_backup' '$UFW_RULES_FILE'" "创建最新规则链接"
        fi
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        local iptables_backup
        if [[ -n "$backup_file" ]]; then
            # 用户提供了自定义文件名，确保保存到备份目录
            iptables_backup="$RULES_BACKUP_DIR/$backup_file"
        else
            # 使用默认文件名
            iptables_backup="$IPTABLES_RULES_FILE.$timestamp"
        fi
        execute_command "iptables-save > '$iptables_backup'" "保存iptables规则到 $iptables_backup"
        if [[ $? -eq 0 && -z "$backup_file" ]]; then
            # 创建最新规则的符号链接
            execute_command "ln -sf '$iptables_backup' '$IPTABLES_RULES_FILE'" "创建最新规则链接"
        fi
    fi
}

# 从文件恢复防火墙规则
restore_rules() {
    local restore_file="${1:-}"
    
    print_info "恢复防火墙规则..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        local ufw_restore="${restore_file:-$UFW_RULES_FILE}"
        if [[ ! -f "$ufw_restore" ]]; then
            print_error "UFW规则文件不存在: $ufw_restore"
            return 1
        fi
        
        print_warning "恢复UFW规则将重置当前所有规则！"
        read -p "确认恢复？(y/N): " confirm
        
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            execute_command "ufw --force reset" "重置UFW规则"
            # UFW规则文件是状态输出，需要手动解析和应用
            print_warning "UFW规则恢复需要手动重新配置，请参考备份文件: $ufw_restore"
            execute_command "cat '$ufw_restore'" "显示备份的UFW规则"
        else
            print_info "操作已取消"
        fi
        
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        local iptables_restore="${restore_file:-$IPTABLES_RULES_FILE}"
        if [[ ! -f "$iptables_restore" ]]; then
            print_error "iptables规则文件不存在: $iptables_restore"
            return 1
        fi
        
        print_warning "恢复iptables规则将替换当前所有规则！"
        read -p "确认恢复？(y/N): " confirm
        
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            execute_command "iptables-restore < '$iptables_restore'" "恢复iptables规则从 $iptables_restore"
        else
            print_info "操作已取消"
        fi
    fi
}

# 自动备份当前规则
auto_backup_rules() {
    if [[ "$AUTO_BACKUP" == "true" ]]; then
        print_info "自动备份当前规则..."
        local timestamp=$(date +"%Y%m%d_%H%M%S")
        save_rules "auto_backup_$timestamp"
    fi
}

# 列出所有备份文件
list_backups() {
    print_info "列出所有备份文件..."
    
    if [[ ! -d "$RULES_BACKUP_DIR" ]]; then
        print_warning "备份目录不存在: $RULES_BACKUP_DIR"
        return 1
    fi
    
    echo -e "${BLUE}备份目录: $RULES_BACKUP_DIR${NC}"
    
    # 检查目录是否为空
    if [[ -z "$(ls -A "$RULES_BACKUP_DIR" 2>/dev/null)" ]]; then
        print_warning "备份目录为空，没有找到任何备份文件"
        return 0
    fi
    
    echo -e "${YELLOW}所有备份文件:${NC}"
    ls -la "$RULES_BACKUP_DIR"/ 2>/dev/null
    
    echo
    if [[ "$USE_UFW" == "true" ]]; then
        echo -e "${YELLOW}UFW相关备份文件:${NC}"
        ls -la "$RULES_BACKUP_DIR"/ufw.rules* 2>/dev/null || echo "  无UFW默认备份文件"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        echo -e "${YELLOW}iptables相关备份文件:${NC}"
        ls -la "$RULES_BACKUP_DIR"/iptables.rules* 2>/dev/null || echo "  无iptables默认备份文件"
    fi
    
    echo -e "${YELLOW}自动备份文件:${NC}"
    ls -la "$RULES_BACKUP_DIR"/auto_backup_* 2>/dev/null || echo "  无自动备份文件"
    
    echo -e "${YELLOW}用户自定义备份文件:${NC}"
    # 列出不匹配默认模式的文件
    find "$RULES_BACKUP_DIR" -maxdepth 1 -type f ! -name "ufw.rules*" ! -name "iptables.rules*" ! -name "auto_backup_*" -exec ls -la {} \; 2>/dev/null || echo "  无用户自定义备份文件"
}

# ============================================================================
# 主程序入口
# ============================================================================

show_help() {
    cat << EOF
${SCRIPT_NAME} v${VERSION}

用法: $0 [选项]

选项:
  -s, --status              显示防火墙状态
  --start                   启动防火墙
  --stop                    停止防火墙
  --restart                 重启防火墙
  --allow-port <端口> [协议] 开放端口 (默认tcp)
  --deny-port <端口> [协议]  关闭端口 (默认tcp)
  --allow-ip <IP地址>       允许IP访问
  --deny-ip <IP地址>        阻止IP访问
  --allow-ip-port <IP> <端口> <协议>  允许特定IP访问指定端口
  --deny-ip-port <IP> <端口> <协议>   阻止特定IP访问指定端口
  --reset                   重置所有规则
  --quick-ssh               快速开放SSH(端口22)
  --save-rules [文件名]      保存当前防火墙规则
  --restore-rules [文件名]   恢复防火墙规则
  --list-backups            列出所有备份文件
  -i, --interactive         交互式菜单模式
  -h, --help                显示此帮助信息

示例:
  $0 --status
  $0 --allow-port 80
  $0 --allow-port 443 tcp
  $0 --allow-ip 192.168.1.100
  $0 --allow-ip-port 192.168.1.100 22 tcp
  $0 --interactive

环境变量:
  FIREWALL_TEST_MODE=true   启用测试模式(不执行实际命令)

EOF
}

# ============================================================================
# 防火墙操作函数
# ============================================================================

# 显示防火墙状态
show_firewall_status() {
    print_info "检查防火墙状态..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw status verbose" "获取UFW状态"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "iptables -L -n -v" "获取iptables规则"
    fi
}

# 启动防火墙
start_firewall() {
    print_info "启动防火墙..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw --force enable" "启动UFW防火墙"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "systemctl start iptables" "启动iptables服务"
    fi
}

# 停止防火墙
stop_firewall() {
    print_info "停止防火墙..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw --force disable" "停止UFW防火墙"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "systemctl stop iptables" "停止iptables服务"
    fi
}

# 重启防火墙
restart_firewall() {
    print_info "重启防火墙..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw --force disable && ufw --force enable" "重启UFW防火墙"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "systemctl restart iptables" "重启iptables服务"
    fi
}

# 重置防火墙规则
reset_firewall() {
    print_warning "即将重置所有防火墙规则，此操作不可逆！"
    read -p "确认重置？(y/N): " confirm
    
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        print_info "重置防火墙规则..."
        
        if [[ "$USE_UFW" == "true" ]]; then
            execute_command "ufw --force reset" "重置UFW规则"
        elif [[ "$USE_IPTABLES" == "true" ]]; then
            execute_command "iptables -F && iptables -X && iptables -t nat -F && iptables -t nat -X" "清空iptables规则"
        fi
    else
        print_info "操作已取消"
    fi
}

# 快速SSH配置
quick_ssh() {
    print_info "快速开放SSH端口(22)..."
    allow_port "22" "tcp"
}

# 开放端口
allow_port() {
    local port="$1"
    local protocol="${2:-tcp}"
    
    # 验证端口号
    if ! [[ "$port" =~ ^[0-9]+$ ]] || [[ "$port" -lt 1 ]] || [[ "$port" -gt 65535 ]]; then
        print_error "无效的端口号: $port (范围: 1-65535)"
        return 1
    fi
    
    # 验证协议
    if [[ "$protocol" != "tcp" && "$protocol" != "udp" ]]; then
        print_error "无效的协议: $protocol (支持: tcp, udp)"
        return 1
    fi
    
    # 自动备份当前规则
    auto_backup_rules
    
    print_info "开放端口 $port/$protocol..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw allow $port/$protocol" "UFW开放端口 $port/$protocol"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "iptables -A INPUT -p $protocol --dport $port -j ACCEPT" "iptables开放端口 $port/$protocol"
    fi
}

# 关闭端口
deny_port() {
    local port="$1"
    local protocol="${2:-tcp}"
    
    # 验证端口号
    if ! [[ "$port" =~ ^[0-9]+$ ]] || [[ "$port" -lt 1 ]] || [[ "$port" -gt 65535 ]]; then
        print_error "无效的端口号: $port (范围: 1-65535)"
        return 1
    fi
    
    # 验证协议
    if [[ "$protocol" != "tcp" && "$protocol" != "udp" ]]; then
        print_error "无效的协议: $protocol (支持: tcp, udp)"
        return 1
    fi
    
    # 自动备份当前规则
    auto_backup_rules
    
    print_info "关闭端口 $port/$protocol..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw deny $port/$protocol" "UFW关闭端口 $port/$protocol"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "iptables -A INPUT -p $protocol --dport $port -j DROP" "iptables关闭端口 $port/$protocol"
    fi
}

# 验证端口号
validate_port() {
    local port="$1"
    if ! [[ "$port" =~ ^[0-9]+$ ]] || [[ "$port" -lt 1 ]] || [[ "$port" -gt 65535 ]]; then
        return 1
    fi
    return 0
}

# 验证协议
validate_protocol() {
    local protocol="$1"
    if [[ "$protocol" != "tcp" && "$protocol" != "udp" ]]; then
        return 1
    fi
    return 0
}

# 验证IP地址格式
validate_ip() {
    local ip="$1"
    local regex="^([0-9]{1,3}\.){3}[0-9]{1,3}$"
    
    if [[ ! "$ip" =~ $regex ]]; then
        return 1
    fi
    
    # 检查每个数字段是否在0-255范围内
    IFS='.' read -ra ADDR <<< "$ip"
    for i in "${ADDR[@]}"; do
        if [[ "$i" -gt 255 ]]; then
            return 1
        fi
    done
    
    return 0
}

# 允许IP访问
allow_ip() {
    local ip="$1"
    
    # 验证IP地址
    if ! validate_ip "$ip"; then
        print_error "无效的IP地址: $ip"
        return 1
    fi
    
    # 自动备份当前规则
    auto_backup_rules
    
    print_info "允许IP $ip 访问..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw allow from $ip" "UFW允许IP $ip"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "iptables -A INPUT -s $ip -j ACCEPT" "iptables允许IP $ip"
    fi
}

# 阻止IP访问
deny_ip() {
    local ip="$1"
    
    # 验证IP地址
    if ! validate_ip "$ip"; then
        print_error "无效的IP地址: $ip"
        return 1
    fi
    
    # 自动备份当前规则
    auto_backup_rules
    
    print_info "阻止IP $ip 访问..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw deny from $ip" "UFW阻止IP $ip"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "iptables -A INPUT -s $ip -j DROP" "iptables阻止IP $ip"
    fi
}

# 允许特定IP访问指定端口
allow_ip_port() {
    local ip="$1"
    local port="$2"
    local protocol="$3"
    
    # 验证IP地址
    if ! validate_ip "$ip"; then
        print_error "无效的IP地址: $ip"
        return 1
    fi
    
    # 验证端口
    if ! validate_port "$port"; then
        print_error "无效的端口: $port"
        return 1
    fi
    
    # 验证协议
    if ! validate_protocol "$protocol"; then
        print_error "无效的协议: $protocol (支持: tcp, udp)"
        return 1
    fi
    
    # 自动备份当前规则
    auto_backup_rules
    
    print_info "允许IP $ip 访问端口 $port/$protocol..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw allow from $ip to any port $port proto $protocol" "UFW允许IP $ip 访问端口 $port/$protocol"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "iptables -A INPUT -s $ip -p $protocol --dport $port -j ACCEPT" "iptables允许IP $ip 访问端口 $port/$protocol"
    fi
}

# 阻止特定IP访问指定端口
deny_ip_port() {
    local ip="$1"
    local port="$2"
    local protocol="$3"
    
    # 验证IP地址
    if ! validate_ip "$ip"; then
        print_error "无效的IP地址: $ip"
        return 1
    fi
    
    # 验证端口
    if ! validate_port "$port"; then
        print_error "无效的端口: $port"
        return 1
    fi
    
    # 验证协议
    if ! validate_protocol "$protocol"; then
        print_error "无效的协议: $protocol (支持: tcp, udp)"
        return 1
    fi
    
    # 自动备份当前规则
    auto_backup_rules
    
    print_info "阻止IP $ip 访问端口 $port/$protocol..."
    
    if [[ "$USE_UFW" == "true" ]]; then
        execute_command "ufw deny from $ip to any port $port proto $protocol" "UFW阻止IP $ip 访问端口 $port/$protocol"
    elif [[ "$USE_IPTABLES" == "true" ]]; then
        execute_command "iptables -A INPUT -s $ip -p $protocol --dport $port -j DROP" "iptables阻止IP $ip 访问端口 $port/$protocol"
    fi
}

# ============================================================================
# 交互式菜单
# ============================================================================

# 交互式菜单模式
interactive_menu() {
    while true; do
        echo
        print_info "=== ${SCRIPT_NAME} v${VERSION} ==="
        print_info "当前防火墙类型: ${FIREWALL_TYPE}"
        echo
        echo "请选择操作:"
        echo "1) 查看防火墙状态"
        echo "2) 启动防火墙"
        echo "3) 停止防火墙"
        echo "4) 重启防火墙"
        echo "5) 开放端口"
        echo "6) 关闭端口"
        echo "7) IP访问控制"
        echo "8) 重置所有规则"
        echo "9) 快速开放SSH"
        echo "10) 保存防火墙规则"
        echo "11) 恢复防火墙规则"
        echo "12) 列出备份文件"
        echo "0) 退出"
        echo
        
        read -p "请输入选择 [0-12]: " choice
        
        case $choice in
            1)
                show_firewall_status
                ;;
            2)
                start_firewall
                ;;
            3)
                stop_firewall
                ;;
            4)
                restart_firewall
                ;;
            5)
                echo
                read -p "请输入端口号: " port
                read -p "请输入协议 (tcp/udp) [默认tcp]: " protocol
                protocol=${protocol:-tcp}
                allow_port "$port" "$protocol"
                ;;
            6)
                echo
                read -p "请输入端口号: " port
                read -p "请输入协议 (tcp/udp) [默认tcp]: " protocol
                protocol=${protocol:-tcp}
                deny_port "$port" "$protocol"
                ;;
            7)
                ip_control_submenu
                ;;
            8)
                reset_firewall
                ;;
            9)
                quick_ssh
                ;;
            10)
                echo
                read -p "请输入备份文件名 (留空使用默认名称): " backup_name
                if [[ -z "$backup_name" ]]; then
                    save_rules
                else
                    save_rules "$backup_name"
                fi
                ;;
            11)
                echo
                read -p "请输入要恢复的备份文件名 (留空使用最新备份): " backup_name
                if [[ -z "$backup_name" ]]; then
                    restore_rules
                else
                    restore_rules "$backup_name"
                fi
                ;;
            12)
                list_backups
                ;;
            0)
                print_info "退出程序"
                exit 0
                ;;
            *)
                print_error "无效选择，请输入 0-12"
                ;;
        esac
        
        echo
        read -p "按回车键继续..."
    done
}

# IP控制子菜单
ip_control_submenu() {
    while true; do
        echo
        print_info "=== IP访问控制 ==="
        echo "1) 允许IP访问"
        echo "2) 阻止IP访问"
        echo "3) 允许IP访问指定端口"
        echo "4) 阻止IP访问指定端口"
        echo "0) 返回主菜单"
        echo
        
        read -p "请输入选择 [0-4]: " choice
        
        case $choice in
            1)
                echo
                read -p "请输入IP地址: " ip
                allow_ip "$ip"
                break
                ;;
            2)
                echo
                read -p "请输入IP地址: " ip
                deny_ip "$ip"
                break
                ;;
            3)
                echo
                read -p "请输入IP地址: " ip
                read -p "请输入端口号: " port
                read -p "请输入协议 (tcp/udp): " protocol
                allow_ip_port "$ip" "$port" "$protocol"
                break
                ;;
            4)
                echo
                read -p "请输入IP地址: " ip
                read -p "请输入端口号: " port
                read -p "请输入协议 (tcp/udp): " protocol
                deny_ip_port "$ip" "$port" "$protocol"
                break
                ;;
            0)
                break
                ;;
            *)
                print_error "无效选择，请输入 0-4"
                ;;
        esac
    done
}

# ============================================================================
# 主程序入口
# ============================================================================

# 参数解析函数
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -s|--status)
                show_firewall_status
                exit 0
                ;;
            --start)
                start_firewall
                exit 0
                ;;
            --stop)
                stop_firewall
                exit 0
                ;;
            --restart)
                restart_firewall
                exit 0
                ;;
            --allow-port)
                if [[ -z "${2:-}" ]]; then
                    print_error "--allow-port 需要端口号参数"
                    exit 1
                fi
                local port="$2"
                local protocol="${3:-tcp}"
                allow_port "$port" "$protocol"
                shift 2
                if [[ "$protocol" != "tcp" && "$protocol" != "udp" ]]; then
                    shift
                fi
                exit 0
                ;;
            --deny-port)
                if [[ -z "${2:-}" ]]; then
                    print_error "--deny-port 需要端口号参数"
                    exit 1
                fi
                local port="$2"
                local protocol="${3:-tcp}"
                deny_port "$port" "$protocol"
                shift 2
                if [[ "$protocol" != "tcp" && "$protocol" != "udp" ]]; then
                    shift
                fi
                exit 0
                ;;
            --allow-ip)
                if [[ -z "${2:-}" ]]; then
                    print_error "--allow-ip 需要IP地址参数"
                    exit 1
                fi
                allow_ip "$2"
                shift
                exit 0
                ;;
            --deny-ip)
                if [[ -z "${2:-}" ]]; then
                    print_error "--deny-ip 需要IP地址参数"
                    exit 1
                fi
                deny_ip "$2"
                shift
                exit 0
                ;;
            --allow-ip-port)
                if [[ -z "${2:-}" || -z "${3:-}" || -z "${4:-}" ]]; then
                    print_error "--allow-ip-port 需要 <IP> <端口> <协议> 三个参数"
                    exit 1
                fi
                allow_ip_port "$2" "$3" "$4"
                shift 3
                exit 0
                ;;
            --deny-ip-port)
                if [[ -z "${2:-}" || -z "${3:-}" || -z "${4:-}" ]]; then
                    print_error "--deny-ip-port 需要 <IP> <端口> <协议> 三个参数"
                    exit 1
                fi
                deny_ip_port "$2" "$3" "$4"
                shift 3
                exit 0
                ;;
            --reset)
                reset_firewall
                exit 0
                ;;
            --quick-ssh)
                quick_ssh
                exit 0
                ;;
            --save-rules)
                if [[ -z "${2:-}" ]]; then
                    save_rules
                else
                    save_rules "$2"
                    shift
                fi
                exit 0
                ;;
            --restore-rules)
                if [[ -z "${2:-}" ]]; then
                    restore_rules
                else
                    restore_rules "$2"
                    shift
                fi
                exit 0
                ;;
            --list-backups)
                list_backups
                exit 0
                ;;
            -i|--interactive)
                interactive_menu
                exit 0
                ;;
            -h|--help)
                show_help
                exit 0
                ;;
            *)
                print_error "未知选项: $1"
                show_help
                exit 1
                ;;
        esac
        shift
    done
}

# 主函数
main() {
    # 检查权限
    check_root
    
    # 检测防火墙类型
    detect_firewall
    
    # 如果没有参数，显示帮助
    if [[ $# -eq 0 ]]; then
        show_help
        exit 0
    fi
    
    # 解析参数并执行相应功能
    parse_arguments "$@"
}

# 脚本入口点
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi