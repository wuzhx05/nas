use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use serde_json;
use std::path::PathBuf;
use once_cell::sync::Lazy;

/// 全局根目录单例
/// 
/// 在应用启动时从 `directories.json` 加载目录结构。
pub static ROOT_DIRECTORY: Lazy<RootDirectory> = Lazy::new(|| {
    RootDirectory::new("directories.json")
});

#[derive(Deserialize)]
pub(crate) struct JsonDirectory {
    #[serde(default)]
    pub(crate) children: Vec<JsonChild>,
}

#[derive(Deserialize)]
pub(crate) struct JsonChild {
    pub(crate) name: String,
    #[serde(flatten)]
    pub(crate) kind: DirectoryKind,
    #[serde(default)]
    pub(crate) readers: Option<Vec<String>>,
    #[serde(default)]
    pub(crate) writers: Option<Vec<String>>,
}

#[derive(Deserialize)]
#[serde(tag = "type")]
pub(crate) enum DirectoryKind {
    Real { real_path: String },
    Virtual { children: Vec<JsonChild> },
}

#[derive(Clone)]
pub struct RealDirectory {
    pub(crate) logic_path: String,
    pub real_path: PathBuf,
    pub(crate) readers: Vec<String>,
    pub(crate) writers: Vec<String>,
}

#[derive(Clone)]
pub struct VirtualDirectory {
    pub(crate) logic_path: String,
    pub(crate) children: Vec<(String, Directory)>,
    pub(crate) readers: Vec<String>,
    pub(crate) writers: Vec<String>,
}

#[derive(Clone)]
pub struct RootDirectory {
    pub(crate) children: Vec<(String, Directory)>,
}

#[derive(Clone)]
pub enum Directory {
    Real(RealDirectory),
    Virtual(VirtualDirectory),
    Root(RootDirectory),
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

impl RealDirectory {
    pub(crate) fn new(logic_path: String, real_path: PathBuf, readers: Vec<String>, writers: Vec<String>) -> Self {
        RealDirectory {
            logic_path,
            real_path,
            readers,
            writers,
        }
    }

    pub fn can_read(&self, user: &str) -> bool {
        self.readers.contains(&user.to_string()) || self.writers.contains(&user.to_string())
    }

    pub fn can_write(&self, user: &str) -> bool {
        self.writers.contains(&user.to_string())
    }
}

impl VirtualDirectory {
    pub(crate) fn new(logic_path: String, children: Vec<(String, Directory)>, readers: Vec<String>, writers: Vec<String>) -> Self {
        VirtualDirectory {
            logic_path,
            children,
            readers,
            writers,
        }
    }

    pub fn can_read(&self, user: &str) -> bool {
        self.readers.contains(&user.to_string()) || self.writers.contains(&user.to_string())
    }

    pub fn can_write(&self, user: &str) -> bool {
        self.writers.contains(&user.to_string())
    }
}

impl Directory {
    pub(crate) fn can_read(&self, user: &str) -> bool {
        match self {
            Directory::Real(r) => r.readers.contains(&user.to_string()) || r.writers.contains(&user.to_string()),
            Directory::Virtual(v) => v.readers.contains(&user.to_string()) || v.writers.contains(&user.to_string()),
            Directory::Root(_) => true, // Root is always readable to navigate? Or should we block root?
        }
    }

    pub(crate) fn can_write(&self, user: &str) -> bool {
        match self {
            Directory::Real(r) => r.writers.contains(&user.to_string()),
            Directory::Virtual(v) => v.writers.contains(&user.to_string()),
            Directory::Root(_) => false,
        }
    }

    fn logic_path(&self) -> &str {
        match self {
            Directory::Real(r) => &r.logic_path,
            Directory::Virtual(v) => &v.logic_path,
            Directory::Root(_) => "/",
        }
    }

    fn name(&self) -> &str {
        match self {
            Directory::Real(r) => r
                .logic_path
                .split('/')
                .filter(|s| !s.is_empty())
                .last()
                .unwrap_or(""),
            Directory::Virtual(v) => v
                .logic_path
                .split('/')
                .filter(|s| !s.is_empty())
                .last()
                .unwrap_or(""),
            Directory::Root(_) => "",
        }
    }

