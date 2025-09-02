/// 应用程序常量定义
/// 
/// 包含应用程序中使用的所有常量值，如字符串、数值、颜色等。
class AppConstants {
  /// 私有构造函数，防止实例化
  AppConstants._();
  
  /// 字符串常量
  static const Strings strings = Strings._();
  
  /// 数值常量
  static const Numbers numbers = Numbers._();
  
  /// 文件类型常量
  static const FileTypes fileTypes = FileTypes._();
}

/// 字符串常量类
class Strings {
  const Strings._();
  
  // 应用标题
  static const String appTitle = 'NAS文件浏览器';
  
  // 通用字符串
  static const String loading = '加载中...';
  static const String error = '错误';
  static const String retry = '重试';
  static const String refresh = '刷新';
  static const String cancel = '取消';
  static const String confirm = '确认';
  static const String close = '关闭';
  
  // 文件浏览相关
  static const String fileBrowser = '文件浏览器';
  static const String rootDirectory = '根目录';
  static const String goUp = '返回上级';
  static const String noFilesFound = '此目录中没有找到文件';
  static const String connected = '已连接';
  static const String disconnected = '未连接';
  
  // 错误信息
  static const String connectionError = '无法连接到服务器';
  static const String serverNotRunning = '请确保后端服务器正在运行';
  static const String networkError = '网络错误';
  static const String loadingFilesError = '加载文件时出错';
  static const String retryConnection = '重试连接';
  static const String dismiss = '忽略';
  
  // 文件大小单位
  static const String bytes = 'B';
  static const String kilobytes = 'KB';
  static const String megabytes = 'MB';
  static const String gigabytes = 'GB';
  static const String terabytes = 'TB';
}

/// 数值常量类
class Numbers {
  const Numbers._();
  
  // UI尺寸
  static const double defaultPadding = 16.0;
  static const double smallPadding = 8.0;
  static const double largePadding = 24.0;
  
  static const double defaultBorderRadius = 8.0;
  static const double smallBorderRadius = 4.0;
  static const double largeBorderRadius = 12.0;
  
  // 图标尺寸
  static const double smallIcon = 16.0;
  static const double defaultIcon = 24.0;
  static const double largeIcon = 32.0;
  static const double extraLargeIcon = 64.0;
  
  // 字体尺寸
  static const double smallText = 12.0;
  static const double defaultText = 14.0;
  static const double mediumText = 16.0;
  static const double largeText = 18.0;
  static const double titleText = 20.0;
  
  // 文件大小计算
  static const int bytesInKB = 1024;
  static const int bytesInMB = 1024 * 1024;
  static const int bytesInGB = 1024 * 1024 * 1024;
  static const int bytesInTB = 1024 * 1024 * 1024 * 1024;
}

/// 文件类型常量类
class FileTypes {
  const FileTypes._();
  
  // MIME类型前缀
  static const String image = 'image/';
  static const String video = 'video/';
  static const String audio = 'audio/';
  static const String text = 'text/';
  static const String pdf = 'pdf';
  
  // 文件扩展名
  static const List<String> imageExtensions = [
    '.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp', '.svg'
  ];
  
  static const List<String> videoExtensions = [
    '.mp4', '.avi', '.mkv', '.mov', '.wmv', '.flv', '.webm'
  ];
  
  static const List<String> audioExtensions = [
    '.mp3', '.wav', '.flac', '.aac', '.ogg', '.wma'
  ];
  
  static const List<String> documentExtensions = [
    '.pdf', '.doc', '.docx', '.txt', '.rtf', '.odt'
  ];
}
