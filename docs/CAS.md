# CAS (Content-Addressable Storage) Subsystem

## Overview

The CAS subsystem adds a third directory type alongside `Real` and `Virtual`.
A `Cas` directory exposes a **read-only snapshot** of file content that was
imported from an external source (e.g. the legacy C++ backup tool).

All metadata lives in a single embedded SQLite database (`cas_store.db`).
Physical file content is stored in a flat "blob pool" directory, where each
file is named by its MD5 hex hash.  Because content is keyed by hash, **no
file is ever stored twice** — multiple snapshots that share files reference the
same blob transparently.

---

## Database Schema

```
blobs   (hash TEXT PK, size INTEGER, ref_count INTEGER, created_at)
volumes (id TEXT PK, name TEXT, is_readonly BOOLEAN, created_at)
nodes   (id TEXT PK, volume_id, parent_id, name, is_dir, blob_hash, mtime)
```

- **blobs** – deduplicated content pool.  `ref_count` tracks how many nodes
  point to each blob.
- **volumes** – logical snapshot roots (analogous to Git branches / tags).
  Each imported backup becomes one volume.
- **nodes** – virtual filesystem tree.  One row per file or directory.  The
  tree is scoped to a `volume_id` so each snapshot has its own isolated view.

---

## `volume_id` Explained

Each snapshot is assigned a UUID (`volume_id`) at import time.  Think of it
like a Git commit hash: it uniquely identifies one particular state of the
file tree.  The `directories.json` entry for a `Cas` directory must include
this ID so the HTTP server knows which snapshot to serve.

Multiple snapshots can coexist in the same database and blob pool.  Only the
nodes differ between them — the underlying blob files are shared.

---

## Importing Snapshots with `cas_importer`

The `cas_importer` binary (under `src/bin/cas_importer.rs`) is a standalone
CLI that populates the database.  Build it with:

```powershell
cargo build --release --bin cas_importer
```

### Import a legacy C++ backup

The old backup tool writes a `file_info.json` inside each snapshot directory.
Two JSON shapes are supported automatically:

| Field name      | Meaning              |
|-----------------|----------------------|
| `path` / `name_and_path` | File path (string or UTF-8 byte array) |
| `md5` / `md5_value`      | MD5 hex (upper-case)                   |
| `size` / `file_size`     | File size in bytes                     |

```powershell
.\target\release\cas_importer.exe old `
    cas_store.db `
    G:\backup\backup_copies `
    G:\backup\backup_v3.2\20240812101326_ACM `
    20240812101326_ACM
```

### Import a live directory

Hashes every file with MD5, copies new blobs to the pool, and records the
tree in the database:

```powershell
.\target\release\cas_importer.exe real `
    cas_store.db `
    G:\backup\backup_copies `
    E:\some\folder `
    "My Folder Import"
```

Both commands print the new `volume_id` on success.

### Batch-import all snapshots in a directory

```powershell
Get-ChildItem -Path "G:\backup\backup_v3.2" -Directory |
  ForEach-Object {
    $info = Join-Path $_.FullName "file_info.json"
    if (Test-Path $info) {
      .\target\release\cas_importer.exe old cas_store.db G:\backup\backup_copies $_.FullName $_.Name
    }
  }
```

---

## Registering a Snapshot in `directories.json`

After importing, add an entry (typically as a child of a `Virtual` directory):

```json
{
  "name": "20240812101326_ACM",
  "type": "Cas",
  "db_path": "cas_store.db",
  "blob_pool": "G:\\backup\\backup_copies",
  "volume_id": "57e3f3c4-7db3-4dab-8a27-a250dd3bc84f",
  "readers": ["admin"],
  "writers": []
}
```

`writers` is intentionally empty — `Cas` directories are **always read-only**.

---

## Read-Only Guarantee

`Directory::can_write()` unconditionally returns `false` for `Cas` directories
(see `src/directory.rs`).  Upload, rename, delete and mkdir endpoints will
respond with `403 Forbidden` if the resolved directory is a `Cas` node.

---

## Source Files

| File | Purpose |
|------|---------|
| `src/cas_db.rs` | SQLite wrapper: schema init, CRUD for blobs/volumes/nodes |
| `src/importer.rs` | Import logic shared by the CLI binary |
| `src/bin/cas_importer.rs` | CLI entry point |
| `src/directory.rs` | `CasDirectory` struct; `get_children` and `navigate` for CAS nodes |
| `src/handlers.rs` | `resolve_readable_file` extension to serve blobs from the pool |
| `cas_store.db` | SQLite database (runtime, not committed to VCS) |
