import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';

/// 错误显示组件
/// 
/// 统一的错误信息展示组件，支持不同类型的错误显示
class ErrorDisplayWidget extends StatelessWidget {
  /// 错误消息
  final String message;
  
  /// 错误类型
  final ErrorType type;
  
  /// 重试回调
  final VoidCallback? onRetry;
  
  /// 关闭回调
  final VoidCallback? onDismiss;
  
  /// 创建错误显示组件
  const ErrorDisplayWidget({
    super.key,
    required this.message,
    this.type = ErrorType.generic,
    this.onRetry,
    this.onDismiss,
  });
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Numbers.largePadding),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 错误图标
            Icon(
              _getErrorIcon(),
              size: Numbers.extraLargeIcon,
              color: _getErrorColor(theme),
            ),
            
            const SizedBox(height: Numbers.defaultPadding),
            
            // 错误标题
            Text(
              _getErrorTitle(),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            
            const SizedBox(height: Numbers.smallPadding),
            
            // 错误消息
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
            ),
            
            const SizedBox(height: Numbers.largePadding),
            
            // 操作按钮
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 关闭按钮
                if (onDismiss != null) ...[
                  ElevatedButton.icon(
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close),
                    label: const Text(Strings.dismiss),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.surfaceContainerHighest,
                      foregroundColor: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  
                  if (onRetry != null) const SizedBox(width: Numbers.defaultPadding),
                ],
                
                // 重试按钮
                if (onRetry != null)
                  ElevatedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text(Strings.retry),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  /// 获取错误图标
  IconData _getErrorIcon() {
    switch (type) {
      case ErrorType.network:
        return Icons.wifi_off;
      case ErrorType.server:
        return Icons.cloud_off;
      case ErrorType.notFound:
        return Icons.search_off;
      case ErrorType.permission:
        return Icons.lock;
      case ErrorType.generic:
        return Icons.error_outline;
    }
  }
  
  /// 获取错误颜色
  Color _getErrorColor(ThemeData theme) {
    switch (type) {
      case ErrorType.network:
        return Colors.orange.shade400;
      case ErrorType.server:
        return Colors.red.shade400;
      case ErrorType.notFound:
        return Colors.blue.shade400;
      case ErrorType.permission:
        return Colors.amber.shade400;
      case ErrorType.generic:
        return theme.colorScheme.error;
    }
  }
  
  /// 获取错误标题
  String _getErrorTitle() {
    switch (type) {
      case ErrorType.network:
        return Strings.networkError;
      case ErrorType.server:
        return Strings.connectionError;
      case ErrorType.notFound:
        return '未找到内容';
      case ErrorType.permission:
        return '权限不足';
      case ErrorType.generic:
        return Strings.loadingFilesError;
    }
  }
}

/// 错误类型枚举
enum ErrorType {
  /// 通用错误
  generic,
  /// 网络错误
  network,
  /// 服务器错误
  server,
  /// 未找到错误
  notFound,
  /// 权限错误
  permission,
}
