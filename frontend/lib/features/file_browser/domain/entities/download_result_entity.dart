/// 下载结果实体
/// 
/// 表示文件下载操作的结果
class DownloadResult {
  /// 是否下载成功
  final bool success;
  
  /// 错误信息（如果下载失败）
  final String? errorMessage;
  
  /// 下载的文件路径（如果下载成功）
  final String? filePath;
  
  /// 文件大小（字节）
  final int? fileSize;
  
  /// 创建下载结果
  const DownloadResult({
    required this.success,
    this.errorMessage,
    this.filePath,
    this.fileSize,
  });
  
  /// 创建成功的下载结果
  factory DownloadResult.success({
    required String filePath,
    int? fileSize,
  }) {
    return DownloadResult(
      success: true,
      filePath: filePath,
      fileSize: fileSize,
    );
  }
  
  /// 创建失败的下载结果
  factory DownloadResult.failure(String errorMessage) {
    return DownloadResult(
      success: false,
      errorMessage: errorMessage,
    );
  }
}
