import 'package:file_browser_app/core/constants/app_constants.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../config/app_config.dart';

/// 设置状态管理类
/// 
/// 使用Provider模式管理应用设置状态
/// 负责持久化存储和设置项的管理
class SettingsProvider with ChangeNotifier {
  static const String _serverAddressKey = 'server_address';
  static const String _serverPortKey = 'server_port';
    
  /// 服务器地址
  String _serverAddress = DefaultUrls.hostAddress;
  
  /// 服务器端口
  int _serverPort = DefaultUrls.apiPort;
  
  /// 是否正在保存设置
  bool _isSaving = false;
  
  /// 创建设置状态管理类
  SettingsProvider();
  
  // Getters
  
  /// 获取服务器地址
  String get serverAddress => _serverAddress;
  
  /// 获取服务器端口
  int get serverPort => _serverPort;
  
  /// 是否正在保存
  bool get isSaving => _isSaving;
  
  /// 获取完整的服务器URL
  String get serverUrl => 'http://$_serverAddress:$_serverPort';
  
  /// 初始化设置
  /// 
  /// 从SharedPreferences加载已保存的设置
  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      _serverAddress = prefs.getString(_serverAddressKey) ?? DefaultUrls.hostAddress;
      _serverPort = prefs.getInt(_serverPortKey) ?? DefaultUrls.apiPort;
      
      // 如果有保存的配置，更新AppConfig
      if (_serverAddress != DefaultUrls.hostAddress || _serverPort != DefaultUrls.apiPort) {
        AppConfig.instance.setCustomServerConfig(_serverAddress, _serverPort);
      }
      
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        print('加载设置失败: $e');
      }
    }
  }
  
  /// 更新服务器地址
  /// 
  /// [address] 新的服务器地址
  void updateServerAddress(String address) {
    if (_serverAddress != address) {
      _serverAddress = address.trim();
      notifyListeners();
    }
  }
  
  /// 更新服务器端口
  /// 
  /// [port] 新的服务器端口
  void updateServerPort(int port) {
    if (_serverPort != port && port > 0 && port <= 65535) {
      _serverPort = port;
      notifyListeners();
    }
  }
  
  /// 保存设置
  /// 
  /// 将当前设置保存到SharedPreferences
  /// 返回是否保存成功
  Future<bool> saveSettings() async {
    _isSaving = true;
    notifyListeners();
    
    try {
      final prefs = await SharedPreferences.getInstance();
      
      await Future.wait([
        prefs.setString(_serverAddressKey, _serverAddress),
        prefs.setInt(_serverPortKey, _serverPort),
      ]);
      
      // 更新AppConfig中的服务器配置
      AppConfig.instance.setCustomServerConfig(_serverAddress, _serverPort);
      
      return true;
    } catch (e) {
      if (kDebugMode) {
        print('保存设置失败: $e');
      }
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
  
  /// 重置为默认设置
  void resetToDefaults() {
    _serverAddress = DefaultUrls.hostAddress;
    _serverPort = DefaultUrls.apiPort;
    
    // 清除AppConfig中的自定义配置
    AppConfig.instance.clearCustomServerConfig();
    
    notifyListeners();
  }
  
  /// 验证服务器地址格式
  /// 
  /// [address] 要验证的地址
  /// 返回错误信息，如果为null则表示验证通过
  String? validateServerAddress(String address) {
    if (address.trim().isEmpty) {
      return '服务器地址不能为空';
    }
    
    final trimmedAddress = address.trim();
    
    // 基本的IP地址或域名格式验证
    final ipRegex = RegExp(r'^(\d{1,3}\.){3}\d{1,3}$');
    final domainRegex = RegExp(r'^[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?)*$');
    
    if (ipRegex.hasMatch(trimmedAddress)) {
      // 验证IP地址
      final parts = trimmedAddress.split('.');
      for (final part in parts) {
        final num = int.tryParse(part);
        if (num == null || num < 0 || num > 255) {
          return '无效的IP地址格式';
        }
      }
      return null;
    } else if (domainRegex.hasMatch(trimmedAddress) || trimmedAddress == 'localhost') {
      // 域名格式或localhost
      return null;
    } else {
      return '无效的服务器地址格式';
    }
  }
  
  /// 验证服务器端口
  /// 
  /// [portString] 要验证的端口字符串
  /// 返回错误信息，如果为null则表示验证通过
  String? validateServerPort(String portString) {
    if (portString.trim().isEmpty) {
      return '端口号不能为空';
    }
    
    final port = int.tryParse(portString.trim());
    if (port == null) {
      return '端口号必须是数字';
    }
    
    if (port < 1 || port > 65535) {
      return '端口号必须在1-65535之间';
    }
    
    return null;
  }
  
  /// 检查设置是否有变更
  bool get hasChanges {
    return _serverAddress != DefaultUrls.hostAddress || 
           _serverPort != DefaultUrls.apiPort;
  }
}
