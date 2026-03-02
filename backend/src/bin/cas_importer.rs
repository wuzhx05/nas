//! CLI tool for importing snapshots into the CAS database.
//!
//! # Usage
//!
//! **Import an old backup** (produced by the legacy C++ backup system):
//! ```
//! cas_importer old <db_path> <blob_pool_dir> <old_backup_meta_dir> <volume_name>
//! ```
//!
//! **Import a live folder** (hashes and copies files into the blob pool):
//! ```
//! cas_importer real <db_path> <blob_pool_dir> <real_folder_path> <volume_name>
//! ```
//!
//! Both commands print the resulting `volume_id` which must be added to
//! `directories.json` to make the snapshot accessible through the HTTP server.

// We need to re-import these modules since they aren't fully exposed via lib.rs
// Alternatively we can use #[path] to directly include them

#[path = "../cas_db.rs"]
mod cas_db;
#[path = "../importer.rs"]
mod importer;

use std::env;

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 5 {
        println!("NAS CAS Backup Importer");
        println!("Usage: ");
        println!("  1. Import old backup from 'backup_system_new_rebuild':");
        println!("     cargo run --bin cas_importer -- old <db_path> <blob_pool_dir> <old_backup_meta_dir> <volume_name>");
        println!("     Example: cargo run --bin cas_importer -- old ./cas.db ./blobs ./backup_v0.0.1/2026_03_01_XX \"My Old Backup\"");
        println!();
        println!("  2. Import real physical folder into CAS database:");
        println!("     cargo run --bin cas_importer -- real <db_path> <blob_pool_dir> <real_folder_path> <volume_name>");
        println!("     Example: cargo run --bin cas_importer -- real ./cas.db ./blobs C:/Users/Docs \"Documents\"");
        return;
    }

    let command = &args[1];
    let db_path = &args[2];
    let blob_pool = &args[3];
    let source_path = &args[4];
    let volume_name = if args.len() > 5 { &args[5] } else { "Imported Volume" };

    match command.as_str() {
        "old" => {
            println!("Importing old backup from {}...", source_path);
            match importer::import_old_backup(db_path, blob_pool, source_path, volume_name) {
                Ok(vol_id) => {
                    println!("Success!");
                    println!("Volume ID: {}", vol_id);
                    println!("You can now add this to your directories.json:");
                    println!("{{");
                    println!("  \"name\": \"{}\",", volume_name);
                    println!("  \"type\": \"Cas\",");
                    println!("  \"db_path\": \"{}\",", db_path);
                    println!("  \"blob_pool\": \"{}\",", blob_pool);
                    println!("  \"volume_id\": \"{}\"", vol_id);
                    println!("}}");
                },
                Err(e) => eprintln!("Error: {}", e),
            }
        },
        "real" => {
            println!("Importing real folder from {}...", source_path);
            match importer::import_real_folder(db_path, blob_pool, source_path, volume_name) {
                Ok(vol_id) => {
                    println!("Success!");
                    println!("Volume ID: {}", vol_id);
                    println!("You can now add this to your directories.json:");
                    println!("{{");
                    println!("  \"name\": \"{}\",", volume_name);
                    println!("  \"type\": \"Cas\",");
                    println!("  \"db_path\": \"{}\",", db_path);
                    println!("  \"blob_pool\": \"{}\",", blob_pool);
                    println!("  \"volume_id\": \"{}\"", vol_id);
                    println!("}}");
                },
                Err(e) => eprintln!("Error: {}", e),
            }
        },
        _ => eprintln!("Unknown command: {}", command),
    }
}
