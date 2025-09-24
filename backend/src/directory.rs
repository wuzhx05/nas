use serde::{Deserialize, Serialize};
use serde_json;
use std::path::PathBuf;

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
}

#[derive(Clone)]
pub struct VirtualDirectory {
    pub(crate) logic_path: String,
    pub(crate) children: Vec<(String, Directory)>,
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
    pub(crate) fn new(logic_path: String, real_path: PathBuf) -> Self {
        RealDirectory {
            logic_path,
            real_path,
        }
    }
}

impl VirtualDirectory {
    pub(crate) fn new(logic_path: String, children: Vec<(String, Directory)>) -> Self {
        VirtualDirectory {
            logic_path,
            children,
        }
    }
}

impl Directory {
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
                                sub_directories.push(Directory::Real(RealDirectory::new(
                                    r.logic_path.clone() + &name + "/",
                                    path,
                                )));
                            }
                        } else {
                            // 创建文件的 FileItem
                            if let Some(name) = path.file_name().and_then(|n| n.to_str()) {
                                let file_path = r.logic_path.clone() + &name;
                                let metadata = path.metadata().ok();
                                let size = metadata.as_ref().and_then(|m| Some(m.len()));
                                let modified_time = metadata
                                    .as_ref()
                                    .and_then(|m| m.modified().ok())
                                    .and_then(|t| {
                                        t.duration_since(std::time::UNIX_EPOCH)
                                            .ok()
                                            .map(|d| d.as_secs().to_string())
                                    });
                                let mime_type = Some(
                                    mime_guess::from_path(&path)
                                        .first_or_octet_stream()
                                        .to_string(),
                                );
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
                    let logic_path = format!("{}{}/", r.logic_path, part);
                    Some(Directory::Real(RealDirectory::new(logic_path, new_path)))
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
        let children = Self::build_children("/", &json.children);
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

    fn build_children(
        current_logic_path: &str,
        json_children: &[JsonChild],
    ) -> Vec<(String, Directory)> {
        let mut children = Vec::new();
        for child in json_children {
            let dir = match &child.kind {
                DirectoryKind::Real { real_path } => Directory::Real(RealDirectory::new(
                    format!("{}{}/", current_logic_path, child.name.clone()),
                    PathBuf::from(real_path),
                )),
                DirectoryKind::Virtual {
                    children: sub_children,
                } => {
                    let sub_children = Self::build_children(
                        &format!("{}{}/", current_logic_path, child.name),
                        sub_children,
                    );
                    Directory::Virtual(VirtualDirectory::new(child.name.clone(), sub_children))
                }
            };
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
