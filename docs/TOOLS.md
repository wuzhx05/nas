# CLI 工具指南

本文档介绍 File Browser NAS 后端附带的命令行工具的使用方法。

## `cas_importer` (CAS导入工具)

`cas_importer` 是一个独立的 CLI 程序，用于将外部数据源导入到 CAS (Content-Addressable Storage) 数据库中。它负责生成文件快照、计算 MD5 哈希并将元数据写入 `cas_store.db`。

### 编译

在使用前，请确保已编译发布版本：

```powershell
cargo build --release --bin cas_importer
```
生成的可执行文件位于 `target/release/cas_importer.exe`。

### 命令格式

工具支持两种导入模式：`old` (旧版备份) 和 `real` (物理文件夹)。

#### 1. 导入旧版备份 (`old`)

用于导入由旧版 C++ 备份系统生成的备份快照。该模式会解析 `file_info.json` 元数据文件。

**语法**:
```powershell
cas_importer old <数据库路径> <Blob池路径> <备份源目录> <卷名称>
```

**参数说明**:
- `<数据库路径>`: SQLite 数据库文件路径 (如 `cas_store.db`)。
- `<Blob池路径>`: 存放物理文件的哈希池目录。旧版备份系统的池目录通常位于 `backup_copies`。
- `<备份源目录>`: 包含 `file_info.json` 的旧备份根目录。
- `<卷名称>`: 导入后显示的快照名称（建议使用备份时间戳或版本号）。

**示例**:
```powershell
.\target\release\cas_importer.exe old `
    cas_store.db `
    G:\backup\backup_copies `
    G:\backup\backup_v3.2\20240812_Full `
    "2024-08-12 Full Backup"
```

#### 2. 导入物理文件夹 (`real`)

用于将服务器上的普通文件夹转换为只读快照。工具会遍历目录、计算所有文件的 MD5 哈希，并将新文件复制到 Blob 池中。

**语法**:
```powershell
cas_importer real <数据库路径> <Blob池路径> <物理源目录> <卷名称>
```

**示例**:
```powershell
.\target\release\cas_importer.exe real `
    cas_store.db `
    G:\backup\blob_pool `
    E:\Documents\ProjectX `
    "ProjectX Snapshot v1.0"
```

### 批量导入脚本示例

如果您有多个备份文件夹需要一次性导入，可以使用 PowerShell 脚本：

```powershell
$AppPtr = ".\target\release\cas_importer.exe"
$DbPath = "cas_store.db"
$BlobPool = "G:\backup\backup_copies"
$SourceRoot = "G:\backup\backup_v3.2"

Get-ChildItem -Path $SourceRoot -Directory | ForEach-Object {
    $MetaFile = Join-Path $_.FullName "file_info.json"
    if (Test-Path $MetaFile) {
        & $AppPtr old $DbPath $BlobPool $_.FullName $_.Name
    }
}
```

### 输出结果

导入成功后，工具会输出生成的 **Volume ID**。您需要将此 ID 配置到 `directories.json` 中。

```text
Success!
Volume ID: 57e3f3c4-7db3-4dab-8a27-a250dd3bc84f
You can now add this to your directories.json:
{
  "name": "2024-08-12 Full Backup",
  "type": "Cas",
  ...
}
```
