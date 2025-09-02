import '../entities/browse_response_entity.dart';

/// 文件浏览仓储接口
/// 
/// 定义文件浏览功能的数据访问契约
/// 遵循DDD（领域驱动设计）原则，领域层定义接口，数据层实现接口
abstract class FileBrowserRepository {
  /// 浏览指定路径的文件和目录
  /// 
  /// [path] 要浏览的路径，null或空字符串表示根目录
  /// 
  /// 返回包含文件列表的浏览响应
  /// 可能抛出以下异常：
  /// - [NetworkException] 网络连接异常
  /// - [ServerException] 服务器响应异常
  /// - [ParseException] 数据解析异常
  Future<BrowseResponseEntity> browseFiles({String? path});
  
  /// 检查服务器健康状态
  /// 
  /// 返回服务器是否可用
  Future<bool> checkServerHealth();
  
  /// 获取当前API基础URL
  /// 
  /// 主要用于调试和错误显示
  String getCurrentApiUrl();
}
