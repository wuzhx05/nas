# 部署指南

本指南介绍如何将 File Browser NAS 部署到生产环境。

## 目录

- [前置准备](#前置准备)
- [后端部署](#后端部署)
- [前端部署](#前端部署)
- [配置优化](#配置优化)
- [安全加固](#安全加固)
- [运维监控](#运维监控)

## 前置准备

### 服务器要求

**最低配置**:
- CPU: 2 核心
- 内存: 2GB RAM
- 存储: 根据文件大小，建议至少 50GB
- 操作系统: Windows Server 2019+, Linux (Ubuntu 20.04+, CentOS 8+)

**推荐配置**:
- CPU: 4 核心或更多
- 内存: 4GB+ RAM
- 存储: SSD，100GB+
- 网络: 千兆网卡

### 域名和 SSL 证书（可选）

- 注册域名（如 `nas.yourdomain.com`）
- 获取 SSL 证书（推荐使用 Let's Encrypt 免费证书）

## 后端部署

### Windows Server 部署

#### 1. 编译生产版本

```powershell
cd backend
cargo build --release
```

编译产物位于 `target/release/file-browser-backend.exe`

#### 2. 准备部署目录

```powershell
# 创建部署目录
mkdir C:\FileServer

# 复制可执行文件
copy target\release\file-browser-backend.exe C:\FileServer\

# 复制配置文件
copy directories.json C:\FileServer\

# 复制证书文件夹 (包含 server_cert.pem, server_key.pem, ca_cert.pem)
# 注意：确保不要将 server_ext.cnf 或 .ps1 脚本复制到生产环境，仅需 pem 文件
xcopy certs\*.pem C:\FileServer\certs\
```

#### 3. 配置虚拟目录

编辑 `C:\FileServer\directories.json`，配置要共享的目录：

```json
{
  "path": "/",
  "children": [
    {
      "name": "共享文档",
      "type": "Real",
      "real_path": "D:\\SharedFiles\\Documents"
    },
    {
      "name": "媒体文件",
      "type": "Real",
      "real_path": "E:\\Media"
    }
  ]
}
```

#### 4. 配置 Windows 服务（推荐）

使用 NSSM (Non-Sucking Service Manager) 将后端配置为 Windows 服务：

**安装 NSSM**:
```powershell
# 下载 NSSM: https://nssm.cc/download
# 解压到 C:\Tools\nssm

# 安装服务
C:\Tools\nssm\nssm.exe install FileServer C:\FileServer\file-browser-backend.exe

# 配置服务工作目录
C:\Tools\nssm\nssm.exe set FileServer AppDirectory C:\FileServer

# 配置服务描述
C:\Tools\nssm\nssm.exe set FileServer Description "File Browser NAS Backend Service"

# 启动服务
net start FileServer

# 设置服务开机自启
C:\Tools\nssm\nssm.exe set FileServer Start SERVICE_AUTO_START
```

#### 5. 配置防火墙

```powershell
# 允许端口 8080
New-NetFirewallRule -DisplayName "File Server" -Direction Inbound -LocalPort 8080 -Protocol TCP -Action Allow
```

#### 6. 验证部署

```powershell
# 测试服务
curl http://localhost:8080/health
```

### Linux 部署

#### 1. 编译生产版本

```bash
cd backend
cargo build --release
```

#### 2. 准备部署目录

```bash
# 创建部署目录
sudo mkdir -p /opt/fileserver
sudo mkdir -p /var/log/fileserver

# 复制文件
sudo cp target/release/file-browser-backend /opt/fileserver/
sudo cp directories.json /opt/fileserver/

# 设置权限
sudo chmod +x /opt/fileserver/file-browser-backend
```

#### 3. 创建 systemd 服务

创建 `/etc/systemd/system/fileserver.service`:

```ini
[Unit]
Description=File Browser NAS Backend
After=network.target

[Service]
Type=simple
User=www-data
Group=www-data
WorkingDirectory=/opt/fileserver
ExecStart=/opt/fileserver/file-browser-backend
Restart=always
RestartSec=10

# 日志配置
StandardOutput=append:/var/log/fileserver/output.log
StandardError=append:/var/log/fileserver/error.log

# 安全配置
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
```

#### 4. 启动服务

```bash
# 重载 systemd 配置
sudo systemctl daemon-reload

# 启动服务
sudo systemctl start fileserver

# 设置开机自启
sudo systemctl enable fileserver

# 查看状态
sudo systemctl status fileserver

# 查看日志
sudo journalctl -u fileserver -f
```

#### 5. 配置防火墙

```bash
# Ubuntu (ufw)
sudo ufw allow 8080/tcp

# CentOS (firewalld)
sudo firewall-cmd --permanent --add-port=8080/tcp
sudo firewall-cmd --reload
```

### 使用 Nginx 反向代理（推荐）

#### 1. 安装 Nginx

**Ubuntu**:
```bash
sudo apt update
sudo apt install nginx
```

**CentOS**:
```bash
sudo yum install nginx
```

**Windows**:
下载并安装 [Nginx for Windows](http://nginx.org/en/download.html)

#### 2. 配置 Nginx

创建配置文件 `/etc/nginx/sites-available/fileserver`:

```nginx
server {
    listen 80;
    server_name nas.yourdomain.com;

    # 重定向到 HTTPS
    return 301 https://$server_name$request_uri;
}

server {
    listen 443 ssl http2;
    server_name nas.yourdomain.com;

    # SSL 证书配置
    ssl_certificate /etc/letsencrypt/live/nas.yourdomain.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/nas.yourdomain.com/privkey.pem;

    # SSL 安全配置
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;

    # 上传文件大小限制
    client_max_body_size 2G;

    # 代理到后端
    location /api/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        # WebSocket 支持（如需要）
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
    }

    location /health {
        proxy_pass http://127.0.0.1:8080;
    }

    # 前端静态文件
    location / {
        root /var/www/fileserver;
        index index.html;
        try_files $uri $uri/ /index.html;
    }

    # 日志配置
    access_log /var/log/nginx/fileserver_access.log;
    error_log /var/log/nginx/fileserver_error.log;
}
```

#### 3. 启用配置

```bash
# 创建软链接
sudo ln -s /etc/nginx/sites-available/fileserver /etc/nginx/sites-enabled/

# 测试配置
sudo nginx -t

# 重载配置
sudo systemctl reload nginx
```

#### 4. 获取 SSL 证书（Let's Encrypt）

```bash
# 安装 certbot
sudo apt install certbot python3-certbot-nginx

# 获取证书
sudo certbot --nginx -d nas.yourdomain.com

# 自动续期（添加到 crontab）
sudo crontab -e
# 添加以下行：
0 3 * * * certbot renew --quiet
```

## 前端部署

### Web 版本部署

#### 1. 构建生产版本

```powershell
cd frontend
flutter build web --release
```

构建产物位于 `build/web/` 目录。

#### 2. 配置 API 地址

编辑 `lib/config/app_config.dart`，设置生产环境 API 地址：

```dart
static const String baseUrl = 'https://nas.yourdomain.com';
```

重新构建后再部署。

#### 3. 部署到 Web 服务器

**Nginx** (Linux):
```bash
# 复制文件
sudo cp -r build/web/* /var/www/fileserver/

# 设置权限
sudo chown -R www-data:www-data /var/www/fileserver
sudo chmod -R 755 /var/www/fileserver
```

**IIS** (Windows):
1. 将 `build/web/` 目录内容复制到 `C:\inetpub\wwwroot\fileserver\`
2. 在 IIS 管理器中创建新网站
3. 配置网站指向该目录

### Windows 桌面应用分发

#### 1. 构建 Windows 应用

```powershell
cd frontend
flutter build windows --release
```

构建产物位于 `build/windows/x64/runner/Release/`

#### 2. 打包分发

**手动打包**:
```powershell
# 创建分发目录
mkdir FileServerApp

# 复制所有文件
copy build\windows\x64\runner\Release\* FileServerApp\

# 压缩为 ZIP
Compress-Archive -Path FileServerApp -DestinationPath FileServerApp-v1.0.0.zip
```

**使用安装程序制作工具** (推荐):
- 使用 [Inno Setup](https://jrsoftware.org/isinfo.php) 创建安装程序
- 使用 [WiX Toolset](https://wixtoolset.org/) 创建 MSI 安装包

### Android 应用分发

#### 1. 配置签名

编辑 `android/key.properties`:
```properties
storePassword=your_keystore_password
keyPassword=your_key_password
keyAlias=your_key_alias
storeFile=your_keystore_path.jks
```

#### 2. 构建 APK

```powershell
cd frontend
flutter build apk --release
```

APK 文件位于 `build/app/outputs/flutter-apk/app-release.apk`

#### 3. 构建 AAB (Google Play)

```powershell
flutter build appbundle --release
```

AAB 文件位于 `build/app/outputs/bundle/release/app-release.aab`

#### 4. 分发方式

- **直接分发**: 提供 APK 文件供用户下载安装
- **Google Play**: 上传 AAB 文件到 Google Play Console
- **企业分发**: 使用 MDM 系统分发

## 配置优化

### 后端性能优化

#### 1. 调整工作线程数

修改 `main.rs`:
```rust
HttpServer::new(move || {
    // ...
})
.workers(4)  // 设置工作线程数
.bind("0.0.0.0:8080")?
.run()
.await
```

#### 2. 启用 HTTP/2

使用 Nginx 反向代理时已默认启用。

#### 3. 配置日志级别

生产环境使用较低的日志级别：
```bash
export RUST_LOG=info
```

### 前端性能优化

#### 1. Web 构建优化

```powershell
# 启用代码混淆
flutter build web --release --web-renderer html

# 启用树摇优化
flutter build web --release --tree-shake-icons
```

#### 2. 配置缓存策略

在 Nginx 配置中添加：
```nginx
location / {
    # 缓存静态资源
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg|woff|woff2)$ {
        expires 1y;
        add_header Cache-Control "public, immutable";
    }
}
```

## 安全加固

### 1. 限制访问来源

在 Nginx 配置中：
```nginx
# 只允许特定 IP 访问
allow 192.168.1.0/24;
deny all;
```

### 2. 启用访问日志

确保记录所有访问：
```nginx
access_log /var/log/nginx/fileserver_access.log combined;
```

### 3. 配置 CORS

修改后端 `main.rs`，限制允许的来源：
```rust
.wrap(
    Cors::default()
        .allowed_origin("https://nas.yourdomain.com")
        .allowed_methods(vec!["GET", "POST"])
        .allowed_headers(vec![header::CONTENT_TYPE])
        .max_age(3600)
)
```

### 4. 配置文件权限

```bash
# Linux
sudo chmod 600 /opt/fileserver/directories.json
sudo chown www-data:www-data /opt/fileserver/directories.json
```

```powershell
# Windows
icacls C:\FileServer\directories.json /grant "NT AUTHORITY\NETWORK SERVICE:(R)"
```

### 5. 定期更新

```bash
# 定期更新依赖
cd backend
cargo update

cd ../frontend
flutter pub upgrade
```

## 运维监控

### 后端监控

#### 1. 健康检查

配置定期检查：
```bash
# 添加到 crontab
*/5 * * * * curl -f http://localhost:8080/health || systemctl restart fileserver
```

#### 2. 日志监控

```bash
# 实时查看日志
sudo journalctl -u fileserver -f

# 查看错误日志
sudo journalctl -u fileserver -p err
```

### 性能监控

#### 1. 使用 systemd 监控资源使用

```bash
# 查看服务资源使用
systemctl status fileserver
```

#### 2. 使用 Prometheus + Grafana（高级）

可以集成 Prometheus 指标收集和 Grafana 可视化。

### 备份策略

#### 1. 备份配置文件

```bash
# 创建备份脚本
#!/bin/bash
BACKUP_DIR="/backup/fileserver"
DATE=$(date +%Y%m%d_%H%M%S)

mkdir -p $BACKUP_DIR
cp /opt/fileserver/directories.json $BACKUP_DIR/directories_$DATE.json

# 保留最近 7 天的备份
find $BACKUP_DIR -name "directories_*.json" -mtime +7 -delete
```

#### 2. 定期备份

```bash
# 添加到 crontab，每天凌晨 2 点备份
0 2 * * * /opt/scripts/backup_fileserver.sh
```

## 故障排查

### 服务无法启动

**检查日志**:
```bash
sudo journalctl -u fileserver -n 50
```

**常见原因**:
- 端口被占用
- 配置文件格式错误
- 权限不足

### 无法访问文件

**检查**:
1. 目录配置是否正确
2. 文件系统权限
3. SELinux 策略（Linux）

```bash
# 临时禁用 SELinux（测试用）
sudo setenforce 0
```

### 性能问题

**检查**:
1. 磁盘 I/O 性能
2. 网络带宽
3. 服务器资源使用情况

```bash
# 查看磁盘 I/O
iostat -x 1

# 查看网络流量
iftop
```

## 扩展部署

### 高可用部署

使用负载均衡器（如 HAProxy）分发请求到多个后端实例。

### Docker 部署

创建 `Dockerfile`:
```dockerfile
FROM rust:1.70 as builder
WORKDIR /app
COPY backend/ .
RUN cargo build --release

FROM debian:bullseye-slim
WORKDIR /app
COPY --from=builder /app/target/release/file-browser-backend .
COPY backend/directories.json .
EXPOSE 8080
CMD ["./file-browser-backend"]
```

构建和运行：
```bash
docker build -t fileserver:latest .
docker run -d -p 8080:8080 -v /path/to/files:/data fileserver:latest
```

## 相关文档

- [环境配置指南](SETUP.md)
- [API 接口文档](API.md)
- [贡献指南](../CONTRIBUTING.md)
