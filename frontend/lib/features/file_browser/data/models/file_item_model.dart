import 'package:json_annotation/json_annotation.dart';
import '../../domain/entities/file_item_entity.dart';

/// 文件项数据模型
/// 
/// 用于JSON序列化和反序列化的数据传输对象（DTO）
/// 继承自领域实体，添加了JSON处理能力
@JsonSerializable()
class FileItemModel extends FileItemEntity {
  /// 创建文件项模型
  const FileItemModel({
    required String name,
    required String path,
    required bool isDirectory,
    int? size,
    DateTime? modifiedTime,
    String? mimeType,
  }) : super(
          name: name,
          path: path,
          isDirectory: isDirectory,
          size: size,
          modifiedTime: modifiedTime,
          mimeType: mimeType,
        );
  
  /// 从JSON创建文件项模型
  factory FileItemModel.fromJson(Map<String, dynamic> json) {
    return FileItemModel(
      name: json['name'] as String,
      path: json['path'] as String,
      isDirectory: json['is_directory'] as bool,
      size: json['size'] as int?,
      modifiedTime: json['modified_time'] != null 
          ? DateTime.parse(json['modified_time'] as String)
          : null,
      mimeType: json['mime_type'] as String?,
    );
  }
  
  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'path': path,
      'is_directory': isDirectory,
      'size': size,
      'modified_time': modifiedTime?.toIso8601String(),
      'mime_type': mimeType,
    };
  }
  
  /// 从领域实体创建模型
  factory FileItemModel.fromEntity(FileItemEntity entity) {
    return FileItemModel(
      name: entity.name,
      path: entity.path,
      isDirectory: entity.isDirectory,
      size: entity.size,
      modifiedTime: entity.modifiedTime,
      mimeType: entity.mimeType,
    );
  }
  
  /// 转换为领域实体
  FileItemEntity toEntity() {
    return FileItemEntity(
      name: name,
      path: path,
      isDirectory: isDirectory,
      size: size,
      modifiedTime: modifiedTime,
      mimeType: mimeType,
    );
  }
  
  /// 创建副本并更新指定字段
  @override
  FileItemModel copyWith({
    String? name,
    String? path,
    bool? isDirectory,
    int? size,
    DateTime? modifiedTime,
    String? mimeType,
  }) {
    return FileItemModel(
      name: name ?? this.name,
      path: path ?? this.path,
      isDirectory: isDirectory ?? this.isDirectory,
      size: size ?? this.size,
      modifiedTime: modifiedTime ?? this.modifiedTime,
      mimeType: mimeType ?? this.mimeType,
    );
  }
}
