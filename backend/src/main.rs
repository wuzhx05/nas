use actix_cors::Cors;
use actix_web::{web, App, HttpServer, Result, HttpResponse, middleware::Logger, http::header};
use actix_files::NamedFile;
use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use std::fs;
use chrono::{DateTime, Utc};

mod database;

use database::Database;

#[derive(Debug, Serialize, Deserialize)]
pub struct FileItem {
    pub name: String,
    pub path: String,
    pub is_directory: bool,
    pub size: Option<u64>,
    pub modified_time: Option<String>,
    pub mime_type: Option<String>,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct DownloadRequest {
    pub path: String,
}

async fn download_file(
    query: web::Query<DownloadRequest>,
    data: web::Data<AppState>,
) -> Result<NamedFile> {
    println!("Download request: {:?}", query);
    let requested_path = &query.path;
    
    // 如果请求路径为空，返回错误
    if requested_path.is_empty() {
        return Err(actix_web::error::ErrorBadRequest("File path is required"));
    }

    let full_path = data.root_path.join(requested_path);

    // 安全检查：确保路径在根目录内
    if !full_path.starts_with(&data.root_path) {
        return Err(actix_web::error::ErrorBadRequest("Invalid path"));
    }

    // 检查文件是否存在
    if !full_path.exists() {
        return Err(actix_web::error::ErrorNotFound("File not found"));
    }

    // 检查是否为文件（而不是目录）
    if !full_path.is_file() {
        return Err(actix_web::error::ErrorBadRequest("Path is not a file"));
    }

    // 获取文件名用于下载
    let file_name = full_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("download");

    // 创建NamedFile并设置为下载附件
    let named_file = NamedFile::open(&full_path)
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

async fn browse_files(
    query: web::Query<BrowseRequest>,
    data: web::Data<AppState>,
) -> Result<HttpResponse> {
    println!("Browse request: {:?}", query);
    let requested_path = query.path.as_deref().unwrap_or("");
    
    let full_path = if requested_path.is_empty() {
        data.root_path.clone()
    } else {
        data.root_path.join(requested_path)
    };

    // 安全检查：确保路径在根目录内
    if !full_path.starts_with(&data.root_path) {
        return Ok(HttpResponse::BadRequest().json(serde_json::json!({
            "error": "Invalid path"
        })));
    }

    if !full_path.exists() {
        return Ok(HttpResponse::NotFound().json(serde_json::json!({
            "error": "Path not found"
        })));
    }

    if !full_path.is_dir() {
        return Ok(HttpResponse::BadRequest().json(serde_json::json!({
            "error": "Path is not a directory"
        })));
    }

    let mut items = Vec::new();
    
    if let Ok(entries) = fs::read_dir(&full_path) {
        for entry in entries {
            if let Ok(entry) = entry {
                let path = entry.path();
                let metadata = entry.metadata().ok();
                
                let relative_path = if requested_path.is_empty() {
                    path.file_name()
                        .and_then(|n| n.to_str())
                        .unwrap_or("")
                        .to_string()
                } else {
                    format!("{}/{}", requested_path, 
                           path.file_name()
                               .and_then(|n| n.to_str())
                               .unwrap_or(""))
                };

                let file_item = FileItem {
                    name: path.file_name()
                        .and_then(|n| n.to_str())
                        .unwrap_or("")
                        .to_string(),
                    path: relative_path,
                    is_directory: path.is_dir(),
                    size: metadata.as_ref().and_then(|m| {
                        if m.is_file() { Some(m.len()) } else { None }
                    }),
                    modified_time: metadata.and_then(|m| {
                        m.modified().ok().and_then(|time| {
                            let datetime: DateTime<Utc> = time.into();
                            Some(datetime.to_rfc3339())
                        })
                    }),
                    mime_type: if path.is_file() {
                        Some(mime_guess::from_path(&path)
                             .first_or_octet_stream()
                             .to_string())
                    } else {
                        None
                    },
                };
                
                items.push(file_item);
            }
        }
    }

    // 排序：目录在前，然后按名称排序
    items.sort_by(|a, b| {
        match (a.is_directory, b.is_directory) {
            (true, false) => std::cmp::Ordering::Less,
            (false, true) => std::cmp::Ordering::Greater,
            _ => a.name.cmp(&b.name),
        }
    });

    let parent_path = if requested_path.is_empty() {
        None
    } else {
        Path::new(requested_path)
            .parent()
            .map(|p| p.to_string_lossy().to_string())
            .filter(|s| !s.is_empty())
    };

    let response = BrowseResponse {
        current_path: requested_path.to_string(),
        parent_path,
        items,
    };

    Ok(HttpResponse::Ok().json(response))
}

async fn health_check() -> Result<HttpResponse> {
    Ok(HttpResponse::Ok().json(serde_json::json!({
        "status": "healthy",
        "timestamp": Utc::now().to_rfc3339()
    })))
}

pub struct AppState {
    pub root_path: PathBuf,
    pub database: Database,
}

#[actix_web::main]
async fn main() -> std::io::Result<()> {
    env_logger::init();

    // 设置根目录路径（可以通过环境变量配置）
    let root_path = std::env::var("FILE_BROWSER_ROOT")
        .unwrap_or_else(|_| "E:\\".to_string());
    
    let root_path = PathBuf::from(root_path);
    
    if !root_path.exists() || !root_path.is_dir() {
        eprintln!("Error: Root path '{}' does not exist or is not a directory", 
                 root_path.display());
        std::process::exit(1);
    }

    println!("Starting file browser server...");
    println!("Root path: {}", root_path.display());

    // 初始化数据库
    let database = Database::new("file_browser.db")
        .expect("Failed to initialize database");

    let app_state = web::Data::new(AppState {
        root_path,
        database,
    });

    HttpServer::new(move || {
        App::new()
            .app_data(app_state.clone())
            .wrap(Logger::default())
            .wrap(
                Cors::default()
                    .allow_any_origin()
                    .allow_any_method()
                    .allow_any_header()
            )
            .route("/health", web::get().to(health_check))
            .route("/api/browse", web::get().to(browse_files))
            .route("/api/download", web::get().to(download_file))
    })
    .bind("127.0.0.1:8080")?
    .run()
    .await
}
