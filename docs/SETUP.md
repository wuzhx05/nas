# 开发环境配置指南

本指南将帮助您从零开始配置 File Browser NAS 的完整开发环境。

## 目录

- [系统要求](#系统要求)
- [后端环境配置](#后端环境配置)
- [前端环境配置](#前端环境配置)
- [平台特定配置](#平台特定配置)
- [验证安装](#验证安装)
- [故障排除](#故障排除)

## 系统要求

### 通用要求
- **操作系统**: Windows 10/11, macOS 10.14+, 或 Linux
- **网络**: 稳定的互联网连接（用于下载依赖）
- **磁盘空间**: 至少 10GB 可用空间
- **IPv6 环境 (建议)**: 为了实现公网高速直连，建议服务器（笔记本/NAS）和客户端（手机/平板）均具备全球单播 IPv6 地址（2000::/3）。

### 推荐配置
- CPU: 4 核心或更多
- 内存: 8GB RAM 或更多
- SSD: 建议使用固态硬盘以获得更快的构建速度

## 后端环境配置

### 安装 Rust

#### Windows

1. 下载并运行 [rustup-init.exe](https://rustup.rs/)

2. 按照安装向导提示操作，选择默认选项

3. 安装完成后，打开新的 PowerShell 窗口验证：
   ```powershell
   rustc --version
   cargo --version
   ```

4. 如需安装特定工具链：
   ```powershell
   rustup toolchain install stable
   rustup default stable
   ```

#### macOS / Linux

1. 在终端中运行：
   ```bash
   curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
   ```

2. 按照提示完成安装

3. 刷新环境变量：
   ```bash
   source $HOME/.cargo/env
   ```

4. 验证安装：
   ```bash
   rustc --version
   cargo --version
   ```

### 配置后端

1. 进入后端目录：
   ```powershell
   cd backend
   ```

2. **生成安全证书 (重要)**
   后端默认开启双向 TLS 认证，必须先生成证书才能运行。
   ```powershell
   cd certs
   ./gen_nas_identity.ps1 -Username "admin"
   cd ..
   ```

3. 编辑 `directories.json` 配置文件，添加您要管理的目录：
   ```json
   {
     "path": "/",
     "children": [
       {
         "name": "我的文档",
         "type": "Real",
         "real_path": "C:\\Users\\YourName\\Documents"
       },
       {
         "name": "项目文件",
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

   **配置说明**：
   - `Real` 类型：映射到实际的物理目录
   - `Virtual` 类型：虚拟目录，仅用于组织结构
   - `real_path`: Windows 路径使用双反斜杠 `\\`

3. 构建并运行后端：
   ```powershell
   cargo build
   cargo run
   ```

4. 验证后端运行：
   在浏览器访问 `http://localhost:8080`，应该能看到服务器响应。

## 前端环境配置

### 安装 Flutter

#### Windows

1. 下载 [Flutter SDK](https://docs.flutter.dev/get-started/install/windows)

2. 解压到合适的位置（如 `C:\src\flutter`）

3. 添加到系统环境变量 PATH：
   - 打开"系统属性" → "环境变量"
   - 在"系统变量"中找到 Path
   - 添加 `C:\src\flutter\bin`

4. 打开新的 PowerShell 窗口，验证安装：
   ```powershell
   flutter doctor
   ```

5. 根据 `flutter doctor` 的提示完成必要的配置

#### macOS

1. 使用 Homebrew 安装：
   ```bash
   brew install flutter
   ```

   或手动下载安装：
   ```bash
   cd ~/development
   unzip ~/Downloads/flutter_macos_*.zip
   export PATH="$PATH:`pwd`/flutter/bin"
   ```

2. 验证安装：
   ```bash
   flutter doctor
   ```

#### Linux

1. 下载并解压 Flutter SDK：
   ```bash
   cd ~/development
   tar xf ~/Downloads/flutter_linux_*.tar.xz
   export PATH="$PATH:`pwd`/flutter/bin"
   ```

2. 验证安装：
   ```bash
   flutter doctor
   ```

### 配置前端

1. 进入前端目录：
   ```powershell
   cd frontend
   ```

2. 获取依赖：
   ```powershell
   flutter pub get
   ```

3. 配置后端 API 地址（如需要）：
   编辑 `lib/config/app_config.dart`：
   ```dart
   static const String baseUrl = 'http://localhost:8080';
   ```

## 平台特定配置

### Web 开发

**前置要求**: Chrome 浏览器

无需额外配置，Flutter 已内置 Web 支持。

**运行**:
```powershell
flutter run -d chrome
```

### Windows 桌面开发

**前置要求**: Visual Studio 2022 或 Visual Studio Build Tools

1. 下载并安装 [Visual Studio 2022 Community](https://visualstudio.microsoft.com/downloads/)

2. 在安装时选择"使用 C++ 的桌面开发"工作负载

3. 启用 Flutter Windows 支持：
   ```powershell
   flutter config --enable-windows-desktop
   ```

4. 验证配置：
   ```powershell
   flutter doctor
   ```

**运行**:
```powershell
flutter run -d windows
```

### Android 开发

**前置要求**: 
- Android Studio 或 Android Command Line Tools
- JDK 11 或更高版本

#### 安装 Android Studio

1. 下载并安装 [Android Studio](https://developer.android.com/studio)

2. 打开 Android Studio，按照向导安装 Android SDK

3. 安装必要的 SDK 组件：
   - Tools → SDK Manager
   - 安装 Android SDK Platform-API 33 或更高
   - 安装 Android SDK Build-Tools
   - 安装 Android SDK Command-line Tools

4. 配置 Android 环境变量（Windows）：
   ```powershell
   setx ANDROID_HOME "C:\Users\YourName\AppData\Local\Android\Sdk"
   ```

5. Flutter 配置：
   ```powershell
   flutter doctor --android-licenses
   ```

#### 配置模拟器

1. 在 Android Studio 中：
   - Tools → Device Manager
   - Create Device
   - 选择设备类型（推荐 Pixel 5）
   - 下载系统镜像（推荐 Android 13）

2. 启动模拟器并验证：
   ```powershell
   flutter devices
   ```

**运行**:
```powershell
flutter run -d android
```

## 验证安装

### 检查所有依赖

运行 Flutter 诊断工具：
```powershell
flutter doctor -v
```

确保以下项目显示 ✓：
- Flutter SDK
- Dart SDK
- VS Code 或 Android Studio（可选）
- 连接的设备（至少一个）

### 测试完整流程

1. **启动后端**:
   ```powershell
   cd backend
   cargo run
   ```
   预期输出：`Server running at http://localhost:8080`

2. **启动前端**（新终端窗口）:
   ```powershell
   cd frontend
   flutter run -d chrome
   ```
   预期：Chrome 浏览器自动打开应用

3. **测试功能**:
   - 浏览虚拟目录结构
   - 点击文件夹导航
   - 尝试下载文件

## 故障排除

### 后端问题

#### 端口 8080 已被占用
**错误信息**: `Address already in use (os error 48)`

**解决方案**:
```powershell
# Windows - 查找占用端口的进程
netstat -ano | findstr :8080

# 终止进程（替换 <PID> 为实际进程 ID）
taskkill /PID <PID> /F
```

#### Rust 编译错误
**解决方案**:
```powershell
# 清理构建缓存
cargo clean

# 更新依赖
cargo update

# 重新构建
cargo build
```

#### directories.json 路径错误
**症状**: 后端启动但无法浏览文件

**解决方案**:
- 确保路径使用双反斜杠 `\\`（Windows）
- 检查路径是否存在且可访问
- 验证 JSON 格式正确（使用 JSON 验证工具）

### 前端问题

#### flutter doctor 显示问题

**Android licenses 未接受**:
```powershell
flutter doctor --android-licenses
```
按 `y` 接受所有许可证。

**Visual Studio 未找到**:
- 确保安装了"使用 C++ 的桌面开发"工作负载
- 重启计算机后重试

**Chrome 未找到**:
- 安装 Google Chrome
- 确保 Chrome 在系统 PATH 中

#### flutter pub get 失败

**网络问题**:
```powershell
# 使用镜像（中国大陆用户）
$env:PUB_HOSTED_URL="https://pub.flutter-io.cn"
$env:FLUTTER_STORAGE_BASE_URL="https://storage.flutter-io.cn"
flutter pub get
```

**依赖冲突**:
```powershell
# 清理缓存
flutter clean
rm pubspec.lock
flutter pub get
```

#### 构建失败

**Windows 构建失败**:
```powershell
# 清理构建缓存
flutter clean

# 确保 Visual Studio 正确安装
flutter doctor -v

# 重新构建
flutter build windows
```

**Android 构建失败**:
```powershell
# 清理 Gradle 缓存
cd android
.\gradlew clean

# 返回项目根目录重新构建
cd ..
flutter clean
flutter pub get
flutter build apk
```

#### 运行时错误

**后端连接失败**:
- 确保后端服务正在运行（`http://localhost:8080`）
- 检查防火墙设置
- 验证 `app_config.dart` 中的 API 地址

**文件列表为空**:
- 检查 `directories.json` 配置
- 确保配置的路径存在且可访问
- 查看后端日志输出

### 性能问题

#### 构建速度慢
- 使用 SSD 存储项目
- 关闭杀毒软件的实时扫描（仅限构建目录）
- 增加 Gradle 内存（Android）：
  编辑 `android/gradle.properties`:
  ```properties
  org.gradle.jvmargs=-Xmx4096m
  ```

#### 热重载缓慢
```powershell
# 启用详细日志查看问题
flutter run -v
```

## 开发工具推荐

### IDE 选择

**Visual Studio Code** (推荐)
- 安装 Dart 和 Flutter 扩展
- 轻量级，启动快速

**Android Studio**
- 完整的 Android 开发支持
- 内置设备管理器

### 有用的 VS Code 扩展

- Flutter
- Dart
- Rust Analyzer
- Error Lens
- Better Comments

### 有用的命令

```powershell
# Flutter 相关
flutter devices           # 列出可用设备
flutter clean            # 清理构建缓存
flutter pub outdated     # 检查过期依赖
flutter analyze          # 静态代码分析

# Rust 相关
cargo check              # 快速检查编译错误
cargo clippy             # 代码质量检查
cargo fmt                # 格式化代码
cargo tree               # 查看依赖树
```

## 下一步

环境配置完成后，您可以：

1. 阅读 [API 文档](API.md) 了解后端接口
2. 查看 [前端架构文档](../frontend/docs/architecture.md) 理解代码结构
3. 参考 [贡献指南](../CONTRIBUTING.md) 了解开发规范
4. 阅读 [部署指南](DEPLOYMENT.md) 准备生产环境

## 获取帮助

如果遇到本指南未涵盖的问题：

1. 查看项目 Issues
2. 阅读 Flutter 官方文档: https://docs.flutter.dev
3. 阅读 Rust 官方文档: https://doc.rust-lang.org
4. 提交新的 Issue 描述您的问题
