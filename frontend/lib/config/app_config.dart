import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;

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
  
  /// 默认API端口
  static const int _defaultPort = 8080;
  
  /// 默认超时时间（秒）
  static const int _defaultTimeoutSeconds = 10;
  
  /// 健康检查超时时间（秒）
  static const int _healthCheckTimeoutSeconds = 5;
  
  /// 获取基础API URL
  /// 
  /// 根据运行平台返回相应的API地址：
  /// - Web平台：使用127.0.0.1
  /// - Android模拟器：使用10.0.2.2访问宿主机
  /// - 其他平台：使用127.0.0.1
  String get baseUrl {
    if (kIsWeb) {
      return 'http://127.0.0.1:$_defaultPort';
    } else if (Platform.isAndroid) {
      // Android模拟器使用10.0.2.2访问宿主机的localhost
      // 真机测试时需要修改为电脑的实际IP地址
      return 'http://10.0.2.2:$_defaultPort';
    } else {
      return 'http://127.0.0.1:$_defaultPort';
    }
  }
  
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
