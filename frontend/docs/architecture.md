# 前端架构设计文档

## 项目概述

基于 Flutter 的跨平台文件浏览应用，采用清洁架构（Clean Architecture）设计，支持 Web、Windows 和 Android 平台。

**技术栈**:
- Flutter 3.x + Dart 3.x
- Provider (状态管理和依赖注入)
- HTTP (网络请求)
- json_annotation + json_serializable (JSON 序列化)

## 架构设计

### 整体架构

采用清洁架构（Clean Architecture），遵循依赖倒置原则：

```
┌──────────────────────────────────────────────┐
│        Presentation Layer                    │
│    (Screens, Widgets, Providers)             │
├──────────────────────────────────────────────┤
│        Domain Layer                          │
│    (Entities, Use Cases, Repositories)       │
├──────────────────────────────────────────────┤
│        Data Layer                            │
│    (Models, Data Sources, Repositories Impl) │
├──────────────────────────────────────────────┤
│        Core Layer                            │
│    (Constants, Utils, Network, Error)        │
└──────────────────────────────────────────────┘
```

### 层级职责

**Presentation Layer（表示层）**
- 处理 UI 渲染和用户交互
- 使用 Provider 管理状态
- 调用 Use Cases 执行业务逻辑

**Domain Layer（领域层）**
- 定义业务实体（Entities）
- 封装业务逻辑（Use Cases）
- 定义数据访问接口（Repository 抽象）

**Data Layer（数据层）**
- 实现 Repository 接口
- 处理数据源访问（API、本地存储）
- 数据模型转换（DTO ↔ Entity）

**Core Layer（核心层）**
- 提供通用功能和基础设施
- 网络客户端、错误处理、工具类

## 目录结构

```
lib/
├── main.dart                    # 应用入口
├── config/                      # 配置
│   └── app_config.dart          # API 地址等配置
├── core/                        # 核心层
│   ├── constants/               # 常量定义
│   ├── error/                   # 错误处理
│   ├── network/                 # 网络客户端
│   ├── utils/                   # 工具类
│   └── di/                      # 依赖注入
└── features/                    # 功能模块（按功能分组）
    └── file_browser/            # 文件浏览功能
        ├── data/                # 数据层
        │   ├── models/          # 数据模型 (JSON 映射)
        │   ├── datasources/     # 数据源 (API 调用)
        │   └── repositories/    # Repository 实现
        ├── domain/              # 领域层
        │   ├── entities/        # 业务实体
        │   ├── repositories/    # Repository 接口
        │   └── usecases/        # 业务用例
        └── presentation/        # 表示层
            ├── providers/       # 状态管理
            ├── screens/         # 页面
            └── widgets/         # UI 组件
```

### 核心组件

#### 智能连接管理器 (ConnectionManager)

`ConnectionManager` 是系统的核心服务之一，负责处理网络环境的多变性：
- **职责**: 自动发现、测试和选择最佳的服务器物理连接路径。
- **工作流**:
  1. 从当前活动的 API 获取服务器的 `NetworkInfo`。
  2. 构建候选 URL 列表（中转 URL、局域网 IPv4、全球 IPv6）。
  3. 通过并发 HTTP HEAD 请求测量每个候选地址的可用性和往返延迟。
  4. 按照预定义的优先级分数（Score）和延迟选择胜出者。
  5. 更新全局 `AppConfig` 的动态 BaseUrl，使后续所有网络请求无感知地使用高速直连路径。
- **触发时机**: 初始化启动连接后、手动刷新、定期（每5分钟）刷新。

#### 状态管理（Provider）

使用 Provider 实现状态管理和依赖注入：

```dart
// Provider 管理状态
class FileBrowserProvider extends ChangeNotifier {
  final BrowseFilesUseCase browseFilesUseCase;
  
  FileBrowserProvider(this.browseFilesUseCase);
  
  Future<void> loadFiles(String path) async {
    // 调用 Use Case
    final result = await browseFilesUseCase.call(path);
    // 更新状态
    notifyListeners();
  }
}

// 依赖注入配置
class DependencyInjection {
  static List<Provider> get providers => [
    ChangeNotifierProvider(
      create: (_) => FileBrowserProvider(
        BrowseFilesUseCase(FileBrowserRepositoryImpl()),
      ),
    ),
  ];
}
```

### 网络通信

统一的 HTTP 客户端封装：

```dart
class NetworkClient {
  final http.Client client;
  final String baseUrl;
  
  Future<T> get<T>(String endpoint) async {
    final response = await client.get(Uri.parse('$baseUrl$endpoint'));
    // 统一错误处理和响应解析
    return _handleResponse(response);
  }
}
```

