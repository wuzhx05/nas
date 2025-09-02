import '../constants/app_constants.dart';

/// 文件工具类
/// 
/// 提供文件相关的实用方法，如文件大小格式化、文件类型判断等
class FileUtils {
  /// 私有构造函数
  FileUtils._();
  
  /// 格式化文件大小
  /// 
  /// 将字节数转换为人类可读的格式（B, KB, MB, GB, TB）
  /// 
  /// [bytes] 文件大小（字节）
  /// [decimalPlaces] 小数位数，默认为1
  /// 
  /// 返回格式化后的文件大小字符串
  static String formatFileSize(int? bytes, {int decimalPlaces = 1}) {
    if (bytes == null || bytes == 0) return '0 ${Strings.bytes}';
    
    const units = [
      Strings.bytes,
      Strings.kilobytes,
      Strings.megabytes,
      Strings.gigabytes,
      Strings.terabytes,
    ];
    
    double fileSize = bytes.toDouble();
    int unitIndex = 0;
    
    while (fileSize >= Numbers.bytesInKB && unitIndex < units.length - 1) {
      fileSize /= Numbers.bytesInKB;
      unitIndex++;
    }
    
    return '${fileSize.toStringAsFixed(decimalPlaces)} ${units[unitIndex]}';
  }
  
  /// 根据MIME类型判断文件类型
  /// 
  /// [mimeType] MIME类型字符串
  /// 
  /// 返回文件类型枚举
  static FileTypeCategory getFileTypeFromMimeType(String? mimeType) {
    if (mimeType == null) return FileTypeCategory.unknown;
    
    final lowerMimeType = mimeType.toLowerCase();
    
    if (lowerMimeType.startsWith(FileTypes.image)) {
      return FileTypeCategory.image;
    } else if (lowerMimeType.startsWith(FileTypes.video)) {
      return FileTypeCategory.video;
    } else if (lowerMimeType.startsWith(FileTypes.audio)) {
      return FileTypeCategory.audio;
    } else if (lowerMimeType.contains(FileTypes.pdf)) {
      return FileTypeCategory.document;
    } else if (lowerMimeType.startsWith(FileTypes.text)) {
      return FileTypeCategory.text;
    }
    
    return FileTypeCategory.unknown;
  }
  
  /// 根据文件扩展名判断文件类型
  /// 
  /// [fileName] 文件名
  /// 
  /// 返回文件类型枚举
  static FileTypeCategory getFileTypeFromExtension(String fileName) {
    final extension = getFileExtension(fileName).toLowerCase();
    
    if (FileTypes.imageExtensions.contains(extension)) {
      return FileTypeCategory.image;
    } else if (FileTypes.videoExtensions.contains(extension)) {
      return FileTypeCategory.video;
    } else if (FileTypes.audioExtensions.contains(extension)) {
      return FileTypeCategory.audio;
    } else if (FileTypes.documentExtensions.contains(extension)) {
      return FileTypeCategory.document;
    }
    
    return FileTypeCategory.unknown;
  }
  
  /// 获取文件扩展名
  /// 
  /// [fileName] 文件名
  /// 
  /// 返回文件扩展名（包含点号）
  static String getFileExtension(String fileName) {
    final lastDotIndex = fileName.lastIndexOf('.');
    if (lastDotIndex == -1 || lastDotIndex == fileName.length - 1) {
      return '';
    }
    return fileName.substring(lastDotIndex);
  }
  
  /// 获取不带扩展名的文件名
  /// 
  /// [fileName] 文件名
  /// 
  /// 返回不带扩展名的文件名
  static String getFileNameWithoutExtension(String fileName) {
    final lastDotIndex = fileName.lastIndexOf('.');
    if (lastDotIndex == -1) {
      return fileName;
    }
    return fileName.substring(0, lastDotIndex);
  }
  
  /// 验证文件名是否有效
  /// 
  /// [fileName] 文件名
  /// 
  /// 返回文件名是否有效
  static bool isValidFileName(String fileName) {
    if (fileName.isEmpty) return false;
    
    // 检查是否包含非法字符
    const illegalChars = ['/', '\\', ':', '*', '?', '"', '<', '>', '|'];
    for (final char in illegalChars) {
      if (fileName.contains(char)) return false;
    }
    
    // 检查是否为保留名称（Windows）
    const reservedNames = [
      'CON', 'PRN', 'AUX', 'NUL',
      'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
      'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
    ];
    
    final nameWithoutExtension = getFileNameWithoutExtension(fileName).toUpperCase();
    if (reservedNames.contains(nameWithoutExtension)) return false;
    
    return true;
  }
}

/// 文件类型分类枚举
enum FileTypeCategory {
  /// 图像文件
  image,
  /// 视频文件
  video,
  /// 音频文件
  audio,
  /// 文档文件
  document,
  /// 文本文件
  text,
  /// 目录
  directory,
  /// 未知类型
  unknown,
}
