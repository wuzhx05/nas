# API 接口文档

本文档详细说明 File Browser NAS 后端的 RESTful API 接口。

## 基础信息

### 服务器地址

- **开发环境**: `https://localhost:8443`
- **生产环境**: 根据实际部署地址配置

> 所有接口均强制 mTLS (双向 TLS 认证)。客户端必须提供受信任 CA 签发的客户端证书，服务端通过证书 CN 识别用户身份。

### 认证方式

用户身份通过 mTLS 客户端证书的 **Common Name (CN)** 字段自动提取。无需额外的 Authorization 头部或 token。

### 通用错误响应格式

```json
{
  "error": "错误描述信息",
  "user": "user_cn (可选)",
  "path": "相关路径 (可选)"
}
```

### HTTP 状态码

| 状态码 | 说明 |
|--------|------|
| 200 | 请求成功 |
| 400 | 请求参数错误（路径不是文件/目录、无效的上传流） |
| 403 | 权限不足（证书无效或无权访问） |
| 404 | 资源未找到 |
| 500 | 服务器内部错误 |

---

## API 端点

### 1. 健康检查

检查服务器是否正常运行。

```http
GET /health
```

**响应**

```json
{
  "status": "healthy",
  "timestamp": "2026-02-27T12:00:00+00:00"
}
```

---

### 2. 浏览文件

获取指定路径下的文件和目录列表。

```http
GET /api/browse?path={path}
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 否 | 目标虚拟路径，默认为根路径 `""` |

**响应**

```json
{
  "current_path": "相册/2025 旅行",
  "parent_path": "相册",
  "items": [
    {
      "name": "images",
      "path": "相册/2025 旅行/images/",
      "is_directory": true,
      "size": null,
      "modified_time": null,
      "mime_type": null
    },
    {
      "name": "photo.jpg",
      "path": "相册/2025 旅行/photo.jpg",
      "is_directory": false,
      "size": 2048576,
      "modified_time": "2026-01-20T15:30:00+00:00",
      "mime_type": "image/jpeg"
    }
  ],
  "is_writable": true
}
```

**响应字段**

| 字段 | 类型 | 说明 |
|------|------|------|
| current_path | string | 当前浏览的虚拟路径 |
| parent_path | string \| null | 父级路径，根目录时为 null |
| items | FileItem[] | 文件和文件夹列表（目录在前，按名称排序） |
| is_writable | boolean | 当前用户是否拥有此目录的写权限 |

**FileItem 字段**

| 字段 | 类型 | 说明 |
|------|------|------|
| name | string | 文件/文件夹名称 |
| path | string | 完整虚拟路径 |
| is_directory | boolean | 是否为文件夹 |
| size | number \| null | 文件大小（字节），文件夹为 null |
| modified_time | string \| null | 最后修改时间（RFC 3339），文件夹为 null |
| mime_type | string \| null | MIME 类型，文件夹为 null |

**权限**: 需要目录的读权限；不可见的子目录会自动过滤。

---

### 3. 下载文件

下载指定路径的文件。

```http
GET /api/download?path={file_path}&inline={inline}
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 是 | 文件的虚拟路径 |
| inline | boolean | 否 | 为 `true` 时不设置 `Content-Disposition: attachment`，允许浏览器内联显示 |

**响应**

- **成功**: 返回文件二进制流
- `Content-Type`: 根据文件类型自动推断
- `Content-Disposition`: `attachment; filename="文件名"`（`inline=true` 时无此头部）

**权限**: 需要文件所在目录的读权限。

---

### 4. 上传文件

向指定目录上传一个或多个文件。

```http
POST /api/upload?path={dir_path}
Content-Type: multipart/form-data
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 是 | 目标目录的虚拟路径 |

**请求体**

- `multipart/form-data` 格式，每个 part 包含一个文件。

**响应**

```json
{
  "uploaded": ["photo1.jpg", "photo2.jpg"],
  "skipped": ["existing_file.txt"]
}
```

| 字段 | 类型 | 说明 |
|------|------|------|
| uploaded | string[] | 成功上传的文件名列表 |
| skipped | string[] | 因同名文件已存在而跳过的文件名列表 |

**行为说明**:
- 不会覆盖已有文件，同名文件会被跳过并列入 `skipped`。
- 仅允许上传到 Real 目录，不允许上传到 Virtual 目录或根目录。
- 文件名会自动清理，防止路径穿越攻击。

**权限**: 需要目标目录的写权限。Virtual 目录和 Root 目录始终不可写。

---

### 5. 获取缩略图

获取图片文件的缩略图。

```http
GET /api/thumbnail?path={file_path}
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 是 | 图片文件的虚拟路径 |

