# API 接口文档

本文档详细说明 File Browser NAS 后端的 RESTful API 接口。

## 基础信息

### 服务器地址

- **开发环境**: `https://localhost:8443`
- **生产环境**: 根据实际部署地址配置

> 注意：服务器默认启用 mTLS (双向 TLS 认证)，客户端必须提供有效的客户端证书才能建立连接。

### 通用响应格式

所有 API 响应均采用 JSON 格式。

**成功响应** (HTTP 200):
```json
{
  "current_path": "...",
  "items": [
      {
          "name": "example.txt",
          "is_directory": false,
          "size": 1024,
          "modified": "2023-01-01T12:00:00Z"
      }
  ]
}
```

**错误响应** (HTTP 4xx/5xx):
```json
{
  "error": "错误描述信息",
  "user": "optional_user_cn",
  "path": "optional_path"
}
```

### HTTP 状态码

| 状态码 | 说明 |
|--------|------|
| 200 | 请求成功 |
| 400 | 请求参数错误 |
| 403 | 权限不足 (证书无效或无权访问) |
| 404 | 资源未找到 |
| 500 | 服务器内部错误 |

## API 端点

### 1. 健康检查

检查服务器是否正常运行。

**请求**

```http
GET /health
```

**响应**

```json
{
  "status": "healthy",
  "timestamp": "2026-01-26T12:00:00+00:00"
}
```

### 2. 网络信息 (Network Info)

获取服务器的网络接口地址，供客户端进行智能连接发现。

**请求**

```http
GET /api/network-info
```

**响应**

```json
{
  "ipv6_addresses": [
    "240e:3b4:d03d:b870:bc4e:d1dc:811b:4586",
    "240e:3b4:d03d:b870:ccca:66ca:8b4a:13f7"
  ],
  "ipv4_addresses": [
    "192.168.1.22",
    "192.168.25.1"
  ],
  "hostname": "nas-server",
  "server_port": 8443
}
```

- `ipv6_addresses`: 过滤后的全球单播 IPv6 地址。
- `ipv4_addresses`: 过滤后的私有 IPv4 地址（局域网地址）。
- `hostname`: 服务器主机名。
- `server_port`: 服务运行端口。

### 3. 浏览文件

获取指定路径下的文件和目录列表。

**请求**

```http
GET /api/browse?path=subdir/nested
```

- `path`: (可选) 相对路径，默认为根目录 `/`

**响应**

```json
{
  "current_path": "subdir/nested",
  "parent_path": "subdir",
  "items": [
      {
          "name": "file.txt",
          "is_directory": false
      }
  ]
}
```

### 3. 下载文件

下载指定文件。浏览器通常会提示保存文件。

**请求**

```http
GET /api/download?path=subdir/file.txt
```

**响应**

- Header: `Content-Disposition: attachment; filename="file.txt"`
- Body: 文件二进制流


**响应**

```json
{
  "status": "healthy",
  "timestamp": "2026-01-24T10:30:00Z"
}
```

**示例**

```bash
curl http://localhost:8080/health
```

---

### 2. 浏览文件

获取指定路径下的文件和文件夹列表。

**请求**

```http
GET /api/browse?path={path}
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 否 | 目标路径，默认为根路径 "/" |

**响应**

```json
{
  "current_path": "/coursewares",
  "parent_path": "/",
  "items": [
    {
      "name": "document.pdf",
      "path": "/coursewares/document.pdf",
      "is_directory": false,
      "size": 1048576,
      "modified_time": "2026-01-20T15:30:00Z",
      "mime_type": "application/pdf"
    },
    {
      "name": "images",
      "path": "/coursewares/images",
      "is_directory": true,
      "size": null,
      "modified_time": "2026-01-22T09:15:00Z",
      "mime_type": null
    }
  ]
}
```

**响应字段说明**

| 字段 | 类型 | 说明 |
|------|------|------|
| current_path | string | 当前浏览的路径 |
| parent_path | string \| null | 父级路径，根目录时为 null |
| items | array | 文件和文件夹列表 |

**items 数组元素字段**

| 字段 | 类型 | 说明 |
|------|------|------|
| name | string | 文件/文件夹名称 |
| path | string | 完整路径 |
| is_directory | boolean | 是否为文件夹 |
| size | number \| null | 文件大小（字节），文件夹为 null |
| modified_time | string | 最后修改时间（ISO 8601 格式） |
| mime_type | string \| null | MIME 类型，文件夹为 null |

**示例**

```bash
# 浏览根目录
curl "http://localhost:8080/api/browse"

