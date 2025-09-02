import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';

/// 面包屑导航组件
/// 
/// 显示当前路径并支持快速导航到上级目录
class BreadcrumbNavigation extends StatelessWidget {
  /// 路径段列表
  final List<String> pathSegments;
  
  /// 导航回调
  final Function(List<String>) onNavigate;
  
  /// 创建面包屑导航组件
  const BreadcrumbNavigation({
    super.key,
    required this.pathSegments,
    required this.onNavigate,
  });
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Numbers.defaultPadding,
        vertical: Numbers.smallPadding,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline.withValues(alpha: 0.2),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // 根目录按钮
            _buildRootButton(theme),
            
            // 路径段
            ...pathSegments.asMap().entries.map((entry) {
              final index = entry.key;
              final segment = entry.value;
              return _buildPathSegment(
                theme,
                segment,
                index,
                pathSegments.length,
              );
            }),
          ],
        ),
      ),
    );
  }
  
  /// 构建根目录按钮
  Widget _buildRootButton(ThemeData theme) {
    final isActive = pathSegments.isEmpty;
    
    return InkWell(
      onTap: () => onNavigate([]),
      borderRadius: BorderRadius.circular(Numbers.smallBorderRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Numbers.smallPadding,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: isActive 
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.8)
              : null,
          borderRadius: BorderRadius.circular(Numbers.smallBorderRadius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.home,
              size: Numbers.defaultIcon - 4,
              color: isActive 
                  ? theme.colorScheme.onPrimaryContainer
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              Strings.rootDirectory,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isActive 
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  /// 构建路径段
  Widget _buildPathSegment(
    ThemeData theme,
    String segment,
    int index,
    int totalSegments,
  ) {
    final isLast = index == totalSegments - 1;
    final segmentsUpToHere = pathSegments.sublist(0, index + 1);
    
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 分隔符箭头
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(
            Icons.chevron_right,
            size: Numbers.defaultIcon - 4,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          ),
        ),
        
        // 路径段按钮
        InkWell(
          onTap: isLast ? null : () => onNavigate(segmentsUpToHere),
          borderRadius: BorderRadius.circular(Numbers.smallBorderRadius),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Numbers.smallPadding,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: isLast 
                  ? theme.colorScheme.primaryContainer.withValues(alpha: 0.8)
                  : null,
              borderRadius: BorderRadius.circular(Numbers.smallBorderRadius),
            ),
            child: Text(
              segment,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isLast 
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: isLast ? FontWeight.bold : FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}
