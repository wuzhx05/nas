use actix_cors::Cors;
use actix_files::NamedFile;
use actix_web::{
    dev::Extensions, http::header, middleware::Logger, web, App, HttpMessage, HttpRequest,
    HttpResponse, HttpServer, Result,
};
use actix_web::rt::net::TcpStream;
// use actix_tls::accept::TlsStream; // This is a type alias to tokio_rustls::server::TlsStream

use chrono::Utc;
use once_cell::sync::Lazy;
use rustls::pki_types::{CertificateDer, PrivateKeyDer};
use rustls::server::WebPkiClientVerifier;
use rustls::RootCertStore;
use serde::{Deserialize, Serialize};
use std::any::Any;
use std::fs::File;
use std::io::BufReader;
use std::sync::Arc;
use x509_parser::prelude::*;

mod directory;
use directory::{Directory, FileItem, RootDirectory};
use fern::colors::{Color, ColoredLevelConfig};

fn setup_logger() -> Result<(), fern::InitError> {
    let colors = ColoredLevelConfig::new()
        .debug(Color::Magenta)
        .info(Color::Green)
        .warn(Color::Yellow)
        .error(Color::Red);

    let stdout_config = fern::Dispatch::new()
        .format(move |out, message, record| {
            out.finish(format_args!(
                "{}[{}][{}] {}",
                chrono::Local::now().format("[%Y-%m-%d %H:%M:%S]"),
                record.target(),
                colors.color(record.level()),
                message
            ))
        })
        .level(log::LevelFilter::Debug)
        .chain(std::io::stdout());

    let file_config = fern::Dispatch::new()
        .format(|out, message, record| {
            out.finish(format_args!(
                "{}[{}][{}] {}",
                chrono::Local::now().format("[%Y-%m-%d %H:%M:%S]"),
                record.target(),
                record.level(),
                message
            ))
        })
        .level(log::LevelFilter::Debug)
        .chain(fern::log_file("server.log")?);

    fern::Dispatch::new()
        .chain(stdout_config)
        .chain(file_config)
        .apply()?;
    Ok(())
}

// Helper functions for TLS
fn load_certs(filename: &str) -> Vec<CertificateDer<'static>> {
    let certfile = File::open(filename).expect("cannot open certificate file");
    let mut reader = BufReader::new(certfile);
    rustls_pemfile::certs(&mut reader)
        .map(|result| result.unwrap())
        .collect()
}

fn load_private_key(filename: &str) -> PrivateKeyDer<'static> {
    let keyfile = File::open(filename).expect("cannot open private key file");
    let mut reader = BufReader::new(keyfile);

    loop {
        match rustls_pemfile::read_one(&mut reader).expect("cannot read private key") {
            Some(rustls_pemfile::Item::Pkcs8Key(key)) => return key.into(),
            Some(rustls_pemfile::Item::Sec1Key(key)) => return key.into(),
            None => break,
            _ => {}
        }
    }

    panic!("no keys found in {:?} (only supports PKCS8 or Sec1)", filename);
}


#[derive(Debug, Clone)]
struct AuthUser(String);

fn on_connect(connection: &dyn Any, data: &mut Extensions) {
    use std::any::TypeId;
    // use actix_tls::accept::TlsStream; // Import locally to valid check
    use actix_tls::accept::rustls_0_23::TlsStream;

    // Debugging Type Mismatch
    let conn_type_id = connection.type_id();
    let tls_stream_id = TypeId::of::<TlsStream<TcpStream>>();
    let tcp_stream_id = TypeId::of::<TcpStream>();
    
    if conn_type_id == tls_stream_id {
         // It IS the correct type, so downcast MUST succeed
         if let Some(tls_stream) = connection.downcast_ref::<TlsStream<TcpStream>>() {
            let (_, session) = tls_stream.get_ref();
            if let Some(certs) = session.peer_certificates() {
                if let Some(cert) = certs.first() {
                    if let Ok((_, x509)) = X509Certificate::from_der(cert.as_ref()) {
                        if let Some(subject) = x509.subject().iter_common_name().next() {
                            if let Ok(cn_str) = subject.as_str() {
                                log::info!("Identity Verified: User=[{}]", cn_str);
                                data.insert(AuthUser(cn_str.to_string()));
                            }
                        }
                    }
                } else {
                    log::warn!("TLS Handshake succeeded but no client certs found.");
                }
            } else {
                log::warn!("TLS session has no peer certificates (Client Auth optional?)");
            }
         }
    } else if conn_type_id == tcp_stream_id {
        log::warn!("Received raw TcpStream - Handshake hasn't happened yet?!");
    } else {
        log::error!("Type Mismatch! Got TypeId: {:?} Expected TlsStream<TcpStream>: {:?} Expected TcpStream: {:?}", conn_type_id, tls_stream_id, tcp_stream_id);
    }
}

// 全局根目录实例
pub static ROOT_DIRECTORY: Lazy<RootDirectory> = Lazy::new(|| {
    RootDirectory::new("directories.json")
});

