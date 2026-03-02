//! CAS (Content-Addressable Storage) database layer.
//!
//! Wraps a single SQLite database shared by the HTTP server and the
//! `cas_importer` CLI tool.  Three tables store all CAS state:
//!
//! * **blobs** – deduplicated file content keyed by MD5 hex hash.
//! * **volumes** – logical snapshot roots (analogous to Git branches).
//! * **nodes** – virtual filesystem tree; one row per file or directory.
//!
//! The physical blob files live in a separate "blob pool" directory whose path
//! is recorded here for convenience but managed by the caller.

#![allow(dead_code)] // Many methods are only called by the cas_importer binary.

use rusqlite::{params, Connection, Result};
use std::path::{Path, PathBuf};
use uuid::Uuid;
use chrono::Utc;
use log;

pub struct CasDb {
    pub conn: Connection,
    pub blob_pool: PathBuf,
}

impl CasDb {
    pub fn new<P1: AsRef<Path>, P2: AsRef<Path>>(db_path: P1, blob_pool: P2) -> Result<Self> {
        let pool_path = blob_pool.as_ref().to_path_buf();
        // If the blob pool path doesn't exist (e.g. drive not mounted), do NOT attempt
        // to create it. Treat the CAS backend as unavailable and return an error so
        // callers can decide to skip mounting/reading this Cas directory. This
        // avoids creating directories on disconnected drives.
        if !pool_path.exists() {
            log::warn!(
                "Blob pool path does not exist; treating CAS as unavailable: {:?}",
                pool_path
            );
            return Err(rusqlite::Error::InvalidPath(pool_path));
        }

        let conn = Connection::open(db_path)?;
        let cas = CasDb { conn, blob_pool: pool_path };
        cas.init_schema()?;
        Ok(cas)
    }

    fn init_schema(&self) -> Result<()> {
        self.conn.execute_batch(
            "
            CREATE TABLE IF NOT EXISTS blobs (
                hash TEXT PRIMARY KEY,
                size INTEGER NOT NULL,
                ref_count INTEGER DEFAULT 1,
                created_at DATETIME DEFAULT CURRENT_TIMESTAMP
            );

            CREATE TABLE IF NOT EXISTS volumes (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                is_readonly BOOLEAN DEFAULT 0,
                created_at DATETIME DEFAULT CURRENT_TIMESTAMP
            );

            CREATE TABLE IF NOT EXISTS nodes (
                id TEXT PRIMARY KEY,
                volume_id TEXT NOT NULL,
                parent_id TEXT,
                name TEXT NOT NULL,
                is_dir BOOLEAN NOT NULL,
                blob_hash TEXT,
                mtime DATETIME DEFAULT CURRENT_TIMESTAMP,
                
                FOREIGN KEY(volume_id) REFERENCES volumes(id) ON DELETE CASCADE,
                FOREIGN KEY(blob_hash) REFERENCES blobs(hash) ON DELETE RESTRICT,
                UNIQUE(volume_id, parent_id, name)
            );

            CREATE INDEX IF NOT EXISTS idx_nodes_parent ON nodes(volume_id, parent_id);
            "
        )?;
        Ok(())
    }

    /// Creates a new volume (snapshot root) and returns its UUID.
    pub fn create_volume(&self, name: &str, is_readonly: bool) -> Result<String> {
        let id = Uuid::new_v4().to_string();
        self.conn.execute(
            "INSERT INTO volumes (id, name, is_readonly) VALUES (?1, ?2, ?3)",
            params![id, name, is_readonly],
        )?;
        Ok(id)
    }

    /// Registers a blob in the pool, or increments its reference count if
    /// it already exists (deduplication).
    pub fn add_blob(&self, hash: &str, size: u64) -> Result<()> {
        self.conn.execute(
            "INSERT INTO blobs (hash, size, ref_count) VALUES (?1, ?2, 1)
             ON CONFLICT(hash) DO UPDATE SET ref_count = ref_count + 1",
            params![hash, size],
        )?;
        Ok(())
    }

