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

## 4. 完整配置示例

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
