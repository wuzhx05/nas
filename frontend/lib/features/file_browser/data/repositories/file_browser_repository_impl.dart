import '../../domain/entities/browse_response_entity.dart';
import '../../domain/repositories/file_browser_repository.dart';
import '../datasources/file_browser_remote_datasource.dart';

/// 文件浏览仓储实现
/// 
/// 实现领域层定义的仓储接口，协调不同数据源的数据获取
/// 遵循依赖倒置原则，依赖于抽象而非具体实现
class FileBrowserRepositoryImpl implements FileBrowserRepository {
  /// 远程数据源
  final FileBrowserRemoteDataSource remoteDataSource;
  
  /// 创建文件浏览仓储实现
  const FileBrowserRepositoryImpl({
    required this.remoteDataSource,
  });
  
  /// 浏览指定路径的文件和目录
  /// 
  /// [path] 要浏览的路径，null或空字符串表示根目录
  /// 
  /// 返回包含文件列表的浏览响应
  @override
  Future<BrowseResponseEntity> browseFiles({String? path}) async {
    try {
      // 从远程数据源获取数据
      final responseModel = await remoteDataSource.browseFiles(path: path);
      
      // 转换为领域实体并返回
      return responseModel.toEntity();
    } catch (e) {
      // 在这里可以添加缓存逻辑、重试机制等
      // 例如：从本地缓存获取数据作为降级方案
      rethrow;
    }
  }
  
  /// 检查服务器健康状态
  /// 
  /// 返回服务器是否可用
  @override
  Future<bool> checkServerHealth() async {
    try {
      return await remoteDataSource.checkServerHealth();
    } catch (e) {
      // 如果检查过程中出现异常，认为服务器不可用
      return false;
    }
  }
  
  /// 获取当前API基础URL
  /// 
  /// 主要用于调试和错误显示
  @override
  String getCurrentApiUrl() {
    return remoteDataSource.getCurrentApiUrl();
  }
}
