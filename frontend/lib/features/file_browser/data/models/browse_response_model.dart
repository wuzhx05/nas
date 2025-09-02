import 'package:json_annotation/json_annotation.dart';
import '../../domain/entities/browse_response_entity.dart';
import 'file_item_model.dart';

/// 浏览响应数据模型
/// 
/// 用于JSON序列化和反序列化的数据传输对象（DTO）
/// 不继承自领域实体，而是作为独立的数据模型
@JsonSerializable()
class BrowseResponseModel {
  /// 当前路径
  @JsonKey(name: 'current_path')
  final String currentPath;
  
  /// 父级路径
  @JsonKey(name: 'parent_path')
  final String? parentPath;
  
  /// 文件项列表
  final List<FileItemModel> items;
  
  /// 创建浏览响应模型
  const BrowseResponseModel({
    required this.currentPath,
    this.parentPath,
    required this.items,
  });
  
  /// 从JSON创建浏览响应模型
  factory BrowseResponseModel.fromJson(Map<String, dynamic> json) {
    final itemsJson = json['items'] as List<dynamic>;
    final items = itemsJson
        .map((item) => FileItemModel.fromJson(item as Map<String, dynamic>))
        .toList();
    
    return BrowseResponseModel(
      currentPath: json['current_path'] as String,
      parentPath: json['parent_path'] as String?,
      items: items,
    );
  }
  
  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'current_path': currentPath,
      'parent_path': parentPath,
      'items': items.map((item) => item.toJson()).toList(),
    };
  }
  
  /// 从领域实体创建模型
  factory BrowseResponseModel.fromEntity(BrowseResponseEntity entity) {
    final itemModels = entity.items
        .map((item) => FileItemModel.fromEntity(item))
        .toList();
    
    return BrowseResponseModel(
      currentPath: entity.currentPath,
      parentPath: entity.parentPath,
      items: itemModels,
    );
  }
  
  /// 转换为领域实体
  BrowseResponseEntity toEntity() {
    final itemEntities = items
        .map((item) => item.toEntity())
        .toList();
    
    return BrowseResponseEntity(
      currentPath: currentPath,
      parentPath: parentPath,
      items: itemEntities,
    );
  }
  
  /// 创建副本并更新指定字段
  BrowseResponseModel copyWith({
    String? currentPath,
    String? parentPath,
    List<FileItemModel>? items,
  }) {
    return BrowseResponseModel(
      currentPath: currentPath ?? this.currentPath,
      parentPath: parentPath ?? this.parentPath,
      items: items ?? this.items,
    );
  }
}
