import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:http/http.dart' as http;
import '../services/security_service.dart';
import '../services/connection_manager.dart';
import '../../features/file_browser/data/datasources/file_browser_remote_datasource.dart';

import '../../features/file_browser/data/repositories/file_browser_repository_impl.dart';
import '../../features/file_browser/data/repositories/download_repository_impl.dart';
import '../../features/file_browser/data/repositories/upload_repository_impl.dart';
import '../../features/file_browser/domain/repositories/file_browser_repository.dart';
import '../../features/file_browser/domain/repositories/download_repository.dart';
import '../../features/file_browser/domain/repositories/upload_repository.dart';
import '../../features/file_browser/domain/usecases/browse_files_usecase.dart';
import '../../features/file_browser/domain/usecases/check_server_health_usecase.dart';
import '../../features/file_browser/domain/usecases/download_file_usecase.dart';
import '../../features/file_browser/domain/usecases/upload_file_usecase.dart';
import '../../features/file_browser/presentation/providers/file_browser_provider.dart';
import '../../features/file_browser/presentation/providers/download_provider.dart';
import '../../features/file_browser/presentation/providers/upload_provider.dart';
import '../../features/settings/presentation/providers/settings_provider.dart';

/// 依赖注入配置类
/// 
/// 配置应用程序的依赖关系，使用Provider模式进行依赖注入
/// 遵循依赖倒置原则，确保各层之间的松耦合
class DependencyInjection {
  /// 私有构造函数
  DependencyInjection._();
  
  /// 获取所有Provider
  /// 
  /// 返回应用程序需要的所有Provider列表
  static List<SingleChildWidget> get providers {
    return [
      // 数据源
      Provider<FileBrowserRemoteDataSource>(
        create: (_) => FileBrowserRemoteDataSource(),
      ),
      
      // HTTP客户端
      Provider<http.Client>(
        create: (_) => SecurityService.instance.getHttpClient(),
      ),
      
      // 仓储
      ProxyProvider<FileBrowserRemoteDataSource, FileBrowserRepository>(
        update: (_, remoteDataSource, __) => FileBrowserRepositoryImpl(
          remoteDataSource: remoteDataSource,
        ),
      ),
      
      ProxyProvider<http.Client, DownloadRepository>(
        update: (_, httpClient, __) => DownloadRepositoryImpl(
          httpClient: httpClient,
        ),
      ),

      Provider<UploadRepository>(
        create: (_) => const UploadRepositoryImpl(),
      ),
      
      // 用例
      ProxyProvider<FileBrowserRepository, BrowseFilesUseCase>(
        update: (_, repository, __) => BrowseFilesUseCase(repository),
      ),
      
      ProxyProvider<FileBrowserRepository, CheckServerHealthUseCase>(
        update: (_, repository, __) => CheckServerHealthUseCase(repository),
      ),
      
      ProxyProvider<DownloadRepository, DownloadFileUseCase>(
        update: (_, repository, __) => DownloadFileUseCase(repository: repository),
      ),

      ProxyProvider<UploadRepository, UploadFileUseCase>(
        update: (_, repository, __) => UploadFileUseCase(repository: repository),
      ),
      
      // 状态管理
      ChangeNotifierProvider<SettingsProvider>(
        create: (_) {
          final provider = SettingsProvider();
          // 异步初始化，不阻塞UI
          provider.initialize();
          return provider;
        },
      ),
      
      // 连接管理器 - 智能选择最佳连接方式
      ChangeNotifierProvider<ConnectionManager>(
        create: (_) => ConnectionManager(),
      ),
      
      ChangeNotifierProxyProvider3<DownloadFileUseCase, BrowseFilesUseCase, SettingsProvider, DownloadProvider>(
        create: (context) => DownloadProvider(
          downloadFileUseCase: Provider.of<DownloadFileUseCase>(context, listen: false),
          browseFilesUseCase: Provider.of<BrowseFilesUseCase>(context, listen: false),
        ),
        update: (_, downloadFileUseCase, browseFilesUseCase, settingsProvider, previous) {
          final provider = previous ?? DownloadProvider(
            downloadFileUseCase: downloadFileUseCase,
            browseFilesUseCase: browseFilesUseCase,
          );
          provider.downloadFileUseCase = downloadFileUseCase;
          provider.browseFilesUseCase = browseFilesUseCase;
          provider.customDownloadPath = settingsProvider.downloadPath;
          return provider;
        },
      ),

      ChangeNotifierProxyProvider<UploadFileUseCase, UploadProvider>(
        create: (context) => UploadProvider(
          uploadFileUseCase: Provider.of<UploadFileUseCase>(context, listen: false),
        ),
        update: (_, uploadFileUseCase, previous) {
          final provider = previous ?? UploadProvider(uploadFileUseCase: uploadFileUseCase);
          provider.uploadFileUseCase = uploadFileUseCase;
          return provider;
        },
      ),
      
      ChangeNotifierProxyProvider2<BrowseFilesUseCase, CheckServerHealthUseCase, FileBrowserProvider>(
        create: (_) => FileBrowserProvider(
          browseFilesUseCase: BrowseFilesUseCase(FileBrowserRepositoryImpl(
            remoteDataSource: FileBrowserRemoteDataSource(),
          )),
          checkServerHealthUseCase: CheckServerHealthUseCase(FileBrowserRepositoryImpl(
            remoteDataSource: FileBrowserRemoteDataSource(),
          )),
        ),
        update: (_, browseFilesUseCase, checkServerHealthUseCase, previous) {
          return previous ?? FileBrowserProvider(
            browseFilesUseCase: browseFilesUseCase,
            checkServerHealthUseCase: checkServerHealthUseCase,
          );
        },
      ),
    ];
  }
}
