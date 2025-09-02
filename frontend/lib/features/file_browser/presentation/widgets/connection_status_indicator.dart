import 'package:flutter/material.dart';
import '../../../../core/constants/app_constants.dart';

/// 连接状态指示器组件
/// 
/// 显示服务器连接状态的指示器
class ConnectionStatusIndicator extends StatelessWidget {
  /// 是否已连接
  final bool isConnected;
  
  /// 是否显示文本
  final bool showText;
  
  /// 创建连接状态指示器组件
  const ConnectionStatusIndicator({
    super.key,
    required this.isConnected,
    this.showText = true,
  });
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    final backgroundColor = isConnected 
        ? Colors.green.shade100
        : Colors.red.shade100;
    
    final foregroundColor = isConnected 
        ? Colors.green.shade700
        : Colors.red.shade700;
    
    final icon = isConnected 
        ? Icons.cloud_done
        : Icons.cloud_off;
    
    final text = isConnected 
        ? Strings.connected
        : Strings.disconnected;
    
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Numbers.smallPadding,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(Numbers.largeBorderRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: Numbers.smallIcon,
            color: foregroundColor,
          ),
          
          if (showText) ...[
            const SizedBox(width: 4),
            Text(
              text,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
