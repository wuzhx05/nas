import '../core/constants/app_constants.dart';

/// 应用程序配置类
/// 
/// 管理应用程序的基本配置信息，包括API端点、超时设置等。
/// 根据不同平台（Web、Android、桌面）提供相应的配置。
class AppConfig {
  /// 私有构造函数，确保单例模式
  AppConfig._();
  
  /// 单例实例
  static final AppConfig _instance = AppConfig._();
  
  /// 获取单例实例
  static AppConfig get instance => _instance;
    
  /// 默认超时时间（秒）
  static const int _defaultTimeoutSeconds = 10;
  
  /// 健康检查超时时间（秒）
  static const int _healthCheckTimeoutSeconds = 5;
  
  /// 自定义服务器地址和端口（可由SettingsProvider设置）
  String? _customServerAddress;
  int? _customServerPort;
  
  /// 设置自定义服务器配置
  void setCustomServerConfig(String address, int port) {
    _customServerAddress = address;
    _customServerPort = port;
  }
  
  /// 清除自定义服务器配置
  void clearCustomServerConfig() {
    _customServerAddress = null;
    _customServerPort = null;
  }

  /// 动态选定的 baseUrl（由 ConnectionManager 设置）
  String? _dynamicBaseUrl;

  /// 设置动态 baseUrl（由 ConnectionManager 自动选择）
  void setDynamicBaseUrl(String url) {
    _dynamicBaseUrl = url;
  }

  /// 清除动态 baseUrl，回退到配置值
  void clearDynamicBaseUrl() {
    _dynamicBaseUrl = null;
  }

  /// 配置的 baseUrl（从设置/身份证书中来，通常是中转地址）
  String get configuredBaseUrl {
    if (_customServerAddress != null && _customServerPort != null) {
      return 'https://$_customServerAddress:$_customServerPort';
    }
    return 'https://${DefaultUrls.hostAddress}:${DefaultUrls.apiPort}';
  }

  /// 实际使用的 baseUrl（动态 > 配置）
  String get baseUrl => _dynamicBaseUrl ?? configuredBaseUrl;

  /// 服务器监听端口
  int get serverPort => _customServerPort ?? DefaultUrls.apiPort;
  
  /// API请求超时时间
  Duration get apiTimeout => const Duration(seconds: _defaultTimeoutSeconds);
  
  /// 健康检查超时时间
  Duration get healthCheckTimeout => const Duration(seconds: _healthCheckTimeoutSeconds);
  
  /// API端点配置
  ApiEndpoints get apiEndpoints => ApiEndpoints._();
  
  /// 应用信息配置
  AppInfo get appInfo => AppInfo._();
}

/// API端点配置类
/// 
/// 定义所有API端点的路径
class ApiEndpoints {
  ApiEndpoints._();
  
  /// 文件浏览API端点
  String get browse => '/api/browse';
  
  /// 健康检查端点
  String get health => '/health';
  
  /// 文件下载端点
  String get download => '/api/download';
  
  /// 文件上传端点
  String get upload => '/api/upload';
  
  /// 服务器网络信息端点（用于直连发现）
  String get networkInfo => '/api/network-info';
}

/// 应用信息配置类
/// 
/// 定义应用程序的基本信息
class AppInfo {
  AppInfo._();
  
  /// 应用名称
  String get appName => 'NAS文件浏览器';
  
  /// 应用版本
  String get version => '1.0.0';
  
  /// 应用描述
  String get description => '一个简单的NAS文件浏览应用程序';
  
  /// 开发者信息
  String get developer => 'NAS Team';
}
