import 'package:flutter/foundation.dart';
import '../../../../core/error/exceptions.dart';
import '../../domain/entities/browse_response_entity.dart';
import '../../domain/entities/file_item_entity.dart';
import '../../domain/usecases/browse_files_usecase.dart';
import '../../domain/usecases/check_server_health_usecase.dart';

/// 文件浏览器状态管理类
/// 
/// 使用Provider模式管理文件浏览器的状态
/// 负责协调UI层和业务逻辑层的交互
class FileBrowserProvider with ChangeNotifier {
  /// 浏览文件用例
  final BrowseFilesUseCase browseFilesUseCase;
  
  /// 检查服务器健康状态用例
  final CheckServerHealthUseCase checkServerHealthUseCase;
  
  /// 当前文件列表
  List<FileItemEntity> _items = [];

  /// 选中的文件路径集合
  final Set<String> _selectedPaths = {};
  
  /// 是否处于选择模式
  bool get isSelectionMode => _selectedPaths.isNotEmpty;
  
  Set<String> get selectedPaths => _selectedPaths;
  
  /// 当前路径
  String _currentPath = '';
  
  /// 父级路径
  String? _parentPath;
  
  /// 是否正在加载
  bool _isLoading = false;
  
  /// 错误信息
  String? _error;
  
  /// 服务器连接状态
  bool _isServerConnected = false;

  /// 当前目录是否可写（由服务器根据用户权限返回）
  bool _isCurrentDirWritable = false;

  /// 是否为网格视图 (默认为列表视图)
  bool _isGridView = false;
  
  /// 创建文件浏览器状态管理类
  FileBrowserProvider({
    required this.browseFilesUseCase,
    required this.checkServerHealthUseCase,
  });
  
  // Getters
  
  /// 获取当前文件列表
  List<FileItemEntity> get items => List.unmodifiable(_items);
  
  /// 获取当前路径
  String get currentPath => _currentPath;
  
  /// 获取父级路径
  String? get parentPath => _parentPath;
  
  /// 获取加载状态
  bool get isLoading => _isLoading;
  
  /// 获取错误信息
  String? get error => _error;
  
  /// 获取服务器连接状态
  bool get isServerConnected => _isServerConnected;

  /// 当前目录是否可写
  bool get isCurrentDirWritable => _isCurrentDirWritable;

  /// 获取是否为网格视图
  bool get isGridView => _isGridView;
  
  /// 获取路径段列表（用于面包屑导航）
  List<String> get pathSegments {
    if (_currentPath.isEmpty) return [];
    
    // 同时支持正斜杠和反斜杠作为分隔符
    String normalizedPath = _currentPath.replaceAll('\\', '/');
    return normalizedPath.split('/').where((s) => s.isNotEmpty).toList();
  }
  
  /// 获取当前目录中的目录数量
  int get directoryCount => _items.where((item) => item.isDirectory).length;
  
  /// 获取当前目录中的文件数量
  int get fileCount => _items.where((item) => !item.isDirectory).length;
  
  /// 判断是否在根目录
  bool get isAtRoot => _currentPath.isEmpty;
  
  /// 判断是否可以返回上级目录
  bool get canGoUp => _parentPath != null;

  /// 切换视图模式
  void toggleViewMode() {
    _isGridView = !_isGridView;
    notifyListeners();
  }

  /// 
  // 公共方法
  
  /// 检查服务器连接状态
  Future<void> checkServerConnection() async {
    try {
      _isServerConnected = await checkServerHealthUseCase.call();
    } catch (e) {
      _isServerConnected = false;
    }
    notifyListeners();
  }
  
  /// 浏览指定目录
  /// 
  /// [path] 要浏览的路径，null表示根目录
  Future<void> browseDirectory({String? path}) async {
    // 切换目录时清空选择
    if (_selectedPaths.isNotEmpty) {
      _selectedPaths.clear();
      // notifyListeners(); // _performOperation calls setLoading which notifies
    }
    
    await _performOperation(() async {
      final response = await browseFilesUseCase.call(path: path);
      _updateFromResponse(response);
      _isServerConnected = true;
    });
  }

