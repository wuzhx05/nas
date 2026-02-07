import 'package:file_browser_app/core/constants/app_constants.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path/path.dart' as path;
import '../../../../config/app_config.dart';
import '../../../../core/services/security_service.dart';

/// 设置状态管理类
/// 
/// 使用Provider模式管理应用设置状态
/// 负责持久化存储和设置项的管理
class SettingsProvider with ChangeNotifier {
  static const String _serverAddressKey = 'server_address';
  static const String _serverPortKey = 'server_port';
  static const String _downloadPathKey = 'download_path';
    
  /// 服务器地址
  String _serverAddress = DefaultUrls.hostAddress;
  
  /// 服务器端口
  int _serverPort = DefaultUrls.apiPort;
  
  /// 下载路径
  String _downloadPath = '';
  
  /// 是否正在保存设置
  bool _isSaving = false;
  
  /// 是否已初始化
  bool _isInitialized = false;

  /// Identity Status
  bool get hasIdentity => SecurityService.instance.isConfigured;
  
  /// 创建设置状态管理类
  SettingsProvider();
  
  // Getters
  
  /// 获取服务器地址
  String get serverAddress => _serverAddress;
  
  /// 获取服务器端口
  int get serverPort => _serverPort;
  
  /// 获取下载路径
  String get downloadPath => _downloadPath;
  
  /// 是否正在保存
  bool get isSaving => _isSaving;
  
  /// 是否已初始化
  bool get isInitialized => _isInitialized;
  
  /// 获取完整的服务器URL
  String get serverUrl => 'http://$_serverAddress:$_serverPort';
  
  /// 初始化设置
  /// 
  /// 从SharedPreferences加载已保存的设置
  Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      // 在Web端，给SharedPreferences更多时间初始化
      if (kIsWeb) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      
      final prefs = await SharedPreferences.getInstance();
      
      _serverAddress = prefs.getString(_serverAddressKey) ?? DefaultUrls.hostAddress;
      _serverPort = prefs.getInt(_serverPortKey) ?? DefaultUrls.apiPort;
      _downloadPath = prefs.getString(_downloadPathKey) ?? '';
      
      // 如果有保存的配置，更新AppConfig
      if (_serverAddress != DefaultUrls.hostAddress || _serverPort != DefaultUrls.apiPort) {
        AppConfig.instance.setCustomServerConfig(_serverAddress, _serverPort);
      }
      
      _isInitialized = true;
      notifyListeners();
      
