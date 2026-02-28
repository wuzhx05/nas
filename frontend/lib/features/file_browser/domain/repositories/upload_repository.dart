/// 上传仓库接口
/// 
/// 定义文件上传相关的操作接口
abstract class UploadRepository {
  /// 获取上传URL
  /// 
  /// [targetPath] 目标目录路径
  /// 返回上传URL
  String getUploadUrl(String targetPath);
}
