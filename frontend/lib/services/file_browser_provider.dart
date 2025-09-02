import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/api_service.dart';

class FileBrowserProvider extends ChangeNotifier {
  List<FileItem> _items = [];
  String _currentPath = '';
  String? _parentPath;
  bool _isLoading = false;
  String? _error;
  bool _isServerConnected = false;

  List<FileItem> get items => _items;
  String get currentPath => _currentPath;
  String? get parentPath => _parentPath;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isServerConnected => _isServerConnected;

  List<String> get pathSegments {
    if (_currentPath.isEmpty) return [];
    return _currentPath.split('/').where((s) => s.isNotEmpty).toList();
  }

  Future<void> checkServerConnection() async {
    _isServerConnected = await ApiService.checkServerHealth();
    notifyListeners();
  }

  Future<void> browseDirectory({String? path}) async {
    _setLoading(true);
    _error = null;
    
    try {
      final response = await ApiService.browseFiles(path: path);
      _items = response.items;
      _currentPath = response.currentPath;
      _parentPath = response.parentPath;
      _isServerConnected = true;
    } catch (e) {
      _error = e.toString();
      _isServerConnected = false;
      _items = [];
    } finally {
      _setLoading(false);
    }
  }

  Future<void> navigateToDirectory(String path) async {
    await browseDirectory(path: path);
  }

  Future<void> navigateUp() async {
    if (_parentPath != null) {
      await browseDirectory(path: _parentPath);
    }
  }

  Future<void> navigateToRoot() async {
    await browseDirectory();
  }

  Future<void> navigateToPath(List<String> pathSegments) async {
    final path = pathSegments.join('/');
    await browseDirectory(path: path.isEmpty ? null : path);
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
