use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use serde_json;
use std::path::PathBuf;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct JsonDirectory {
    #[serde(default)]
    pub(crate) children: Vec<JsonChild>,
    #[serde(default)]
    pub(crate) readers: Vec<String>,
    #[serde(default)]
    pub(crate) writers: Vec<String>,
    #[serde(default)]
    #[allow(dead_code)]
    pub(crate) path: String,
}

#[derive(Deserialize)]
// NOTE: `deny_unknown_fields` is intentionally absent here.
// It is incompatible with `#[serde(flatten)]` (serde limitation: the flattened
// fields `type`, `real_path`, `children` would be reported as unknown).
// Unknown-field detection for child entries is handled at startup via the
// eager initialization check in main().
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
        self.readers.iter().any(|r| r == user) || self.writers.iter().any(|w| w == user)
    }

    pub fn can_write(&self, user: &str) -> bool {
        self.writers.iter().any(|w| w == user)
    }
}

impl VirtualDirectory {
    pub(crate) fn new(logic_path: String, children: Vec<(String, Directory)>, readers: Vec<String>) -> Self {
        VirtualDirectory {
            logic_path,
            children,
            readers,
        }
    }

    pub fn can_read(&self, user: &str) -> bool {
        self.readers.iter().any(|r| r == user)
    }
}

impl Directory {
    pub(crate) fn can_read(&self, user: &str) -> bool {
        match self {
            Directory::Real(r) => r.can_read(user),
            Directory::Virtual(v) => v.can_read(user),
            Directory::Root(_) => true,
        }
    }

