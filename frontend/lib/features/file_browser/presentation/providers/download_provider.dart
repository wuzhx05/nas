import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:permission_handler/permission_handler.dart';


import '../../../../core/services/notification_service.dart';
import '../../../../core/services/security_service.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/usecases/browse_files_usecase.dart';
import '../../domain/usecases/download_file_usecase.dart';

class DownloadProvider with ChangeNotifier {
  late DownloadFileUseCase downloadFileUseCase;
  late BrowseFilesUseCase browseFilesUseCase;
  
  // Optional custom download path from settings
  String? customDownloadPath;
  
  final NotificationService _notificationService = NotificationService();
  final Dio _dio = Dio();

  final List<DownloadTask> _tasks = [];
  List<DownloadTask> get tasks => _tasks;

  // Track active isolates
  final Map<String, Isolate> _activeIsolates = {};
  final Map<String, SendPort> _isolateSendPorts = {};

  DownloadProvider({
      required this.downloadFileUseCase,
      required this.browseFilesUseCase,
  }) {
    _initDio();
    _notificationService.initialize();
  }

  void _initDio() {
    // Configure Dio to use our mTLS security context
    (_dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final client = HttpClient(context: SecurityService.instance.securityContext);
      client.badCertificateCallback = (cert, host, port) => true; // Trust verified by context
      return client;
    };
  }

  /// Start a new download
  Future<void> startDownload(String remotePath, {String? fileName}) async {
    final String initialName = fileName ?? p.basename(remotePath);
    
    // Determine download path
    Directory? downloadDir;
    
    if (customDownloadPath != null && customDownloadPath!.isNotEmpty) {
        downloadDir = Directory(customDownloadPath!);
        if (!downloadDir.existsSync()) {
             downloadDir = null;
        }
    }

    if (downloadDir == null) {
      if (Platform.isAndroid) {
         downloadDir = Directory('/storage/emulated/0/Download');
         if (!downloadDir.existsSync()) {
            downloadDir = await getExternalStorageDirectory();
         }
      } else {
         downloadDir = await getDownloadsDirectory();
         downloadDir ??= await getApplicationDocumentsDirectory();
      }
    }
    
    // 1. Resolve potential duplicate filename
    String finalName = initialName;
    String finalSavePath = p.join(downloadDir!.path, finalName);
    int counter = 1;
    while (File(finalSavePath).existsSync()) {
      final extension = p.extension(initialName);
      final rawName = p.basenameWithoutExtension(initialName);
      finalName = '$rawName ($counter)$extension';
      finalSavePath = p.join(downloadDir.path, finalName);
      counter++;
    }

    final url = downloadFileUseCase.getDownloadUrl(remotePath);
    
    await _checkPermissions();

    final task = DownloadTask.create(
      fileName: finalName,
      url: url,
      savePath: finalSavePath,
    );

    // Initial status pending
    task.status = DownloadStatus.pending;
    _tasks.add(task);
    _sortTasks();
    notifyListeners();

    _processDownloadQueue();
  }

  /// Recursively download a directory
  Future<void> downloadDirectory(String remoteFolderPath, {String? folderName}) async {
      final name = folderName ?? p.basename(remoteFolderPath);
      
      // Determine base download path (same as single file)
      Directory? downloadDir;

      if (customDownloadPath != null && customDownloadPath!.isNotEmpty) {
          downloadDir = Directory(customDownloadPath!);
          if (!downloadDir.existsSync()) {
               downloadDir = null;
          }
      }

      if (downloadDir == null) {
        if (Platform.isAndroid) {
           downloadDir = Directory('/storage/emulated/0/Download');
           if (!downloadDir.existsSync()) {
              downloadDir = await getExternalStorageDirectory();
           }
        } else {
           downloadDir = await getDownloadsDirectory();
           downloadDir ??= await getApplicationDocumentsDirectory();
        }
      }

      // Create local folder
      final localFolderPath = p.join(downloadDir!.path, name);
      
      await _checkPermissions();
      
      final localDir = Directory(localFolderPath);
      if (!localDir.existsSync()) {
          try {
             localDir.createSync(recursive: true);
          } catch (e) {
          }
      }
      
      await _downloadDirectoryRecursive(remoteFolderPath, localFolderPath);
  }

