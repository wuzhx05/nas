import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/connection_manager.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../providers/file_browser_provider.dart';
import '../providers/download_provider.dart';
import '../providers/upload_provider.dart';
import '../widgets/breadcrumb_navigation.dart';
import '../widgets/connection_status_indicator.dart';
import '../widgets/error_display_widget.dart';
import '../widgets/file_item_widget.dart';
import '../widgets/file_grid_item_widget.dart';
import 'transfer_list_screen.dart';
import 'photo_viewer_screen.dart';
import '../../domain/entities/file_item_entity.dart';


/// 文件浏览器主屏幕
/// 
/// 应用的主界面，展示文件列表和相关操作
class FileBrowserScreen extends StatefulWidget {
  /// 创建文件浏览器主屏幕
  const FileBrowserScreen({super.key});
  
  @override
  State<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends State<FileBrowserScreen> {
  @override
  void initState() {
    super.initState();
    // 在组件初始化完成后进行初始化操作
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeFileBrowser();
    });
  }
  
  /// 初始化文件浏览器
  Future<void> _initializeFileBrowser() async {
    // 确保SettingsProvider已初始化
    final settingsProvider = context.read<SettingsProvider>();
    if (!settingsProvider.isInitialized) {
      await settingsProvider.initialize();
    }
    
    if (!mounted) return;
    
    final provider = context.read<FileBrowserProvider>();
    
    // 检查服务器连接状态
    await provider.checkServerConnection();
    
    // 如果服务器已连接，开始浏览根目录
    if (provider.isServerConnected) {
      await provider.browseDirectory();
      
      // 启动智能连接管理器，自动发现最佳连接方式
      if (mounted) {
        final connectionManager = context.read<ConnectionManager>();
        connectionManager.initialize();
      }
    }
  }
  
  /// 导航到设置页面
  Future<void> _navigateToSettings() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => const SettingsScreen(),
      ),
    );
    
    // 如果设置被修改了，重新初始化文件浏览器
    if (result == true && mounted) {
      await _initializeFileBrowser();
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: Consumer<FileBrowserProvider>(
        builder: (context, provider, child) {
          // 如果服务器未连接，显示连接错误页面
          if (!provider.isServerConnected) {
            return _buildConnectionError(provider);
          }
          
          // 如果正在加载，显示加载指示器
          if (provider.isLoading) {
            return _buildLoadingIndicator();
          }
          
          // 如果有错误，显示错误页面
          if (provider.error != null) {
            return _buildErrorPage(provider);
          }
          
          // 显示正常的文件列表
          return _buildFileList(provider);
        },
      ),
    );
  }
  
  /// 构建应用栏
  PreferredSizeWidget _buildAppBar() {
    // 监听 Provider 以切换 AppBar 模式
    return PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Consumer<FileBrowserProvider>(
          builder: (context, provider, child) {
            if (provider.isSelectionMode) {
                return AppBar(
                    leading: IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => provider.clearSelection(),
                    ),
                    title: Text('已选择 ${provider.selectedPaths.length} 项'),
                    actions: [
                        IconButton(
                            icon: Icon(
                                provider.selectedPaths.length == provider.items.length
                                    ? Icons.deselect
                                    : Icons.select_all
                            ),
                            tooltip: provider.selectedPaths.length == provider.items.length ? '取消全选' : '全选',
                            onPressed: () => provider.toggleSelectAll(),
                        ),
                        IconButton(
                            icon: const Icon(Icons.download),
                            tooltip: '下载选中',
                            onPressed: () {
                                _downloadSelectedFiles(provider);
                            },
                        ),
                    ],
                    backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                );
            }
            
            return AppBar(
              title: const Text(Strings.fileBrowser),
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
              actions: [
                // 连接状态指示器
                ConnectionStatusIndicator(
                  isConnected: provider.isServerConnected,
                ),

                IconButton(
                  icon: Icon(
                    Icons.file_upload,
                    color: provider.isServerConnected &&
                            !provider.isLoading &&
                            provider.isCurrentDirWritable
                        ? null  // default theme colour
                        : Theme.of(context).disabledColor,
                  ),
                  tooltip: provider.isCurrentDirWritable
                      ? Strings.upload
                      : '当前目录不可写（无上传权限）',
                  onPressed: provider.isServerConnected &&
                          !provider.isLoading &&
                          provider.isCurrentDirWritable
                      ? () => _startUpload(provider)
                      : null,
                ),
                
                // 视图切换按钮
                IconButton(
                  icon: Icon(provider.isGridView ? Icons.view_list : Icons.grid_view),
                  onPressed: () => provider.toggleViewMode(),
                  tooltip: provider.isGridView ? "列表视图" : "网格视图",
                ),

                // 更多菜单 (放置较少使用的功能)
                PopupMenuButton<String>(
                  tooltip: '更多选项',
                  onSelected: (value) {
                    switch (value) {
                      case 'refresh':
                        if (!provider.isLoading) provider.refresh();
                        break;
                      case 'up':
                        if (provider.canGoUp && !provider.isLoading) provider.navigateUp();
                        break;
                      case 'transfers':
                         Navigator.of(context).push(
                           MaterialPageRoute(builder: (_) => const TransferListScreen())
                        );
                        break;
                      case 'settings':
                        _navigateToSettings();
                        break;
                    }
                  },
                  itemBuilder: (BuildContext context) {
                    return [
                      PopupMenuItem<String>(
                        value: 'refresh',
                        enabled: !provider.isLoading,
                        child: const Row(
                          children: [
                            Icon(Icons.refresh),
                            SizedBox(width: 8),
                            Text(Strings.refresh),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'up',
                        enabled: provider.canGoUp && !provider.isLoading,
                        child: const Row(
                          children: [
                            Icon(Icons.arrow_upward),
                            SizedBox(width: 8),
                            Text(Strings.goUp),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem<String>(
                        value: 'transfers',
                        child: Row(
                          children: [
                            const Icon(Icons.sync_alt),
                            const SizedBox(width: 8),
                            Text(Strings.transfers),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'settings',
                        child: Row(
                          children: [
                            const Icon(Icons.settings),
                            const SizedBox(width: 8),
                            Text(Strings.settings),
                          ],
                        ),
                      ),
                    ];
                  },
                ),
            ],
            );
          },
        ),
    );
  }
  
  /// 构建连接错误页面
  Widget _buildConnectionError(FileBrowserProvider provider) {
    return ErrorDisplayWidget(
      message: '${Strings.serverNotRunning}\n\nAPI URL: ${provider.browseFilesUseCase.repository.getCurrentApiUrl()}',
      type: ErrorType.server,
      onRetry: () => _initializeFileBrowser(),
    );
  }
  
  /// 构建加载指示器
  Widget _buildLoadingIndicator() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: Numbers.defaultPadding),
          Text(Strings.loading),
        ],
      ),
    );
  }
  
  /// 构建错误页面
  Widget _buildErrorPage(FileBrowserProvider provider) {
    return ErrorDisplayWidget(
      message: provider.error!,
      type: ErrorType.network,
      onRetry: () => provider.retry(),
      onDismiss: () => provider.clearError(),
    );
  }
  
  /// 构建文件列表
  Widget _buildFileList(FileBrowserProvider provider) {
    return Column(
      children: [
        // 面包屑导航
        Align(
          alignment: Alignment.centerLeft,
          child: BreadcrumbNavigation(
            pathSegments: provider.pathSegments,
            onNavigate: (segments) => provider.navigateToPath(segments),
          ),
        ),
        
        // 文件列表内容
        Expanded(
          child: provider.items.isEmpty
              ? _buildEmptyState()
              : (provider.isGridView 
                  ? _buildFileGridView(provider) 
                  : _buildFileListView(provider)),
        ),
      ],
    );
  }
  
  /// 构建空状态显示
  Widget _buildEmptyState() {
    final theme = Theme.of(context);
    
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.folder_open,
            size: Numbers.extraLargeIcon,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: Numbers.defaultPadding),
          Text(
            Strings.noFilesFound,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
  
  /// 构建文件网格视图
  Widget _buildFileGridView(FileBrowserProvider provider) {
    return GridView.builder(
      padding: const EdgeInsets.all(Numbers.smallPadding),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200, // 每个网格最大宽度200，自动计算列数
        childAspectRatio: 0.8, 
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: provider.items.length,
      itemBuilder: (context, index) {
        final item = provider.items[index];
        final isSelected = provider.selectedPaths.contains(item.path);
        
        return FileGridItemWidget(
          item: item,
          isSelected: isSelected,
          isSelectionMode: provider.isSelectionMode,
          onSelected: (val) {
             provider.toggleSelection(item.path);
          },
          onDoubleTap: item.isDirectory
              ? () {
                   provider.navigateToDirectory(item.path);
                }
              : null,
          onTap: () {
            if (provider.isSelectionMode) {
              provider.toggleSelection(item.path);
              return;
            }
            if (item.isDirectory) {
              provider.navigateToDirectory(item.path);
              return;
            }
            if (item.isImage) {
              _openGallery(context, provider, item);
            }
          },
          onLongPress: () {
            if (!provider.isSelectionMode) {
                provider.toggleSelection(item.path);
            }
          },
        );
      },
    );
  }

  /// 构建文件列表视图
  Widget _buildFileListView(FileBrowserProvider provider) {
    return ListView.builder(
      padding: const EdgeInsets.all(Numbers.smallPadding),
      itemCount: provider.items.length,
      itemBuilder: (context, index) {
        final item = provider.items[index];
        final isSelected = provider.selectedPaths.contains(item.path);
        
        return FileItemWidget(
          item: item,
          isSelected: isSelected,
          isSelectionMode: provider.isSelectionMode,
          onSelected: (val) {
             provider.toggleSelection(item.path);
          },
          onDoubleTap: item.isDirectory
              ? () {
                  provider.navigateToDirectory(item.path);
                }
              : null,
          onTap: () {
            // 如果在选择模式，单击也是切换选择
            if (provider.isSelectionMode) {
              provider.toggleSelection(item.path);
              return;
            }
            if (item.isDirectory) {
              provider.navigateToDirectory(item.path);
              return;
            }
            if (item.isImage) {
              _openGallery(context, provider, item);
            }
          },
          onMoreTap: () {
             _showItemContextMenu(context, item);
          },
          onLongPress: () {
            // 进入选择模式并选中当前项
            if (!provider.isSelectionMode) {
                provider.toggleSelection(item.path);
            }
          },
        );
      },
    );
  }
  
  void _openGallery(BuildContext context, FileBrowserProvider provider, FileItemEntity currentItem) {
    final images = provider.items.where((e) => e.isImage).toList();
    final initialIndex = images.indexOf(currentItem);

    if (initialIndex != -1) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PhotoViewerScreen(
            galleryItems: images,
            initialIndex: initialIndex,
          ),
        ),
      );
    }
  }

  /// 显示文件项上下文菜单
  void _showItemContextMenu(BuildContext context, dynamic item) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(Numbers.defaultPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.info),
                title: const Text('详细信息'),
                onTap: () {
                  Navigator.pop(context);
                  _showItemDetails(context, item);
                },
              ),
              if (!item.isDirectory) ...[
                ListTile(
                  leading: const Icon(Icons.download),
                  title: const Text(Strings.download),
                  onTap: () {
                    Navigator.pop(context);
                    _downloadFile(item);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }
  
  /// 显示文件项详细信息
  void _showItemDetails(BuildContext context, dynamic item) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(item.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow('路径', item.path),
              _buildDetailRow('类型', item.isDirectory ? '目录' : '文件'),
              if (!item.isDirectory && item.size != null)
                _buildDetailRow('大小', item.displaySize),
              if (item.modifiedTime != null)
                _buildDetailRow('修改时间', item.modifiedTime.toString()),
              if (item.mimeType != null)
                _buildDetailRow('MIME类型', item.mimeType!),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(Strings.close),
            ),
          ],
        );
      },
    );
  }
  
  /// 构建详细信息行
  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: Text(value),
          ),
        ],
      ),
    );
  }
  
  /// 下载文件
  /// 
  /// [item] 要下载的文件项
  Future<void> _downloadFile(dynamic item) async {
    final downloadProvider = context.read<DownloadProvider>();
    
    // 显示下载开始的消息
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('开始下载: ${item.name}'),
          action: SnackBarAction(
            label: '查看',
            onPressed: () {
               Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const TransferListScreen())
               );
            },
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    
    try {
      // 开始下载任务 (后台运行)
      if (item.isDirectory) {
          await downloadProvider.downloadDirectory(item.path, folderName: item.name);
      } else {
          await downloadProvider.startDownload(item.path, fileName: item.name);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${Strings.downloadFailed}: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  Future<void> _downloadSelectedFiles(FileBrowserProvider provider) async {
      final selectedPaths = provider.selectedPaths;
      if (selectedPaths.isEmpty) return;
      
      final downloadProvider = context.read<DownloadProvider>();
      final itemsToDownload = provider.items.where((i) => selectedPaths.contains(i.path)).toList();
      
      // Clear selection mode
      provider.clearSelection();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('开始下载 ${itemsToDownload.length} 个任务'),
                action: SnackBarAction(
                    label: '查看',
                    onPressed: () {
                        Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const TransferListScreen())
                        );
                    },
                ),
            )
        );
      }
      
      for (var item in itemsToDownload) {
          try {
             if (item.isDirectory) {
                 await downloadProvider.downloadDirectory(item.path, folderName: item.name);
             } else {
                 await downloadProvider.startDownload(item.path, fileName: item.name);
             } 
          } catch(e) {
              print("Error starting batch download for ${item.name}: $e");
          }
      }
  }

  Future<void> _startUpload(FileBrowserProvider provider) async {
    final uploadProvider = context.read<UploadProvider>();
    final targetPath = provider.currentPath.isEmpty ? '/' : provider.currentPath;
    final initialCount = uploadProvider.tasks.length;

    await uploadProvider.pickAndQueueUploads(targetPath);

    final addedCount = uploadProvider.tasks.length - initialCount;
    if (addedCount <= 0 || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('开始上传 $addedCount 个任务'),
        action: SnackBarAction(
          label: '查看',
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TransferListScreen()),
            );
          },
        ),
      ),
    );
  }
}
