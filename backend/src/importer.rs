//! Importers that populate a [`CasDb`](crate::cas_db::CasDb) from external
//! sources.
//!
//! Two strategies are supported:
//!
//! * [`import_old_backup`] – parses the `file_info.json` produced by the
//!   legacy C++ backup tool and registers every blob / node without copying
//!   physical files (the existing blob pool is reused in-place).
//!
//! * [`import_real_folder`] – walks a live directory, hashes every file with
//!   MD5, copies new blobs into the pool, and builds the node tree.
//!
//! Both functions are called by the `cas_importer` CLI binary, not by the
//! HTTP server, hence the `#[allow(dead_code)]` attribute below.

#![allow(dead_code)]

use crate::cas_db::CasDb;
use serde::Deserialize;
use std::path::{Path, PathBuf};
use std::fs;
use md5::{Md5, Digest};
use std::io::Read;

#[derive(Deserialize)]
struct OldBackupFileInfo {
    path: Option<String>,
    name_and_path: Option<Vec<u8>>,
    modified: Option<i64>,
    modified_time: Option<String>,
    size: Option<u64>,
    file_size: Option<u64>,
    md5: Option<String>,
    md5_value: Option<String>,
}

impl OldBackupFileInfo {
    fn extract_path(&self) -> String {
        if let Some(ref p) = self.path {
            return p.clone();
        }
        if let Some(ref np) = self.name_and_path {
            // For older backups, it might be GBK if Chinese chars are present. 
            // We can first try utf8 lossy.
            return String::from_utf8_lossy(np).to_string();
        }
        "unknown_format".to_string()
    }
    
    fn extract_size(&self) -> u64 {
        self.size.or(self.file_size).unwrap_or(0)
    }
    
    fn extract_md5(&self) -> String {
        self.md5.as_ref().or(self.md5_value.as_ref()).cloned().unwrap_or_default()
    }
}

/// Imports a snapshot produced by the legacy C++ backup tool.
///
/// Reads `<old_backup_metadata_dir>/file_info.json` and registers every
/// entry in the CAS database.  Supports both the old `{ path, md5, size }`
/// schema and the newer `{ name_and_path (byte array), md5_value, file_size }`
/// schema transparently.
///
/// Returns the UUID of the newly created volume on success.
pub fn import_old_backup(db_path: &str, blob_pool: &str, old_backup_metadata_dir: &str, volume_name: &str) -> Result<String, String> {
    let db = CasDb::new(db_path, blob_pool).map_err(|e| e.to_string())?;
    
    let vol_id = db.create_volume(volume_name, true).map_err(|e| e.to_string())?;
    
    // Read file_info.json
    let file_info_path = Path::new(old_backup_metadata_dir).join("file_info.json");
    if !file_info_path.exists() {
        return Err("file_info.json not found".to_string());
    }
    
    let content = fs::read_to_string(file_info_path).map_err(|e| e.to_string())?;
    let files: Vec<OldBackupFileInfo> = serde_json::from_str(&content).map_err(|e| e.to_string())?;
    
    // Map of path to node_id so we can build missing parent nodes
    let mut dir_to_node_id: std::collections::HashMap<String, String> = std::collections::HashMap::new();
    
    // Root level represents the snapshot itself, we might want to put them under some path but old paths are absolute.
    // For simplicity, we just strip the drive letter and build pseudo-roots.
    
    for f in files {
        let md5 = f.extract_md5();
        let size = f.extract_size();
        let path = f.extract_path();
        
        if md5.is_empty() { continue; }
        
        // Ensure blob exists in old pool (we assume old pool is shared or we need to copy? 
        // For import, we assume `blob_pool` points to the `backup_copies` directory of the old project,
        // or we should be migrating it.
        // Actually, the old blob pool IS named by MD5 hex uppercase, which matches our system perfectly!
        // We just need to register them.
        
        db.add_blob(&md5, size).map_err(|e| e.to_string())?;
        
        // Clean path (C:\Users\foo\file.txt -> Users/foo/file.txt)
        let normalized = path.replace("\\", "/");
        let parts: Vec<&str> = normalized.split('/').filter(|s| !s.is_empty() && !s.contains(":")).collect();
        
        if parts.is_empty() { continue; }
        
        let filename = parts.last().unwrap();
        let dirs = &parts[0..parts.len()-1];
        
        let mut parent_id: Option<String> = None;
        let mut current_path = String::new();
        
        for dir in dirs {
            if !current_path.is_empty() { current_path.push('/'); }
            current_path.push_str(dir);
            
            if let Some(id) = dir_to_node_id.get(&current_path) {
                parent_id = Some(id.clone());
            } else {
                let id = db.insert_node(&vol_id, parent_id.as_deref(), dir, true, None).map_err(|e| e.to_string())?;
                dir_to_node_id.insert(current_path.clone(), id.clone());
                parent_id = Some(id);
            }
        }
        
        // Check if file already exists in this dir
        db.insert_node(&vol_id, parent_id.as_deref(), filename, false, Some(&md5)).map_err(|e| e.to_string())?;
    }
    
    Ok(vol_id)
}

/// Imports a live directory from the host filesystem into the CAS database.
///
/// Every file is MD5-hashed; if its hash is not yet in the blob pool the
/// file is copied there.  Directories are not copied — only their tree
/// structure is recorded in the database.
///
/// Returns the UUID of the newly created volume on success.
pub fn import_real_folder(db_path: &str, blob_pool: &str, real_folder_path: &str, volume_name: &str) -> Result<String, String> {
    let db = CasDb::new(db_path, blob_pool).map_err(|e| e.to_string())?;
    let bp = Path::new(blob_pool);
    
    let vol_id = db.create_volume(volume_name, true).map_err(|e| e.to_string())?;
    
    let mut dir_to_node_id: std::collections::HashMap<PathBuf, String> = std::collections::HashMap::new();
    let root_path_canon = fs::canonicalize(real_folder_path).map_err(|e| e.to_string())?;
    
    for entry in walkdir::WalkDir::new(&root_path_canon).into_iter().filter_map(|e| e.ok()) {
        let path = entry.path();
        
        if path == root_path_canon { continue; } // Skip root dir itself
        
        let parent = path.parent().unwrap();
        let parent_id = if parent == root_path_canon {
            None
        } else {
            Some(dir_to_node_id.get(parent).unwrap().clone())
        };
        
        let name = path.file_name().unwrap().to_string_lossy().to_string();
        
        if path.is_dir() {
            let id = db.insert_node(&vol_id, parent_id.as_deref(), &name, true, None).map_err(|e| e.to_string())?;
            dir_to_node_id.insert(path.to_path_buf(), id);
        } else {
            // Compute MD5
            let mut file = fs::File::open(path).map_err(|e| e.to_string())?;
            let mut hasher = Md5::new();
            let mut buffer = [0; 65536];
            let mut size = 0;
            loop {
                let n = file.read(&mut buffer).map_err(|e| e.to_string())?;
                if n == 0 { break; }
                hasher.update(&buffer[..n]);
                size += n as u64;
            }
            let md5_hex = format!("{:X}", hasher.finalize());
            
            // Save to pool if not exists
            let blob_dest = bp.join(&md5_hex);
            if !blob_dest.exists() {
                fs::copy(path, blob_dest).map_err(|e| e.to_string())?;
            }
            
            db.add_blob(&md5_hex, size).map_err(|e| e.to_string())?;
            db.insert_node(&vol_id, parent_id.as_deref(), &name, false, Some(&md5_hex)).map_err(|e| e.to_string())?;
        }
    }
    
    Ok(vol_id)
}