  /// 切换文件选择状态
  void toggleSelection(String path) {
    if (_selectedPaths.contains(path)) {
      _selectedPaths.remove(path);
    } else {
      _selectedPaths.add(path);
    }
    notifyListeners();
  }

  /// 选中所有文件
  void selectAll() {
    for (var item in _items) {
      _selectedPaths.add(item.path);
    }
    notifyListeners();
  }

  /// 清除所有选择
  void clearSelection() {
    _selectedPaths.clear();
    notifyListeners();
  }

  /// 切换全选状态
  void toggleSelectAll() {
    if (_selectedPaths.length == _items.length) {
      // 已经全选 -> 动作是取消全选
      _selectedPaths.clear(); 
    } else {
      // 未全选 -> 动作是全选
      // 注意：应该只选中文件，还是文件和目录都选中？通常是选中当前列表所有项
      for (var item in _items) {
        _selectedPaths.add(item.path);
      }
    }
    notifyListeners();
  }
  
  /// 导航到指定目录
  /// 
  /// [path] 目录路径
  Future<void> navigateToDirectory(String path) async {
    
    // 服务器返回的路径已经是完整路径，直接使用
    // 只需要移除开头和结尾的斜杠进行标准化
    String fullPath = path;
    
    // 移除开头的斜杠
    if (fullPath.startsWith('/')) {
      fullPath = fullPath.substring(1);
    }
    
    // 移除结尾的斜杠
    if (fullPath.endsWith('/')) {
      fullPath = fullPath.substring(0, fullPath.length - 1);
    }
    
    await browseDirectory(path: fullPath);
  }
  
  /// 返回上级目录
  Future<void> navigateUp() async {
    if (_parentPath != null) {
      await browseDirectory(path: _parentPath);
    }
  }
  
  /// 导航到根目录
  Future<void> navigateToRoot() async {
    await browseDirectory();
  }
  
  /// 根据路径段导航
  /// 
  /// [pathSegments] 路径段列表
  Future<void> navigateToPath(List<String> pathSegments) async {
    // 构造完整路径，确保路径段正确连接
    String fullPath;
    if (pathSegments.isEmpty) {
      fullPath = '';
    } else {
      // 使用正斜杠连接路径段，与服务器期望的格式一致
      fullPath = pathSegments.join('/');
    }
    
    await browseDirectory(path: fullPath.isEmpty ? null : fullPath);
  }
  
  /// 刷新当前目录
  Future<void> refresh() async {
    await browseDirectory(path: _currentPath.isEmpty ? null : _currentPath);
  }
  
  /// 清除错误信息
  void clearError() {
    _error = null;
    notifyListeners();
  }
  
  /// 重试上次失败的操作
  Future<void> retry() async {
    clearError();
    await refresh();
  }
  
  // 私有方法
  
  /// 执行操作的通用模板方法
  /// 
  /// 统一处理加载状态、错误处理等
  Future<void> _performOperation(Future<void> Function() operation) async {
    _setLoading(true);
    _clearError();
    
    try {
      await operation();
    } catch (e) {
      _handleError(e);
      _isServerConnected = false;
    } finally {
      _setLoading(false);
    }
  }
  
  /// 从浏览响应更新状态
  void _updateFromResponse(BrowseResponseEntity response) {
    _items = response.items;
    _currentPath = response.currentPath;
    _parentPath = response.parentPath;
    _isCurrentDirWritable = response.isWritable;
  }
  
  /// 设置加载状态
  void _setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      notifyListeners();
    }
  }
  
  /// 清除错误信息
  void _clearError() {
    if (_error != null) {
      _error = null;
      notifyListeners();
    }
  }
  
  /// 处理错误
  void _handleError(dynamic error) {
    _error = ExceptionHandler.getUserFriendlyMessage(error);
    _items = [];
    
    // 记录详细错误信息用于调试
    if (kDebugMode) {
      print('FileBrowserProvider Error: $error');
    }
    
    notifyListeners();
  }
}
