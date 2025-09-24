import '../entities/download_result_entity.dart';
import '../repositories/download_repository.dart';

/// 下载文件用例
/// 
/// 负责处理文件下载的业务逻辑
class DownloadFileUseCase {
  /// 下载仓库
  final DownloadRepository repository;
  
  /// 创建下载文件用例
  const DownloadFileUseCase({required this.repository});
  
  /// 下载文件
  /// 
  /// [filePath] 文件路径
  /// [savePath] 保存路径（可选，Web端不需要）
  /// 返回下载结果
  Future<DownloadResult> call(String filePath, {String? savePath}) async {
    return await repository.downloadFile(filePath, savePath: savePath);
  }
  
  /// 获取下载URL
  /// 
  /// [filePath] 文件路径
  /// 返回下载URL
  String getDownloadUrl(String filePath) {
    return repository.getDownloadUrl(filePath);
  }
}