    pub fn to_file_item(&self) -> FileItem {
        FileItem {
            name: self.name().to_string(),
            path: self.logic_path().to_string(),
            is_directory: true,
            size: None,
            modified_time: None,
            mime_type: None,
        }
    }

    pub fn get_children(&self) -> (Vec<Directory>, Vec<FileItem>) {
        match self {
            Directory::Real(r) => {
                let mut sub_directories = Vec::new();
                let mut files = Vec::new();
                if let Ok(entries) = std::fs::read_dir(&r.real_path) {
                    for entry in entries.flatten() {
                        let path = entry.path();
                        if path.is_dir() {
                            // 创建子目录的 Directory::Real
                            if let Some(name) = path.file_name().and_then(|n| n.to_str()) {
                                // Inherit permissions from parent for Physical sub-directories
                                sub_directories.push(Directory::Real(RealDirectory::new(
                                    r.logic_path.clone() + &name + "/",
                                    path,
                                    r.readers.clone(),
                                    r.writers.clone(),
                                )));
                            }
                        } else {
                            // 创建文件的 FileItem
                            if let Some(name) = path.file_name().and_then(|n| n.to_str()) {
                                let file_path = r.logic_path.clone() + &name;
                                let metadata = path.metadata().ok();
                                let size = metadata.as_ref().map(|m| m.len());
                                let modified_time = metadata.as_ref().and_then(|m| m.modified().ok()).map(|t| {
                                    let datetime: DateTime<Utc> = t.into();
                                    datetime.to_rfc3339()
                                });
                                let mime_type =
                                    Some(mime_guess::from_path(&path).first_or_octet_stream().to_string());
                                files.push(FileItem {
                                    name: name.to_string(),
                                    path: file_path,
                                    is_directory: false,
                                    size,
                                    modified_time,
                                    mime_type,
                                });
                            }
                        }
                    }
                }
                (sub_directories, files)
            }
            Directory::Virtual(v) => {
                (
                    v.children.iter().map(|(_, child)| child.clone()).collect(),
                    Vec::new(), // 虚拟目录中没有文件
                )
            }
            Directory::Root(r) => {
                (
                    r.children.iter().map(|(_, child)| child.clone()).collect(),
                    Vec::new(), // 根目录中没有文件
                )
            }
        }
    }

    fn navigate(&self, parts: &[&str]) -> Option<Directory> {
        if parts.is_empty() {
            return Some(self.clone());
        }

        let part = parts[0];
        let remaining = &parts[1..];
        match self {
            Directory::Virtual(v) => {
                if let Some((_, child)) = v.children.iter().find(|(name, _)| name == part) {
                    child.navigate(remaining)
                } else {
                    None
                }
            }
            Directory::Real(r) => {
                let mut new_path = r.real_path.clone();
                for part in parts {
                    new_path.push(part);
                }
                if new_path.exists() {
                    let logic_path = format!("{}{}/", r.logic_path, parts.join("/"));
                    // Inherit permissions from parent
                    Some(Directory::Real(RealDirectory::new(
                        logic_path, 
                        new_path,
                        r.readers.clone(),
                        r.writers.clone(),
                    )))
                } else {
                    None
                }
            }
            Directory::Root(r) => {
                if let Some((_, child)) = r.children.iter().find(|(name, _)| name == part) {
                    child.navigate(remaining)
                } else {
                    None
                }
            }
        }
    }
}

impl RootDirectory {
    pub fn new(json_file_path: &str) -> Self {
        let content = std::fs::read_to_string(json_file_path).expect("Failed to read JSON file");
        let json: JsonDirectory = serde_json::from_str(&content).expect("Failed to parse JSON");
        let children = Self::build_children("/", &json.children, &[], &[]);
        RootDirectory { children }
    }

