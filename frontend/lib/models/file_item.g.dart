// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'file_item.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

FileItem _$FileItemFromJson(Map<String, dynamic> json) => FileItem(
      name: json['name'] as String,
      path: json['path'] as String,
      isDirectory: json['is_directory'] as bool,
      size: (json['size'] as num?)?.toInt(),
      modifiedTime: json['modified_time'] as String?,
      mimeType: json['mime_type'] as String?,
    );

Map<String, dynamic> _$FileItemToJson(FileItem instance) => <String, dynamic>{
      'name': instance.name,
      'path': instance.path,
      'is_directory': instance.isDirectory,
      'size': instance.size,
      'modified_time': instance.modifiedTime,
      'mime_type': instance.mimeType,
    };

BrowseResponse _$BrowseResponseFromJson(Map<String, dynamic> json) =>
    BrowseResponse(
      currentPath: json['current_path'] as String,
      parentPath: json['parent_path'] as String?,
      items: (json['items'] as List<dynamic>)
          .map((e) => FileItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$BrowseResponseToJson(BrowseResponse instance) =>
    <String, dynamic>{
      'current_path': instance.currentPath,
      'parent_path': instance.parentPath,
      'items': instance.items,
    };
