import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import '../../../../core/constants/app_constants.dart';
import '../providers/settings_provider.dart';

/// 设置页面
/// 
/// 用于配置服务器地址和端口号等应用设置
class SettingsScreen extends StatefulWidget {
  /// 创建设置页面
  const SettingsScreen({super.key});
  
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _serverAddressController;
  late final TextEditingController _serverPortController;
  late final TextEditingController _downloadPathController;
  final _formKey = GlobalKey<FormState>();
  
  @override
  void initState() {
    super.initState();
    final settingsProvider = context.read<SettingsProvider>();
    _serverAddressController = TextEditingController(text: settingsProvider.serverAddress);
    _serverPortController = TextEditingController(text: settingsProvider.serverPort.toString());
    _downloadPathController = TextEditingController(text: settingsProvider.downloadPath);
  }
  
  @override
  void dispose() {
    _serverAddressController.dispose();
    _serverPortController.dispose();
    _downloadPathController.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: _buildBody(),
    );
  }
  
  /// 构建应用栏
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: const Text(Strings.settings),
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
      actions: [
        Consumer<SettingsProvider>(
          builder: (context, provider, child) {
            return TextButton(
              onPressed: provider.isSaving ? null : _saveSettings,
              child: provider.isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(Strings.save),
            );
          },
        ),
        const SizedBox(width: Numbers.smallPadding),
      ],
    );
  }
  
  /// 构建页面主体
  Widget _buildBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Numbers.defaultPadding),
      child: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildServerConfigSection(),
                const SizedBox(height: Numbers.largePadding),
                _buildConnectionTestSection(),
                const SizedBox(height: Numbers.largePadding),
                _buildActionsSection(),
              ],
            ),
          ),
        ),      ),
    );
  }
  
  /// 构建服务器配置部分
  Widget _buildServerConfigSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Numbers.defaultPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Strings.serverConfiguration,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: Numbers.defaultPadding),
            
            // 服务器地址输入框
            TextFormField(
              controller: _serverAddressController,
              decoration: const InputDecoration(
                labelText: Strings.serverAddress,
                hintText: Strings.serverAddressHint,
                helperText: Strings.serverAddressHelper,
                prefixIcon: Icon(Icons.computer),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final provider = context.read<SettingsProvider>();
                return provider.validateServerAddress(value ?? '');
              },
              onChanged: (value) {
                final provider = context.read<SettingsProvider>();
                provider.updateServerAddress(value);
              },
            ),
            
            const SizedBox(height: Numbers.defaultPadding),
            
            // 服务器端口输入框
            TextFormField(
              controller: _serverPortController,
              decoration: const InputDecoration(
                labelText: Strings.serverPort,
                hintText: Strings.serverPortHint,
                helperText: Strings.serverPortHelper,
                prefixIcon: Icon(Icons.settings_ethernet),
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              validator: (value) {
                final provider = context.read<SettingsProvider>();
                return provider.validateServerPort(value ?? '');
              },
              onChanged: (value) {
                final port = int.tryParse(value);
                if (port != null) {
                  final provider = context.read<SettingsProvider>();
                  provider.updateServerPort(port);
                }
              },
            ),
            
            const SizedBox(height: Numbers.defaultPadding),
            
            // 下载路径输入框
            TextFormField(
              controller: _downloadPathController,
              decoration: const InputDecoration(
                labelText: Strings.downloadPath,
                hintText: Strings.downloadPathHint,
                helperText: Strings.downloadPathHelper,
                prefixIcon: Icon(Icons.folder),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final provider = context.read<SettingsProvider>();
                return provider.validateDownloadPath(value ?? '');
              },
              onChanged: (value) {
                final provider = context.read<SettingsProvider>();
                provider.updateDownloadPath(value);
              },
            ),
          ],
        ),
      ),
    );
  }
  
  /// 构建连接测试部分
  Widget _buildConnectionTestSection() {
    return Consumer<SettingsProvider>(
      builder: (context, provider, child) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(Numbers.defaultPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Strings.connectionTest,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: Numbers.defaultPadding),
                
                // 当前配置显示
                Container(
                  // width: double.infinity,
                  padding: const EdgeInsets.all(Numbers.smallPadding),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(Numbers.defaultBorderRadius),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Strings.currentConfiguration,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: Numbers.smallPadding),
                      Text(
                        '${Strings.serverUrl}: ${provider.serverUrl}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: Numbers.defaultPadding),
                
                // 测试连接按钮
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _testConnection,
                    icon: const Icon(Icons.wifi_find),
                    label: const Text(Strings.testConnection),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
  
  /// 构建操作按钮部分
  Widget _buildActionsSection() {
    return Column(
      children: [
        // 重置按钮
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _resetToDefaults,
            icon: const Icon(Icons.restore),
            label: const Text(Strings.resetToDefaults),
          ),
        ),
      ],
    );
  }
  
  /// 保存设置
  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    
    final provider = context.read<SettingsProvider>();
    final success = await provider.saveSettings();
    
    if (!mounted) return;
    
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(Strings.settingsSaved),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
      
      // 保存成功后返回上一页
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(Strings.settingsSaveFailed),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 3),
        ),
      );
    }
  }
  
  /// 测试连接
  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(Strings.pleaseFixErrors),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    // 显示测试进度
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: Numbers.defaultPadding),
            Text(Strings.testingConnection),
          ],
        ),
      ),
    );
    
    try {
      // 使用当前输入框的配置进行健康检查
      final serverAddress = _serverAddressController.text.trim();
      final serverPort = int.tryParse(_serverPortController.text.trim()) ?? 80;
      
      // 构建健康检查URL
      final scheme = serverPort == 443 ? 'https' : 'http';
      final url = Uri.parse('$scheme://$serverAddress:$serverPort/health');
      
      // 发送HTTP请求，设置超时时间
      final response = await http.get(url).timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          throw Exception('连接超时');
        },
      );
      
      if (!mounted) return;
      Navigator.of(context).pop(); // 关闭进度对话框
      
      // 根据响应状态显示结果
      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;
      
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(Strings.connectionTestResult),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSuccess ? Icons.check_circle : Icons.warning,
                color: isSuccess ? Colors.green : Colors.orange,
                size: 48,
              ),
              const SizedBox(height: Numbers.defaultPadding),
              Text(
                isSuccess 
                  ? '${Strings.connectionSuccessful}\n$url\n状态码: ${response.statusCode}'
                  : '服务器响应异常\n$url\n状态码: ${response.statusCode}',
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(Strings.close),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); // 关闭进度对话框
      
      // 显示错误
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(Strings.connectionTestResult),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error,
                color: Colors.red,
                size: 48,
              ),
              const SizedBox(height: Numbers.defaultPadding),
              Text(
                '${Strings.connectionFailed}\n${e.toString()}',
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(Strings.close),
            ),
          ],
        ),
      );
    }
  }
  
  /// 重置为默认设置
  void _resetToDefaults() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(Strings.resetToDefaults),
        content: const Text(Strings.resetConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(Strings.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              
              final provider = context.read<SettingsProvider>();
              provider.resetToDefaults();
              
              // 更新输入框
              _serverAddressController.text = provider.serverAddress;
              _serverPortController.text = provider.serverPort.toString();
              _downloadPathController.text = provider.downloadPath;
              
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(Strings.settingsReset),
                  duration: Duration(seconds: 2),
                ),
              );
            },
            child: const Text(Strings.reset),
          ),
        ],
      ),
    );
  }
}