    pub fn navigate(&self, path: &str) -> Option<Directory> {
        let parts: Vec<&str> = path
            .trim_matches('/')
            .split('/')
            .filter(|p| !p.is_empty())
            .collect();
        if parts
            .iter()
            .any(|p| p.is_empty() || *p == "." || *p == "..")
        {
            return None;
        }
        Directory::Root(self.clone()).navigate(&parts)
    }

const INHERIT_MARKER: &str = "<INHERIT>";

    fn build_children(
        current_logic_path: &str,
        json_children: &[JsonChild],
        parent_readers: &[String],
        parent_writers: &[String],
    ) -> Vec<(String, Directory)> {
        let mut children = Vec::new();
        for child in json_children {
            // Determine readers and writers
            let mut readers = match &child.readers {
                Some(r) => {
                    if r.contains(&Self::INHERIT_MARKER.to_string()) {
                        let mut merged = parent_readers.to_vec();
                        merged.extend(r.iter().filter(|&x| x != Self::INHERIT_MARKER).cloned());
                        merged
                    } else {
                        r.clone()
                    }
                },
                None => {
                    log::warn!("Implicit reader inheritance for '{}'. Suggestion: Use '{}' explicitly.", child.name, Self::INHERIT_MARKER);
                    parent_readers.to_vec()
                },
            };
            
            let mut writers = match &child.writers {
                Some(w) => {
                    if w.contains(&Self::INHERIT_MARKER.to_string()) {
                        let mut merged = parent_writers.to_vec();
                        merged.extend(w.iter().filter(|&x| x != Self::INHERIT_MARKER).cloned());
                        merged
                    } else {
                        w.clone()
                    }
                },
                None => {
                    log::warn!("Implicit writer inheritance for '{}'. Suggestion: Use '{}' explicitly.", child.name, Self::INHERIT_MARKER);
                    parent_writers.to_vec()
                }
            };

            // Remove duplicates
            readers.sort();
            readers.dedup();
            writers.sort();
            writers.dedup();

            // Validation: Check for intersection between readers and writers
            for reader in &readers {
                if writers.contains(reader) {
                   panic!(
                        "Configuration Error: User '{}' is listed in both readers and writers for directory '{}'", 
                        reader, child.name
                    );
                }
            }

            // Validation: Readers/Writers of parent should be superset of child's
            // TODO 

            let dir = match &child.kind {
                DirectoryKind::Real { real_path } => Directory::Real(RealDirectory::new(
                    format!("{}{}/", current_logic_path, child.name.clone()),
                    PathBuf::from(real_path),
                    readers.clone(),
                    writers.clone(),
                )),
                DirectoryKind::Virtual {
                    children: sub_children,
                } => {
                    let full_logic_path = format!("{}{}/", current_logic_path, child.name);
                    let sub_children = Self::build_children(
                        &full_logic_path,
                        sub_children,
                        &readers,
                        &writers,
                    );
                    Directory::Virtual(VirtualDirectory::new(
                        full_logic_path, 
                        sub_children,
                        readers.clone(),
                        writers.clone(),
                    ))
                }
            };
            log::info!("Loaded directory: {}", dir.logic_path());
            if !readers.is_empty() {
                log::debug!("  Readers: {:?}", readers);
            }
            if !writers.is_empty() {
                log::debug!("  Writers: {:?}", writers);
            }

            children.push((child.name.clone(), dir));
        }
        children
    }
}

// fn print_directory_structure_recursive(dir: &Directory, indent: usize) {
//     let indent_str = "  ".repeat(indent);
//     println!("{}-{}", indent_str, dir.name());
//     println!("{}  {}", indent_str, dir.logic_path());
//     let (sub_dirs, files) = dir.get_children();
//     for sub_dir in sub_dirs {
//         print_directory_structure_recursive(&sub_dir, indent + 1);
//     }
//     for file in files {
//         println!("{}  -{} (file)", indent_str, file.name);
//         println!("{}    {}", indent_str, file.path);
//         if let Directory::Real(real_dir) = dir {
//             println!("{}    Real path: {:?}", indent_str, real_dir.real_path);
//         }
//     }
// }