#[derive(Debug, Serialize, Deserialize)]
pub struct DownloadRequest {
    pub path: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct BrowseRequest {
    pub path: Option<String>,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct BrowseResponse {
    pub current_path: String,
    pub parent_path: Option<String>,
    pub items: Vec<FileItem>,
}

async fn download_file(
    req: HttpRequest,
    query: web::Query<DownloadRequest>,
    _data: web::Data<AppState>,
) -> Result<NamedFile> {
    
    // Extract CN from connection data (populated by on_connect)
    let user_cn = if let Some(auth_user) = req.conn_data::<AuthUser>() {
        auth_user.0.clone()
    } else {
        log::warn!("Access Denied: No mTLS identity found in connection data");
        return Err(actix_web::error::ErrorForbidden("Access Denied: No Valid Certificate Identity"));
    };
    
    log::info!("Download request: {:?} by User: {}", query, user_cn);
    
    let path = &query.path;
    
    // 使用新的目录系统导航到文件
    match ROOT_DIRECTORY.navigate(path) {
        Some(Directory::Real(real_dir)) => {
            // AUTHORIZATION CHECK
            if !real_dir.can_read(&user_cn) {
                 return Err(actix_web::error::ErrorForbidden("Access Denied"));
            }

            let full_path = &real_dir.real_path;
            
            // 检查是否为文件
            if !full_path.is_file() {
                return Err(actix_web::error::ErrorBadRequest("Path is not a file"));
            }
            
            // 获取文件名用于下载
            let file_name = full_path
                .file_name()
                .and_then(|n| n.to_str())
                .unwrap_or("download");

            // 创建NamedFile并设置为下载附件
            let named_file = NamedFile::open(full_path)
                .map_err(|e| {
                    log::error!("Error opening file {}: {}", full_path.display(), e);
                    actix_web::error::ErrorInternalServerError("Failed to open file")
                })?
                .set_content_disposition(header::ContentDisposition {
                    disposition: header::DispositionType::Attachment,
                    parameters: vec![header::DispositionParam::Filename(file_name.to_string())],
                });

            Ok(named_file)
        }
        Some(_) => {
            Err(actix_web::error::ErrorBadRequest("Path is not a file"))
        }
        None => {
            Err(actix_web::error::ErrorNotFound("File not found"))
        }
    }
}

async fn browse_files(
    req: HttpRequest,
    query: web::Query<BrowseRequest>,
    _data: web::Data<AppState>,
) -> Result<HttpResponse> {
    // Extract CN from connection data
    let user_cn = if let Some(auth_user) = req.conn_data::<AuthUser>() {
        auth_user.0.clone()
    } else {
        log::warn!("Access Denied: No mTLS identity found in connection data");
        return Ok(HttpResponse::Forbidden().json(serde_json::json!({
            "error": "Access Denied: No Valid Certificate Identity"
        })));
    };
    
    log::info!("Browse request: {:?} by User: {}", query, user_cn);
    let path = query.path.as_deref().unwrap_or("");
    
    // Root access check (if we assume root needs permission, checked here)
    if path.is_empty() {
         // Root logic if any
    }

    match ROOT_DIRECTORY.navigate(path) {
        Some(directory) => {
            // AUTHORIZATION CHECK
            if !directory.can_read(&user_cn) {
                return Ok(HttpResponse::Forbidden().json(serde_json::json!({
                    "error": "Access Denied",
                    "user": user_cn,
                    "path": path
                })));
            }

            let (sub_directories, files) = directory.get_children();
            
            // Filter sub-directories based on READ permission
            // This hides folders the user cannot see
            let visible_sub_directories: Vec<Directory> = sub_directories
                .into_iter()
                .filter(|d| d.can_read(&user_cn))
                .collect();

            // 将子目录转换为FileItem
            let mut items: Vec<FileItem> = visible_sub_directories
                .iter()
                .map(|dir| dir.to_file_item())
                .collect();
                
            // 添加文件
            items.extend(files);

            // 排序：目录在前，然后按名称排序
            items.sort_by(|a, b| match (a.is_directory, b.is_directory) {
                (true, false) => std::cmp::Ordering::Less,
                (false, true) => std::cmp::Ordering::Greater,
                _ => a.name.cmp(&b.name),
            });

            let parent_path = if path.is_empty() {
                None
            } else {
                let parts: Vec<&str> = path.trim_matches('/').split('/').collect();
                if parts.len() > 1 {
                    Some(parts[..parts.len() - 1].join("/"))
                } else {
                    Some("".to_string())
                }
            };

            let response = BrowseResponse {
                current_path: path.to_string(),
                parent_path,
                items,
            };

            Ok(HttpResponse::Ok().json(response))
        }
        None => {
            Ok(HttpResponse::NotFound().json(serde_json::json!({
                "error": "Path not found"
            })))
        }
    }
}

async fn health_check() -> Result<HttpResponse> {
    Ok(HttpResponse::Ok().json(serde_json::json!({
        "status": "healthy",
        "timestamp": Utc::now().to_rfc3339()
    })))
}

pub struct AppState {}

#[actix_web::main]
async fn main() -> std::io::Result<()> {
    // Install default crypto provider (Ring) to avoid panic
    rustls::crypto::ring::default_provider().install_default().ok();

    setup_logger().ok();

    // 1. Load CA for Client Auth
    let mut root_store = RootCertStore::empty();
    // Assuming running from 'backend/' folder
    let ca_certs = load_certs("certs/ca_cert.pem");
    for cert in ca_certs {
        root_store.add(cert).expect("failed to add CA cert");
    }

    let client_verifier = WebPkiClientVerifier::builder(Arc::new(root_store))
        .build()
        .expect("failed to build client verifier");

    // 2. Load Server Cert and Key
    let certs = load_certs("certs/server_cert.pem");
    let key = load_private_key("certs/server_key.pem");

    // 3. Configure ServerConfig
    let config = rustls::ServerConfig::builder()
        .with_client_cert_verifier(client_verifier)
        .with_single_cert(certs, key)
        .expect("bad certificate/key");

    log::info!("Starting mTLS server on 0.0.0.0:8443");

    let app_state: web::Data<AppState> = web::Data::new(AppState {});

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
            .route("/health", web::get().to(health_check))
            .route("/api/browse", web::get().to(browse_files))
            .route("/api/download", web::get().to(download_file))
    })
    .on_connect(on_connect)
    .bind_rustls_0_23("0.0.0.0:8443", config)?
    .run()
    .await
}
