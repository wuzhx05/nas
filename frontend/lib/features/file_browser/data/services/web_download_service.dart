import 'package:web/web.dart' as web;

/// Web端下载服务
/// 
/// 在Web端实现文件下载功能
class WebDownloadService {
  /// 触发Web端文件下载
  /// 
  /// [downloadUrl] 下载URL
  /// [fileName] 文件名
  static void downloadFile(String downloadUrl, String fileName) {
    try {
      // 创建一个隐藏的链接元素
      final anchor = web.HTMLAnchorElement()
        ..href = downloadUrl
        ..download = fileName
        ..style.display = 'none';
      
      // 添加到DOM
      web.document.body?.appendChild(anchor);
      
      // 触发点击下载
      anchor.click();
      
      // 从DOM移除
      anchor.remove();
    } catch (e) {
      // 如果上述方法失败，尝试使用window.open
      try {
        web.window.open(downloadUrl, '_blank');
      } catch (e2) {
        // 最后的备选方案：直接在当前页面打开
        web.window.location.href = downloadUrl;
      }
    }
  }
}
