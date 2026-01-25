import 'package:flutter/foundation.dart';
import '../../../../config/app_config.dart';
import '../../../../core/network/network_client.dart';
import '../../../../core/services/security_service.dart';
import '../models/browse_response_model.dart';

/// 文件浏览远程数据源
/// 
/// 负责与远程API进行通信，获取文件浏览相关数据
class FileBrowserRemoteDataSource {
  /// 网络客户端
  NetworkClient? _networkClient;
  
  /// 创建文件浏览远程数据源
  FileBrowserRemoteDataSource();
  
  /// 获取网络客户端
  /// 
  /// 每次获取时都会检查配置是否变化，如有变化则重新创建客户端
  NetworkClient get networkClient {
    if (_networkClient == null || _networkClient!.baseUrl != AppConfig.instance.baseUrl) {
      _networkClient?.dispose();
      _networkClient = NetworkClient(
        baseUrl: AppConfig.instance.baseUrl,
        timeout: AppConfig.instance.apiTimeout,
        client: SecurityService.instance.getHttpClient(),
      );
    }
    return _networkClient!;
  }
  
  /// 浏览指定路径的文件和目录
  /// 
  /// [path] 要浏览的路径，null或空字符串表示根目录
  /// 
  /// 返回包含文件列表的浏览响应模型
  Future<BrowseResponseModel> browseFiles({String? path}) async {
    final queryParameters = <String, String>{};
    
    if (path != null && path.isNotEmpty) {
      // 确保路径使用正斜杠分隔符，服务器期望这种格式
      final normalizedPath = path.replaceAll('\\', '/');
      queryParameters['path'] = normalizedPath;
      
      if (kDebugMode) {
        print('发送浏览请求 - 完整路径: "$normalizedPath"');
      }
    } else {
      if (kDebugMode) {
        print('发送浏览请求 - 根目录');
      }
    }
    
    final response = await networkClient.get(
      AppConfig.instance.apiEndpoints.browse,
      queryParameters: queryParameters,
    );
    
    return BrowseResponseModel.fromJson(response);
  }
  
  /// 检查服务器健康状态
  /// 
  /// 返回服务器是否可用
  Future<bool> checkServerHealth() async {
    return await networkClient.checkHealth(
      AppConfig.instance.apiEndpoints.health,
    );
  }
  
  /// 获取当前API基础URL
  /// 
  /// 主要用于调试和错误显示
  String getCurrentApiUrl() {
    return networkClient.baseUrl;
  }
  
  /// 释放资源
  void dispose() {
    _networkClient?.dispose();
    _networkClient = null;
  }
}
