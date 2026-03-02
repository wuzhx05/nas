
# File Browser NAS

一个基于 Rust 后端和 Flutter 前端的跨平台文件浏览 NAS 系统。

## 项目简介

File Browser NAS 是一个轻量级的网络附加存储（NAS）文件浏览系统，通过虚拟目录结构统一管理多个物理路径的文件。后端采用 Rust 提供高性能 HTTP 服务，前端使用 Flutter 实现跨平台界面。

**支持平台**：Web、Windows 桌面、Android

## 文档索引 (Documentation)

详细的开发与使用文档请参阅 [docs/](docs/README.md)：

- [系统架构 (Architecture)](docs/ARCHITECTURE.md)
- [配置指南 (Configuration)](docs/CONFIGURATION.md)
- [部署指南 (Deployment)](docs/DEPLOYMENT.md)
- [API 参考 (API)](docs/API.md)
- [CLI 工具 (Tools)](docs/TOOLS.md)

## 主要特性

- 📁 **虚拟目录结构**：通过配置文件映射多个物理路径到统一的虚拟目录树
- 🔍 **文件浏览**：浏览、导航和下载文件
- 📱 **跨平台**：一套代码，多端运行（Web、Windows、Android）
- ⚡ **高性能**：Rust 后端提供快速响应
- 🚀 **多线程下载**：前端采用 Isolate 隔离下载任务，Windows 平台无卡顿
- 📥 **下载管理**：完善的下载队列，支持暂停排队任务、优先下载、后台通知
- 🖼️ **EXIF 支持**：自动识别图片 EXIF 旋转信息，生成正确方向的缩略图
- 🎴 **图片预览**：画廊模式浏览图片，支持手势滑动切换、键盘快捷键、滚轮缩放等
- 💾 **智能缓存**：服务端和客户端双层缓存机制，支持 mTLS 缓存清理
- ✅ **批量操作**：支持批量暂停、恢复、取消和删除下载任务
- ⚙️ **自定义配置**：支持自定义下载存储路径、服务器地址
- 🎨 **现代界面**：Material Design 3 设计语言
- 🌐 **智能网络发现**：
    - **IPv6 高速直连**：自动绕过中转服务器（如 FRP）的带宽限制，利用公网 IPv6 进行 100Mbps+ 的无损传输。
    - **智能路径优化**：自动探测局域网(LAN)、IPv6、及中转路径，根据优先级和延迟自动切换至最优连接。
    - **双栈绑定**：后端服务器自动支持 IPv4/IPv6 双协议连接。

## 技术栈

| 层级 | 技术 | 说明 |
|------|------|------|
| 后端 | Rust + Actix-Web | HTTP 服务器 |
| 前端 | Flutter + Dart | 跨平台 UI |
| 状态管理 | Provider | Flutter 状态管理 |
| 数据格式 | JSON | API 数据交换 |

## 快速开始

### 前置要求

- **Rust** 1.70+ 和 Cargo
- **Flutter** 3.10+ 和 Dart 3.0+

### 1. 启动后端

#### 1.1 生成证书（必须）
```powershell
cd backend/certs
./gen_nas_identity.ps1 -Username "admin"
cd ..
```

#### 1.2 运行服务
```powershell
cargo run
```

后端服务将在 `https://localhost:8443` (mTLS) 启动。

### 2. 配置虚拟目录

编辑 `backend/directories.json` 配置虚拟目录结构：

```json
{
  "path": "/",
  "children": [
    {
      "name": "我的文档",
      "type": "Real",
      "real_path": "C:\\Users\\YourName\\Documents"
    }
  ]
}
```

### 3. 启动前端

```powershell
cd frontend
flutter pub get
flutter run -d chrome    # Web 浏览器
# 或
flutter run -d windows   # Windows 应用
# 或
flutter run -d android   # Android 设备/模拟器
```

## 项目结构

```
nas/
├── backend/              # Rust 后端
│   ├── src/
│   │   ├── main.rs      # 主程序和 API 路由
│   │   └── directory.rs # 虚拟目录系统
│   ├── directories.json # 虚拟目录配置
│   └── Cargo.toml       # Rust 依赖配置
│
└── frontend/            # Flutter 前端
    ├── lib/
    │   ├── main.dart    # 应用入口
    │   ├── config/      # 应用配置
    │   ├── core/        # 核心功能（网络、依赖注入等）
    │   └── features/    # 功能模块（文件浏览等）
    ├── android/         # Android 平台配置
    ├── windows/         # Windows 平台配置
    ├── web/             # Web 平台配置
    └── pubspec.yaml     # Flutter 依赖配置
```

## 文档

- [环境配置详细指南](docs/SETUP.md) - 开发环境搭建步骤
- [证书管理指南](docs/CERTIFICATES.md) - CA 与 客户端证书生成
- [配置文件指南](docs/CONFIGURATION.md) - directories.json 详解
- [API 接口文档](docs/API.md) - 后端 API 详细说明
- [部署指南](docs/DEPLOYMENT.md) - 生产环境部署指南
- [前端架构设计](frontend/docs/architecture.md) - Flutter 应用架构说明
- [贡献指南](CONTRIBUTING.md) - 代码规范和开发流程

## 常见问题

**Q: 后端启动失败？**  
A: 检查端口 8080 是否被占用，或查看 `directories.json` 配置是否正确。

**Q: 前端构建失败？**  
A: 运行 `flutter doctor` 检查环境，确保所有依赖正确安装。

**Q: 如何添加新的文件目录？**  
A: 编辑 `backend/directories.json`，添加新的目录配置后重启后端服务。

更多问题请查看 [环境配置指南](docs/SETUP.md#故障排除)。

## 许可证

本项目采用 MIT 许可证。详见 LICENSE 文件。