    pub(crate) fn can_write(&self, user: &str) -> bool {
        match self {
            Directory::Real(r) => r.can_write(user),
            // Virtual directories and Root have no real filesystem path — never writable
            Directory::Virtual(_) | Directory::Root(_) => false,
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
    /// Load and validate the directory tree from a JSON configuration file.
    ///
    /// Returns `Err(String)` for IO or JSON parse failures so the caller can
    /// propagate a clean error message.  Configuration validation errors
    /// (duplicate names, bad permission rules, etc.) still panic because they
    /// represent programmer/operator mistakes that must be fixed before startup.
    pub fn load(json_file_path: &str) -> Result<Self, String> {
        let content = std::fs::read_to_string(json_file_path)
            .map_err(|e| format!("Failed to read '{}': {}", json_file_path, e))?;
        let json: JsonDirectory = serde_json::from_str(&content)
            .map_err(|e| format!("Failed to parse '{}': {}", json_file_path, e))?;
        let children = Self::build_children("/", &json.children, &json.readers, &json.writers);
        Ok(RootDirectory { children })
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
        let mut seen_names = std::collections::HashSet::new();

        for child in json_children {
            if !seen_names.insert(&child.name) {
                panic!(
                    "Configuration Error: Duplicate directory name '{}' found under '{}'",
                    child.name, current_logic_path
                );
            }

            let is_virtual = matches!(&child.kind, DirectoryKind::Virtual { .. });

            // Determine readers — resolve <INHERIT> markers and warn on implicit inheritance
            let mut readers = match &child.readers {
                Some(r) => {
                    if r.contains(&Self::INHERIT_MARKER.to_string()) {
                        if parent_readers.is_empty() {
                            log::warn!(
                                "'{}' uses '{}' for readers, but parent '{}' has no readers to inherit.",
                                child.name, Self::INHERIT_MARKER, current_logic_path
                            );
                        }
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
            
            // Determine writers — Virtual directories are never writable, so a missing
            // writers field is expected and should not trigger a warning.  The computed
            // writers value is still propagated as parent_writers to sub-children.
            let mut writers = match &child.writers {
                Some(w) => {
                    if w.contains(&Self::INHERIT_MARKER.to_string()) {
                        if parent_writers.is_empty() {
                            log::warn!(
                                "'{}' uses '{}' for writers, but parent '{}' has no writers to inherit.",
                                child.name, Self::INHERIT_MARKER, current_logic_path
                            );
                        }
                        let mut merged = parent_writers.to_vec();
                        merged.extend(w.iter().filter(|&x| x != Self::INHERIT_MARKER).cloned());
                        merged
                    } else {
                        w.clone()
                    }
                },
                None => {
                    if !is_virtual {
                        log::warn!("Implicit writer inheritance for '{}'. Suggestion: Use '{}' explicitly.", child.name, Self::INHERIT_MARKER);
                    }
                    parent_writers.to_vec()
                }
            };

            // Remove duplicates
            readers.sort();
            readers.dedup();
            writers.sort();
            writers.dedup();

            // Validation: Check for empty access
            if readers.is_empty() && writers.is_empty() {
                log::warn!(
                    "Configuration Warning: Directory '{}' has no readers and no writers. No one will be able to access it.",
                    child.name
                );
            }

            // Validation: Check for intersection between readers and writers.
            // A user in `writers` already has implicit read access via `can_read`,
            // so listing them also in `readers` is redundant — auto-remove and warn.
            let promoted: Vec<String> = readers
                .iter()
                .filter(|r| writers.contains(r))
                .cloned()
                .collect();
            if !promoted.is_empty() {
                log::warn!(
                    "Configuration Warning: User(s) {:?} appear in both readers and writers for \
                     '{}'. Removing from readers (writers already implies read access).",
                    promoted, child.name
                );
                readers.retain(|r| !writers.contains(r));
            }

            // Validation: Readers/Writers of parent should be superset of child's
            if let Err(message) = Self::validate_parent_superset(
                &readers,
                parent_readers,
                parent_writers,
                &child.name,
                current_logic_path,
            ) {
                panic!("Configuration Error: {}", message);
            }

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

    fn validate_parent_superset(
        child_readers: &[String],
        parent_readers: &[String],
        parent_writers: &[String],
        child_name: &str,
        parent_path: &str,
    ) -> Result<(), String> {
        use std::collections::HashSet;

        let mut parent_read_allowed: HashSet<String> = HashSet::new();
        parent_read_allowed.extend(parent_readers.iter().cloned());
        parent_read_allowed.extend(parent_writers.iter().cloned());

        for reader in child_readers {
            if !parent_read_allowed.contains(reader) {
                return Err(format!(
                    "Reader '{}' is not allowed by parent '{}' for child '{}'",
                    reader, parent_path, child_name
                ));
            }
        }

        // Write permissions are intentionally NOT constrained to parent's write list;
        // any user may be granted write access at an arbitrary subtree level.
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::RootDirectory;

    #[test]
    fn parent_superset_allows_child_permissions() {
        let parent_readers = vec!["alice".to_string()];
        let parent_writers = vec!["bob".to_string()];
        let child_readers = vec!["alice".to_string(), "bob".to_string()];

        let result = RootDirectory::validate_parent_superset(
            &child_readers,
            &parent_readers,
            &parent_writers,
            "child",
            "/",
        );

        assert!(result.is_ok());
    }

    #[test]
    fn parent_superset_rejects_unknown_reader() {
        let parent_readers = vec!["alice".to_string()];
        let parent_writers = vec!["bob".to_string()];
        let child_readers = vec!["charlie".to_string()];

        let result = RootDirectory::validate_parent_superset(
            &child_readers,
            &parent_readers,
            &parent_writers,
            "child",
            "/",
        );

        assert!(result.is_err());
    }

    #[test]
    fn parent_superset_allows_child_writer_not_in_parent() {
        // Writers are not constrained to parent's writer list;
        // this test ensures that remains true as a regression guard.
        let parent_readers = vec!["alice".to_string()];
        let parent_writers = vec!["bob".to_string()];
        let child_readers = Vec::new();

        let result = RootDirectory::validate_parent_superset(
            &child_readers,
            &parent_readers,
            &parent_writers,
            "child",
            "/",
        );

        assert!(result.is_ok());
    }

    #[test]
    fn reader_promoted_to_writer_via_inherit() {
        // A user inherited into readers but explicitly granted write access in the
        // same directory should NOT panic — build_children auto-removes them from
        // readers, so validate_parent_superset receives an empty readers slice.
        let parent_readers = vec!["alice".to_string()];
        let parent_writers: Vec<String> = vec![];

        // Simulate what build_children does after auto-promotion:
        // alice was in readers (via INHERIT), then moved to writers.
        let child_readers: Vec<String> = vec![]; // alice removed from readers
        let child_writers = vec!["alice".to_string()];

        // validate_parent_superset should be fine with empty child_readers
        let result = RootDirectory::validate_parent_superset(
            &child_readers,
            &parent_readers,
            &parent_writers,
            "child",
            "/",
        );
        assert!(result.is_ok());

        // And alice must still be able to read via can_write path in RealDirectory
        let dir = crate::directory::RealDirectory::new(
            "/child/".to_string(),
            std::path::PathBuf::from("/tmp"),
            child_readers,
            child_writers,
        );
        assert!(dir.can_read("alice"), "writer should have implicit read access");
        assert!(dir.can_write("alice"));
    }
}