**响应**

- **成功**: 返回 JPEG 格式缩略图
- `Content-Type`: `image/jpeg`
- `Cache-Control`: `public, max-age=31536000`（强缓存一年）

**说明**:
- 自动处理 EXIF 旋转信息（支持全部 1-8 种 orientation）
- 缩略图缓存在服务端 `target/tmp/thumbs/` 目录

**权限**: 需要文件所在目录的读权限。

---

### 6. 获取预览图

获取图片文件的高质量预览图。

```http
GET /api/preview?path={file_path}
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 是 | 图片文件的虚拟路径 |

**响应**

- **成功**: 返回 JPEG 格式预览图
- `Content-Type`: `image/jpeg`
- `Cache-Control`: `public, max-age=31536000`

**说明**:
- 预览图比缩略图分辨率更高
- 缓存在服务端 `target/tmp/previews/` 目录

**权限**: 需要文件所在目录的读权限。

---

### 7. 网络信息

获取服务器的网络接口地址，供客户端进行智能连接发现。

```http
GET /api/network-info
```

**响应**

```json
{
  "ipv6_addresses": [
    "240e:3b4:d03d:b870:bc4e:d1dc:811b:4586"
  ],
  "ipv4_addresses": [
    "192.168.1.22"
  ],
  "hostname": "nas-server",
  "server_port": 8443
}
```

| 字段 | 类型 | 说明 |
|------|------|------|
| ipv6_addresses | string[] | 全球单播 IPv6 地址 |
| ipv4_addresses | string[] | 私有 IPv4 地址（局域网） |
| hostname | string | 服务器主机名 |
| server_port | number | 服务端口号 |

---

## 虚拟目录系统

File Browser NAS 使用虚拟目录系统，将多个物理路径映射到统一的虚拟路径树下。

### 目录类型

| 类型 | 可浏览 | 可写入 | 说明 |
|------|--------|--------|------|
| Root | ✅（所有认证用户） | ❌ | 虚拟根节点 |
| Virtual | ✅（需 readers 权限） | ❌ | 组织结构容器 |
| Real | ✅（需 readers 或 writers 权限） | ✅（需 writers 权限） | 映射到物理路径 |

### 路径映射示例

```
配置:
  ├── ebooks (Real → E:\cources\ebooks)
  └── 相册 (Virtual)
      ├── 2025 旅行 (Real → E:\Album\2025)
      └── 2026 (Real → E:\Album\2026)

虚拟路径 → 物理路径:
  /ebooks/book.pdf       → E:\cources\ebooks\book.pdf
  /相册/2025 旅行/photo.jpg → E:\Album\2025\photo.jpg
```

详细配置说明参见 [CONFIGURATION.md](CONFIGURATION.md)。

---

## 调试技巧

### 启用详细日志

```powershell
$env:RUST_LOG="debug"
cargo run
```

### 使用 curl 测试（需 mTLS 证书）

```bash
# 健康检查
curl --cert client.pem --key client-key.pem --cacert ca.pem \
  https://localhost:8443/health

# 浏览根目录
curl --cert client.pem --key client-key.pem --cacert ca.pem \
  "https://localhost:8443/api/browse"

# 下载文件
curl --cert client.pem --key client-key.pem --cacert ca.pem \
  -O "https://localhost:8443/api/download?path=ebooks/book.pdf"

# 上传文件
curl --cert client.pem --key client-key.pem --cacert ca.pem \
  -F "file=@local_file.txt" \
  "https://localhost:8443/api/upload?path=ebooks"
```

---

## 相关文档

- [配置文件指南](CONFIGURATION.md)
- [证书管理](CERTIFICATES.md)
- [环境配置指南](SETUP.md)
- [部署指南](DEPLOYMENT.md)
- [前端架构文档](../frontend/docs/architecture.md)
