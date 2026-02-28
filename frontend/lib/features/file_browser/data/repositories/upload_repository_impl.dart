import '../../../../config/app_config.dart';
import '../../domain/repositories/upload_repository.dart';

/// 上传仓库实现
/// 
/// 构建上传URL
class UploadRepositoryImpl implements UploadRepository {
  const UploadRepositoryImpl();

  @override
  String getUploadUrl(String targetPath) {
    final baseUrl = AppConfig.instance.baseUrl;
    final normalizedPath = targetPath.replaceAll('\\', '/');
    final encodedPath = Uri.encodeComponent(normalizedPath);
    return '$baseUrl${AppConfig.instance.apiEndpoints.upload}?path=$encodedPath';
  }
}
