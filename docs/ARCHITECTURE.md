# 系统架构概览

File Browser NAS 后端是一个基于 Rust (Actix-web) 构建的高性能文件服务器，其核心是一个灵活的虚拟文件系统层，支持多种类型的存储后瑞。

## 1. 核心组件

### 1.1 虚拟文件系统 (VFS)

后端不直接暴露物理磁盘结构，而是通过 `directories.json` 配置构建一个虚拟的目录树。每个节点可以是以下三种类型之一：

1.  **Real (物理目录)**:
    -   直接映射到宿主机上的一个真实文件夹路径。
    -   支持读写操作（上传、下载、删除、重命名）。
    -   权限可配置（Reader/Writer 列表）。

2.  **Virtual (虚拟目录)**:
    -   仅存在于配置中的逻辑容器，不对应物理路径。
    -   用于组织结构（如将多个物理盘挂载到一个逻辑目录下）。
    -   **只读**（不可包含文件，只能包含子目录）。

3.  **Cas (内容寻址存储)**:
    -   基于 SQLite 数据库和扁平化 Blob 池的快照存储。
    -   用于挂载历史备份或归档数据。
    -   **只读**（不可修改，保证快照不可变性）。
    -   支持秒级浏览海量文件（目录树存储在 SQLite 中，无需扫描磁盘）。

### 1.2 认证与安全 (mTLS)

系统采用双向 TLS (mTLS) 进行强身份认证：
-   **服务端**: 必须配置有效的 TLS 证书。
-   **客户端**: 必须提供由受信任 CA 签发的客户端证书。
-   **用户身份**: 后端自动提取客户端证书的 `CN (Common Name)` 字段作为用户名 (User ID)。
-   没有传统的登录页面或密码，安全性由 PKI (公钥基础设施) 保证。

### 1.3 数据存储

-   **物理文件**: 直接存储在文件系统中。
-   **CAS 数据**:
    -   **Metadata**: 存储在 `cas_store.db` (SQLite) 中，包含所有目录树结构和文件属性。
    -   **Blob Content**: 存储在 `blob_pool` 目录中，文件名即为 MD5 哈希。多个快照共享同一个 Blob 池，实现自动去重。

### 1.4 CAS 数据库设计

CAS 存储核心是一个 SQLite 数据库，使用以下三张表：

```sql
blobs   (hash TEXT PK, size INTEGER, ref_count INTEGER, created_at)
volumes (id TEXT PK, name TEXT, is_readonly BOOLEAN, created_at)
nodes   (id TEXT PK, volume_id, parent_id, name, is_dir, blob_hash, mtime)
```

- **blobs**: 去重的内容池。`ref_count` 跟踪有多少个节点指向该 blob。
- **volumes**: 逻辑快照根（类似于 Git 的 commit/tag）。每个导入的备份作为一个独立的 volume。
- **nodes**: 虚拟文件系统树。每个文件或目录对应一行。树结构通过 `volume_id` 进行隔离，确保不同快照互不干扰。

## 2. 模块划分

| 模块 | 职责 |
|------|------|
| `main.rs` | 应用程序入口，启动 HTTP 服务器，加载初始配置。 |
| `directory.rs` | 定义 VFS 节点结构 (`Real`, `Virtual`, `Cas`) 及核心导航逻辑 (`navigate`, `get_children`)。 |
| `handlers.rs` | HTTP 请求处理器 (Browse, Upload, Stream, Auth)。 |
| `auth.rs` | TLS 证书解析与身份提取中间件。 |
| `cas_db.rs` | SQLite 数据库封装层，处理 CAS 相关的 SQL 操作。 |
| `importer.rs` | 导入引撃，负责解析外部数据源并写入 CAS 数据库。 |