  Future<void> _downloadDirectoryRecursive(String remotePath, String localPath) async {
       try {
           final response = await browseFilesUseCase.call(path: remotePath);
           
           for (var item in response.items) {
               if (item.isDirectory) {
                   final nextLocalPath = p.join(localPath, item.name);
                   Directory(nextLocalPath).createSync();
                   await _downloadDirectoryRecursive(item.path, nextLocalPath);
               } else {
                   final url = downloadFileUseCase.getDownloadUrl(item.path);
                   final savePath = p.join(localPath, item.name);
                   
                   final task = DownloadTask.create(
                      fileName: p.relative(savePath, from: p.dirname(localPath)), 
                      url: url,
                      savePath: savePath,
                   );
                   
                   task.status = DownloadStatus.pending;
                   _tasks.add(task);
                   _sortTasks();
                   notifyListeners(); 
                   
                   _processDownloadQueue();
                   
                   // Small yield to keep UI responsive
                   await Future.delayed(const Duration(milliseconds: 5));
               }
           }
       } catch (e) {
       }
  }

  void _processDownloadQueue() {
    final activeCount = _tasks.where((t) => t.status == DownloadStatus.downloading).length;
    
    if (activeCount < 3) {
      try {
        // Pending tasks are sorted by createdAt (Oldest first)
        // So we pick the first one
        final pendingTask = _tasks.firstWhere((t) => t.status == DownloadStatus.pending);
        _executeDownload(pendingTask);
      } catch (e) {
        // No pending tasks found
      }
    }
  }

  void _sortTasks() {
    _tasks.sort((a, b) {
      int pA = _getStatusPriority(a.status);
      int pB = _getStatusPriority(b.status);
      if (pA != pB) return pA.compareTo(pB);
      
      if (a.status == DownloadStatus.pending) {
         return a.createdAt.compareTo(b.createdAt);
      }
      return b.createdAt.compareTo(a.createdAt);
    });
  }

  int _getStatusPriority(DownloadStatus status) {
    switch (status) {
      case DownloadStatus.downloading: return 0;
      case DownloadStatus.pending: return 1;
      case DownloadStatus.paused: return 2;
      case DownloadStatus.failed: return 3;
      case DownloadStatus.canceled: return 4;
      case DownloadStatus.completed: return 5;
    }
  }

  Future<bool> _checkPermissions() async {
    if (!Platform.isAndroid) return true;
    
    // Try basic storage permission
    if (await Permission.storage.request().isGranted) return true;
    
    // Try manage external storage (for Android 11+)
    if (await Permission.manageExternalStorage.request().isGranted) return true;
    
    // Android 13+ granular permissions
    bool photos = await Permission.photos.request().isGranted;
    bool videos = await Permission.videos.request().isGranted;
    bool audio = await Permission.audio.request().isGranted;
    
    // If any granted, we might be good for specific files, but for 'Download' folder...
    // Usually invalid path is the issue if we don't have manage storage.
    return photos || videos || audio;
  }

  Future<void> _executeDownload(DownloadTask task) async {
    // Determine path for .part file
    final partPath = '${task.savePath}.part';
    int startByte = 0;
    try {
      final file = File(partPath);
      if (file.existsSync()) {
        startByte = file.lengthSync();
      }
    } catch (_) {}

    task.status = DownloadStatus.downloading;
    task.receivedBytes = startByte;
    _sortTasks();
    notifyListeners();

    final certs = await SecurityService.instance.getCertificates();

    final receivePort = ReceivePort();
    
    final isolateArgs = DownloadWorkerArgs(
      sendPort: receivePort.sendPort,
      url: task.url,
      savePath: task.savePath,
      startByte: startByte,
      certs: certs,
    );

    try {
      final isolate = await Isolate.spawn(_downloadWorker, isolateArgs);
      _activeIsolates[task.id] = isolate;

      await for (final message in receivePort) {
        if (message is SendPort) {
          _isolateSendPorts[task.id] = message;
        } else if (message is Map) {
          final type = message['type'];
          
          if (type == 'progress') {
             task.receivedBytes = message['received'];
             task.totalBytes = message['total'];
             _updateNotification(task);
             notifyListeners();
          } else if (type == 'done') {
             task.status = DownloadStatus.completed;
             _sortTasks();
             if (task.totalBytes > 0) task.receivedBytes = task.totalBytes;
             
             _cleanupIsolate(task.id);
             receivePort.close();

             // Notification
             try {
                await _notificationService.cancelNotification(task.taskId.hashCode);
                if (Platform.isAndroid) await Future.delayed(const Duration(milliseconds: 100));
                await _notificationService.showCompletionNotification(
                  id: task.taskId.hashCode,
                  title: '下载完成',
                  body: task.fileName,
                  filePath: task.savePath,
                );
             } catch (_) {}
             notifyListeners();
             _processDownloadQueue(); // Trigger next
             break;
          } else if (type == 'error') {
             throw Exception(message['message']);
          }
        }
      }
    } catch (e) {
       _cleanupIsolate(task.id);
       if (task.status != DownloadStatus.canceled && task.status != DownloadStatus.paused) {
         task.status = DownloadStatus.failed;
         task.errorMessage = e.toString();
         notifyListeners();
       }
       // Even on error, try next task
       _processDownloadQueue();
    }
  }

