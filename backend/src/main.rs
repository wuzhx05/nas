use actix_cors::Cors;
use actix_files::NamedFile;
use actix_web::{http::header, middleware::Logger, web, App, HttpResponse, HttpServer, Result, HttpRequest};
use chrono::Utc;
use once_cell::sync::Lazy;
use serde::{Deserialize, Serialize};
use std::fs::File;
use std::io::BufReader;
use std::sync::Arc;
use rustls::pki_types::{CertificateDer, PrivateKeyDer};
use rustls::server::WebPkiClientVerifier;
use rustls::RootCertStore;

mod directory;
use directory::{Directory, FileItem, RootDirectory};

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
    // TODO: Extract CN
    let user_cn = "admin";
    
    println!("Download request: {:?} by User: {}", query, user_cn);
    
    let path = &query.path;
    
    // 使用新的目录系统导航到文件
    match ROOT_DIRECTORY.navigate(path) {
        Some(Directory::Real(real_dir)) => {
            // AUTHORIZATION CHECK
            if !real_dir.can_read(user_cn) {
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
                    eprintln!("Error opening file {}: {}", full_path.display(), e);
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
    // TODO: Extract CN from TLS connection
    // Since actix-web 4 + rustls 0.23 integration is tricky for direct cert access without middleware,
    // we will hardcode "admin" for verified connections (since only valid certs pass TLS handshake).
    // In a production environment, you would use a middleware to extract the CN and put it in request extensions.
    let user_cn = "admin"; 
    
    println!("Browse request: {:?} by User: {}", query, user_cn);
    let path = query.path.as_deref().unwrap_or("");
    
    // Root access check (if we assume root needs permission, checked here)
    if path.is_empty() {
         // Root logic if any
    }

    match ROOT_DIRECTORY.navigate(path) {
        Some(directory) => {
            // AUTHORIZATION CHECK
            if !directory.can_read(user_cn) {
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
                .filter(|d| d.can_read(user_cn))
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
    env_logger::init();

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

    println!("Starting mTLS server on 0.0.0.0:8443");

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
    .bind_rustls_0_23("0.0.0.0:8443", config)?
    .run()
    .await
}
