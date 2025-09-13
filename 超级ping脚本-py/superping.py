#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
SuperPing - 高性能批量ICMP Ping工具

功能特性:
- 支持单个IP、IP范围、CIDR网络和域名
- 多线程并发扫描
- 详细的统计信息和结果输出
- 跨平台兼容性
"""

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

try:
    from tqdm import tqdm
except ImportError:
    tqdm = None


# 自定义异常类
class SuperPingError(Exception):
    """SuperPing基础异常类"""
    pass


class HostResolutionError(SuperPingError):
    """主机解析异常"""
    pass


class PingExecutionError(SuperPingError):
    """Ping执行异常"""
    pass


class FileOperationError(SuperPingError):
    """文件操作异常"""
    pass


class ConfigurationError(SuperPingError):
    """配置异常"""
    pass


@dataclass
class HostEntry:
    """主机条目，存储原始输入和解析后的IP地址"""
    original: str
    ip: str
    
    def __str__(self) -> str:
        """格式化显示主机信息"""
        return f"{self.original} ({self.ip})" if self.original != self.ip else self.ip


@dataclass
class PingResult:
    """Ping测试结果，包含主机信息、可达性和响应时间"""
    host: HostEntry
    is_reachable: bool
    response_time: Optional[float] = None  # 毫秒
    
    @property
    def time_display(self) -> str:
        """格式化响应时间显示"""
        return f"{self.response_time:.2f}ms" if self.response_time else "无数据"


class PingExecutor:
    """ICMP Ping执行器，负责执行ping命令和解析结果"""
    
    # 平台相关的ping命令参数映射
    PLATFORM_CONFIG = {
        'windows': {'timeout_param': '-w', 'count_param': '-n', 'timeout_multiplier': 1000},
        'default': {'timeout_param': '-W', 'count_param': '-c', 'timeout_multiplier': 1}
    }
    
    def __init__(self, count: int = 1, timeout: int = 1):
        """初始化Ping执行器
        
        Args:
            count: ping请求次数
            timeout: 超时时间（秒）
        """
        self.platform = platform.system().lower()
        self.count = count
        self.timeout = timeout
        self._config = self._get_platform_config()
    
    def _get_platform_config(self) -> Dict[str, Any]:
        """获取当前平台的ping命令配置"""
        return self.PLATFORM_CONFIG.get(self.platform, self.PLATFORM_CONFIG['default'])
    
    def _build_ping_command(self, target_ip: str) -> List[str]:
        """构建跨平台ping命令
        
        Args:
            target_ip: 目标IP地址
            
        Returns:
            ping命令参数列表
        """
        timeout_value = self.timeout * self._config['timeout_multiplier']
        return [
            'ping',
            self._config['count_param'], str(self.count),
            self._config['timeout_param'], str(timeout_value),
            target_ip
        ]
    
    def _extract_response_time(self, ping_output: str) -> Optional[float]:
        """从ping输出中提取响应时间
        
        Args:
            ping_output: ping命令的标准输出
            
        Returns:
            响应时间（毫秒），如果未找到则返回None
        """
        time_pattern = r'time[=<]\s*(\d+\.?\d*)\s*ms'
        match = re.search(time_pattern, ping_output, re.IGNORECASE)
        return float(match.group(1)) if match else None
    
    def ping_host(self, host: HostEntry) -> PingResult:
        """执行单个主机的ping测试
        
        Args:
            host: 主机条目
            
        Returns:
            ping测试结果
            
        Raises:
            PingExecutionError: ping执行严重错误时抛出
        """
        try:
            command = self._build_ping_command(host.ip)
            logging.debug(f"执行ping命令: {' '.join(command)}")
            
            process_result = subprocess.run(
                command,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                timeout=self.timeout + 5  # 额外的进程超时时间
            )
            
            is_reachable = process_result.returncode == 0
            response_time = self._extract_response_time(process_result.stdout) if is_reachable else None
            
            return PingResult(host, is_reachable, response_time)
            
        except FileNotFoundError:
            logging.error("系统中未找到ping命令，请确保已正确安装")
            raise PingExecutionError("ping命令不可用")
        except subprocess.TimeoutExpired:
            logging.warning(f"ping命令执行超时: {host}")
            return PingResult(host, False, None)
        except (OSError, subprocess.SubprocessError) as e:
            # 系统级错误，可能需要抛出异常
            error_msg = f"ping命令执行失败: {e}"
            logging.error(f"主机 {host} {error_msg}")
            raise PingExecutionError(error_msg) from e
        except Exception as e:
            logging.error(f"ping执行失败 {host}: {e}")
            return PingResult(host, False, None)


class InputValidator:
    """输入验证器，负责验证各种输入格式"""
    
    @staticmethod
    def is_valid_ipv4(ip: str) -> bool:
        """验证是否为有效的IPv4地址
        
        Args:
            ip: IP地址字符串
            
        Returns:
            是否为有效的IPv4地址
        """
        try:
            ipaddress.IPv4Address(ip)
            return True
        except ipaddress.AddressValueError:
            return False
    
    @staticmethod
    def is_valid_domain(domain: str) -> bool:
        """验证是否为有效的域名
        
        Args:
            domain: 域名字符串
            
        Returns:
            是否为有效的域名
        """
        if not domain or len(domain) > 253:
            return False
        
        # 域名正则表达式
        pattern = r'^(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$'
        return bool(re.match(pattern, domain))
    
    @staticmethod
    def is_ip_range(input_str: str) -> bool:
        """检查是否为IP范围格式
        
        Args:
            input_str: 输入字符串
            
        Returns:
            是否为IP范围格式
        """
        return '-' in input_str and '/' not in input_str
    
    @staticmethod
    def is_cidr_network(input_str: str) -> bool:
        """检查是否为CIDR网络格式
        
        Args:
            input_str: 输入字符串
            
        Returns:
            是否为CIDR网络格式
        """
        return '/' in input_str


class FileHandler:
    """文件处理器，统一处理所有文件操作"""
    
    @staticmethod
    def read_input_file(file_path: str) -> List[str]:
        """从文件读取主机列表
        
        Args:
            file_path: 输入文件路径
            
        Returns:
            文件中的主机列表
            
        Raises:
            FileOperationError: 文件操作失败时抛出
        """
        if not os.path.exists(file_path):
            error_msg = f"输入文件不存在: '{file_path}'"
            logging.error(error_msg)
            raise FileOperationError(error_msg)
        
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                hosts = [line.strip() for line in f if line.strip() and not line.strip().startswith('#')]
            logging.info(f"从文件 '{file_path}' 读取了 {len(hosts)} 个主机")
            return hosts
        except (IOError, OSError, UnicodeDecodeError) as e:
            error_msg = f"读取文件 '{file_path}' 失败: {e}"
            logging.error(error_msg)
            raise FileOperationError(error_msg) from e
        except Exception as e:
            error_msg = f"读取文件 '{file_path}' 时发生未知错误: {e}"
            logging.error(error_msg)
            raise FileOperationError(error_msg) from e
    
    @staticmethod
    def save_results_to_file(results: List[PingResult], file_path: str) -> None:
        """保存ping结果到文件
        
        Args:
            results: ping结果列表
            file_path: 输出文件路径
            
        Raises:
            FileOperationError: 文件操作失败时抛出
        """
        try:
            with open(file_path, 'w', encoding='utf-8') as f:
                f.write("SuperPing测试结果\n")
                f.write(f"测试时间: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
                f.write("=" * 50 + "\n\n")
                
                # 写入详细结果
                f.write("详细结果:\n")
                for result in results:
                    status = "可达" if result.is_reachable else "不可达"
                    if result.is_reachable and result.response_time is not None:
                        f.write(f"{result.host}: {status} - 平均响应时间: {result.response_time:.2f}ms\n")
                    else:
                        error_info = f" - {result.error_message}" if hasattr(result, 'error_message') and result.error_message else ""
                        f.write(f"{result.host}: {status}{error_info}\n")
                
                # 写入统计信息
                total_hosts = len(results)
                reachable_hosts = sum(1 for r in results if r.is_reachable)
                success_rate = (reachable_hosts / total_hosts) * 100 if total_hosts > 0 else 0
                
                f.write("\n统计信息:\n")
                f.write(f"总主机数: {total_hosts}\n")
                f.write(f"可达主机: {reachable_hosts}\n")
                f.write(f"不可达主机: {total_hosts - reachable_hosts}\n")
                f.write(f"成功率: {success_rate:.1f}%\n")
                
                # 计算平均响应时间
                valid_times = [r.response_time for r in results if r.is_reachable and r.response_time is not None]
                if valid_times:
                    avg_response_time = sum(valid_times) / len(valid_times)
                    f.write(f"平均响应时间: {avg_response_time:.2f}ms\n")
            
            logging.info(f"结果已保存到文件: {file_path}")
            
        except (IOError, OSError) as e:
            error_msg = f"保存结果到文件 '{file_path}' 失败: {e}"
            logging.error(error_msg)
            raise FileOperationError(error_msg) from e
        except Exception as e:
            error_msg = f"保存结果时发生未知错误: {e}"
            logging.error(error_msg)
            raise FileOperationError(error_msg) from e


class ResultFormatter:
    """结果格式化器，统一处理结果输出和显示"""
    
    @staticmethod
    def print_results(results: List[PingResult]) -> None:
        """打印ping测试结果
        
        Args:
            results: ping结果列表
        """
        if not results:
            print("没有测试结果")
            return
        
        print("\n=== Ping测试结果 ===")
        for result in results:
            status = "✓ 可达" if result.is_reachable else "✗ 不可达"
            if result.is_reachable and result.response_time is not None:
                print(f"{result.host}: {status} - 平均响应时间: {result.response_time:.2f}ms")
            else:
                error_info = f" - {result.error_message}" if hasattr(result, 'error_message') and result.error_message else ""
                print(f"{result.host}: {status}{error_info}")
    
    @staticmethod
    def print_statistics(results: List[PingResult]) -> None:
        """打印统计信息
        
        Args:
            results: ping结果列表
        """
        if not results:
            return
        
        total_hosts = len(results)
        reachable_hosts = sum(1 for r in results if r.is_reachable)
        success_rate = (reachable_hosts / total_hosts) * 100 if total_hosts > 0 else 0
        
        print(f"\n=== 统计信息 ===")
        print(f"总主机数: {total_hosts}")
        print(f"可达主机: {reachable_hosts}")
        print(f"不可达主机: {total_hosts - reachable_hosts}")
        print(f"成功率: {success_rate:.1f}%")
        
        # 计算平均响应时间
        valid_times = [r.response_time for r in results if r.is_reachable and r.response_time is not None]
        if valid_times:
            avg_response_time = sum(valid_times) / len(valid_times)
            print(f"平均响应时间: {avg_response_time:.2f}ms")


class InputProcessor:
    """输入处理器，统一处理所有输入来源和格式"""
    
    @staticmethod
    def process_inputs(host_inputs: List[str], file_path: Optional[str] = None) -> List[str]:
        """处理所有输入来源，返回统一的主机列表
        
        Args:
            host_inputs: 命令行输入的主机列表
            file_path: 可选的输入文件路径
            
        Returns:
            统一处理后的主机列表
            
        Raises:
            FileOperationError: 文件操作失败时抛出
            ConfigurationError: 配置错误时抛出
        """
        all_inputs = []
        
        # 处理文件输入
        if file_path:
            try:
                file_inputs = FileHandler.read_input_file(file_path)
                all_inputs.extend(file_inputs)
                logging.info(f"从文件 '{file_path}' 读取了 {len(file_inputs)} 个主机")
            except FileOperationError:
                raise
            except Exception as e:
                error_msg = f"读取文件失败: {e}"
                logging.error(error_msg)
                raise FileOperationError(error_msg) from e
        
        # 处理命令行输入
        if host_inputs:
            all_inputs.extend(host_inputs)
        
        # 验证是否有输入
        if not all_inputs:
            error_msg = "请提供要ping的主机列表或使用 -f 参数指定文件"
            logging.error(error_msg)
            raise ConfigurationError(error_msg)
        
        return all_inputs
    
    @staticmethod
    def validate_and_resolve_hosts(host_inputs: List[str]) -> List[HostEntry]:
        """验证并解析主机输入为主机条目列表
        
        Args:
            host_inputs: 主机输入列表
            
        Returns:
            解析后的主机条目列表
        """
        resolved_hosts = []
        
        for host_input in host_inputs:
            try:
                host_entries = HostResolver.expand_input(host_input)
                resolved_hosts.extend(host_entries)
                logging.debug(f"解析 '{host_input}' 得到 {len(host_entries)} 个主机")
            except HostResolutionError as e:
                logging.error(f"处理主机输入 '{host_input}' 失败: {e}")
                continue
            except Exception as e:
                logging.error(f"处理主机输入 '{host_input}' 失败: {e}")
                continue
        
        if not resolved_hosts:
            logging.error("没有有效的主机需要测试")
        
        return resolved_hosts


class HostResolver:
    """主机解析器，负责处理各种输入格式并解析为主机列表"""
    
    @staticmethod
    def resolve_domain(domain: str) -> Optional[str]:
        """解析域名为IP地址
        
        Args:
            domain: 域名
            
        Returns:
            解析得到的IP地址，失败时返回None
            
        Raises:
            HostResolutionError: 域名解析失败时抛出
        """
        try:
            return socket.gethostbyname(domain)
        except socket.gaierror as e:
            error_msg = f"域名解析失败 '{domain}': {e}"
            logging.error(error_msg)
            raise HostResolutionError(error_msg) from e
    
    @classmethod
    def parse_ip_range(cls, range_str: str) -> List[HostEntry]:
        """解析IP范围格式 (如: 192.168.1.1-192.168.1.10 或 192.168.1.1-10)
        
        Args:
            range_str: IP范围字符串
            
        Returns:
            主机条目列表
        """
        try:
            start_ip, end_part = map(str.strip, range_str.split('-', 1))
            start_octets = start_ip.split('.')
            
            if len(start_octets) != 4:
                raise ValueError(f"无效的起始IP地址: {start_ip}")
            
            # 验证起始IP
            start_addr = ipaddress.IPv4Address(start_ip)
            
            # 处理结束部分
            if '.' in end_part:
                # 完整IP地址格式：192.168.1.1-192.168.1.10
                end_ip = end_part
                end_addr = ipaddress.IPv4Address(end_ip)
                
                # 确保在同一个子网
                start_base = '.'.join(start_octets[:3])
                end_base = '.'.join(end_ip.split('.')[:3])
                if start_base != end_base:
                    raise ValueError("IP范围必须在同一个子网内")
                
                start_last_octet = int(start_octets[3])
                end_last_octet = int(end_ip.split('.')[3])
            else:
                # 简化格式：192.168.1.1-10（表示192.168.1.1到192.168.1.10）
                end_last_octet = int(end_part)
                start_last_octet = int(start_octets[3])
                
                # 验证范围
                if not (0 <= end_last_octet <= 255):
                    raise ValueError(f"无效的结束八位组: {end_last_octet}")
            
            if start_last_octet > end_last_octet:
                raise ValueError("起始IP不能大于结束IP")
            
            # 生成IP列表
            hosts = []
            base_ip = '.'.join(start_octets[:3])
            
            for i in range(start_last_octet, end_last_octet + 1):
                ip = f"{base_ip}.{i}"
                hosts.append(HostEntry(original=range_str, ip=ip))
            
            return hosts
            
        except Exception as e:
            logging.error(f"IP范围解析失败 '{range_str}': {e}")
            return []
    
    @classmethod
    def parse_cidr_network(cls, cidr_str: str) -> List[HostEntry]:
        """解析CIDR网络格式 (如: 192.168.1.0/24)
        
        Args:
            cidr_str: CIDR网络字符串
            
        Returns:
            主机条目列表
        """
        try:
            network = ipaddress.IPv4Network(cidr_str, strict=False)
            return [HostEntry(str(host), str(host)) for host in network.hosts()]
        except Exception as e:
            logging.error(f"CIDR网络解析失败 '{cidr_str}': {e}")
            return []
    
    @classmethod
    def expand_input(cls, input_str: str) -> List[HostEntry]:
        """根据输入字符串类型解析为主机列表
        
        Args:
            input_str: 输入字符串（IP、IP范围、CIDR或域名）
            
        Returns:
            解析得到的主机条目列表
            
        Raises:
            HostResolutionError: 输入解析失败时抛出
        """
        input_str = input_str.strip()
        if not input_str:
            return []
        
        try:
            # IP范围格式
            if InputValidator.is_ip_range(input_str):
                return cls.parse_ip_range(input_str)
            
            # CIDR网络格式
            elif InputValidator.is_cidr_network(input_str):
                return cls.parse_cidr_network(input_str)
            
            # 单个IP地址
            elif InputValidator.is_valid_ipv4(input_str):
                return [HostEntry(input_str, input_str)]
            
            # 域名
            elif InputValidator.is_valid_domain(input_str):
                try:
                    resolved_ip = cls.resolve_domain(input_str)
                    return [HostEntry(input_str, resolved_ip)]
                except HostResolutionError:
                    # 域名解析失败，返回空列表但不抛出异常
                    return []
            
            else:
                error_msg = f"无效的输入格式: '{input_str}'"
                logging.error(error_msg)
                raise HostResolutionError(error_msg)
                
        except HostResolutionError:
            # 重新抛出自定义异常
            raise
        except Exception as e:
            error_msg = f"输入解析失败 '{input_str}': {e}"
            logging.error(error_msg)
            raise HostResolutionError(error_msg) from e


class LoggingConfig:
    """日志配置管理器"""
    
    @classmethod
    def setup_logging(cls, level: str = 'INFO', log_file: Optional[str] = None, verbose: bool = False) -> None:
        """配置日志系统
        
        Args:
            level: 日志级别
            log_file: 日志文件路径（可选）
            verbose: 是否启用详细输出
        """
        # 根据verbose参数调整日志级别
        if verbose:
            log_level = logging.DEBUG
        else:
            log_level = getattr(logging, level.upper(), logging.INFO)
        
        # 配置日志格式
        if verbose:
            log_format = '%(asctime)s - %(name)s - %(levelname)s - %(message)s'
        else:
            log_format = '%(levelname)s: %(message)s'
        
        # 基础配置
        logging.basicConfig(
            level=log_level,
            format=log_format,
            force=True
        )
        
        # 如果指定了日志文件，添加文件处理器
        if log_file:
            file_handler = logging.FileHandler(log_file, encoding='utf-8')
            file_handler.setLevel(log_level)
            file_handler.setFormatter(logging.Formatter(log_format))
            logging.getLogger().addHandler(file_handler)








class SuperPing:
    """SuperPing主类，整合所有ping测试功能"""
    
    def __init__(self, timeout: int = 3, count: int = 1, workers: int = 50, verbose: bool = False):
        """初始化SuperPing实例
        
        Args:
            timeout: ping超时时间（秒）
            count: 每个主机的ping次数
            workers: 并发线程数
            verbose: 是否启用详细输出
        """
        self.timeout = timeout
        self.count = count
        self.workers = workers
        self.verbose = verbose
        
        # 初始化组件
        self.ping_executor = PingExecutor(timeout=timeout, count=count)
    
    def execute_ping_tests(self, host_inputs: List[str]) -> List[PingResult]:
        """执行批量ping测试
        
        Args:
            host_inputs: 主机输入列表（IP、域名、范围等）
            
        Returns:
            ping测试结果列表
        """
        # 使用InputProcessor统一处理主机输入
        resolved_hosts = InputProcessor.validate_and_resolve_hosts(host_inputs)
        
        if not resolved_hosts:
            logging.error("没有有效的主机需要测试")
            return []
        
        logging.info(f"开始ping测试，共{len(resolved_hosts)}个主机，使用{self.workers}个线程")
        
        # 执行并发ping测试
        ping_results = []
        with ThreadPoolExecutor(max_workers=self.workers) as executor:
            # 提交所有任务
            future_to_host_mapping = {
                executor.submit(self.ping_executor.ping_host, host): host 
                for host in resolved_hosts
            }
            
            # 使用进度条显示进度（如果可用）
            if tqdm:
                progress_bar = tqdm(total=len(resolved_hosts), desc="Ping测试进度", unit="host")
            else:
                progress_bar = None
                
            try:
                for completed_future in as_completed(future_to_host_mapping):
                    current_host = future_to_host_mapping[completed_future]
                    try:
                        ping_result = completed_future.result()
                        ping_results.append(ping_result)
                        
                        if self.verbose:
                            status_text = "可达" if ping_result.is_reachable else "不可达"
                            time_info = f" ({ping_result.time_display})" if ping_result.is_reachable else ""
                            logging.info(f"{current_host} - {status_text}{time_info}")
                            
                    except Exception as e:
                        logging.error(f"ping {current_host} 时发生错误: {e}")
                        # 创建失败结果
                        ping_results.append(PingResult(
                            host=current_host,
                            is_reachable=False,
                            response_time=None
                        ))
                    finally:
                        if progress_bar:
                            progress_bar.update(1)
            finally:
                if progress_bar:
                    progress_bar.close()
        
        return ping_results
    
    def run_from_args(self, args: argparse.Namespace) -> List[PingResult]:
        """根据命令行参数执行ping测试
        
        Args:
            args: 解析后的命令行参数
            
        Returns:
            ping测试结果列表
            
        Raises:
            ConfigurationError: 配置错误时抛出
            FileOperationError: 文件操作失败时抛出
        """
        try:
            # 使用InputProcessor统一处理输入
            host_inputs = InputProcessor.process_inputs(args.hosts or [], args.file)
            
            # 执行ping测试
            results = self.execute_ping_tests(host_inputs)
            
            # 输出结果
            if results:
                ResultFormatter.print_results(results)
                ResultFormatter.print_statistics(results)
                
                # 保存到文件（如果指定）
                if args.output:
                    FileHandler.save_results_to_file(results, args.output)
            
            return results
            
        except (ConfigurationError, FileOperationError):
            # 重新抛出已知的自定义异常
            raise
        except Exception as e:
            error_msg = f"程序执行失败: {e}"
            logging.error(error_msg)
            raise ConfigurationError(error_msg) from e


def parse_arguments() -> argparse.Namespace:
    """解析命令行参数
    
    Returns:
        解析后的命令行参数
    """
    parser = argparse.ArgumentParser(
        description="SuperPing - 高性能批量Ping工具",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""使用示例:
  %(prog)s 192.168.1.1 192.168.1.2
  %(prog)s 192.168.1.1-10
  %(prog)s 192.168.1.0/24
  %(prog)s -f hosts.txt
  %(prog)s google.com baidu.com
  %(prog)s -t 10 -c 3 192.168.1.1
        """
    )
    
    parser.add_argument(
        'hosts', nargs='*',
        help='要ping的主机列表（IP地址、域名、IP范围或CIDR）'
    )
    parser.add_argument(
        '-f', '--file', type=str,
        help='从文件读取主机列表'
    )
    parser.add_argument(
        '-t', '--timeout', type=int, default=3,
        help='ping超时时间（秒，默认3）'
    )
    parser.add_argument(
        '-c', '--count', type=int, default=1,
        help='每个主机的ping次数（默认1）'
    )
    parser.add_argument(
        '-w', '--workers', type=int, default=50,
        help='并发线程数（默认50）'
    )
    parser.add_argument(
        '-o', '--output', type=str,
        help='输出结果到文件'
    )
    parser.add_argument(
        '-v', '--verbose', action='store_true',
        help='详细输出模式'
    )
    
    return parser.parse_args()


def main() -> None:
    """主函数"""
    try:
        args = parse_arguments()
        
        # 设置日志
        LoggingConfig.setup_logging(verbose=args.verbose)
        
        # 创建SuperPing实例并运行
        super_ping = SuperPing(
            timeout=args.timeout,
            count=args.count,
            workers=args.workers,
            verbose=args.verbose
        )
        super_ping.run_from_args(args)
            
    except ConfigurationError as e:
        print(f"配置错误: {e}", file=sys.stderr)
        sys.exit(1)
    except FileOperationError as e:
        print(f"文件操作错误: {e}", file=sys.stderr)
        sys.exit(1)
    except PingExecutionError as e:
        print(f"Ping执行错误: {e}", file=sys.stderr)
        sys.exit(1)
    except HostResolutionError as e:
        print(f"主机解析错误: {e}", file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        print("\n用户中断操作", file=sys.stderr)
        sys.exit(130)
    except Exception as e:
        print(f"程序执行失败: {e}", file=sys.stderr)
        logging.exception("未处理的异常")
        sys.exit(1)


if __name__ == '__main__':
    main()