    /// Deletes a node and, for directories, recursively all descendants.
    /// Also decrements the blob reference count for deleted files.
    pub fn delete_node(&self, id: &str) -> Result<()> {
        let mut stmt = self.conn.prepare("SELECT blob_hash, is_dir FROM nodes WHERE id = ?1")?;
        let mut rows = stmt.query(params![id])?;
        if let Some(row) = rows.next()? {
            let blob_hash: Option<String> = row.get(0)?;
            let is_dir: bool = row.get(1)?;
            
            if is_dir {
                // Recursively delete children if is directory
                let mut child_ids = Vec::new();
                {
                    let mut child_stmt = self.conn.prepare("SELECT id FROM nodes WHERE parent_id = ?1")?;
                    let mut child_rows = child_stmt.query(params![id])?;
                    while let Some(child_row) = child_rows.next()? {
                        let child_id: String = child_row.get(0)?;
                        child_ids.push(child_id);
                    }
                }
                
                for cid in child_ids {
                    self.delete_node(&cid)?;
                }
            } else if let Some(hash) = blob_hash {
                self.conn.execute(
                    "UPDATE blobs SET ref_count = ref_count - 1 WHERE hash = ?1",
                    params![hash],
                )?;
            }
            self.conn.execute("DELETE FROM nodes WHERE id = ?1", params![id])?;
        }
        Ok(())
    }

    /// Inserts a file or directory node into the tree and returns its UUID.
    /// `blob_hash` should be `None` for directories and the MD5 hex for files.
    pub fn insert_node(&self, volume_id: &str, parent_id: Option<&str>, name: &str, is_dir: bool, blob_hash: Option<&str>) -> Result<String> {
        let id = Uuid::new_v4().to_string();
        let now = Utc::now().to_rfc3339();
        self.conn.execute(
            "INSERT INTO nodes (id, volume_id, parent_id, name, is_dir, blob_hash, mtime) 
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
            params![id, volume_id, parent_id, name, is_dir, blob_hash, now],
        )?;
        Ok(id)
    }

    /// Resolves a `/`-separated path (relative to the volume root) to a node
    /// UUID, or returns `None` if any component is missing.
    pub fn get_node_by_path(&self, volume_id: &str, path: &str) -> Result<Option<String>> {
        let mut current_id = None;
        let parts: Vec<&str> = path.split('/').filter(|s| !s.is_empty()).collect();
        
        for part in parts {
            let query = match current_id {
                Some(ref _id) => "SELECT id FROM nodes WHERE volume_id = ?1 AND parent_id = ?2 AND name = ?3",
                None => "SELECT id FROM nodes WHERE volume_id = ?1 AND parent_id IS NULL AND name = ?2",
            };
            
            let mut stmt = self.conn.prepare(query)?;
            let mut rows = match current_id {
                Some(ref id) => stmt.query(params![volume_id, id, part])?,
                None => stmt.query(params![volume_id, part])?,
            };
            
            if let Some(row) = rows.next()? {
                let id: String = row.get(0)?;
                current_id = Some(id);
            } else {
                return Ok(None);
            }
        }
        Ok(current_id)
    }

    /// Creates an immutable snapshot of an existing volume by copying all
    /// nodes (with fresh UUIDs) into a new volume.  Blob data is not copied.
    pub fn snapshot_volume(&self, src_volume_id: &str, snapshot_name: &str) -> Result<String> {
        let new_vol_id = self.create_volume(snapshot_name, true)?;
        
        // Using temporary table to generate new UUIDs for snapshot
        self.conn.execute("CREATE TEMP TABLE IF NOT EXISTS id_map (old_id TEXT PRIMARY KEY, new_id TEXT)", [])?;
        self.conn.execute("DELETE FROM id_map", [])?;
        
        self.conn.execute(
            "INSERT INTO id_map (old_id, new_id) 
             SELECT id, lower(hex(randomblob(4))) || '-' || lower(hex(randomblob(2))) || '-4' || substr(lower(hex(randomblob(2))),2) || '-a' || substr(lower(hex(randomblob(2))),2) || '-' || lower(hex(randomblob(6))) 
             FROM nodes WHERE volume_id = ?1",
            params![src_volume_id],
        )?;

        self.conn.execute(
            "INSERT INTO nodes (id, volume_id, parent_id, name, is_dir, blob_hash, mtime)
             SELECT 
                m1.new_id,
                ?2,
                m2.new_id,
                n.name,
                n.is_dir,
                n.blob_hash,
                n.mtime
             FROM nodes n
             JOIN id_map m1 ON n.id = m1.old_id
             LEFT JOIN id_map m2 ON n.parent_id = m2.old_id
             WHERE n.volume_id = ?1",
            params![src_volume_id, new_vol_id],
        )?;
        
        self.conn.execute("DROP TABLE id_map", [])?;
        
        Ok(new_vol_id)
    }
}
