import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/date_utils.dart';
import '../../domain/entities/file_item_entity.dart';
import '../screens/photo_viewer_screen.dart';

/// 文件项组件
/// 
/// 展示单个文件或目录的信息，包括图标、名称、大小、修改时间等
class FileItemWidget extends StatelessWidget {
  /// 文件项实体
  final FileItemEntity item;
  
  /// 点击回调
  final VoidCallback? onTap;
  
  /// 双击回调
  final VoidCallback? onDoubleTap;
  
  /// 长按回调
  final VoidCallback? onLongPress;

  /// 是否显示详细信息
  final bool showDetails;
  
  /// 是否选中
  final bool isSelected;

  /// 选择模式状态
  final bool isSelectionMode;

  /// 选择回调
  final ValueChanged<bool?>? onSelected;

  /// 更多操作回调
  final VoidCallback? onMoreTap;

  /// 创建文件项组件
  const FileItemWidget({
    super.key,
    required this.item,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onMoreTap,
    this.showDetails = true,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.onSelected,
  });
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: Numbers.smallPadding,
        vertical: 2,
      ),
      color: isSelected ? theme.colorScheme.secondaryContainer : null,
      child: InkWell(
        onTap: () {
          if (isSelectionMode) {
            onSelected?.call(!isSelected);
            return;
          }
          if (item.isDirectory) {
            onTap?.call();
            return;
          }
          if (item.isImage) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => PhotoViewerScreen(item: item),
              ),
            );
            return;
          }
           ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Cannot open ${item.name}')),
          );
        },
        onDoubleTap: isSelectionMode ? null : onDoubleTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(Numbers.defaultBorderRadius),
        child: Padding(
          padding: const EdgeInsets.all(Numbers.defaultPadding),
          child: Row(
            children: [
              // 选框 (如果处于选择模式)
              if (isSelectionMode)
                Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: Checkbox(
                    value: isSelected,
                    onChanged: onSelected,
                  ),
                ),

              // 文件图标
              _buildIcon(theme),
              
              const SizedBox(width: Numbers.defaultPadding),
              
              // 文件信息
              Expanded(
                child: _buildFileInfo(theme),
              ),

              // 更多菜单按钮 (替代原长按功能)
              if (!isSelectionMode)
                 IconButton(
                     icon: const Icon(Icons.more_vert),
                     onPressed: onMoreTap, // 使用专门的更多操作回调
                 ),
              
              // 修改时间（如果有且需要显示详细信息）
              if (showDetails && item.modifiedTime != null && isSelectionMode) // 仅选择模式不显示时间，或调整布局
                _buildModifiedTime(theme),
            ],
          ),
        ),
      ),
    );
  }
  
  /// 构建文件图标
  Widget _buildIcon(ThemeData theme) {
    final color = item.isDirectory 
        ? theme.colorScheme.primary 
        : theme.colorScheme.onSurfaceVariant;
    
    return Icon(
      item.icon,
      size: Numbers.largeIcon,
      color: color,
    );
  }
  
  /// 构建文件信息
  Widget _buildFileInfo(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 文件名
        Text(
          item.name,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w500,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        
        // 文件大小和类型信息
        if (showDetails) ...[
          const SizedBox(height: 4),
          _buildSubtitle(theme),
        ],
      ],
    );
  }
  
  /// 构建副标题（文件大小、类型等信息）
  Widget _buildSubtitle(ThemeData theme) {
    final subtitleParts = <String>[];
    
    // 添加文件大小信息
    if (!item.isDirectory && item.size != null) {
      subtitleParts.add(item.displaySize);
    }
    
    // 添加文件类型信息
    if (!item.isDirectory && item.mimeType != null) {
      subtitleParts.add(item.mimeType!);
    } else if (item.isDirectory) {
      subtitleParts.add(Strings.rootDirectory);
    }
    
    if (subtitleParts.isEmpty) return const SizedBox.shrink();
    
    return Text(
      subtitleParts.join(' • '),
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
    );
  }
  
  /// 构建修改时间
  Widget _buildModifiedTime(ThemeData theme) {
    if (item.modifiedTime == null) return const SizedBox.shrink();
    
    final formattedDate = DateTimeUtils.formatDateTime(
      item.modifiedTime!,
      format: DateFormat.medium,
    );
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formattedDate,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        
        // 相对时间（如果是最近修改的）
        if (DateTimeUtils.isToday(item.modifiedTime!) || 
            DateTimeUtils.isYesterday(item.modifiedTime!)) ...[
          const SizedBox(height: 2),
          Text(
            DateTimeUtils.getRelativeTime(item.modifiedTime!),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ],
    );
  }
}
