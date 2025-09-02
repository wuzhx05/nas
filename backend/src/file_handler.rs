use std::path::{Path, PathBuf};
use std::fs;
use crate::FileItem;

pub struct FileHandler {
    root_path: PathBuf,
}

impl FileHandler {
    pub fn new(root_path: PathBuf) -> Self {
        Self { root_path }
    }

    pub fn is_path_safe(&self, requested_path: &str) -> bool {
        let full_path = self.root_path.join(requested_path);
        full_path.starts_with(&self.root_path)
    }

    pub fn get_full_path(&self, relative_path: &str) -> PathBuf {
        if relative_path.is_empty() {
            self.root_path.clone()
        } else {
            self.root_path.join(relative_path)
        }
    }

    pub fn list_directory(&self, path: &Path) -> Result<Vec<FileItem>, std::io::Error> {
        let mut items = Vec::new();
        
        for entry in fs::read_dir(path)? {
            let entry = entry?;
            let entry_path = entry.path();
            let metadata = entry.metadata()?;
            
            // 计算相对路径
            let relative_path = entry_path
                .strip_prefix(&self.root_path)
                .map_err(|_| std::io::Error::new(
                    std::io::ErrorKind::InvalidData,
                    "Path is outside root directory"
                ))?;

            let file_item = FileItem {
                name: entry_path
                    .file_name()
                    .and_then(|n| n.to_str())
                    .unwrap_or("")
                    .to_string(),
                path: relative_path.to_string_lossy().to_string(),
                is_directory: metadata.is_dir(),
                size: if metadata.is_file() { Some(metadata.len()) } else { None },
                modified_time: metadata.modified()
                    .ok()
                    .and_then(|time| {
                        let datetime: chrono::DateTime<chrono::Utc> = time.into();
                        Some(datetime.to_rfc3339())
                    }),
                mime_type: if metadata.is_file() {
                    Some(mime_guess::from_path(&entry_path)
                         .first_or_octet_stream()
                         .to_string())
                } else {
                    None
                },
            };
            
            items.push(file_item);
        }

        // 排序：目录在前，然后按名称排序
        items.sort_by(|a, b| {
            match (a.is_directory, b.is_directory) {
                (true, false) => std::cmp::Ordering::Less,
                (false, true) => std::cmp::Ordering::Greater,
                _ => a.name.cmp(&b.name),
            }
        });

        Ok(items)
    }
}
