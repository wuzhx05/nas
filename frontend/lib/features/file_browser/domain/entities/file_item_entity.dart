import 'package:flutter/material.dart';
import '../../../../core/utils/file_utils.dart';

/// 文件项实体类
/// 
/// 表示文件系统中的一个项目（文件或目录）
/// 这是领域层的核心实体，不依赖于任何外部框架
class FileItemEntity {
  /// 文件或目录名称
  final String name;
  
  /// 完整路径
  final String path;
  
  /// 是否为目录
  final bool isDirectory;
  
  /// 文件大小（字节），目录为null
  final int? size;
  
  /// 最后修改时间
  final DateTime? modifiedTime;
  
  /// MIME类型
  final String? mimeType;
  
  /// 创建文件项实体
  const FileItemEntity({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.size,
    this.modifiedTime,
    this.mimeType,
  });
  
  /// 获取格式化的文件大小
  String get displaySize => FileUtils.formatFileSize(size);


  
  /// 获取文件类型分类
  FileTypeCategory get fileType {
    if (isDirectory) return FileTypeCategory.directory;
    
    // 优先使用MIME类型判断
    if (mimeType != null) {
      final typeFromMime = FileUtils.getFileTypeFromMimeType(mimeType);
      if (typeFromMime != FileTypeCategory.unknown) {
        return typeFromMime;
      }
    }
    
    // 使用文件扩展名判断
    return FileUtils.getFileTypeFromExtension(name);
  }
  
  /// 获取对应的图标
  IconData get icon {
    switch (fileType) {
      case FileTypeCategory.directory:
        return Icons.folder;
      case FileTypeCategory.image:
        return Icons.image;
      case FileTypeCategory.video:
        return Icons.video_file;
      case FileTypeCategory.audio:
        return Icons.audio_file;
      case FileTypeCategory.document:
        return Icons.picture_as_pdf;
      case FileTypeCategory.text:
        return Icons.text_snippet;
      case FileTypeCategory.unknown:
        return Icons.insert_drive_file;
    }
  }
  
  /// 获取文件扩展名
  String get extension => FileUtils.getFileExtension(name);
  
  /// 获取不带扩展名的文件名
  String get nameWithoutExtension => FileUtils.getFileNameWithoutExtension(name);
  
  /// 判断是否为图像文件
  bool get isImage => fileType == FileTypeCategory.image;
  
  /// 判断是否为视频文件
  bool get isVideo => fileType == FileTypeCategory.video;
  
  /// 判断是否为音频文件
  bool get isAudio => fileType == FileTypeCategory.audio;
  
  /// 判断是否为文档文件
  bool get isDocument => fileType == FileTypeCategory.document;
  
  /// 判断是否为文本文件
  bool get isText => fileType == FileTypeCategory.text;
  
  /// 比较两个文件项是否相等
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    
    return other is FileItemEntity &&
           other.name == name &&
           other.path == path &&
           other.isDirectory == isDirectory &&
           other.size == size &&
           other.modifiedTime == modifiedTime &&
           other.mimeType == mimeType;
  }
  
  /// 计算哈希值
  @override
  int get hashCode {
    return Object.hash(
      name,
      path,
      isDirectory,
      size,
      modifiedTime,
      mimeType,
    );
  }
  
  /// 转换为字符串表示
  @override
  String toString() {
    return 'FileItemEntity{'
           'name: $name, '
           'path: $path, '
           'isDirectory: $isDirectory, '
           'size: $size, '
           'modifiedTime: $modifiedTime, '
           'mimeType: $mimeType'
           '}';
  }
  
  /// 创建副本并更新指定字段
  FileItemEntity copyWith({
    String? name,
    String? path,
    bool? isDirectory,
    int? size,
    DateTime? modifiedTime,
    String? mimeType,
  }) {
    return FileItemEntity(
      name: name ?? this.name,
      path: path ?? this.path,
      isDirectory: isDirectory ?? this.isDirectory,
      size: size ?? this.size,
      modifiedTime: modifiedTime ?? this.modifiedTime,
      mimeType: mimeType ?? this.mimeType,
    );
  }
}