      if (kDebugMode) {
        print('设置初始化成功: 服务器=$_serverAddress:$_serverPort, 下载路径=$_downloadPath');
      }
    } catch (e) {
      if (kDebugMode) {
        print('加载设置失败: $e');
      }
      // 即使加载失败，也标记为已初始化，使用默认值
      _isInitialized = true;
      notifyListeners();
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

  /// 清除图片缓存
  void clearImageCache() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    notifyListeners();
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
  
  /// 更新下载路径
  /// 
  /// [path] 新的下载路径
  void updateDownloadPath(String path) {
    if (_downloadPath != path) {
      _downloadPath = path.trim();
      notifyListeners();
    }
  }


  /// Import Identity Config
  Future<void> importIdentity(String password) async {
    _isSaving = true;
    notifyListeners();
    try {
      final serverUrls = await SecurityService.instance.importIdentity(password);
      if (serverUrls.isNotEmpty) {
         // Parse serverUrl to update address/port to avoid redundancy
         // User prefers the first one by default, but can switch later if UI supports it
         try {
           final uri = Uri.parse(serverUrls.first);
           _serverAddress = uri.host;
           _serverPort = uri.port;
           // Save these updates
           final prefs = await SharedPreferences.getInstance();
           await prefs.setString(_serverAddressKey, _serverAddress);
           await prefs.setInt(_serverPortKey, _serverPort);
           AppConfig.instance.setCustomServerConfig(_serverAddress, _serverPort);
           
           // Run Auto Select on First Import for better UX
           if (serverUrls.length > 1) {
             // Don't await, let it run in background and update UI when done
             autoSelectBestServer();
           }

         } catch (_) {}
      }
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Get available server URLs from identity
  Future<List<String>> getAvailableUrls() {
    return SecurityService.instance.getAvailableServerUrls();
  }

  /// Manually select a server URL
  Future<void> selectServerUrl(String url) async {
      try {
           final uri = Uri.parse(url);
           _serverAddress = uri.host;
           _serverPort = uri.port;
           
           _isSaving = true;
           notifyListeners();

           // Save these updates
           final prefs = await SharedPreferences.getInstance();
           await prefs.setString(_serverAddressKey, _serverAddress);
           await prefs.setInt(_serverPortKey, _serverPort);
           AppConfig.instance.setCustomServerConfig(_serverAddress, _serverPort);
      } catch (_) {
        // invalid url
      } finally {
        _isSaving = false;
        notifyListeners();
      }
  }

  /// 自动选择最佳节点
  /// 
  /// 并发测试所有可用节点的连通性，选择响应最快的一个
  Future<String?> autoSelectBestServer() async {
    final urls = await getAvailableUrls();
    if (urls.isEmpty) return null;
    if (urls.length == 1) {
      await selectServerUrl(urls.first);
      return urls.first;
    }

    _isSaving = true;
    notifyListeners();

    try {
      final client = SecurityService.instance.getHttpClient();
      
      // 创建并发任务
      final futures = urls.map((url) async {
        try {
          final uri = Uri.parse("$url/health");
          final stopwatch = Stopwatch()..start();
          final response = await client.get(uri).timeout(const Duration(seconds: 3));
          stopwatch.stop();
          
          if (response.statusCode == 200) {
            return MapEntry(url, stopwatch.elapsedMilliseconds);
          }
        } catch (e) {
          // ignore error
        }
        return null;
      });

      final results = await Future.wait(futures);
      
      // 过滤掉失败的，按时间排序
      final validResults = results
          .where((e) => e != null)
          .map((e) => e!)
          .toList();
      
      validResults.sort((a, b) => a.value.compareTo(b.value));

      if (validResults.isNotEmpty) {
        final bestUrl = validResults.first.key;
        // 调用现有的选择逻辑来完成切换和持久化
        await selectServerUrl(bestUrl); 
        return bestUrl;
      }
    } finally {
      // selectServerUrl 会处理 isSaving = false，但为了保险
      if (_isSaving) {
        _isSaving = false;
        notifyListeners();
      }
    }
    return null;
  }

  
  /// Clear Identity
  Future<void> clearIdentity() async {
    await SecurityService.instance.clearIdentity();
    notifyListeners();
  }
  
  /// 保存设置
  /// 
  /// 将当前设置保存到SharedPreferences
  /// 返回是否保存成功
  Future<bool> saveSettings() async {
    // 确保已初始化
    if (!_isInitialized) {
      await initialize();
    }
    
    _isSaving = true;
    notifyListeners();
    
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // 在Web端使用分开保存，增加稳定性
      if (kIsWeb) {
        await prefs.setString(_serverAddressKey, _serverAddress);
        await Future.delayed(const Duration(milliseconds: 10));
        await prefs.setInt(_serverPortKey, _serverPort);
        await Future.delayed(const Duration(milliseconds: 10));
        await prefs.setString(_downloadPathKey, _downloadPath);
        
        // 强制提交更改
        if (kDebugMode) {
          print('Web端设置保存: 服务器=$_serverAddress:$_serverPort, 下载路径=$_downloadPath');
        }
      } else {
        await Future.wait([
          prefs.setString(_serverAddressKey, _serverAddress),
          prefs.setInt(_serverPortKey, _serverPort),
          prefs.setString(_downloadPathKey, _downloadPath),
        ]);
      }
      
      // 更新AppConfig中的服务器配置
      AppConfig.instance.setCustomServerConfig(_serverAddress, _serverPort);
      
      if (kDebugMode) {
        print('设置保存成功');
      }
      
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
    _downloadPath = '';
    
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
  
  /// 验证下载路径
  /// 
  /// [pathString] 要验证的路径字符串
  /// 返回错误信息，如果为null则表示验证通过
  String? validateDownloadPath(String pathString) {
    final trimmedPath = pathString.trim();
    
    // 空路径是允许的，表示使用默认路径
    if (trimmedPath.isEmpty) {
      return null;
    }
    
    // 检查路径格式是否合法
    try {
      // 在不同平台上验证路径格式
      if (kIsWeb) {
        // Web端不需要验证本地路径
        return null;
      }
      
      // 检查路径是否为绝对路径
      if (!path.isAbsolute(trimmedPath)) {
        return '请输入绝对路径';
      }
      
      return null;
    } catch (e) {
      return '无效的路径格式';
    }
  }
  
  /// 检查设置是否有变更
  bool get hasChanges {
    return _serverAddress != DefaultUrls.hostAddress || 
           _serverPort != DefaultUrls.apiPort ||
           _downloadPath.isNotEmpty;
  }
  
  /// 测试SharedPreferences是否可用（主要用于调试）
  Future<bool> testPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const testKey = 'test_key';
      const testValue = 'test_value';
      
      await prefs.setString(testKey, testValue);
      final result = prefs.getString(testKey);
      await prefs.remove(testKey);
      
      final success = result == testValue;
      if (kDebugMode) {
        print('SharedPreferences测试: ${success ? "成功" : "失败"}');
      }
      return success;
    } catch (e) {
      if (kDebugMode) {
        print('SharedPreferences测试失败: $e');
      }
      return false;
    }
  }
}