# 浏览指定路径
curl "http://localhost:8080/api/browse?path=/coursewares"

# 浏览嵌套路径
curl "http://localhost:8080/api/browse?path=/coursewares/images"
```

**错误响应**

路径不存在 (HTTP 404):
```json
{
  "error": "Path not found"
}
```

---

### 3. 下载文件

下载指定路径的文件。

**请求**

```http
GET /api/download?path={file_path}
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 是 | 文件的完整路径 |

**响应**

- **成功**: 返回文件流，浏览器会自动下载
- **Content-Type**: 根据文件类型自动设置
- **Content-Disposition**: `attachment; filename="文件名"`

**示例**

```bash
# 下载文件
curl -O "http://localhost:8080/api/download?path=/coursewares/document.pdf"

# 使用自定义文件名下载
curl -o "my-document.pdf" "http://localhost:8080/api/download?path=/coursewares/document.pdf"
```

**错误响应**

路径不是文件 (HTTP 400):
```json
{
  "error": "Path is not a file"
}
```

文件不存在 (HTTP 404):
```json
{
  "error": "File not found"
}
```

文件无法打开 (HTTP 500):
```json
{
  "error": "Failed to open file"
}
```


### 获取缩略图

获取图片文件的缩略图预览，仅支持图片类型。

**请求方式**

```http
GET /api/thumbnail?path={file_path}
```

**查询参数**

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| path | string | 是 | 图片文件的完整虚拟路径 |

**响应**

- **成功**：返回 JPG 格式图片流
- **Content-Type**：`image/jpeg`
- **Cache-Control**：`public, max-age=31536000`（强缓存）

**接口说明**

- 自动识别并处理 EXIF 旋转信息（支持全部1-8种情况）
- 生成的缩略图会被服务端缓存，无需重复生成
- 若文件不是图片或不支持，返回 400 错误

**示例**

```bash
curl "http://localhost:8080/api/thumbnail?path=/photos/vacation.jpg" > thumb.jpg
```

---

## 虚拟目录系统

File Browser NAS 使用虚拟目录系统，将多个物理路径映射到统一的虚拟路径下。

### 配置文件

虚拟目录通过 `backend/directories.json` 配置：

```json
{
  "path": "/",
  "children": [
    {
      "name": "文档",
      "type": "Real",
      "real_path": "C:\\Users\\User\\Documents"
    },
    {
      "name": "项目",
      "type": "Virtual",
      "children": [
        {
          "name": "工作项目",
          "type": "Real",
          "real_path": "D:\\Projects\\Work"
        },
        {
          "name": "个人项目",
          "type": "Real",
          "real_path": "D:\\Projects\\Personal"
        }
      ]
    }
  ]
}
```

### 目录类型

#### Real 类型

映射到实际的物理目录。

```json
{
  "name": "我的文档",
  "type": "Real",
  "real_path": "C:\\Users\\User\\Documents"
}
```

#### Virtual 类型

虚拟目录，仅用于组织结构，不对应实际物理路径。

```json
{
  "name": "项目文件",
  "type": "Virtual",
  "children": [
    // 子目录...
  ]
}
```

### 路径映射示例

**配置**:
```json
{
  "path": "/",
  "children": [
    {
      "name": "ebooks",
      "type": "Real",
      "real_path": "E:\\cources\\ebooks"
    }
  ]
}
```

**路径映射**:
- 虚拟路径: `/ebooks`
- 物理路径: `E:\cources\ebooks`
- 虚拟路径: `/ebooks/book.pdf`
- 物理路径: `E:\cources\ebooks\book.pdf`

---

## 使用示例

### JavaScript (Fetch API)

```javascript
// 浏览文件
async function browseFiles(path = '') {
  const response = await fetch(`http://localhost:8080/api/browse?path=${path}`);
  const data = await response.json();
  return data;
}

