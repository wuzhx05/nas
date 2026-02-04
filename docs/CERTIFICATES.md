# 证书管理指南

File Browser NAS 默认启用 **mTLS (双向 TLS 认证)**，这意味着：
1. **服务器身份验证**：客户端验证服务器证书，确保不连接到恶意服务器。
2. **客户端身份验证**：服务器验证客户端证书，确保只有授权用户（持有证书）才能访问 API。

## 1. 快速生成证书

项目提供了一个 PowerShell 脚本来一键生成自签名的 CA、服务器证书和客户端证书。

### 前置要求
- Windows (PowerShell)
- OpenSSL (必须安装并添加到 PATH 环境变量)

### 生成步骤

1. 进入 `backend/certs` 目录：
   ```powershell
   cd backend/certs
   ```

2. 运行生成脚本：
   ```powershell
   ./gen_nas_identity.ps1 -Username "你的用户名" -Password "证书保护密码"
   ```
   *默认用户名: `admin`, 默认密码: `123456`*

   **示例**:
   ```powershell
   ./gen_nas_identity.ps1 -Username "alice" -Password "secure_pass"
   ```

### 生成产物说明

脚本运行后会生成以下关键文件：

| 文件名 | 用途 | 部署位置 | 敏感性 |
|--------|------|----------|--------|
| `ca_cert.pem` | 自签名根证书 | 后端 `certs/`, 客户端受信任根 | 公开 |
| `ca_key.pem` | CA 私钥 | **不要部署** (妥善保管) | **极高** |
| `server_cert.pem` | 服务器证书链 | 后端 `certs/` | 公开 |
| `server_key.pem` | 服务器私钥 | 后端 `certs/` | **高** |
| `client_cert.pem` | 客户端证书 | 客户端应用 | 仅限用户 |
| `client_key.pem` | 客户端私钥 | 客户端应用 | **高** |
| `client.p12` | PKCS#12 格式证书 | 浏览器/OS 导入使用 | **高** |

## 2. 客户端配置

### 浏览器访问 (调试用)

由于是 mTLS，普通浏览器直接访问 `https://localhost:8443/api/browse` 会提示连接被重置或证书错误，**必须导入客户端证书**。

1. **导入 CA 根证书**:
   - 将 `ca_cert.pem` 重命名为 `ca_cert.crt`。
   - 双击安装 -> "存储到受信任的根证书颁发机构"。

2. **导入客户端身份**:
   - 如果你有 `client.p12` (脚本暂未自动打包 p12，可用 openssl转换):
     ```bash
     openssl pkcs12 -export -out client.p12 -inkey client_key.pem -in client_cert.pem -certfile ca_cert.pem
     ```
   - 双击 `client.p12`，输入密码导入到 "个人" 证书存储。

3. **访问**:
   - 重启浏览器。
   - 访问 `https://localhost:8443/...`。
   - 浏览器会弹出窗口，询问使用哪个证书进行身份验证，选择通过脚本生成的证书。

### Flutter 客户端

客户端应用需要加载 `ca_cert.pem` 和 `client.p12` (或 key/cert 对) 才能发起请求。

*(具体前端配置详见前端文档)*

## 3. 重要安全提示

- **`<INHERIT>` 关键字**: 用户名不能为 `<INHERIT>`，这是配置系统中的保留关键字。
- **证书有效期**: 默认生成证书有效期为 10 年 (3650天)。
- **IP 绑定**: 默认服务器证书绑定到 `localhost` 和 `127.0.0.1`。如需局域网访问，请修改脚本中的 `server_ext.cnf` 添加局域网 IP。

```ini
[ alt_names ]
DNS.1 = localhost
IP.1 = 127.0.0.1
IP.2 = 192.168.1.100  <-- 添加你的局域网IP
```
