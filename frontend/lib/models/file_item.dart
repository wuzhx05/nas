import 'package:json_annotation/json_annotation.dart';
import 'package:flutter/material.dart';

part 'file_item.g.dart';

@JsonSerializable()
class FileItem {
  final String name;
  final String path;
  @JsonKey(name: 'is_directory')
  final bool isDirectory;
  final int? size;
  @JsonKey(name: 'modified_time')
  final String? modifiedTime;
  @JsonKey(name: 'mime_type')
  final String? mimeType;

  const FileItem({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.size,
    this.modifiedTime,
    this.mimeType,
  });

  factory FileItem.fromJson(Map<String, dynamic> json) =>
      _$FileItemFromJson(json);

  Map<String, dynamic> toJson() => _$FileItemToJson(this);

  String get displaySize {
    if (size == null) return '';
    
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    double fileSize = size!.toDouble();
    int unitIndex = 0;
    
    while (fileSize >= 1024 && unitIndex < units.length - 1) {
      fileSize /= 1024;
      unitIndex++;
    }
    
    return '${fileSize.toStringAsFixed(1)} ${units[unitIndex]}';
  }

  IconData get icon {
    if (isDirectory) {
      return Icons.folder;
    }
    
    if (mimeType != null) {
      if (mimeType!.startsWith('image/')) {
        return Icons.image;
      } else if (mimeType!.startsWith('video/')) {
        return Icons.video_file;
      } else if (mimeType!.startsWith('audio/')) {
        return Icons.audio_file;
      } else if (mimeType!.contains('pdf')) {
        return Icons.picture_as_pdf;
      } else if (mimeType!.contains('text/')) {
        return Icons.text_snippet;
      }
    }
    
    return Icons.insert_drive_file;
  }
}

@JsonSerializable()
class BrowseResponse {
  @JsonKey(name: 'current_path')
  final String currentPath;
  @JsonKey(name: 'parent_path')
  final String? parentPath;
  final List<FileItem> items;

  const BrowseResponse({
    required this.currentPath,
    this.parentPath,
    required this.items,
  });

  factory BrowseResponse.fromJson(Map<String, dynamic> json) =>
      _$BrowseResponseFromJson(json);

  Map<String, dynamic> toJson() => _$BrowseResponseToJson(this);
}
