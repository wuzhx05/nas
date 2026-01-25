import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'config/app_config.dart';
import 'core/constants/app_constants.dart';
import 'core/di/dependency_injection.dart';
import 'core/services/security_service.dart';
import 'features/file_browser/presentation/screens/file_browser_screen.dart';

/// 应用程序入口点
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SecurityService.instance.initialize();
  runApp(const NasFileBrowserApp());
}

/// NAS文件浏览器应用
/// 
/// 应用程序的根组件，配置主题、路由和依赖注入
class NasFileBrowserApp extends StatelessWidget {
  /// 创建NAS文件浏览器应用
  const NasFileBrowserApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: DependencyInjection.providers,
      child: MaterialApp(
        title: AppConfig.instance.appInfo.appName,
        theme: _buildTheme(),
        home: const FileBrowserScreen(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
  
  /// 构建应用主题
  /// 
  /// 返回Material 3设计规范的主题配置
  ThemeData _buildTheme() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.blue,
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Numbers.defaultBorderRadius),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Numbers.defaultBorderRadius),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: Numbers.defaultPadding,
            vertical: Numbers.smallPadding,
          ),
        ),
      ),
    );
  }
}
