# 配置文件指南

`backend/directories.json` 是 NAS 系统的核心配置文件，它定义了虚拟文件系统的结构以及访问权限控制。

## 1. 基本结构

配置文件是一个 JSON 对象，表示根目录。

```json
{
  "path": "/",
  "children": [
    { ...子目录项... },
    { ...子目录项... }
  ]
}
```

## 2. 目录类型

系统支持两种类型的目录节点：**Real (物理目录)** 和 **Virtual (虚拟目录)**。

### 2.1 Virtual (虚拟目录)

虚拟目录不对应磁盘上的真实文件夹，仅作为组织结构的容器。

- **必须包含**: `children` (子项列表)
- **不能包含**: `real_path`

```json
{
  "name": "课程资料",
  "type": "Virtual",
  "readers": ["student"],
  "writers": ["admin"],
  "children": [ ... ]
}
```

### 2.2 Real (物理目录)

映射到服务器磁盘上的实际路径。

- **必须包含**: `real_path` (绝对路径)
- **可选包含**: `children` (通常不建议在 Real 下再手动挂载 Virtual，但逻辑上支持)

```json
{
  "name": "计算机网络",
  "type": "Real",
  "real_path": "E:\\Courseware\\Network",
  "readers": ["student", "bob"],
  "writers": ["admin"]
}
```

## 3. 权限控制系统

### 3.1 用户标识
权限基于 mTLS 证书中的 Common Name (CN)。配置文件中的用户名必须与生成的客户端证书 CN 完全一致。

### 3.2 权限字段
每个目录节点都有两个权限列表：
- `readers`: 允许浏览和下载的用户列表。
- `writers`: 允许上传和修改的用户列表 (目前仅 implemented 读权限)。

### 3.3 权限继承 (`<INHERIT>`)

为了简化配置，子目录可以继承父目录的权限设置。系统使用特殊标记 `<INHERIT>` 来表示继承。

**规则**:
1. 如果列表中包含 `<INHERIT>`，则该列表会包含父目录对应权限列表的所有用户。
2. 你可以在 `<INHERIT>` 之外额外添加其他用户。
3. 如果未指定权限字段，**默认行为**是隐式继承 (会有日志警告)，建议显式写出。

**示例**:

```json
{
  "name": "父目录",
  "api_permissions": { "readers": ["alice"] },
  "children": [
    {
      "name": "完全继承子目录",
      "readers": ["<INHERIT>"]  <-- 实际读者: ["alice"]
    },
    {
      "name": "扩展权限子目录",
      "readers": ["<INHERIT>", "bob"] <-- 实际读者: ["alice", "bob"]
    }
  ]
}
```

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
  "children": [
    {
      "name": "公共资源",
      "type": "Real",
      "real_path": "E:\\Public",
      "readers": ["guest", "admin"],
      "writers": ["admin"]
    },
    {
      "name": "受限资料",
      "type": "Virtual",
      "readers": ["manager"],
      "writers": ["manager"],
      "children": [
        {
          "name": "顶级机密",
          "type": "Real",
          "real_path": "E:\\Secret",
          "readers": ["<INHERIT>"], <-- 仅 manager 可读
          "writers": ["<INHERIT>"]
        }
      ]
    }
  ]
}
```
