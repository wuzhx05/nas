import '../repositories/file_browser_repository.dart';

/// 检查服务器健康状态用例
/// 
/// 封装服务器健康检查的业务逻辑
class CheckServerHealthUseCase {
  /// 文件浏览仓储
  final FileBrowserRepository repository;
  
  /// 创建服务器健康检查用例
  const CheckServerHealthUseCase(this.repository);
  
  /// 执行服务器健康检查
  /// 
  /// 返回服务器是否可用
  Future<bool> call() async {
    try {
      return await repository.checkServerHealth();
    } catch (e) {
      // 如果检查过程中出现异常，认为服务器不可用
      return false;
    }
  }
}
