import '../repositories/upload_repository.dart';

/// 上传文件用例
/// 
/// 负责处理文件上传的业务逻辑
class UploadFileUseCase {
  final UploadRepository repository;

  const UploadFileUseCase({required this.repository});

  /// 获取上传URL
  /// 
  /// [targetPath] 目标目录路径
  String getUploadUrl(String targetPath) {
    return repository.getUploadUrl(targetPath);
  }
}
