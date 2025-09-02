use rusqlite::{Connection, Result as SqliteResult};
use r2d2_sqlite::SqliteConnectionManager;
use r2d2::Pool;
use std::path::Path;

pub type DbPool = Pool<SqliteConnectionManager>;

pub struct Database {
    pool: DbPool,
}

impl Database {
    pub fn new<P: AsRef<Path>>(db_path: P) -> SqliteResult<Self> {
        let manager = SqliteConnectionManager::file(db_path);
        let pool = Pool::new(manager).map_err(|e| {
            rusqlite::Error::SqliteFailure(
                rusqlite::ffi::Error::new(rusqlite::ffi::SQLITE_CANTOPEN),
                Some(format!("Failed to create connection pool: {}", e))
            )
        })?;

        // Initialize tables
        let conn = pool.get().map_err(|e| {
            rusqlite::Error::SqliteFailure(
                rusqlite::ffi::Error::new(rusqlite::ffi::SQLITE_CANTOPEN),
                Some(format!("Failed to get connection from pool: {}", e))
            )
        })?;

        // 创建文件哈希表（为后续功能预留）
        conn.execute(
            "CREATE TABLE IF NOT EXISTS file_hashes (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                file_path TEXT NOT NULL,
                file_hash TEXT NOT NULL,
                file_size INTEGER NOT NULL,
                created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
                UNIQUE(file_path)
            )",
            [],
        )?;

        // 创建访问日志表
        conn.execute(
            "CREATE TABLE IF NOT EXISTS access_logs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                path TEXT NOT NULL,
                action TEXT NOT NULL,
                timestamp DATETIME DEFAULT CURRENT_TIMESTAMP
            )",
            [],
        )?;

        Ok(Database { pool })
    }

    pub fn get_pool(&self) -> &DbPool {
        &self.pool
    }

    pub fn log_access(&self, path: &str, action: &str) -> SqliteResult<()> {
        let conn = self.pool.get().map_err(|e| {
            rusqlite::Error::SqliteFailure(
                rusqlite::ffi::Error::new(rusqlite::ffi::SQLITE_BUSY),
                Some(format!("Failed to get connection: {}", e))
            )
        })?;
        
        conn.execute(
            "INSERT INTO access_logs (path, action) VALUES (?1, ?2)",
            [path, action],
        )?;
        Ok(())
    }

    // 为后续功能预留的方法
    pub fn store_file_hash(&self, path: &str, hash: &str, size: i64) -> SqliteResult<()> {
        let conn = self.pool.get().map_err(|e| {
            rusqlite::Error::SqliteFailure(
                rusqlite::ffi::Error::new(rusqlite::ffi::SQLITE_BUSY),
                Some(format!("Failed to get connection: {}", e))
            )
        })?;
        
        conn.execute(
            "INSERT OR REPLACE INTO file_hashes (file_path, file_hash, file_size) 
             VALUES (?1, ?2, ?3)",
            [path, hash, &size.to_string()],
        )?;
        Ok(())
    }

    pub fn get_file_by_hash(&self, hash: &str) -> SqliteResult<Option<String>> {
        let conn = self.pool.get().map_err(|e| {
            rusqlite::Error::SqliteFailure(
                rusqlite::ffi::Error::new(rusqlite::ffi::SQLITE_BUSY),
                Some(format!("Failed to get connection: {}", e))
            )
        })?;
        
        let mut stmt = conn.prepare(
            "SELECT file_path FROM file_hashes WHERE file_hash = ?1 LIMIT 1"
        )?;
        
        let mut rows = stmt.query_map([hash], |row| {
            Ok(row.get::<_, String>(0)?)
        })?;

        if let Some(row) = rows.next() {
            Ok(Some(row?))
        } else {
            Ok(None)
        }
    }
}
