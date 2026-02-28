use actix_web::{web, HttpRequest, HttpResponse, Result};
use actix_files::NamedFile;
use actix_web::http::header;
use actix_multipart::Multipart;
use futures_util::StreamExt;
use serde::{Deserialize, Serialize};
use crate::directory::{Directory, FileItem, RootDirectory};
use crate::auth::AuthUser;
use crate::network;
use std::hash::{Hash, Hasher};
use std::collections::hash_map::DefaultHasher;
use std::fs;
use std::path::Path;
use image::{DynamicImage, imageops::FilterType};
use std::io::Cursor;
use tokio::io::AsyncWriteExt;
use exif;

#[derive(Debug, Serialize, Deserialize)]
pub struct DownloadRequest {
    pub path: String,
    pub inline: Option<bool>,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct UploadRequest {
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
    /// true when the authenticated user can write to this directory
    pub is_writable: bool,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct UploadResponse {
    pub uploaded: Vec<String>,
    pub skipped: Vec<String>,
}

/// Extract authenticated user CN from mTLS connection data.
fn extract_user_cn(req: &HttpRequest) -> Result<String> {
    req.conn_data::<AuthUser>()
        .map(|auth| auth.0.clone())
        .ok_or_else(|| {
            log::warn!("Access Denied: No mTLS identity found in connection data");
            actix_web::error::ErrorForbidden("Access Denied: No Valid Certificate Identity")
        })
}

/// Resolve a logical path to a readable real file's filesystem path.
fn resolve_readable_file(path: &str, user_cn: &str, dir: &RootDirectory) -> Result<std::path::PathBuf> {
    match dir.navigate(path) {
        Some(Directory::Real(real_dir)) => {
            if !real_dir.can_read(user_cn) {
                return Err(actix_web::error::ErrorForbidden("Access Denied"));
            }
            if !real_dir.real_path.is_file() {
                return Err(actix_web::error::ErrorBadRequest("Path is not a file"));
            }
            Ok(real_dir.real_path.clone())
        }
        Some(_) => Err(actix_web::error::ErrorNotFound("File not found or is virtual")),
        None => Err(actix_web::error::ErrorNotFound("File not found")),
    }
}

/// Read EXIF orientation value from raw image bytes (defaults to 1).
fn read_exif_orientation(bytes: &[u8]) -> u32 {
    exif::Reader::new()
        .read_from_container(&mut Cursor::new(bytes))
        .ok()
        .and_then(|exif_data| {
            exif_data
                .get_field(exif::Tag::Orientation, exif::In::PRIMARY)
                .and_then(|f| f.value.get_uint(0))
        })
        .unwrap_or(1)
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
    dir: web::Data<RootDirectory>,
) -> Result<NamedFile> {
    let user_cn = extract_user_cn(&req)?;
    log::info!("Download request: {:?} by User: {}", query, user_cn);
    
    let path = &query.path;
    
    // 使用新的目录系统导航到文件
    match dir.navigate(path) {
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

/// 文件上传处理器
/// 
/// 1. 验证用户mTLS身份
/// 2. 检查目标目录是否存在
/// 3. 检查用户是否有写入权限
/// 4. 保存上传文件（不覆盖已有文件）
pub async fn upload_file(
    req: HttpRequest,
    query: web::Query<UploadRequest>,
    mut payload: Multipart,
    dir: web::Data<RootDirectory>,
) -> Result<HttpResponse> {
    let user_cn = extract_user_cn(&req)?;

    let target_path = if query.path.trim().is_empty() {
        "/"
    } else {
        query.path.as_str()
    };

    let (target_dir, logic_path) = match dir.navigate(target_path) {
        Some(Directory::Real(real_dir)) => {
            if !real_dir.can_write(&user_cn) {
                return Err(actix_web::error::ErrorForbidden("Access Denied"));
            }
            if !real_dir.real_path.is_dir() {
                return Err(actix_web::error::ErrorBadRequest("Path is not a directory"));
            }
            (real_dir.real_path.clone(), real_dir.logic_path.clone())
        }
        Some(_) => return Err(actix_web::error::ErrorBadRequest("Path is not a directory")),
        None => return Err(actix_web::error::ErrorNotFound("Target directory not found")),
    };

    log::info!("Upload request to '{}' by User: {}", logic_path, user_cn);

    let mut uploaded = Vec::new();
    let mut skipped = Vec::new();

    while let Some(item) = payload.next().await {
        let mut field = item.map_err(|e| {
            log::error!("Upload stream error: {}", e);
            actix_web::error::ErrorBadRequest("Invalid upload stream")
        })?;

        let file_name = field
            .content_disposition()
            .get_filename()
            .and_then(|name| Path::new(name).file_name())
            .and_then(|name| name.to_str())
            .map(|name| name.to_string());

        let Some(file_name) = file_name else {
            log::warn!("Skipping upload part without filename");
            continue;
        };

        let file_path = target_dir.join(&file_name);
        if file_path.exists() {
            skipped.push(file_name);
            continue;
        }

        let mut file = tokio::fs::File::create(&file_path)
            .await
            .map_err(|e| {
                log::error!("Failed to create upload file {}: {}", file_path.display(), e);
                actix_web::error::ErrorInternalServerError("Failed to create file")
            })?;

        while let Some(chunk) = field.next().await {
            let data = chunk.map_err(|e| {
                log::error!("Upload chunk error: {}", e);
                actix_web::error::ErrorBadRequest("Invalid upload data")
            })?;
            file.write_all(&data).await.map_err(|e| {
                log::error!("Failed writing upload file {}: {}", file_path.display(), e);
                actix_web::error::ErrorInternalServerError("Failed to write file")
            })?;
        }

        uploaded.push(file_name);
    }

    Ok(HttpResponse::Ok().json(UploadResponse { uploaded, skipped }))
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

/// 生成（或返回缓存的）调整尺寸后的图片，供缩略图/预览图使用。
///
/// 1. 鉴权 + 路径解析
/// 2. 以 Hash(path + mtime) 作为缓存键
/// 3. 缓存未命中时，在阻塞线程池中读取、旋转、缩放并存储
async fn generate_cached_image(
    req: &HttpRequest,
    dir: &RootDirectory,
    path: &str,
    cache_subdir: &str,
    max_dimension: u32,
    label: &str,
) -> Result<NamedFile> {
    let user_cn = extract_user_cn(req)?;
    let real_path = resolve_readable_file(path, &user_cn, dir)?;

    // Cache key from path + mtime
    let metadata = fs::metadata(&real_path)?;
    let mtime = metadata.modified().unwrap_or(std::time::SystemTime::UNIX_EPOCH);
    let mut hasher = DefaultHasher::new();
    real_path.hash(&mut hasher);
    format!("{:?}", mtime).hash(&mut hasher);
    let hash = hasher.finish();

    let cache_dir = Path::new("target/tmp").join(cache_subdir);
    if !cache_dir.exists() {
        fs::create_dir_all(&cache_dir)?;
    }
    let cached_path = cache_dir.join(format!("{:x}.jpg", hash));

    if cached_path.exists() {
        return Ok(NamedFile::open(&cached_path)?);
    }

    // Generate in blocking thread-pool
    let out_path = cached_path.clone();
    let label_owned = label.to_string();
    let label_err = label.to_string();
    web::block(move || {
        let bytes = fs::read(&real_path)?;
        let orientation = read_exif_orientation(&bytes);
        let mut img = image::load_from_memory(&bytes).map_err(|e| {
            std::io::Error::new(std::io::ErrorKind::Other, format!("Image load error: {}", e))
        })?;

        log::info!("{}: path={:?}, orientation={}, dims={}x{}", label_owned, real_path, orientation, img.width(), img.height());
        img = apply_orientation(img, orientation);
        log::info!("{} after orientation: {}x{}", label_owned, img.width(), img.height());

        let resized = img.resize(max_dimension, max_dimension, FilterType::Triangle);
        resized.save(&out_path).map_err(|e| {
            std::io::Error::new(std::io::ErrorKind::Other, format!("Image save error: {}", e))
        })?;
        Ok::<_, std::io::Error>(())
    })
    .await
    .map_err(|e| {
        log::error!("Blocking error: {}", e);
        actix_web::error::ErrorInternalServerError(format!("{} generation failed", label_err))
    })??;

    Ok(NamedFile::open(&cached_path)?)
}

/// 获取文件缩略图 (300×300)
pub async fn get_thumbnail(
    req: HttpRequest,
    query: web::Query<DownloadRequest>,
    dir: web::Data<RootDirectory>,
) -> Result<NamedFile> {
    generate_cached_image(&req, &dir, &query.path, "thumbs", 300, "Thumbnail").await
}

/// 获取文件预览图 (1920×1920)
pub async fn get_preview(
    req: HttpRequest,
    query: web::Query<DownloadRequest>,
    dir: web::Data<RootDirectory>,
) -> Result<NamedFile> {
    generate_cached_image(&req, &dir, &query.path, "previews", 1920, "Preview").await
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
    dir: web::Data<RootDirectory>,
) -> Result<HttpResponse> {
    let user_cn = extract_user_cn(&req)?;
    log::info!("Browse request: {:?} by User: {}", query, user_cn);
    let path = query.path.as_deref().unwrap_or("");

    match dir.navigate(path) {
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

            let is_writable = directory.can_write(&user_cn);

            let response = BrowseResponse {
                current_path: path.to_string(),
                parent_path,
                items,
                is_writable,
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
