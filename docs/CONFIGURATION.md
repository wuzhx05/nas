# 配置文件指南

`backend/directories.json` 是 NAS 系统的核心配置文件，它定义了虚拟文件系统的结构以及访问权限控制。

## 1. 基本结构

配置文件是一个 JSON 对象，表示根目录。

```json
{
  "path": "/",
  "readers": ["alice", "bob"],
  "writers": ["admin"],
  "children": [
    { ...子目录项... },
    { ...子目录项... }
  ]
}
```

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `path` | string | 是 | 固定为 `"/"`，表示虚拟根路径 |
| `readers` | string[] | 是 | 根目录可读用户列表 |
| `writers` | string[] | 是 | 根目录可写用户列表 |
| `children` | array | 是 | 子目录项列表 |

> **注意**: 根目录本身始终对所有认证用户可读，但 `readers` / `writers` 字段作为子目录继承权限的来源。

## 2. 目录类型

系统支持两种类型的目录节点：**Real (物理目录)** 和 **Virtual (虚拟目录)**。

### 2.1 Virtual (虚拟目录)

虚拟目录不对应磁盘上的真实文件夹，仅作为组织结构的容器。**虚拟目录始终不可写入**（不支持上传）。

- **必须包含**: `name`, `type`, `children`
- **可选包含**: `readers`
- **不能包含**: `real_path`, `writers`（虚拟目录无 writers 字段）

```json
{
  "name": "课程资料",
  "type": "Virtual",
  "readers": ["student", "admin"],
  "children": [ ... ]
}
```

### 2.2 Real (物理目录)

映射到服务器磁盘上的实际路径，支持文件浏览、下载和上传。

- **必须包含**: `name`, `type`, `real_path`
- **可选包含**: `readers`, `writers`
- **不能包含**: `children`

```json
{
  "name": "计算机网络",
  "type": "Real",
  "real_path": "E:\\Courseware\\Network",
  "readers": ["student", "bob"],
  "writers": ["admin"]
}
```

Real 目录下的物理子文件夹会自动继承父目录的读写权限。

## 3. 权限控制系统

### 3.1 用户标识
权限基于 mTLS 证书中的 Common Name (CN)。配置文件中的用户名必须与生成的客户端证书 CN 完全一致。

### 3.2 权限字段
- `readers`: 允许浏览和下载的用户列表。
- `writers`: 允许上传文件的用户列表。**writers 自动拥有读权限**，无需重复列在 readers 中。

> **重要**: Virtual 目录没有 `writers` 字段。只有 Real 目录支持写入操作。

### 3.3 权限继承 (`<INHERIT>`)

为了简化配置，子目录可以继承父目录的权限。系统使用特殊标记 `<INHERIT>` 来表示继承。

**规则**:
1. 如果列表中包含 `<INHERIT>`，则该列表会合并父目录对应权限列表的所有用户。
2. 可以在 `<INHERIT>` 之外额外添加其他用户。
3. 如果 Real 目录未指定权限字段，默认隐式继承父目录权限（会输出日志警告），建议显式写出。
4. Virtual 目录未指定 `writers` 字段是正常行为，不会触发警告。

**示例**:

```json
{
  "name": "相册",
  "type": "Virtual",
  "readers": ["alice", "bob"],
  "children": [
    {
      "name": "完全继承",
      "type": "Real",
      "real_path": "E:\\Album\\2025",
      "readers": ["<INHERIT>"],
      "writers": ["alice"]
    },
    {
      "name": "扩展权限",
      "type": "Real",
      "real_path": "E:\\Album\\2026",
      "readers": ["<INHERIT>", "charlie"],
      "writers": ["<INHERIT>"]
    }
  ]
}
```

| 子目录 | 实际 readers | 实际 writers |
|--------|-------------|-------------|
| 完全继承 | alice, bob | alice |
| 扩展权限 | charlie（alice、bob 被自动提升为 writer） | alice, bob |

### 3.4 自动提升（Readers/Writers 交叉）

如果一个用户同时出现在 `readers` 和 `writers` 中（例如通过 `<INHERIT>` 展开后发生交叉），系统会自动将该用户从 `readers` 中移除，仅保留在 `writers` 中（因为 writers 已隐含读权限），并输出警告日志。

### 3.5 父权限超集校验

子目录的 `readers` 必须是父目录 `readers ∪ writers` 的子集。如果子目录声明了父目录中不存在的 reader，启动时会报错。

> **注意**: `writers` 不受此约束——可以在任意子树层级授予写权限。

## 4. 启动时校验

系统在启动时加载 `directories.json` 并执行以下校验，不通过则拒绝启动：

| 校验项 | 行为 |
|--------|------|
| JSON 格式错误 | 返回错误，拒绝启动 |
| 根节点存在未知字段 | 返回错误（`deny_unknown_fields`） |
| 同一父目录下存在重复目录名 | panic |
| 子目录 reader 不在父目录允许范围内 | panic |
| readers/writers 均为空 | 输出警告（无人可访问该目录） |
| `<INHERIT>` 但父目录对应列表为空 | 输出警告 |
| Real 目录缺少 readers/writers 字段 | 输出警告（建议使用 `<INHERIT>`） |

## 5. 网络与连接配置

### 5.1 双栈绑定 (Dual-Stack Bind)
后端服务器默认支持 IPv4 和 IPv6 双栈访问。
- 监听 `0.0.0.0:8443`: 接受所有 IPv4 接口的连接。
- 监听 `[::]:8443`: 接受所有 IPv6 接口的连接。

### 5.2 智能路径选择 (Smart Select)
前端应用包含智能连接管理逻辑，无需手动切换地址：
1. **探测阶段**: 应用连接到配置的（通常是中转）服务器后，调用 `/api/network-info` 获取服务器的所有本地 IP。
2. **测试阶段**: 应用并发通过 LAN IP、IPv6 IP 及中转 URL 发送健康检查请求。
3. **切换阶段**: 根据结果自动切换到最优路径。
   - 优先级：**局域网 > IPv6直连 > 中转**。
   - 具有相同优先级的路径将根据**延迟 (Latency)** 选择最优。

## 6. 完整配置示例

```json
{
  "path": "/",
  "readers": ["alice", "admin"],
  "writers": ["admin"],
  "children": [
    {
      "name": "公共资源",
      "type": "Real",
      "real_path": "E:\\Public",
      "readers": ["<INHERIT>"],
      "writers": ["<INHERIT>"]
    },
    {
      "name": "受限资料",
      "type": "Virtual",
      "readers": ["admin"],
      "children": [
        {
          "name": "机密文件",
          "type": "Real",
          "real_path": "E:\\Secret",
          "readers": ["<INHERIT>"],
          "writers": ["admin"]
        }
      ]
    },
    {
      "name": "相册",
      "type": "Virtual",
      "readers": ["alice", "admin"],
      "children": [
        {
          "name": "2025 旅行",
          "type": "Real",
          "real_path": "E:\\Album\\2025",
          "readers": ["<INHERIT>"],
          "writers": ["admin"]
        }
      ]
    }
  ]
}
```
