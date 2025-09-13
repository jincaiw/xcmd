
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TCPing - TCP/UDP Port Scanner

A lightweight and efficient port scanner that supports:
- Single IP, IP ranges, and CIDR notation
- Domain name resolution
- TCP and UDP protocol scanning
- Multi-threaded scanning with progress display
- Batch scanning from file input

Author: Optimized version
Version: 2.0
"""

import socket
import ipaddress
import sys
import argparse
import errno
from concurrent.futures import ThreadPoolExecutor, as_completed
from typing import List, Tuple, Set, Optional
from dataclasses import dataclass
from enum import Enum


class Protocol(Enum):
    """Supported network protocols."""
    TCP = "tcp"
    UDP = "udp"


class PortStatus(Enum):
    """Port scan result status."""
    OPEN = "开放"
    CLOSED = "关闭"
    FILTERED = "开放或被屏蔽"
    ERROR = "错误"
    UNKNOWN = "未知"


@dataclass
class ScanResult:
    """Port scan result data structure."""
    ip: str
    port: int
    protocol: str
    status: str


class HostResolver:
    """Host resolution and IP expansion utilities."""
    
    @staticmethod
    def resolve_domain(domain: str) -> List[str]:
        """Resolve domain name to IP addresses.
        
        Args:
            domain: Domain name to resolve
            
        Returns:
            List of resolved IP addresses, empty if resolution fails
        """
        try:
            _, _, ip_list = socket.gethostbyname_ex(domain)
            return ip_list
        except socket.gaierror as e:
            print(f"域名解析失败 {domain}: {e}")
            return []
    
    @staticmethod
    def expand_ip_range(ip_input: str) -> List[str]:
        """Expand IP input to list of IP addresses.
        
        Supports:
        - Single IP: 192.168.1.1
        - IP range: 192.168.1.1-192.168.1.10 or 192.168.1.1-10
        - CIDR notation: 192.168.1.0/24
        
        Args:
            ip_input: IP address, range, or CIDR notation
            
        Returns:
            List of expanded IP addresses
            
        Raises:
            ValueError: If input format is invalid
        """
        try:
            if '-' in ip_input:
                return HostResolver._expand_ip_range(ip_input)
            else:
                network = ipaddress.ip_network(ip_input, strict=False)
                return [str(ip) for ip in network.hosts()]
        except ValueError as e:
            raise ValueError(f"IP输入格式错误: {e}")
    
    @staticmethod
    def _expand_ip_range(ip_range: str) -> List[str]:
        """Expand IP range notation."""
        start_ip_str, end_ip_str = ip_range.split('-', 1)
        start_ip = ipaddress.IPv4Address(start_ip_str.strip())
        
        if '.' in end_ip_str:
            end_ip = ipaddress.IPv4Address(end_ip_str.strip())
        else:
            # Handle short notation like 192.168.1.1-10
            octets = start_ip_str.strip().split('.')
            end_ip = ipaddress.IPv4Address('.'.join(octets[:3] + [end_ip_str.strip()]))
        
        if int(end_ip) < int(start_ip):
            raise ValueError("结束IP必须大于或等于开始IP")
        
        return [str(ipaddress.IPv4Address(ip)) for ip in range(int(start_ip), int(end_ip) + 1)]
    
    @staticmethod
    def process_host_input(host_input: str) -> List[str]:
        """Process single host input (IP, range, CIDR, or domain).
        
        Args:
            host_input: Host specification
            
        Returns:
            List of resolved IP addresses
        """
        host_input = host_input.strip()
        if not host_input:
            return []
        
        # Try IP range or CIDR first
        if '-' in host_input or '/' in host_input:
            try:
                return HostResolver.expand_ip_range(host_input)
            except ValueError:
                print(f"IP格式错误: {host_input}")
                return []
        
        # Try single IP
        try:
            ipaddress.IPv4Address(host_input)
            return [host_input]
        except ipaddress.AddressValueError:
            # Try domain resolution
            resolved_ips = HostResolver.resolve_domain(host_input)
            if not resolved_ips:
                print(f"无法解析主机: {host_input}")
            return resolved_ips
    
    @staticmethod
    def process_host_list(host_list: List[str]) -> List[str]:
        """Process list of host inputs and return unique sorted IPs.
        
        Args:
            host_list: List of host specifications
            
        Returns:
            Sorted list of unique IP addresses
        """
        all_ips = set()
        for host in host_list:
            ips = HostResolver.process_host_input(host)
            all_ips.update(ips)
        
        try:
            return sorted(all_ips, key=lambda ip: ipaddress.IPv4Address(ip))
        except ipaddress.AddressValueError:
            return sorted(all_ips)


class PortParser:
    """Port range parsing utilities."""
    
    PORT_MIN = 1
    PORT_MAX = 65535
    
    @staticmethod
    def parse_port_input(port_input: str) -> List[int]:
        """Parse port input string to list of port numbers.
        
        Supports:
        - Single port: 80
        - Port range: 80-100
        - Comma-separated: 80,443,8080
        - Mixed: 80,443,8000-8010
        
        Args:
            port_input: Port specification string
            
        Returns:
            Sorted list of unique port numbers
            
        Raises:
            ValueError: If port format is invalid or out of range
        """
        port_set: Set[int] = set()
        
        try:
            for part in port_input.split(','):
                part = part.strip()
                if '-' in part:
                    start_port, end_port = map(int, part.split('-', 1))
                    PortParser._validate_port_range(start_port, end_port)
                    port_set.update(range(start_port, end_port + 1))
                else:
                    port = int(part)
                    PortParser._validate_port(port)
                    port_set.add(port)
        except ValueError as e:
            raise ValueError(f"端口输入格式错误: {e}")
        
        return sorted(port_set)
    
    @staticmethod
    def _validate_port(port: int) -> None:
        """Validate single port number."""
        if not (PortParser.PORT_MIN <= port <= PortParser.PORT_MAX):
            raise ValueError(f"端口 {port} 超出有效范围 {PortParser.PORT_MIN}-{PortParser.PORT_MAX}")
    
    @staticmethod
    def _validate_port_range(start_port: int, end_port: int) -> None:
        """Validate port range."""
        PortParser._validate_port(start_port)
        PortParser._validate_port(end_port)
        if end_port < start_port:
            raise ValueError("结束端口必须大于或等于开始端口")


class PortScanner:
    """Core port scanning functionality."""
    
    TCP_TIMEOUT = 1
    UDP_TIMEOUT = 2
    
    @staticmethod
    def scan_tcp_port(ip: str, port: int) -> str:
        """Scan TCP port.
        
        Args:
            ip: Target IP address
            port: Target port number
            
        Returns:
            Port status string
        """
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
                sock.settimeout(PortScanner.TCP_TIMEOUT)
                result = sock.connect_ex((ip, port))
                return PortStatus.OPEN.value if result == 0 else PortStatus.CLOSED.value
        except Exception as e:
            return f"{PortStatus.ERROR.value}: {e}"
    
    @staticmethod
    def scan_udp_port(ip: str, port: int) -> str:
        """Scan UDP port.
        
        Args:
            ip: Target IP address
            port: Target port number
            
        Returns:
            Port status string
        """
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                sock.settimeout(PortScanner.UDP_TIMEOUT)
                try:
                    sock.sendto(b'', (ip, port))
                    sock.recvfrom(1024)
                    return PortStatus.OPEN.value
                except socket.timeout:
                    return PortStatus.FILTERED.value
                except socket.error as e:
                    if e.errno == errno.ECONNREFUSED:
                        return PortStatus.CLOSED.value
                    return f"{PortStatus.ERROR.value}: {e}"
        except Exception as e:
            return f"{PortStatus.ERROR.value}: {e}"
    
    @staticmethod
    def scan_port(ip: str, port: int, protocol: Protocol) -> ScanResult:
        """Scan single port with specified protocol.
        
        Args:
            ip: Target IP address
            port: Target port number
            protocol: Protocol to use (TCP or UDP)
            
        Returns:
            ScanResult object with scan results
        """
        if protocol == Protocol.TCP:
            status = PortScanner.scan_tcp_port(ip, port)
        elif protocol == Protocol.UDP:
            status = PortScanner.scan_udp_port(ip, port)
        else:
            status = PortStatus.UNKNOWN.value
        
        return ScanResult(ip=ip, port=port, protocol=protocol.value.upper(), status=status)


class FileHandler:
    """File I/O operations."""
    
    @staticmethod
    def load_hosts_from_file(file_path: str) -> List[str]:
        """Load host list from file.
        
        Args:
            file_path: Path to hosts file
            
        Returns:
            List of host specifications from file
            
        Raises:
            FileNotFoundError: If file doesn't exist
            ValueError: If file is empty or unreadable
        """
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                hosts = [line.strip() for line in f if line.strip()]
            
            if not hosts:
                raise ValueError(f"文件 {file_path} 为空或无有效主机")
            
            return hosts
        except FileNotFoundError:
            raise FileNotFoundError(f"文件不存在: {file_path}")
        except Exception as e:
            raise ValueError(f"读取文件失败 {file_path}: {e}")


class ResultFormatter:
    """Result formatting and display utilities."""
    
    @staticmethod
    def print_results(results: List[ScanResult]) -> None:
        """Print scan results in formatted table.
        
        Args:
            results: List of scan results
        """
        if not results:
            print("无扫描结果")
            return
        
        header = f"{'IP地址':<15} {'端口':<7} {'协议':<6} {'状态'}"
        print(f"\n{header}")
        print("-" * len(header))
        
        for result in results:
            print(f"{result.ip:<15} {result.port:<7} {result.protocol:<6} {result.status}")
    
    @staticmethod
    def print_statistics(results: List[ScanResult]) -> None:
        """Print scan statistics.
        
        Args:
            results: List of scan results
        """
        if not results:
            return
        
        total = len(results)
        open_count = sum(1 for r in results if PortStatus.OPEN.value in r.status)
        closed_count = sum(1 for r in results if r.status == PortStatus.CLOSED.value)
        filtered_count = sum(1 for r in results if r.status == PortStatus.FILTERED.value)
        error_count = sum(1 for r in results if r.status.startswith(PortStatus.ERROR.value))
        
        print("\n=== 扫描统计 ===")
        print(f"总扫描端口数: {total}")
        print(f"开放端口数: {open_count}")
        print(f"关闭端口数: {closed_count}")
        print(f"过滤端口数: {filtered_count}")
        if error_count > 0:
            print(f"错误端口数: {error_count}")


class ArgumentParser:
    """Command line argument parsing."""
    
    @staticmethod
    def parse_arguments() -> argparse.Namespace:
        """Parse command line arguments.
        
        Returns:
            Parsed arguments namespace
        """
        parser = argparse.ArgumentParser(
            description='高效的TCP/UDP端口扫描工具',
            formatter_class=argparse.RawDescriptionHelpFormatter,
            epilog="""示例:
  %(prog)s 192.168.1.1 -p 80,443
  %(prog)s 192.168.1.1-10 -p 1-1000 --type tcp
  %(prog)s 192.168.1.0/24 -p 22,80,443 -t 200
  %(prog)s -f hosts.txt -p 80-8080 --type udp"""
        )
        
        # Host input group (mutually exclusive)
        host_group = parser.add_mutually_exclusive_group(required=True)
        host_group.add_argument(
            'host', metavar='HOST', nargs='?',
            help='目标主机 (IP地址、IP范围、CIDR或域名)'
        )
        host_group.add_argument(
            '-f', '--file', metavar='FILE',
            help='主机列表文件 (每行一个主机)'
        )
        
        # Required arguments
        parser.add_argument(
            '-p', '--ports', required=True, metavar='PORTS',
            help='端口规范 (如: 80, 80-100, 80,443,8080)'
        )
        
        # Optional arguments
        parser.add_argument(
            '-t', '--threads', type=int, default=100, metavar='N',
            help='并发线程数 (默认: 100)'
        )
        parser.add_argument(
            '--type', choices=['tcp', 'udp'], default='tcp',
            help='扫描协议 (默认: tcp)'
        )
        
        return parser.parse_args()


class TCPingScanner:
    """Main scanner application class."""
    
    def __init__(self, args: argparse.Namespace):
        """Initialize scanner with parsed arguments.
        
        Args:
            args: Parsed command line arguments
        """
        self.args = args
        self.protocol = Protocol(args.type)
    
    def get_target_hosts(self) -> List[str]:
        """Get list of target IP addresses from arguments.
        
        Returns:
            List of target IP addresses
            
        Raises:
            SystemExit: If no valid hosts found
        """
        try:
            if self.args.file:
                host_list = FileHandler.load_hosts_from_file(self.args.file)
                return HostResolver.process_host_list(host_list)
            elif self.args.host:
                return HostResolver.process_host_input(self.args.host)
        except (FileNotFoundError, ValueError) as e:
            print(f"错误: {e}")
            sys.exit(1)
        
        print("错误: 未找到有效的目标主机")
        sys.exit(1)
    
    def get_target_ports(self) -> List[int]:
        """Get list of target ports from arguments.
        
        Returns:
            List of target port numbers
            
        Raises:
            SystemExit: If port parsing fails
        """
        try:
            return PortParser.parse_port_input(self.args.ports)
        except ValueError as e:
            print(f"错误: {e}")
            sys.exit(1)
    
    def run_scan(self) -> List[ScanResult]:
        """Execute port scan.
        
        Returns:
            List of scan results
        """
        hosts = self.get_target_hosts()
        ports = self.get_target_ports()
        
        if not hosts:
            print("错误: 无有效目标主机")
            sys.exit(1)
        
        total_tasks = len(hosts) * len(ports)
        print(f"\n开始扫描 {len(hosts)} 个主机的 {len(ports)} 个端口 (协议: {self.protocol.value.upper()})")
        print(f"总任务数: {total_tasks}, 线程数: {self.args.threads}\n")
        
        results = []
        
        # Use simple progress tracking instead of tqdm to reduce dependencies
        completed = 0
        
        with ThreadPoolExecutor(max_workers=self.args.threads) as executor:
            # Submit all tasks
            future_to_task = {
                executor.submit(PortScanner.scan_port, ip, port, self.protocol): (ip, port)
                for ip in hosts for port in ports
            }
            
            # Collect results
            for future in as_completed(future_to_task):
                result = future.result()
                results.append(result)
                completed += 1
                
                # Simple progress display
                if completed % max(1, total_tasks // 20) == 0 or completed == total_tasks:
                    progress = (completed / total_tasks) * 100
                    print(f"\r进度: {completed}/{total_tasks} ({progress:.1f}%)", end="", flush=True)
        
        print()  # New line after progress
        
        # Sort results by IP and port
        try:
            results.sort(key=lambda x: (ipaddress.IPv4Address(x.ip), x.port))
        except ipaddress.AddressValueError:
            results.sort(key=lambda x: (x.ip, x.port))
        
        return results
    
    def run(self) -> None:
        """Run the complete scanning process."""
        try:
            results = self.run_scan()
            ResultFormatter.print_results(results)
            ResultFormatter.print_statistics(results)
        except KeyboardInterrupt:
            print("\n扫描被用户中断")
            sys.exit(1)
        except Exception as e:
            print(f"扫描过程中发生错误: {e}")
            sys.exit(1)


def main() -> None:
    """Main entry point."""
    args = ArgumentParser.parse_arguments()
    scanner = TCPingScanner(args)
    scanner.run()


if __name__ == '__main__':
    main()