// 使用示例
browseFiles('/coursewares')
  .then(data => {
    console.log('当前路径:', data.current_path);
    console.log('文件列表:', data.items);
  });

// 下载文件
function downloadFile(path) {
  const url = `http://localhost:8080/api/download?path=${path}`;
  window.open(url, '_blank');
}

// 使用示例
downloadFile('/coursewares/document.pdf');
```

### Dart (Flutter)

```dart
import 'package:http/http.dart' as http;
import 'dart:convert';

// 浏览文件
Future<Map<String, dynamic>> browseFiles(String path) async {
  final response = await http.get(
    Uri.parse('http://localhost:8080/api/browse?path=$path'),
  );
  
  if (response.statusCode == 200) {
    return json.decode(response.body);
  } else {
    throw Exception('Failed to load files');
  }
}

// 使用示例
void main() async {
  final data = await browseFiles('/coursewares');
  print('当前路径: ${data['current_path']}');
  print('文件列表: ${data['items']}');
}

// 下载文件URL
String getDownloadUrl(String path) {
  return 'http://localhost:8080/api/download?path=$path';
}
```

### Python

```python
import requests

# 浏览文件
def browse_files(path=''):
    response = requests.get(f'http://localhost:8080/api/browse?path={path}')
    return response.json()

# 使用示例
data = browse_files('/coursewares')
print(f"当前路径: {data['current_path']}")
print(f"文件列表: {data['items']}")

# 下载文件
def download_file(path, save_path):
    response = requests.get(f'http://localhost:8080/api/download?path={path}')
    with open(save_path, 'wb') as f:
        f.write(response.content)

# 使用示例
download_file('/coursewares/document.pdf', 'local_document.pdf')
```

---

## MIME 类型

后端使用 `mime_guess` 库自动识别文件的 MIME 类型。常见类型：

| 文件扩展名 | MIME 类型 |
|-----------|----------|
| .pdf | application/pdf |
| .txt | text/plain |
| .jpg, .jpeg | image/jpeg |
| .png | image/png |
| .mp4 | video/mp4 |
| .mp3 | audio/mpeg |
| .zip | application/zip |
| .doc | application/msword |
| .docx | application/vnd.openxmlformats-officedocument.wordprocessingml.document |

---

## CORS 配置

后端默认允许所有来源的跨域请求：

```rust
Cors::default()
    .allow_any_origin()
    .allow_any_method()
    .allow_any_header()
```

**生产环境建议**: 限制允许的来源以提高安全性。

---

## 性能优化建议

1. **缓存**: 前端可缓存目录结构，减少重复请求
2. **分页**: 对于大量文件的目录，考虑实现分页功能
3. **预加载**: 提前加载常访问的目录
4. **压缩**: 启用 HTTP 压缩传输

---

## 安全注意事项

1. **路径验证**: 后端会验证路径是否在配置的虚拟目录范围内
2. **路径遍历攻击**: 自动防止 `../` 等路径遍历攻击
3. **文件权限**: 确保后端进程有权限访问配置的物理路径
4. **HTTPS**: 生产环境建议使用 HTTPS 加密传输

---

## 调试技巧

### 启用详细日志

```powershell
$env:RUST_LOG="debug"
cargo run
```

### 查看请求日志

后端会自动记录所有请求：

```
[2026-01-24T10:30:00Z INFO] Browse request: BrowseRequest { path: Some("/coursewares") }
[2026-01-24T10:30:05Z INFO] Download request: DownloadRequest { path: "/coursewares/doc.pdf" }
```

### 测试 API

使用 curl 测试：

```bash
# 测试健康检查
curl http://localhost:8080/health

# 测试浏览（输出格式化）
curl -s "http://localhost:8080/api/browse?path=/" | python -m json.tool

# 测试下载（查看响应头）
curl -I "http://localhost:8080/api/download?path=/test.txt"
```

---

## 更新日志

### v0.1.0 (2026-01-24)
- 初始版本
- 基本的文件浏览和下载功能
- 虚拟目录系统支持

---

## 相关文档

- [环境配置指南](SETUP.md)
- [部署指南](DEPLOYMENT.md)
- [前端架构文档](../frontend/docs/architecture.md)
