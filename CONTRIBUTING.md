# 贡献指南

感谢您对 File Browser NAS 项目的关注！本指南将帮助您了解如何为项目做出贡献。

## 行为准则

- 尊重所有贡献者
- 保持专业和友好的交流
- 接受建设性的反馈
- 关注对项目最有利的方向

## 如何贡献

### 报告问题

发现 Bug 或有功能建议？请创建 Issue：

1. 搜索现有 Issues，避免重复
2. 使用清晰的标题描述问题
3. 提供详细的复现步骤（对于 Bug）
4. 说明期望的行为和实际行为
5. 提供环境信息（操作系统、版本等）

### 提交代码

1. **Fork 项目**
   ```bash
   git clone https://github.com/yourusername/nas.git
   cd nas
   ```

2. **创建分支**
   ```bash
   git checkout -b feature/your-feature-name
   # 或
   git checkout -b fix/your-bug-fix
   ```

3. **进行开发**
   - 遵循代码规范（见下文）
   - 添加必要的测试
   - 更新相关文档

4. **提交更改**
   ```bash
   git add .
   git commit -m "feat: add new feature"
   ```

5. **推送到 Fork**
   ```bash
   git push origin feature/your-feature-name
   ```

6. **创建 Pull Request**
   - 提供清晰的 PR 描述
   - 关联相关的 Issue
   - 等待代码审查

## 代码规范

### 提交信息规范

使用 [Conventional Commits](https://www.conventionalcommits.org/) 格式：

```
<type>(<scope>): <description>

[optional body]

[optional footer]
```

**类型（type）**:
- `feat`: 新功能
- `fix`: Bug 修复
- `docs`: 文档更新
- `style`: 代码格式化（不影响功能）
- `refactor`: 代码重构
- `test`: 添加或修改测试
- `chore`: 构建工具、依赖更新等

**示例**:
```
feat(backend): add file upload endpoint
fix(frontend): resolve navigation issue on mobile
docs: update API documentation
style(frontend): format code with dartfmt
refactor(backend): simplify directory traversal logic
test(frontend): add unit tests for file browser provider
chore: update dependencies to latest versions
```

### Rust 代码规范

**格式化**:
```bash
cd backend
cargo fmt
```

**代码检查**:
```bash
cargo clippy -- -D warnings
```

**规范要点**:
- 使用 4 空格缩进
- 每行不超过 100 字符
- 添加必要的文档注释
- 处理所有 `Result` 和 `Option`
- 避免使用 `unwrap()`，优先使用 `?` 操作符

**示例**:
```rust
/// 浏览指定路径的文件
/// 
/// # Arguments
/// * `path` - 要浏览的虚拟路径
/// 
/// # Returns
/// 返回文件列表或错误
async fn browse_files(path: &str) -> Result<Vec<FileItem>, AppError> {
    // 实现...
}
```

### Dart/Flutter 代码规范

**格式化**:
```bash
cd frontend
flutter format .
```

**代码分析**:
```bash
flutter analyze
```

**规范要点**:
- 使用 2 空格缩进
- 每行不超过 80 字符（可适当放宽）
- 添加文档注释
- 使用 `const` 构造函数（当可能时）
- 遵循 Dart 命名约定

**命名约定**:
```dart
// 类名：大驼峰
class FileBrowserProvider {}

// 变量和方法：小驼峰
void loadFiles() {}
String currentPath = '';

// 常量：小驼峰
const defaultTimeout = Duration(seconds: 30);

// 私有成员：下划线前缀
String _privateVariable = '';
void _privateMethod() {}
```

**文档注释示例**:
```dart
/// 文件浏览 Provider
/// 
/// 管理文件浏览的状态和业务逻辑
class FileBrowserProvider extends ChangeNotifier {
  /// 加载指定路径的文件
  /// 
  /// [path] 要加载的虚拟路径
  /// 返回 Future，完成时更新状态
  Future<void> loadFiles(String path) async {
    // 实现...
  }
}
```

## 开发流程

### 设置开发环境

参考 [环境配置指南](docs/SETUP.md) 完成环境搭建。

### 运行测试

**后端测试**:
```bash
cd backend
cargo test
```

**前端测试**:
```bash
cd frontend
flutter test
```

### 本地运行

**启动后端**:
```bash
cd backend
cargo run
```

**启动前端**:
```bash
cd frontend
flutter run -d chrome  # Web
# 或
flutter run -d windows # Windows
```

## 项目结构

在添加新功能前，请熟悉项目结构：

- 后端：查看 [backend/src/](backend/src/)
- 前端：查看 [前端架构文档](frontend/docs/architecture.md)
- API：查看 [API 文档](docs/API.md)

## Pull Request 指南

### PR 检查清单

提交 PR 前，请确保：

- [ ] 代码已格式化（`cargo fmt` / `flutter format`）
- [ ] 通过代码检查（`cargo clippy` / `flutter analyze`）
- [ ] 所有测试通过
- [ ] 添加了必要的测试（对于新功能）
- [ ] 更新了相关文档
- [ ] 提交信息遵循规范
- [ ] PR 描述清晰

### PR 描述模板

```markdown
## 变更类型
- [ ] Bug 修复
- [ ] 新功能
- [ ] 破坏性变更
- [ ] 文档更新

## 变更描述
简要描述此 PR 的内容和目的

## 相关 Issue
关闭 #123

## 测试
描述如何测试这些变更

## 截图（如适用）
添加截图帮助说明变更

## 检查清单
- [ ] 代码已格式化
- [ ] 测试已通过
- [ ] 文档已更新
```

## 代码审查

所有 PR 都需要经过代码审查：

- 审查者会检查代码质量、测试覆盖率和文档
- 请及时回应审查意见
- 进行必要的修改后，重新请求审查

## 文档贡献

文档改进同样重要：

- 修正拼写和语法错误
- 改进说明的清晰度
- 添加示例和教程
- 翻译文档（如需要）

## 问题和讨论

有疑问？可以通过以下方式：

1. 创建 Issue 进行讨论
2. 在现有 Issue 或 PR 中评论
3. 查看现有文档寻找答案

## 版本发布

项目维护者负责版本发布：

1. 遵循 [语义化版本](https://semver.org/)
2. 更新 CHANGELOG
3. 创建 Git tag
4. 发布 Release

版本号格式：`MAJOR.MINOR.PATCH`
- **MAJOR**: 破坏性变更
- **MINOR**: 新功能（向后兼容）
- **PATCH**: Bug 修复（向后兼容）

## 许可证

贡献的代码将采用与项目相同的许可证（MIT License）。

## 致谢

感谢所有为项目做出贡献的开发者！

---

**有问题？** 查看 [FAQ](docs/SETUP.md#故障排除) 或创建 Issue。
