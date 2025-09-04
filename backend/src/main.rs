use actix_cors::Cors;
use actix_files::NamedFile;
use actix_web::{http::header, middleware::Logger, web, App, HttpResponse, HttpServer, Result};
use chrono::{DateTime, Utc};
use once_cell::sync::Lazy;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

mod database;

use database::Database;

pub static PATH_MAPPING: Lazy<HashMap<&'static str, &'static str>> = Lazy::new(|| {
    HashMap::from([
        ("人工智能", r"E:\cources\1_ai\coursewares"),
        ("操作系统", r"E:\cources\1_os\coursewares"),
        ("根目录", r"E:\"),
    ])
});

pub static ALLOWED_ROOTS: Lazy<Vec<PathBuf>> = Lazy::new(|| {
    PATH_MAPPING.values().map(|path| PathBuf::from(path)).collect()
});

#[derive(Debug)]
pub enum PathMappingError {
    InvalidPath,
    NotFound,
    NotDirectory,
    NotFile,
}

#[derive(Debug)]
pub struct PathMappingResult {
    pub original_path: String,
    pub mapped_path: String,
    pub full_path: PathBuf,
}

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

fn path_mapping(path: &str) -> String {
    // 查找是否以某个映射前缀开头
    for (key, base) in PATH_MAPPING.iter() {
        if path == *key {
            return base.to_string();
        } else if let Some(stripped) = path.strip_prefix(&format!(r"{}\", key)) {
            return format!(r"{}\{}", base, stripped);
        }
    }
    
    // 默认返回原路径
    path.to_string()
}

fn path_mapping_with_checks(path: &str, require_file: bool) -> Result<PathMappingResult, PathMappingError> {
    // 空路径处理
    if path.is_empty() {
        return Err(PathMappingError::InvalidPath);
    }

    // 进行路径映射
    let mapped_path = path_mapping(path);
    let full_path = PathBuf::from(&mapped_path);

    // 安全检查：确保路径在允许的目录内
    let is_allowed = ALLOWED_ROOTS.iter().any(|root| full_path.starts_with(root));
    if !is_allowed {
        return Err(PathMappingError::InvalidPath);
    }

    // 检查路径是否存在
    if !full_path.exists() {
        return Err(PathMappingError::NotFound);
    }

    // 根据需求检查文件类型
    if require_file {
        if !full_path.is_file() {
            return Err(PathMappingError::NotFile);
        }
    } else {
        if !full_path.is_dir() {
            return Err(PathMappingError::NotDirectory);
        }
    }

    Ok(PathMappingResult {
        original_path: path.to_string(),
        mapped_path,
        full_path,
    })
}

async fn download_file(
    query: web::Query<DownloadRequest>,
    _data: web::Data<AppState>,
) -> Result<NamedFile> {
    println!("Download request: {:?}", query);
    
    // 使用统一的路径映射和检查函数
    let mapping_result = match path_mapping_with_checks(&query.path, true) {
        Ok(result) => result,
        Err(PathMappingError::InvalidPath) => {
            return Err(actix_web::error::ErrorBadRequest("Invalid path"));
        }
        Err(PathMappingError::NotFound) => {
            return Err(actix_web::error::ErrorNotFound("File not found"));
        }
        Err(PathMappingError::NotFile) => {
            return Err(actix_web::error::ErrorBadRequest("Path is not a file"));
        }
        Err(PathMappingError::NotDirectory) => {
            return Err(actix_web::error::ErrorBadRequest("Path is not a file"));
        }
    };

    let full_path = &mapping_result.full_path;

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
    _data: web::Data<AppState>,
) -> Result<HttpResponse> {
    println!("Browse request: {:?}", query);
    let original_path = query.path.as_deref().unwrap_or("");

    let mut items = Vec::new();

    if original_path.is_empty() {
        // 根目录，列出映射表中的所有顶级目录
        for (name, path) in PATH_MAPPING.iter() {
            let dir_path = PathBuf::from(path);
            if dir_path.exists() && dir_path.is_dir() {
                let file_item = FileItem {
                    name: name.to_string(),
                    path: name.to_string(),
                    is_directory: true,
                    mime_type: None,
                    modified_time: None,
                    size: None,
                };
                items.push(file_item);
            }
        }
    } else {
        // 非根目录，使用统一的路径映射和检查函数
        let mapping_result = match path_mapping_with_checks(original_path, false) {
            Ok(result) => result,
            Err(PathMappingError::InvalidPath) => {
                return Ok(HttpResponse::BadRequest().json(serde_json::json!({
                    "error": "Invalid path"
                })));
            }
            Err(PathMappingError::NotFound) => {
                return Ok(HttpResponse::NotFound().json(serde_json::json!({
                    "error": "Path not found"
                })));
            }
            Err(PathMappingError::NotDirectory) => {
                return Ok(HttpResponse::BadRequest().json(serde_json::json!({
                    "error": "Path is not a directory"
                })));
            }
            Err(PathMappingError::NotFile) => {
                return Ok(HttpResponse::BadRequest().json(serde_json::json!({
                    "error": "Path is not a directory"
                })));
            }
        };

        let full_path = &mapping_result.full_path;

        if let Ok(entries) = fs::read_dir(&full_path) {
            for entry in entries {
                if let Ok(entry) = entry {
                    let path = entry.path();
                    let metadata = entry.metadata().ok();

                    let relative_path = if original_path.is_empty() {
                        path.file_name()
                            .and_then(|n| n.to_str())
                            .unwrap_or("")
                            .to_string()
                    } else {
                        format!(
                            r"{}\{}",
                            original_path,
                            path.file_name().and_then(|n| n.to_str()).unwrap_or("")
                        )
                    };

                    let file_item = FileItem {
                        name: path
                            .file_name()
                            .and_then(|n| n.to_str())
                            .unwrap_or("")
                            .to_string(),
                        path: relative_path,
                        is_directory: path.is_dir(),
                        size: metadata.as_ref().and_then(|m| {
                            if m.is_file() {
                                Some(m.len())
                            } else {
                                None
                            }
                        }),
                        modified_time: metadata.and_then(|m| {
                            m.modified().ok().and_then(|time| {
                                let datetime: DateTime<Utc> = time.into();
                                Some(datetime.to_rfc3339())
                            })
                        }),
                        mime_type: if path.is_file() {
                            Some(
                                mime_guess::from_path(&path)
                                    .first_or_octet_stream()
                                    .to_string(),
                            )
                        } else {
                            None
                        },
                    };

                    items.push(file_item);
                }
            }
        }
    }

    // 排序：目录在前，然后按名称排序
    items.sort_by(|a, b| match (a.is_directory, b.is_directory) {
        (true, false) => std::cmp::Ordering::Less,
        (false, true) => std::cmp::Ordering::Greater,
        _ => a.name.cmp(&b.name),
    });

    let parent_path = if original_path.is_empty() {
        None
    } else {
        Path::new(original_path)
            .parent()
            .map(|p| p.to_string_lossy().to_string())
            .filter(|s| !s.is_empty())
    };

    let response = BrowseResponse {
        current_path: original_path.to_string().replace("\\", "/"),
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
    pub database: Database,
}

#[actix_web::main]
async fn main() -> std::io::Result<()> {
    env_logger::init();

    let database: Database =
        Database::new("file_browser.db").expect("Failed to initialize database");

    let app_state: web::Data<AppState> = web::Data::new(AppState { database });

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
    .bind("0.0.0.0:8080")?
    .run()
    .await
}