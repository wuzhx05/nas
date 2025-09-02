import '../entities/browse_response_entity.dart';
import '../repositories/file_browser_repository.dart';

/// 浏览文件用例
/// 
/// 封装文件浏览的业务逻辑，负责协调仓储层的数据获取
/// 遵循单一职责原则，每个用例只处理一个特定的业务场景
class BrowseFilesUseCase {
  /// 文件浏览仓储
  final FileBrowserRepository repository;
  
  /// 创建浏览文件用例
  const BrowseFilesUseCase(this.repository);
  
  /// 执行文件浏览
  /// 
  /// [path] 要浏览的路径，null或空字符串表示根目录
  /// 
  /// 返回包含文件列表的浏览响应
  Future<BrowseResponseEntity> call({String? path}) async {
    // 在这里可以添加业务逻辑验证
    // 例如：路径格式验证、权限检查等
    
    // 标准化路径
    final normalizedPath = _normalizePath(path);
    
    // 调用仓储层获取数据
    final response = await repository.browseFiles(path: normalizedPath);
    
    // 在这里可以添加后处理逻辑
    // 例如：排序、过滤、数据转换等
    final sortedItems = _sortItems(response.items);
    
    return response.copyWith(items: sortedItems);
  }
  
  /// 标准化路径
  /// 
  /// 确保路径格式的一致性
  String? _normalizePath(String? path) {
    if (path == null || path.isEmpty) return null;
    
    // 移除开头和结尾的斜杠
    String normalized = path.trim();
    if (normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }
    if (normalized.endsWith('/') && normalized.length > 1) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    
    return normalized.isEmpty ? null : normalized;
  }
  
  /// 对文件项进行排序
  /// 
  /// 排序规则：
  /// 1. 目录在前，文件在后
  /// 2. 同类型内按名称字母序排序
  List<T> _sortItems<T extends dynamic>(List<T> items) {
    final sortedItems = List<T>.from(items);
    
    sortedItems.sort((a, b) {
      // 假设items是FileItemEntity类型
      if (a.runtimeType.toString().contains('FileItemEntity')) {
        final itemA = a as dynamic;
        final itemB = b as dynamic;
        
        // 目录优先
        if (itemA.isDirectory && !itemB.isDirectory) return -1;
        if (!itemA.isDirectory && itemB.isDirectory) return 1;
        
        // 同类型按名称排序（忽略大小写）
        return itemA.name.toLowerCase().compareTo(itemB.name.toLowerCase());
      }
      
      return 0;
    });
    
    return sortedItems;
  }
}