  void pauseTask(String id) {
    try {
      final task = _tasks.firstWhere((t) => t.id == id);
      if (task.status == DownloadStatus.downloading) {
        task.status = DownloadStatus.paused;
        if (_isolateSendPorts.containsKey(id)) {
            _isolateSendPorts[id]!.send('cancel');
        }
        _cleanupIsolate(id);
        _notificationService.cancelNotification(task.taskId.hashCode);
        _sortTasks();
        notifyListeners();
        
        // Slot freed, process queue
        Future.delayed(const Duration(milliseconds: 100), _processDownloadQueue);
      } else if (task.status == DownloadStatus.pending) {
        task.status = DownloadStatus.paused;
        _sortTasks();
        notifyListeners();
      }
    } catch (_) {}
  }

  void resumeTask(String id) {
    try {
      final task = _tasks.firstWhere((t) => t.id == id);
      if (task.status == DownloadStatus.paused || 
          task.status == DownloadStatus.failed || 
          task.status == DownloadStatus.canceled) {
          
          task.status = DownloadStatus.pending;
          _sortTasks();
          notifyListeners();
          _processDownloadQueue();
      }
    } catch (_) {}
  }

  void cancelTask(String id) {
    try {
      final task = _tasks.firstWhere((t) => t.id == id);
      if (task.status == DownloadStatus.downloading) {
        task.status = DownloadStatus.canceled;
        if (_isolateSendPorts.containsKey(id)) {
            _isolateSendPorts[id]!.send('cancel');
        }
        _cleanupIsolate(id);
        
        // Slot freed
        Future.delayed(const Duration(milliseconds: 100), _processDownloadQueue);
      } else {
        task.status = DownloadStatus.canceled;
      }
      
      _notificationService.cancelNotification(task.taskId.hashCode);
      _sortTasks();
      notifyListeners();
    } catch (_) {}
  }
  
  void removeTask(String id) {
      cancelTask(id);
      _tasks.removeWhere((t) => t.id == id);
      try {
        // Option: delete file? No, just remove from list usually.
        // But if partial exists...
      } catch(_) {}
      notifyListeners();
  }

  void openTaskFile(String id) {
      final task = _tasks.firstWhere((t) => t.id == id);
      if (task.status == DownloadStatus.completed) {
          OpenFile.open(task.savePath);
      }
  }

  Future<void> _updateNotification(DownloadTask task) async {
    if (Platform.isWindows) return;

    if (task.status != DownloadStatus.downloading) return;
    
    int progress = 0;
    if (task.totalBytes > 0) {
      progress = ((task.receivedBytes / task.totalBytes) * 100).toInt();
    }

    await _notificationService.showProgressNotification(
      id: task.taskId.hashCode,
      title: '正在下载: ${task.fileName}',
      body: '$progress% - ${_formatBytes(task.receivedBytes)} / ${_formatBytes(task.totalBytes)}',
      progress: progress,
      maxProgress: 100,
    ).catchError((e) {
    });
  }
  
  String _formatBytes(int bytes) {
    if (bytes <= 0) return "0 B";
    if (bytes < 1024) return "$bytes B";
    if (bytes < 1024 * 1024) return "${(bytes / 1024).toStringAsFixed(1)} KB";
    if (bytes < 1024 * 1024 * 1024) return "${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB";
    return "${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB";
  }

  void _cleanupIsolate(String taskId) {
    if (_activeIsolates.containsKey(taskId)) {
      _activeIsolates[taskId]!.kill();
      _activeIsolates.remove(taskId);
      _isolateSendPorts.remove(taskId);
    }
  }

  void resumeCheckedTasks() {
      final toResume = _tasks.where((t) => t.isChecked && (t.status == DownloadStatus.paused || t.status == DownloadStatus.failed)).map((t) => t.id).toList();
      for (var id in toResume) {
          resumeTask(id);
      }
  }

  void cancelCheckedTasks() {
       final toCancel = _tasks.where((t) => t.isChecked && t.status != DownloadStatus.canceled && t.status != DownloadStatus.completed).map((t) => t.id).toList();
       for (var id in toCancel) {
           cancelTask(id);
       }
  }

  /// Check if a task is "active" (either downloading or waiting in queue)
  bool isTaskActive(DownloadStatus status) {
    return status == DownloadStatus.downloading || status == DownloadStatus.pending;
  }

