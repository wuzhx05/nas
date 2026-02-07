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

use handlers::AppState;

#[actix_web::main]
async fn main() -> std::io::Result<()> {
    // 0. 安装默认Crypto Provider (Ring)
    rustls::crypto::ring::default_provider().install_default().ok();

    // 1. 初始化日志
    utils::setup_logger().ok();
    
    // Load configuration
    let server_config = config::ServerConfig::load();
    log::info!("Loaded config with {} workers", server_config.workers.unwrap_or(1));

    // 2. 加载CA证书用于客户端身份验证
    let mut root_store = RootCertStore::empty();
    // 假设从backend目录运行(cargo run)
    let ca_certs = utils::load_certs("certs/ca_cert.pem");
    for cert in ca_certs {
        root_store.add(cert).expect("failed to add CA cert");
    }

    let client_verifier = WebPkiClientVerifier::builder(Arc::new(root_store))
        .build()
        .expect("failed to build client verifier");

    // 3. 加载服务器证书和私钥
    let certs = utils::load_certs("certs/server_cert.pem");
    let key = utils::load_private_key("certs/server_key.pem");

    // 4. 配置mTLS (TLS 1.2/1.3, 需要客户端证书)
    let config = rustls::ServerConfig::builder()
        .with_client_cert_verifier(client_verifier)
        .with_single_cert(certs, key)
        .expect("bad certificate/key");

    log::info!("Starting mTLS server on 0.0.0.0:8443");

    let app_state = web::Data::new(AppState {});

    // Use workers from config
    let workers = server_config.workers.unwrap();

    log::info!("Starting mTLS server on 0.0.0.0:8443 with {} workers", workers);

    HttpServer::new(move || {
        App::new()
            .app_data(app_state.clone())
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
            .route("/api/thumbnail", web::get().to(handlers::get_thumbnail))
            .route("/api/preview", web::get().to(handlers::get_preview))
    })
    .on_connect(auth::on_connect)
    .bind_rustls_0_23("0.0.0.0:8443", config)?
    .workers(workers)
    .run()
    .await
}
