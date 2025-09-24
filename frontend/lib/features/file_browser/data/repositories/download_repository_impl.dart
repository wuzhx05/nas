import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;
import '../../domain/entities/download_result_entity.dart';
import '../../domain/repositories/download_repository.dart';
import '../../../../config/app_config.dart';

// 条件导入Web下载服务
import '../services/web_download_service.dart' if (dart.library.io) '../services/web_download_service_stub.dart';

/// 下载仓库实现
/// 
/// 实现文件下载功能
class DownloadRepositoryImpl implements DownloadRepository {
  /// HTTP客户端
  final http.Client httpClient;
  
  /// 创建下载仓库实现
  const DownloadRepositoryImpl({required this.httpClient});
  
  @override
  Future<DownloadResult> downloadFile(String filePath, {String? savePath}) async {
    try {
      final downloadUrl = getDownloadUrl(filePath);
      
      if (kIsWeb) {
        // Web端直接打开下载链接
        return _downloadForWeb(downloadUrl, filePath);
      } else {
        // 移动端和桌面端下载到指定路径
        return await _downloadForNative(downloadUrl, filePath, savePath);
      }
    } catch (e) {
      return DownloadResult.failure('下载失败: $e');
    }
  }
  
  @override
  String getDownloadUrl(String filePath) {
    final baseUrl = AppConfig.instance.baseUrl;
    // 确保下载路径使用正斜杠分隔符，与浏览请求保持一致
    final normalizedPath = filePath.replaceAll('\\', '/');
    final encodedPath = Uri.encodeComponent(normalizedPath);
    return '$baseUrl${AppConfig.instance.apiEndpoints.download}?path=$encodedPath';
  }
  
  /// Web端下载
  DownloadResult _downloadForWeb(String downloadUrl, String filePath) {
    try {
      // 获取文件名
      final fileName = _extractFileName(filePath);
      
      // 使用Web下载服务触发下载
      WebDownloadService.downloadFile(downloadUrl, fileName);
      
      return DownloadResult.success(filePath: filePath);
    } catch (e) {
      return DownloadResult.failure('Web下载失败: $e');
    }
  }
  
  /// 原生端下载
  Future<DownloadResult> _downloadForNative(String downloadUrl, String filePath, String? savePath) async {
    try {
      // 发起HTTP请求
      final response = await httpClient.get(Uri.parse(downloadUrl));
      
      if (response.statusCode != 200) {
        return DownloadResult.failure('下载失败: HTTP ${response.statusCode}');
      }
      
      // 提取文件名（处理不同操作系统的路径分隔符）
      final fileName = _extractFileName(filePath);
      
      // 确定保存路径
      String finalSavePath;
      if (savePath != null && savePath.isNotEmpty) {
        // 使用用户指定的路径
        finalSavePath = path.join(savePath, fileName);
      } else {
        // 如果没有指定保存路径，使用默认下载目录
        final downloadDir = await _getDefaultDownloadDirectory();
        finalSavePath = path.join(downloadDir, fileName);
      }
      
      // 确保目录存在
      final saveDir = Directory(path.dirname(finalSavePath));
      if (!await saveDir.exists()) {
        try {
          await saveDir.create(recursive: true);
        } catch (e) {
          return DownloadResult.failure('无法创建下载目录: ${saveDir.path}。错误: $e');
        }
      }
      
      // 检查目录是否可写
      try {
        final testFile = File(path.join(saveDir.path, '.test'));
        await testFile.writeAsString('test');
        await testFile.delete();
      } catch (e) {
        return DownloadResult.failure('下载目录无写入权限: ${saveDir.path}。错误: $e');
      }
      
      // 保存文件
      final file = File(finalSavePath);
      try {
        await file.writeAsBytes(response.bodyBytes);
      } catch (e) {
        return DownloadResult.failure('保存文件失败: $finalSavePath。错误: $e');
      }
      
      return DownloadResult.success(
        filePath: finalSavePath,
        fileSize: response.bodyBytes.length,
      );
    } on SocketException catch (e) {
      return DownloadResult.failure('网络连接错误: $e');
    } on PathNotFoundException catch (e) {
      return DownloadResult.failure('路径不存在: $e');
    } on FileSystemException catch (e) {
      return DownloadResult.failure('文件系统错误: $e');
    } catch (e) {
      return DownloadResult.failure('下载失败: $e');
    }
  }
  
  /// 提取文件名，处理不同操作系统的路径分隔符
  String _extractFileName(String filePath) {
    // 同时处理Windows的反斜杠和Unix的正斜杠
    String fileName = filePath;
    
    // 使用反斜杠分割
    final backslashIndex = fileName.lastIndexOf('\\');
    if (backslashIndex != -1) {
      fileName = fileName.substring(backslashIndex + 1);
    }
    
    // 使用正斜杠分割
    final forwardSlashIndex = fileName.lastIndexOf('/');
    if (forwardSlashIndex != -1) {
      fileName = fileName.substring(forwardSlashIndex + 1);
    }
    
    // 如果文件名为空，使用默认名称
    if (fileName.isEmpty) {
      fileName = 'download';
    }
    
    return fileName;
  }
  
  /// 获取默认下载目录
  Future<String> _getDefaultDownloadDirectory() async {
    String defaultPath;
    
    if (Platform.isAndroid) {
      // Android下载目录
      defaultPath = '/storage/emulated/0/Download';
    } else if (Platform.isIOS) {
      // iOS文档目录
      defaultPath = Directory.systemTemp.path;
    } else if (Platform.isWindows) {
      // Windows下载目录
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null) {
        defaultPath = path.join(userProfile, 'Downloads');
      } else {
        defaultPath = Directory.systemTemp.path;
      }
    } else if (Platform.isMacOS) {
      // macOS下载目录
      final home = Platform.environment['HOME'];
      if (home != null) {
        defaultPath = path.join(home, 'Downloads');
      } else {
        defaultPath = Directory.systemTemp.path;
      }
    } else if (Platform.isLinux) {
      // Linux下载目录
      final home = Platform.environment['HOME'];
      if (home != null) {
        defaultPath = path.join(home, 'Downloads');
      } else {
        defaultPath = Directory.systemTemp.path;
      }
    } else {
      defaultPath = Directory.systemTemp.path;
    }
    
    // 确保默认路径存在
    final defaultDir = Directory(defaultPath);
    if (!await defaultDir.exists()) {
      try {
        await defaultDir.create(recursive: true);
      } catch (e) {
        // 如果创建失败，回退到系统临时目录
        defaultPath = Directory.systemTemp.path;
      }
    }
    
    return defaultPath;
  }
}