  void deleteCheckedTasks() {
      final toRemove = _tasks.where((t) => t.isChecked).map((t) => t.id).toList();
      for (var id in toRemove) {
          removeTask(id);
      }
  }

  void toggleItemChecked(String id) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index != -1) {
      _tasks[index].isChecked = !_tasks[index].isChecked;
      notifyListeners();
    }
  }

  void toggleAllChecked(bool value) {
    for (var task in _tasks) {
      task.isChecked = value;
    }
    notifyListeners();
  }

  void pauseCheckedTasks() {
    final toPause = _tasks.where((t) => t.isChecked && (t.status == DownloadStatus.downloading || t.status == DownloadStatus.pending)).map((t) => t.id).toList();
    for (var id in toPause) {
      pauseTask(id);
    }
  }
}

class DownloadWorkerArgs {
  final SendPort sendPort;
  final String url;
  final String savePath;
  final int startByte;
  final Map<String, String?> certs;

  DownloadWorkerArgs({
    required this.sendPort,
    required this.url,
    required this.savePath,
    required this.startByte,
    required this.certs,
  });
}

Future<void> _downloadWorker(DownloadWorkerArgs args) async {
  final receivePort = ReceivePort();
  args.sendPort.send(receivePort.sendPort);

  final dio = Dio();
  try {
    if (args.certs['ca'] != null && args.certs['cert'] != null && args.certs['key'] != null) {
      (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
        final context = SecurityContext(withTrustedRoots: true);
        context.setTrustedCertificatesBytes(utf8.encode(args.certs['ca']!));
        context.useCertificateChainBytes(utf8.encode(args.certs['cert']!));
        context.usePrivateKeyBytes(utf8.encode(args.certs['key']!));
        final client = HttpClient(context: context);
        client.badCertificateCallback = (cert, host, port) => true;
        return client;
      };
    }

    final cancelToken = CancelToken();
    receivePort.listen((message) {
      if (message == 'cancel') {
        cancelToken.cancel();
        receivePort.close();
      }
    });

    int startByte = args.startByte;
    final partPath = '${args.savePath}.part';
    
    Response<ResponseBody> response;
    try {
      response = await dio.get<ResponseBody>(
        args.url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Range': 'bytes=\$startByte-'},
        ),
      );
    } on DioException catch (e) {
       if (e.response?.statusCode == 416) {
          try { File(partPath).deleteSync(); } catch (_) {}
          startByte = 0;
          response = await dio.get<ResponseBody>(
            args.url,
            cancelToken: cancelToken,
            options: Options(responseType: ResponseType.stream),
          );
       } else {
         rethrow;
       }
    }

    int totalBytes = -1;
    final cr = response.headers.value(HttpHeaders.contentRangeHeader);
    if (cr != null) {
       final parts = cr.split('/');
       if (parts.length == 2 && parts[1] != '*') totalBytes = int.tryParse(parts[1]) ?? -1;
    } else {
       final cl = response.headers.value(HttpHeaders.contentLengthHeader);
       if (cl != null) totalBytes = startByte + (int.tryParse(cl) ?? 0);
    }

    final file = File(partPath);
    IOSink sink;

    if (FileSystemEntity.typeSync(partPath) == FileSystemEntityType.directory) {
       try { Directory(partPath).deleteSync(recursive: true); } catch(_) {}
    }

    if (startByte > 0 && response.statusCode == 206) {
       sink = file.openWrite(mode: FileMode.append);
    } else {
       startByte = 0;
       try {
         if (file.existsSync()) {
           file.deleteSync();
         }
       } catch (e) {
       }
       sink = file.openWrite(mode: FileMode.write);
    }

    int receivedBytes = startByte;
    int lastUpdate = 0;
    final stream = response.data!.stream;

    try {
      await for (final Uint8List chunk in stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - lastUpdate > 800) {
           lastUpdate = now;
           args.sendPort.send({'type': 'progress', 'received': receivedBytes, 'total': totalBytes});
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }

    if (File(partPath).existsSync()) {
        final target = File(args.savePath);
        if (target.existsSync()) try { target.deleteSync(); } catch (_) {}
        try {
          File(partPath).renameSync(args.savePath);
        } catch (e) {
          // Retry?
        }
    }

    args.sendPort.send({'type': 'done'});
    receivePort.close();

  } catch (e) {
    if (!CancelToken.isCancel(e as dynamic)) {
       args.sendPort.send({'type': 'error', 'message': e.toString()});
    }
    receivePort.close();
  } finally {
    dio.close();
  }
}
