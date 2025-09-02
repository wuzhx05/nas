import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/file_browser_provider.dart';
import '../services/api_service.dart';
import '../widgets/file_item_widget.dart';
import '../widgets/breadcrumb_navigation.dart';

class FileBrowserScreen extends StatefulWidget {
  const FileBrowserScreen({Key? key}) : super(key: key);

  @override
  State<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends State<FileBrowserScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeFileBrowser();
    });
  }

  Future<void> _initializeFileBrowser() async {
    final provider = Provider.of<FileBrowserProvider>(context, listen: false);
    await provider.checkServerConnection();
    if (provider.isServerConnected) {
      await provider.browseDirectory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('File Browser'),
        backgroundColor: Colors.blue[600],
        foregroundColor: Colors.white,
        actions: [
          Consumer<FileBrowserProvider>(
            builder: (context, provider, child) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Connection status indicator
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: provider.isServerConnected 
                          ? Colors.green[100] 
                          : Colors.red[100],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          provider.isServerConnected 
                              ? Icons.cloud_done 
                              : Icons.cloud_off,
                          size: 16,
                          color: provider.isServerConnected 
                              ? Colors.green[700] 
                              : Colors.red[700],
                        ),
                        const SizedBox(width: 4),
                        Text(
                          provider.isServerConnected ? 'Connected' : 'Disconnected',
                          style: TextStyle(
                            fontSize: 12,
                            color: provider.isServerConnected 
                                ? Colors.green[700] 
                                : Colors.red[700],
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Refresh button
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => _refreshCurrentDirectory(),
                    tooltip: 'Refresh',
                  ),
                  // Up button
                  IconButton(
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: provider.parentPath != null 
                        ? () => provider.navigateUp()
                        : null,
                    tooltip: 'Go up',
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: Consumer<FileBrowserProvider>(
        builder: (context, provider, child) {
          if (!provider.isServerConnected) {
            return _buildConnectionError(provider);
          }

          if (provider.isLoading) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (provider.error != null) {
            return _buildErrorWidget(provider);
          }

          return Column(
            children: [
              // Breadcrumb navigation
              BreadcrumbNavigation(
                pathSegments: provider.pathSegments,
                onNavigate: (segments) => provider.navigateToPath(segments),
              ),
              
              // File list
              Expanded(
                child: provider.items.isEmpty
                    ? const Center(
                        child: Text(
                          'No files found in this directory',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: provider.items.length,
                        itemBuilder: (context, index) {
                          final item = provider.items[index];
                          return FileItemWidget(
                            item: item,
                            onDoubleTap: item.isDirectory
                                ? () => provider.navigateToDirectory(item.path)
                                : null,
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildConnectionError(FileBrowserProvider provider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.cloud_off,
            size: 64,
            color: Colors.red[300],
          ),
          const SizedBox(height: 16),
          const Text(
            'Cannot connect to server',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Please make sure the backend server is running',
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'API URL: ${ApiService.getCurrentApiUrl()}',
            style: const TextStyle(
              fontSize: 14,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _initializeFileBrowser(),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry Connection'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorWidget(FileBrowserProvider provider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: Colors.orange[300],
          ),
          const SizedBox(height: 16),
          const Text(
            'Error loading files',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              provider.error!,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: () => provider.clearError(),
                icon: const Icon(Icons.close),
                label: const Text('Dismiss'),
              ),
              const SizedBox(width: 16),
              ElevatedButton.icon(
                onPressed: () => _refreshCurrentDirectory(),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _refreshCurrentDirectory() async {
    final provider = Provider.of<FileBrowserProvider>(context, listen: false);
    await provider.browseDirectory(path: provider.currentPath.isEmpty 
        ? null 
        : provider.currentPath);
  }
}
