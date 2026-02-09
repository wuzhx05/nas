use serde::Serialize;
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr};

/// 服务器网络信息（返回给客户端用于直连发现）
#[derive(Serialize, Clone)]
pub struct NetworkInfo {
    /// 全球可路由的 IPv6 地址列表
    pub ipv6_addresses: Vec<String>,
    /// 局域网 IPv4 地址列表（仅私有地址）
    pub ipv4_addresses: Vec<String>,
    /// 主机名
    pub hostname: String,
    /// 服务器监听端口
    pub server_port: u16,
}

/// 获取本机网络信息
pub fn get_network_info(server_port: u16) -> NetworkInfo {
    let mut ipv6 = Vec::new();
    let mut ipv4 = Vec::new();

    if let Ok(interfaces) = local_ip_address::list_afinet_netifas() {
        for (_name, addr) in interfaces {
            match addr {
                IpAddr::V4(v4) => {
                    if !v4.is_loopback() && is_private_ipv4(&v4) {
                        ipv4.push(v4.to_string());
                    }
                }
                IpAddr::V6(v6) => {
                    if is_global_ipv6(&v6) {
                        ipv6.push(v6.to_string());
                    }
                }
            }
        }
    }

    let hostname = hostname::get()
        .map(|h| h.to_string_lossy().to_string())
        .unwrap_or_else(|_| "unknown".into());

    NetworkInfo {
        ipv6_addresses: ipv6,
        ipv4_addresses: ipv4,
        hostname,
        server_port,
    }
}

/// 判断是否为全球可路由的 IPv6 地址 (2000::/3)
fn is_global_ipv6(addr: &Ipv6Addr) -> bool {
    let first_segment = addr.segments()[0];
    (first_segment & 0xe000) == 0x2000
}

/// 判断是否为私有 IPv4 地址
fn is_private_ipv4(addr: &Ipv4Addr) -> bool {
    let octets = addr.octets();
    match octets[0] {
        10 => true,
        172 => (16..=31).contains(&octets[1]),
        192 => octets[1] == 168,
        _ => false,
    }
}
