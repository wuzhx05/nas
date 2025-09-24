use actix_cors::Cors;
use actix_files::NamedFile;
use actix_web::{http::header, middleware::Logger, web, App, HttpResponse, HttpServer, Result};
use chrono::Utc;
use once_cell::sync::Lazy;
use serde::{Deserialize, Serialize};

mod directory;
use directory::{Directory, FileItem, RootDirectory};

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
    query: web::Query<DownloadRequest>,
    _data: web::Data<AppState>,
) -> Result<NamedFile> {
    println!("Download request: {:?}", query);
    
    let path = &query.path;
    
    // 使用新的目录系统导航到文件
    match ROOT_DIRECTORY.navigate(path) {
        Some(Directory::Real(real_dir)) => {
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
    query: web::Query<BrowseRequest>,
    _data: web::Data<AppState>,
) -> Result<HttpResponse> {
    println!("Browse request: {:?}", query);
    let path = query.path.as_deref().unwrap_or("");

    match ROOT_DIRECTORY.navigate(path) {
        Some(directory) => {
            let (sub_directories, files) = directory.get_children();
            
            // 将子目录转换为FileItem
            let mut items: Vec<FileItem> = sub_directories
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
    .bind("0.0.0.0:8080")?
    .run()
    .await
}