### 多线程下载架构 (Isolates)

为了避免在大文件下载和频繁 I/O 操作时阻塞 UI 线程（尤其是在 Windows 平台），下载功能采用了 Flutter Isolate 隔离技术。

**架构特点**:
- **主 Isolates (UI)**: 负责展示进度、管理任务状态、响应用户操作（暂停/取消）。
- **Worker Isolates**: 每个下载任务在独立的 Isolate 中运行，负责实际的网络请求和文件写入。
- **通信机制**: 使用 `SendPort` 和 `ReceivePort` 进行双向通信。
  - 主 -> Worker: 发送取消指令、证书数据。
  - Worker -> 主: 发送进度更新、完成/错误状态。

**流程图**:
```
[UI Isolate]  <-- (Ports/Messages) --> [Worker Isolate 1 (Task A)]
     |                                          |
[DownloadProvider]                              |--> [Dio (Network)]
     |                                          |
[NotificationService]                           |--> [File System (Write)]
```

### 错误处理

自定义异常体系：

```dart
abstract class AppException implements Exception {
  final String message;
  AppException(this.message);
}

class NetworkException extends AppException {
  NetworkException(String message) : super(message);
}
```

## 数据流

典型的数据流程（以浏览文件为例）：

```
用户点击文件夹
    ↓
FileBrowserScreen (UI)
    ↓
FileBrowserProvider.navigateToDirectory()
    ↓
BrowseFilesUseCase.call()
    ↓
FileBrowserRepository.browseFiles()
    ↓
FileBrowserRemoteDataSource (HTTP 请求)
    ↓
API 响应
    ↓
BrowseResponseModel.fromJson() (数据模型)
    ↓
转换为 Entity (业务实体)
    ↓
返回到 Provider
    ↓
notifyListeners() 更新 UI
    ↓
Consumer<FileBrowserProvider> 重建组件
```

**关键点**:
1. UI 只依赖 Provider，不直接调用数据层
2. Use Case 封装业务逻辑
3. Repository 抽象数据来源
4. 数据模型和业务实体分离

## 设计原则

### SOLID 原则

- **单一职责**: 每个类只负责一件事
- **开闭原则**: 对扩展开放，对修改关闭
- **依赖倒置**: 依赖抽象而非具体实现

### 清洁架构

- **依赖规则**: 依赖只能由外层指向内层
- **业务逻辑独立**: 核心逻辑不依赖 UI 框架
- **可测试性**: 各层可独立测试

## 扩展指南

### 添加新功能

1. 在 `features/` 下创建新模块
2. 按照相同的分层结构组织代码
3. 在 `DependencyInjection` 中注册新的 Provider

### 添加新数据源

1. 在 Data Layer 实现新的 DataSource
2. 更新 Repository 实现使用新数据源
3. Domain Layer 和 Presentation Layer 无需修改

### 支持新平台

Flutter 已内置跨平台支持，只需：
1. 确保依赖包支持目标平台
2. 处理平台特定的 UI 差异（如有）
3. 配置平台特定的构建选项

## 功能模块

### 图片预览（PhotoViewerScreen）

**位置**: `features/file_browser/presentation/screens/photo_viewer_screen.dart`

**功能**:
- 画廊模式浏览同目录下的所有图片
- 支持左右滑动切换图片（移动端和桌面端）
- 鼠标滚轮缩放（桌面端）
- 下拉手势关闭预览（移动端）
- 键盘快捷键支持

**键盘快捷键**:
- `← / →` 或 `A / D`: 切换上一张/下一张
- `↑ / ↓`: 放大/缩小
- `0`: 重置缩放
- `ESC`: 退出预览

**依赖包**:
- `photo_view`: 图片缩放和手势支持
- `cached_network_image`: 图片缓存和加载

## 图片预览交互体验细节

- 下拉关闭手势仅在图片未缩放（原始比例）时生效。
- 放大图片后，所有拖动操作都用于平移图片，不会触发下拉关闭。
- 缩放状态通过监听 PhotoViewController.outputStateStream 实时跟踪。
- 双击还原、捏合缩放等操作后，若图片恢复到原始比例，下拉关闭手势立即恢复。
- 拖动图片旁边的黑色空白区域也会触发下拉关闭（未缩放时）。

## 相关文档

- [项目 README](../../README.md) - 项目概览和快速开始
- [环境配置指南](../../docs/SETUP.md) - 开发环境搭建
- [API 文档](../../docs/API.md) - 后端接口说明
- [部署指南](../../docs/DEPLOYMENT.md) - 生产环境部署

---

**版本**: 1.0.0  
**最后更新**: 2026-02-08