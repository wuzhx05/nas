import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/connection_manager.dart';

/// 连接状态指示器组件
/// 
/// 显示服务器连接状态和连接模式（局域网/IPv6/中转）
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
    
    if (!isConnected) {
      return _buildChip(
        context,
        icon: Icons.cloud_off,
        text: Strings.disconnected,
        backgroundColor: Colors.red.shade100,
        foregroundColor: Colors.red.shade700,
      );
    }
    
    return Consumer<ConnectionManager>(
      builder: (context, cm, child) {
        final IconData icon;
        final String text;
        final Color backgroundColor;
        final Color foregroundColor;
        
        switch (cm.currentMode) {
          case ConnectionMode.lan:
            icon = Icons.wifi;
            text = Strings.connectionModeLan;
            backgroundColor = Colors.green.shade100;
            foregroundColor = Colors.green.shade700;
          case ConnectionMode.ipv6:
            icon = Icons.language;
            text = Strings.connectionModeIpv6;
            backgroundColor = Colors.blue.shade100;
            foregroundColor = Colors.blue.shade700;
          case ConnectionMode.relay:
            icon = Icons.cloud;
            text = Strings.connectionModeRelay;
            backgroundColor = Colors.orange.shade100;
            foregroundColor = Colors.orange.shade700;
          case ConnectionMode.unknown:
            icon = cm.isEvaluating ? Icons.sync : Icons.cloud_done;
            text = cm.isEvaluating ? Strings.connectionModeUnknown : Strings.connected;
            backgroundColor = Colors.green.shade100;
            foregroundColor = Colors.green.shade700;
        }
        
        final latencyText = cm.latencyMs > 0 ? ' ${cm.latencyMs}ms' : '';

        return GestureDetector(
          onTap: () => _showConnectionDetails(context, cm),
          child: _buildChip(
            context,
            icon: icon,
            text: '$text$latencyText',
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            isLoading: cm.isEvaluating,
          ),
        );
      },
    );
  }

  Widget _buildChip(
    BuildContext context, {
    required IconData icon,
    required String text,
    required Color backgroundColor,
    required Color foregroundColor,
    bool isLoading = false,
  }) {
    final theme = Theme.of(context);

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
          if (isLoading)
            SizedBox(
              width: Numbers.smallIcon,
              height: Numbers.smallIcon,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foregroundColor,
              ),
            )
          else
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

  /// 显示连接详情弹窗
  void _showConnectionDetails(BuildContext context, ConnectionManager cm) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('连接详情'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _detailRow('当前模式', cm.modeDisplayName),
                _detailRow('延迟', cm.latencyMs > 0 ? '${cm.latencyMs}ms' : '未测量'),
                _detailRow('连接地址', cm.effectiveBaseUrl),
                if (cm.serverNetworkInfo != null) ...[
                  const Divider(),
                  Text('服务器: ${cm.serverNetworkInfo!.hostname}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  if (cm.serverNetworkInfo!.ipv6Addresses.isNotEmpty) ...[
                    const Text('IPv6 地址:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    for (final addr in cm.serverNetworkInfo!.ipv6Addresses)
                      Text('  $addr', style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
                  ],
                  if (cm.serverNetworkInfo!.ipv4Addresses.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    const Text('LAN 地址:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    for (final addr in cm.serverNetworkInfo!.ipv4Addresses)
                      Text('  $addr', style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
                  ],
                ],
                if (cm.lastResultsSummary.isNotEmpty) ...[
                  const Divider(),
                  const Text('候选测试结果:', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  for (final r in cm.lastResultsSummary)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '${r['success'] ? "✓" : "✗"} ${r['mode']} ${r['latencyMs']}ms',
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: r['success'] ? Colors.green.shade700 : Colors.red.shade400,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                cm.reevaluate();
              },
              child: const Text('重新检测'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text('$label:', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
