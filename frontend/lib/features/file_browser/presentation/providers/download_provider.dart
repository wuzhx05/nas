import 'package:flutter/foundation.dart';
import '../../domain/usecases/download_file_usecase.dart';
import '../../domain/entities/download_result_entity.dart';

/// 下载状态管理类
/// 
/// 使用Provider模式管理文件下载状态
class DownloadProvider with ChangeNotifier {
  /// 下载文件用例
  final DownloadFileUseCase downloadFileUseCase;
  
  /// 正在下载的文件列表
  final Map<String, bool> _downloadingFiles = {};
  
  /// 下载结果缓存
  final Map<String, DownloadResult> _downloadResults = {};
  
  /// 创建下载状态管理类
  DownloadProvider({required this.downloadFileUseCase});
  
  // Getters
  
  /// 检查文件是否正在下载
  bool isDownloading(String filePath) {
    return _downloadingFiles[filePath] ?? false;
  }
  
  /// 获取下载结果
  DownloadResult? getDownloadResult(String filePath) {
    return _downloadResults[filePath];
  }
  
  /// 获取所有正在下载的文件
  List<String> get downloadingFiles {
    return _downloadingFiles.entries
        .where((entry) => entry.value)
        .map((entry) => entry.key)
        .toList();
  }
  
  /// 下载文件
  /// 
  /// [filePath] 文件路径
  /// [customSavePath] 自定义保存路径（可选）
  /// 返回下载是否成功开始
  Future<bool> downloadFile(String filePath, {String? customSavePath}) async {
    // 如果文件已在下载中，直接返回
    if (isDownloading(filePath)) {
      return false;
    }
    
    try {
      // 设置下载状态
      _downloadingFiles[filePath] = true;
      notifyListeners();
      
      // 执行下载
      final result = await downloadFileUseCase.call(filePath, savePath: customSavePath);
      
      // 保存结果
      _downloadResults[filePath] = result;
      
      if (kDebugMode) {
        if (result.success) {
          print('文件下载成功: ${result.filePath}');
        } else {
          print('文件下载失败: ${result.errorMessage}');
        }
      }
      
      return result.success;
    } catch (e) {
      _downloadResults[filePath] = DownloadResult.failure('下载过程中发生错误: $e');
      if (kDebugMode) {
        print('下载文件时发生异常: $e');
      }
      return false;
    } finally {
      // 清除下载状态
      _downloadingFiles[filePath] = false;
      notifyListeners();
    }
  }
  
  /// 获取下载URL
  /// 
  /// [filePath] 文件路径
  /// 返回下载URL
  String getDownloadUrl(String filePath) {
    return downloadFileUseCase.getDownloadUrl(filePath);
  }
  
  /// 清除下载结果
  /// 
  /// [filePath] 文件路径，如果为null则清除所有结果
  void clearDownloadResult([String? filePath]) {
    if (filePath != null) {
      _downloadResults.remove(filePath);
    } else {
      _downloadResults.clear();
    }
    notifyListeners();
  }
  
  /// 清除所有下载状态
  void clearAll() {
    _downloadingFiles.clear();
    _downloadResults.clear();
    notifyListeners();
  }
}
