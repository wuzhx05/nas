use actix_cors::Cors;
use actix_web::{middleware::Logger, web, App, HttpServer};
use rustls::server::WebPkiClientVerifier;
use rustls::RootCertStore;
use std::sync::Arc;

mod directory;
mod utils;
mod auth;
mod handlers;
mod config;
mod network;
mod cas_db;
mod importer;

/// 创建 mTLS 配置（可多次调用，用于绑定多个地址）
fn create_tls_config() -> rustls::ServerConfig {
    let mut root_store = RootCertStore::empty();
    let ca_certs = utils::load_certs("certs/ca_cert.pem");
    for cert in ca_certs {
        root_store.add(cert).expect("failed to add CA cert");
    }

    let client_verifier = WebPkiClientVerifier::builder(Arc::new(root_store))
        .build()
        .expect("failed to build client verifier");

    let certs = utils::load_certs("certs/server_cert.pem");
    let key = utils::load_private_key("certs/server_key.pem");

    rustls::ServerConfig::builder()
        .with_client_cert_verifier(client_verifier)
        .with_single_cert(certs, key)
        .expect("bad certificate/key")
}

#[actix_web::main]
async fn main() -> std::io::Result<()> {
    // 0. (Anti-Zombie) 强行清理可能从上次崩溃中遗留占用 8443 端口的僵尸进程
    #[cfg(target_os = "windows")]
    {
        let _ = std::process::Command::new("cmd")
            .args(&["/c", "for /f \"tokens=5\" %a in ('netstat -aon ^| findstr :8443') do taskkill /f /pid %a >nul 2>&1"])
            .output();
        // 给系统一点时间回收端口内核句柄
        std::thread::sleep(std::time::Duration::from_millis(500));
    }

    // 1. 安装默认Crypto Provider (Ring)
    rustls::crypto::ring::default_provider().install_default().ok();

    // 1. 初始化日志
    utils::setup_logger().ok();
    
    // Load configuration
    let server_config = config::ServerConfig::load();
    log::info!("Loaded config with {} workers", server_config.workers.unwrap_or(1));

    // Load the directory tree at startup.  IO/parse errors become a clean
    // std::io::Error so main() exits with a readable message.  Config
    // validation errors (bad permissions, duplicate names, etc.) still panic.
    let root_dir = directory::RootDirectory::load("directories.json")
        .map_err(|e| std::io::Error::new(std::io::ErrorKind::InvalidData, e))?;
    log::info!("Directory tree loaded successfully.");
    let root_dir = web::Data::new(root_dir);

    // 打印服务器网络信息
    let net_info = network::get_network_info(8443);
    log::info!("Hostname: {}", net_info.hostname);
    for addr in &net_info.ipv4_addresses {
        log::info!("LAN IPv4: {}", addr);
    }
    for addr in &net_info.ipv6_addresses {
        log::info!("Global IPv6: {}", addr);
    }

    let workers = server_config.workers.unwrap();

    // 分别绑定 IPv4 和 IPv6，确保两种协议都可访问
    // 需要两个独立的 TLS 配置（bind_rustls_0_23 消费 ServerConfig）
    let tls_config_v4 = create_tls_config();
    let tls_config_v6 = create_tls_config();

    // 先尝试绑定 IPv6 listener（TcpListener），如果系统不支持则跳过
    let v6_listener = std::net::TcpListener::bind("[::]:8443");

    log::info!("Starting mTLS server on 0.0.0.0:8443 with {} workers", workers);

    let server = HttpServer::new(move || {
        App::new()
            .app_data(root_dir.clone())
            .wrap(Logger::default())
            .wrap(
                Cors::default()
                    .allow_any_origin()
                    .allow_any_method()
                    .allow_any_header(),
            )
            .route("/health", web::get().to(handlers::health_check))
            .route("/api/browse", web::get().to(handlers::browse_files))
            .route("/api/download", web::get().to(handlers::download_file))
            .route("/api/upload", web::post().to(handlers::upload_file))
            .route("/api/thumbnail", web::get().to(handlers::get_thumbnail))
            .route("/api/preview", web::get().to(handlers::get_preview))
            .route("/api/network-info", web::get().to(handlers::network_info))
    })
    .on_connect(auth::on_connect)
    .bind_rustls_0_23("0.0.0.0:8443", tls_config_v4)?;

    // 如果 IPv6 可用，添加 IPv6 listener
    let server = if let Ok(v6_lst) = v6_listener {
        log::info!("IPv6 listener bound on [::]:8443");
        server.listen_rustls_0_23(v6_lst, tls_config_v6)
            .expect("Failed to setup TLS on IPv6 listener")
    } else {
        log::warn!("IPv6 not available, only IPv4 connections supported");
        server
    };

    server.workers(workers).run().await
}
