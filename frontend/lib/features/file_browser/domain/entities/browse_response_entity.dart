import '../entities/file_item_entity.dart';

/// 浏览响应实体类
/// 
/// 表示文件浏览API的响应数据
class BrowseResponseEntity {
  /// 当前路径
  final String currentPath;
  
  /// 父级路径（可能为null，表示已在根目录）
  final String? parentPath;
  
  /// 文件项列表
  final List<FileItemEntity> items;

  /// 当前登录用户是否对此目录有写权限
  final bool isWritable;
  
  /// 创建浏览响应实体
  const BrowseResponseEntity({
    required this.currentPath,
    this.parentPath,
    required this.items,
    this.isWritable = false,
  });
  
  /// 获取路径段列表
  /// 
  /// 将当前路径分割为路径段，用于面包屑导航
  List<String> get pathSegments {
    if (currentPath.isEmpty) return [];
    return currentPath.split('/').where((s) => s.isNotEmpty).toList();
  }
  
  /// 判断是否在根目录
  bool get isAtRoot => currentPath.isEmpty || currentPath == '/';
  
  /// 获取目录数量
  int get directoryCount => items.where((item) => item.isDirectory).length;
  
  /// 获取文件数量
  int get fileCount => items.where((item) => !item.isDirectory).length;
  
  /// 获取所有目录
  List<FileItemEntity> get directories => 
      items.where((item) => item.isDirectory).toList();
  
  /// 获取所有文件
  List<FileItemEntity> get files => 
      items.where((item) => !item.isDirectory).toList();
  
  /// 获取总文件大小（仅包含文件，不包含目录）
  int get totalSize {
    return files
        .where((file) => file.size != null)
        .map((file) => file.size!)
        .fold(0, (sum, size) => sum + size);
  }
  
  /// 比较两个浏览响应是否相等
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    
    return other is BrowseResponseEntity &&
           other.currentPath == currentPath &&
           other.parentPath == parentPath &&
           other.isWritable == isWritable &&
           _listEquals(other.items, items);
  }
  
  /// 计算哈希值
  @override
  int get hashCode {
    return Object.hash(
      currentPath,
      parentPath,
      isWritable,
      Object.hashAll(items),
    );
  }
  
  /// 转换为字符串表示
  @override
  String toString() {
    return 'BrowseResponseEntity{'
           'currentPath: $currentPath, '
           'parentPath: $parentPath, '
           'isWritable: $isWritable, '
           'itemCount: ${items.length}'
           '}';
  }
  
  /// 创建副本并更新指定字段
  BrowseResponseEntity copyWith({
    String? currentPath,
    String? parentPath,
    List<FileItemEntity>? items,
    bool? isWritable,
  }) {
    return BrowseResponseEntity(
      currentPath: currentPath ?? this.currentPath,
      parentPath: parentPath ?? this.parentPath,
      items: items ?? this.items,
      isWritable: isWritable ?? this.isWritable,
    );
  }
  
  /// 列表相等性检查辅助方法
  bool _listEquals<T>(List<T> list1, List<T> list2) {
    if (list1.length != list2.length) return false;
    
    for (int i = 0; i < list1.length; i++) {
      if (list1[i] != list2[i]) return false;
    }
    
    return true;
  }
}
