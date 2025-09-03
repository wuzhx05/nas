# File Browser NAS

一个基于 Rust 后端和 Flutter 前端的文件浏览器 NAS 系统，支持 Web、Windows 桌面和 Android 移动端。

## 项目结构

```
nas/
├── backend/          # Rust 后端服务
│   ├── src/
│   │   ├── main.rs
│   │   ├── database.rs
│   │   └── file_handler.rs
│   └── Cargo.toml
├── frontend/         # Flutter 前端应用
│   ├── lib/
│   │   ├── main.dart
│   │   ├── models/
│   │   ├── screens/
│   │   ├── services/
│   │   └── widgets/
│   ├── android/      # Android 配置
│   ├── windows/      # Windows 配置
│   └── pubspec.yaml
└── file-browser-demo/ # 演示版本（可选）
```

## 功能特性

- 🗂️ 文件和文件夹浏览
- 📱 跨平台支持（Web、Windows、Android）
- 🔄 实时文件系统同步
- 🗄️ SQLite 数据库支持
- 🌐 RESTful API 接口
- 🎨 Material Design 界面

## 技术栈

### 后端
- **Rust** - 系统编程语言
- **Actix-Web** - HTTP 服务器框架
- **SQLite** - 轻量级数据库
- **Serde** - 序列化/反序列化

### 前端
- **Flutter** - 跨平台 UI 框架
- **Dart** - 编程语言
- **Provider** - 状态管理
- **HTTP** - 网络请求

## 开发环境要求

### 后端开发
- Rust 1.70.0 或更高版本
- Cargo 包管理器

### 前端开发
- Flutter 3.10.0 或更高版本
- Dart 3.0.0 或更高版本

### 特定平台要求

#### Windows 开发
- Visual Studio 2022 或 Visual Studio Build Tools
- Windows 10/11 SDK

#### Android 开发
- Android Studio 或 Android SDK
- Java 11 或更高版本
- Android SDK 28 或更高版本

## 快速开始

### 1. 克隆项目

```bash
git clone <repository-url>
cd nas
```

### 2. 后端设置

```powershell
# 进入后端目录
cd backend

# 安装依赖并运行
cargo run
```

后端服务将在 `http://localhost:8080` 启动。

### 3. 前端设置

```powershell
# 进入前端目录
cd frontend

# 获取依赖
flutter pub get

# 生成代码（如果需要）
flutter packages pub run build_runner build
```

## 构建和运行

### 后端构建

#### 开发模式
```powershell
cd backend
cargo run
```

#### 生产构建
```powershell
cd backend
cargo build --release
```

#### 运行测试
```powershell
cd backend
cargo test
```

### 前端构建

#### Web 端

**开发模式**
```powershell
cd frontend
flutter run -d chrome
```

**生产构建**
```powershell
cd frontend
flutter build web
```

构建产物位于 `frontend/build/web/` 目录。

#### Windows 桌面端

**开发模式**
```powershell
cd frontend
flutter run -d windows
```

**生产构建**
```powershell
cd frontend
flutter build windows
```

构建产物位于 `frontend/build/windows/x64/runner/Release/` 目录。

#### Android 端

**开发模式**
```powershell
cd frontend
flutter run -d android
```

或根据可用设备：

```
flutter run -d emulator-5554
```

**生产构建（APK）**

```powershell
cd frontend
flutter build apk
```

**生产构建（AAB）**
```powershell
cd frontend
flutter build appbundle
```

APK 文件位于 `frontend/build/app/outputs/flutter-apk/` 目录。
AAB 文件位于 `frontend/build/app/outputs/bundle/release/` 目录。

## API 接口

### 基础 URL
```
http://localhost:8080
```

### 主要端点

#### 获取文件列表
```http
POST /api/browse
Content-Type: application/json

{
  "path": "/path/to/directory"
}
```

#### 响应格式
```json
{
  "current_path": "/path/to/directory",
  "parent_path": "/path/to",
  "files": [
    {
      "name": "example.txt",
      "path": "/path/to/directory/example.txt",
      "is_directory": false,
      "size": 1024,
      "modified_time": "2024-01-01T12:00:00Z",
      "mime_type": "text/plain"
    }
  ]
}
```

## 开发指南

### 添加新功能

1. **后端** - 在 `backend/src/` 中添加新的模块
2. **前端** - 在 `frontend/lib/` 中添加相应的页面和服务
3. **测试** - 编写单元测试和集成测试

### 提交规范

### 提交规范

使用 [Conventional Commits](https://www.conventionalcommits.org/) 规范：

```
<type>[optional scope]: <description>

[optional body]

[optional footer(s)]
```

#### 类型说明

- `feat`: 新功能
- `fix`: Bug 修复
- `docs`: 文档更新
- `style`: 代码格式化（不影响功能）
- `refactor`: 重构代码
- `test`: 添加或修改测试
- `chore`: 其他修改（构建工具、依赖等）

#### 示例

```
feat(backend): add file upload endpoint
fix(frontend): resolve navigation issue on mobile
docs: update installation guide
```

## 部署

### 后端部署

1. 构建 release 版本
```powershell
cargo build --release
```

2. 复制可执行文件和数据库文件到服务器

3. 配置环境变量（如果需要）

### 前端部署

#### Web 部署
1. 构建生产版本
```powershell
flutter build web
```

2. 将 `build/web/` 目录部署到 Web 服务器

#### Windows 应用分发
1. 构建 Windows 版本
```powershell
flutter build windows
```

2. 打包 `build/windows/x64/runner/Release/` 目录中的文件

#### Android 应用分发
1. 构建 APK 或 AAB
```powershell
flutter build apk --release
# 或
flutter build appbundle --release
```

2. 通过应用商店或直接分发 APK

## 故障排除

### 常见问题

#### 后端启动失败
- 检查端口 8080 是否被占用
- 确认 Rust 和 Cargo 版本
- 查看数据库文件权限

#### 前端构建失败
- 运行 `flutter doctor` 检查环境
- 清理缓存：`flutter clean`
- 重新获取依赖：`flutter pub get`

#### Android 构建问题
- 检查 Android SDK 配置
- 确认 Java 版本兼容性
- 查看 Android Studio 设置

### 调试模式

启用调试日志：
```powershell
# 后端
RUST_LOG=debug cargo run

# 前端
flutter run --debug
```
