use actix_web::{web, HttpRequest, HttpResponse, Result};
use actix_files::NamedFile;
use actix_web::http::header;
use serde::{Deserialize, Serialize};
use crate::directory::{Directory, FileItem, ROOT_DIRECTORY};
use crate::auth::AuthUser;
use crate::network;
use std::hash::{Hash, Hasher};
use std::collections::hash_map::DefaultHasher;
use std::fs;
use std::path::Path;
use image::{DynamicImage, imageops::FilterType};
use std::io::Cursor;
use exif;

/// 应用状态（目前为空）
pub struct AppState {}

#[derive(Debug, Serialize, Deserialize)]
pub struct DownloadRequest {
    pub path: String,
    pub inline: Option<bool>,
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

/// 健康检查接口
pub async fn health_check() -> Result<HttpResponse> {
    Ok(HttpResponse::Ok().json(serde_json::json!({
        "status": "healthy",
        "timestamp": chrono::Utc::now().to_rfc3339()
    })))
}

/// 文件下载处理器
/// 
/// 1. 验证用户mTLS身份
/// 2. 检查文件是否存在
/// 3. 检查用户是否有读取权限
/// 4. 返回文件流
pub async fn download_file(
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

            let mut named_file = NamedFile::open(full_path)
                .map_err(|e| {
                    log::error!("Error opening file {}: {}", full_path.display(), e);
                    actix_web::error::ErrorInternalServerError("Failed to open file")
                })?;

            // If inline is requested, do not set attachment
            if query.inline != Some(true) {
                named_file = named_file.set_content_disposition(header::ContentDisposition {
                    disposition: header::DispositionType::Attachment,
                    parameters: vec![header::DispositionParam::Filename(file_name.to_string())],
                });
            }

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

fn apply_orientation(img: DynamicImage, orientation: u32) -> DynamicImage {
    use image::imageops;
    log::info!("Applying EXIF orientation: {} ({}x{})", orientation, img.width(), img.height());
    match orientation {
        1 => img, // Normal
        2 => {
            // Flip horizontal
            let mut out = img;
            imageops::flip_horizontal_in_place(&mut out);
            out
        },
        3 => imageops::rotate180(&img).into(),
        4 => {
            // Flip vertical
            let mut out = img;
            imageops::flip_vertical_in_place(&mut out);
            out
        },
        5 => {
            // Transpose: rotate 90 CW then flip horizontal
            let rotated: DynamicImage = imageops::rotate90(&img).into();
            let mut out = rotated;
            imageops::flip_horizontal_in_place(&mut out);
            out
        },
        6 => imageops::rotate90(&img).into(),
        7 => {
            // Transverse: rotate 270 CW then flip horizontal
            let rotated: DynamicImage = imageops::rotate270(&img).into();
            let mut out = rotated;
            imageops::flip_horizontal_in_place(&mut out);
            out
        },
        8 => imageops::rotate270(&img).into(),
        _ => {
            log::warn!("Unknown EXIF orientation value: {}", orientation);
            img
        },
    }
}

/// 获取文件缩略图
/// 
/// 1. 验证权限
/// 2. 检查缓存 (Hash(path + mtime))
/// 3. 不存在则生成并缓存 (300x300 jpg)
pub async fn get_thumbnail(
    req: HttpRequest,
    query: web::Query<DownloadRequest>,
) -> Result<NamedFile> {
    // Auth check
    let user_cn = if let Some(auth_user) = req.conn_data::<AuthUser>() {
        auth_user.0.clone()
    } else {
        return Err(actix_web::error::ErrorForbidden("Access Denied"));
    };

    let path = &query.path;

    // Resolve path
    let real_path = match ROOT_DIRECTORY.navigate(path) {
        Some(Directory::Real(real_dir)) => {
            if !real_dir.can_read(&user_cn) {
                    return Err(actix_web::error::ErrorForbidden("Access Denied"));
            }
            real_dir.real_path.clone()
        },
        _ => return Err(actix_web::error::ErrorNotFound("File not found or is virtual")),
    };

    if !real_path.is_file() {
            return Err(actix_web::error::ErrorBadRequest("Path is not a file"));
    }

    // Generate Cache Key
    let metadata = fs::metadata(&real_path)?;
    let mtime = metadata.modified().unwrap_or(std::time::SystemTime::UNIX_EPOCH);
    
    let mut hasher = DefaultHasher::new();
    real_path.hash(&mut hasher);
    format!("{:?}", mtime).hash(&mut hasher);
    let hash = hasher.finish();

    let cache_dir = Path::new("target/tmp/thumbs");
    if !cache_dir.exists() {
        fs::create_dir_all(cache_dir)?;
    }
    
    let thumb_filename = format!("{:x}.jpg", hash);
    let thumb_path = cache_dir.join(&thumb_filename);

    if thumb_path.exists() {
        return Ok(NamedFile::open(thumb_path)?);
    }

    // Generate Thumbnail (Blocking)
    let real_path_clone = real_path.clone();
    let thumb_path_clone = thumb_path.clone();

    web::block(move || {
        let bytes = fs::read(&real_path_clone)?;
        
        let mut img = image::load_from_memory(&bytes).map_err(|e| {
            std::io::Error::new(std::io::ErrorKind::Other, format!("Image load error: {}", e))
        })?;

        // Read EXIF orientation
        let orientation = if let Ok(mut reader) = exif::Reader::new().read_from_container(&mut Cursor::new(&bytes)) {
            if let Some(field) = reader.get_field(exif::Tag::Orientation, exif::In::PRIMARY) {
                field.value.get_uint(0).unwrap_or(1)
            } else {
                1
            }
        } else {
            1
        };

        log::info!("Thumbnail: path={:?}, orientation={}, dims={}x{}", real_path_clone, orientation, img.width(), img.height());
        img = apply_orientation(img, orientation);
        log::info!("Thumbnail after orientation: {}x{}", img.width(), img.height());
        
        let thumb = img.resize(300, 300, FilterType::Triangle);
        
        thumb.save(&thumb_path_clone).map_err(|e| {
            std::io::Error::new(std::io::ErrorKind::Other, format!("Image save error: {}", e))
        })?;
        Ok::<_, std::io::Error>(())
    }).await.map_err(|e| {
            log::error!("Blocking error: {}", e);
            actix_web::error::ErrorInternalServerError("Thumbnail generation failed")
    })??;

    Ok(NamedFile::open(thumb_path)?)
}

/// 获取文件预览图 (1920x1920)
pub async fn get_preview(
    req: HttpRequest,
    query: web::Query<DownloadRequest>,
) -> Result<NamedFile> {
    // Auth check
    let user_cn = if let Some(auth_user) = req.conn_data::<AuthUser>() {
        auth_user.0.clone()
    } else {
        return Err(actix_web::error::ErrorForbidden("Access Denied"));
    };

    let path = &query.path;

    // Resolve path
    let real_path = match ROOT_DIRECTORY.navigate(path) {
        Some(Directory::Real(real_dir)) => {
            if !real_dir.can_read(&user_cn) {
                    return Err(actix_web::error::ErrorForbidden("Access Denied"));
            }
            real_dir.real_path.clone()
        },
        _ => return Err(actix_web::error::ErrorNotFound("File not found or is virtual")),
    };

    if !real_path.is_file() {
            return Err(actix_web::error::ErrorBadRequest("Path is not a file"));
    }

    // Generate Cache Key
    let metadata = fs::metadata(&real_path)?;
    let mtime = metadata.modified().unwrap_or(std::time::SystemTime::UNIX_EPOCH);
    
    let mut hasher = DefaultHasher::new();
    real_path.hash(&mut hasher);
    format!("{:?}", mtime).hash(&mut hasher);
    let hash = hasher.finish();

    let cache_dir = Path::new("target/tmp/previews");
    if !cache_dir.exists() {
        fs::create_dir_all(cache_dir)?;
    }
    
    let preview_filename = format!("{:x}.jpg", hash);
    let preview_path = cache_dir.join(&preview_filename);

    if preview_path.exists() {
        return Ok(NamedFile::open(preview_path)?);
    }

    // Generate Preview (Blocking)
    let real_path_clone = real_path.clone();
    let preview_path_clone = preview_path.clone();

    web::block(move || {
        let bytes = fs::read(&real_path_clone)?;
        
        let mut img = image::load_from_memory(&bytes).map_err(|e| {
            std::io::Error::new(std::io::ErrorKind::Other, format!("Image load error: {}", e))
        })?;

        // Read EXIF orientation
        let orientation = if let Ok(mut reader) = exif::Reader::new().read_from_container(&mut Cursor::new(&bytes)) {
            if let Some(field) = reader.get_field(exif::Tag::Orientation, exif::In::PRIMARY) {
                field.value.get_uint(0).unwrap_or(1)
            } else {
                1
            }
        } else {
            1
        };

        log::info!("Preview: path={:?}, orientation={}, dims={}x{}", real_path_clone, orientation, img.width(), img.height());
        img = apply_orientation(img, orientation);
        log::info!("Preview after orientation: {}x{}", img.width(), img.height());
        
        let preview = img.resize(1920, 1920, FilterType::Triangle);
        
        preview.save(&preview_path_clone).map_err(|e| {
            std::io::Error::new(std::io::ErrorKind::Other, format!("Image save error: {}", e))
        })?;
        Ok::<_, std::io::Error>(())
    }).await.map_err(|e| {
            log::error!("Blocking error: {}", e);
            actix_web::error::ErrorInternalServerError("Preview generation failed")
    })??;

    Ok(NamedFile::open(preview_path)?)
}

/// 文件浏览处理器
/// 
/// 1. 验证用户mTLS身份
/// 2. 导航到指定目录
/// 3. 检查用户权限
/// 4. 返回子目录和文件列表（过滤掉不可见项）
pub async fn browse_files(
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

/// GET /api/network-info - 返回服务器网络地址信息，供客户端发现直连地址
pub async fn network_info() -> Result<HttpResponse> {
    let info = network::get_network_info(8443);
    Ok(HttpResponse::Ok().json(info))
}
