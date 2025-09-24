import '../entities/download_result_entity.dart';

/// 下载仓库接口
/// 
/// 定义文件下载相关的操作接口
abstract class DownloadRepository {
  /// 下载文件
  /// 
  /// [filePath] 文件路径
  /// [savePath] 保存路径（可选，Web端不需要）
  /// 返回下载结果
  Future<DownloadResult> downloadFile(String filePath, {String? savePath});
  
  /// 获取下载URL
  /// 
  /// [filePath] 文件路径
  /// 返回下载URL
  String getDownloadUrl(String filePath);
}
