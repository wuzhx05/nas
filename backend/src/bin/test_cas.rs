#[path = "../cas_db.rs"]
mod cas_db;

#[path = "../importer.rs"]
mod importer;

use cas_db::CasDb;
use std::fs;
use std::path::PathBuf;

fn main() {
    println!("Testing CAS database and Importer...");

    // Setup temp dir for test
    let test_dir = PathBuf::from("E:/developing program/nas/backend/tmp_test_cas");
    if test_dir.exists() {
        fs::remove_dir_all(&test_dir).unwrap();
    }
    fs::create_dir_all(&test_dir).unwrap();
    
    // Paths
    let db_path = test_dir.join("test.db");
    let blob_pool = test_dir.join("blob_pool");
    let dummy_folder = test_dir.join("dummy_folder");
    let backup_meta = test_dir.join("backup_meta");
    
    fs::create_dir_all(&blob_pool).unwrap();
    fs::create_dir_all(&dummy_folder).unwrap();
    fs::create_dir_all(&backup_meta).unwrap();
    
    // Create dummy files in real folder
    fs::write(dummy_folder.join("file1.txt"), "hello world").unwrap(); // MD5: 5eb63bbbe01eeed093cb22bb8f5acdc3
    fs::create_dir_all(dummy_folder.join("sub")).unwrap();
    fs::write(dummy_folder.join("sub").join("file2.txt"), "rust is cool").unwrap(); // MD5: f8fdfd6f9a65d5ef769e356cf64731ed
    
    // 1. Test import_real_folder
    println!("Testing import_real_folder...");
    let vol_id_1 = importer::import_real_folder(
        db_path.to_str().unwrap(),
        blob_pool.to_str().unwrap(),
        dummy_folder.to_str().unwrap(),
        "MyRealFolder"
    ).unwrap();
    println!("Imported real folder to vol: {}", vol_id_1);

    // 2. Create dummy backup meta
    let old_info = r#"[
        {
            "path": "C:\\Users\\test\\old_file.txt",
            "modified": 1600000000,
            "size": 5,
            "md5": "11111111111111111111111111111111"
        },
        {
            "path": "C:\\Users\\test\\docs\\doc1.pdf",
            "modified": 1600000001,
            "size": 10,
            "md5": "22222222222222222222222222222222"
        }
    ]"#;
    fs::write(backup_meta.join("file_info.json"), old_info).unwrap();
    
    // Create dummy blobs in the pool matching those MD5
    fs::write(blob_pool.join("11111111111111111111111111111111"), "old12").unwrap();
    fs::write(blob_pool.join("22222222222222222222222222222222"), "1234567890").unwrap();

    // 3. Test import_old_backup
    println!("Testing import_old_backup...");
    let vol_id_2 = importer::import_old_backup(
        db_path.to_str().unwrap(),
        blob_pool.to_str().unwrap(),
        backup_meta.to_str().unwrap(),
        "MyOldBackup"
    ).unwrap();
    println!("Imported old backup to vol: {}", vol_id_2);

    // 4. Query the DB to ensure things succeed
    let db = CasDb::new(&db_path, &blob_pool).unwrap();
    
    let mut stmt = db.conn.prepare("SELECT name FROM volumes WHERE id = ?1").unwrap();
    let vol1_name: String = stmt.query_row([&vol_id_1], |row| row.get(0)).unwrap();
    assert_eq!(vol1_name, "MyRealFolder");
    
    let vol2_name: String = stmt.query_row([&vol_id_2], |row| row.get(0)).unwrap();
    assert_eq!(vol2_name, "MyOldBackup");
    
    // Check nodes for Real Folder
    let mut count_stmt = db.conn.prepare("SELECT count(*) FROM nodes WHERE volume_id = ?1").unwrap();
    let real_nodes: i64 = count_stmt.query_row([&vol_id_1], |row| row.get(0)).unwrap();
    println!("Real nodes created: {}", real_nodes);
    assert_eq!(real_nodes, 3);
    
    // Check nodes for Old Backup
    let old_nodes: i64 = count_stmt.query_row([&vol_id_2], |row| row.get(0)).unwrap();
    println!("Old backup nodes created: {}", old_nodes);
    assert_eq!(old_nodes, 5);
    
    // Check blobs table
    let total_blobs: i64 = db.conn.query_row("SELECT count(*) FROM blobs", [], |row| row.get(0)).unwrap();
    println!("Total blobs in DB: {}", total_blobs);
    assert_eq!(total_blobs, 4);

    // List all nodes for debugging output
    let mut node_stmt = db.conn.prepare("SELECT name, is_dir, blob_hash FROM nodes").unwrap();
    let node_iter = node_stmt.query_map([], |row| {
        let name: String = row.get(0)?;
        let is_dir: bool = row.get(1)?;
        let blob_hash: Option<String> = row.get(2)?;
        Ok((name, is_dir, blob_hash))
    }).unwrap();

    println!("\nNode List:");
    for node in node_iter {
        let (name, is_dir, hash) = node.unwrap();
        println!(" - {} (dir: {}) hash: {:?}", name, is_dir, hash);
    }
    
    println!("\nAll CAS DB and Importer tests passed successfully!");
}
