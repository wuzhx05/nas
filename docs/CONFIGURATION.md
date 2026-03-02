# 配置文件指南 (Configuration Guide)

本文档详细说明了 `backend/directories.json` 配置文件和 `.env` 环境变量的设置。

## 1. 目录结构配置 (`directories.json`)

`backend/directories.json` 定义了虚拟文件系统的结构、映射规则以及访问权限。

### 1.1 基本结构

配置文件是一个 JSON 对象，表示根目录。

```json
{
  "path": "/",
  "readers": ["user1", "user2"],
  "writers": ["admin"],
  "allow_guest": false,  // 全局 Guest 访问开关 (可选, 默认为 false)
  "children": [
    { ...子目录项... },
    { ...子目录项... }
  ]
}
```

### 1.2 目录类型

系统支持三种类型的目录节点：

#### 1.2.1 Real (物理目录)
映射到服务器文件系统上的真实路径。支持浏览、下载、上传（如果有写权限）。

```json
{
  "name": "文档资料",
  "type": "Real",
  "real_path": "E:\\Documents\\Public",
  "readers": ["<INHERIT>"],
  "writers": ["admin"]
}
```
- `real_path`: 必填。后端服务器上的绝对路径。

#### 1.2.2 Virtual (虚拟目录)
仅作为逻辑容器，用于组织结构，不对应物理路径。虚拟目录**不可写入**。

```json
{
  "name": "多媒体",
  "type": "Virtual",
  "readers": ["family"],
  "children": [ ... ]
}
```

#### 1.2.3 Cas (内容寻址存储)
对应由 `cas_importer` 导入的 SQLite 备份数据库。用于浏览历史快照。**只读**。

```json
{
  "name": "备份快照",
  "type": "Cas",
  "db_path": "E:\\Backups\\cas_store.db",
  "blob_pool": "E:\\Backups\\blobs",
  "volume_id": "57e3f3c4-7db3-4dab-8a27-a250dd3bc84f",
  "readers": ["admin"]
}
```
- `db_path`: 必填。SQLite 数据库文件的绝对路径。
- `blob_pool`: 必填。存储文件内容的扁平化目录路径 (由 importer 管理)。
- `volume_id`: 必填。导入时生成的快照 ID (UUID)，用于区分同一个数据库中的不同快照。

### 1.3 权限控制

权限基于 mTLS 证书中的 Common Name (CN)。

| 字段 | 说明 | 继承规则 |
|------|------|----------|
| `readers` | 允许浏览和下载的用户列表 | 可包含 `<INHERIT>` 继承父级列表 |
| `writers` | 允许上传/删除的用户列表 | 可包含 `<INHERIT>` 继承父级列表 |

> **注意**:
> - `writers` 自动拥有读权限。
> - `Virtual` 和 `Cas` 类型不支持写入，忽略 `writers` 字段。
> - 根目录必须显式定义 `readers` 和 `writers`。

## 2. 环境变量 (`.env`)

后端服务依赖以下环境变量：

### 2.1 基础设置
```bash
HOST=0.0.0.0            # 监听地址
PORT=8443               # 监听端口
RUST_LOG=info           # 日志级别 (error, warn, info, debug, trace)
```

### 2.2 安全与证书
```bash
CERT_PATH=certs/server.crt      # 服务器证书
KEY_PATH=certs/server.key       # 服务器私钥
CA_CERT_PATH=certs/ca.crt       # CA 根证书 (用于验证客户端)
```

### 2.3 缩略图缓存
```bash
THUMBNAIL_ROOT=tmp/thumbs       # 缩略图存储路径
PREVIEW_ROOT=tmp/previews       # 预览图存储路径
```

## 3. 配置示例

```json
{
  "path": "/",
  "readers": ["alice", "bob"],
  "writers": ["admin"],
  "children": [
    {
      "name": "公共存储",
      "type": "Real",
      "real_path": "D:\\Public",
      "readers": ["<INHERIT>"],
      "writers": ["<INHERIT>"]
    },
    {
      "name": "历史备份",
      "type": "Virtual",
      "readers": ["admin"],
      "children": [
        {
          "name": "2024年数据",
          "type": "Cas",
          "db_path": "D:\\Backups\\cas_store.db",
          "blob_pool": "D:\\Backups\\blobs",
          "volume_id": "a1b2c3d4-e5f6-...",
          "readers": ["<INHERIT>"]
        }
      ]
    }
  ]
}
```

