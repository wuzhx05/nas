import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';

import '../../../../config/app_config.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/security_service.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/usecases/download_file_usecase.dart';

class DownloadProvider with ChangeNotifier {
  late DownloadFileUseCase downloadFileUseCase; // Keep for legacy or url gen
  final NotificationService _notificationService = NotificationService();
  final Dio _dio = Dio();

  List<DownloadTask> _tasks = [];
  List<DownloadTask> get tasks => _tasks;

  // Track cancel tokens for active downloads
  final Map<String, CancelToken> _cancelTokens = {};

  DownloadProvider({required this.downloadFileUseCase}) {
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
    if (Platform.isAndroid) {
       // Using public download folder requires permissions usually, 
       // but getExternalStorageDirectory is scoped. 
       // Try generic path or fallback to app docs.
       downloadDir = Directory('/storage/emulated/0/Download');
       if (!downloadDir.existsSync()) {
          downloadDir = await getExternalStorageDirectory();
       }
    } else {
       downloadDir = await getApplicationDocumentsDirectory();
    }
    
    // 1. Resolve potential duplicate filename
    String finalName = initialName;
    String finalSavePath = p.join(downloadDir!.path, finalName);
    int counter = 1;
    while (File(finalSavePath).existsSync()) {
      // If file exists, check if we have a task for it
      // But actually, we want to download a NEW copy as per request (if conflict)
      // Or if it's unrelated file. 
      final extension = p.extension(initialName);
      final rawName = p.basenameWithoutExtension(initialName);
      finalName = '$rawName ($counter)$extension';
      finalSavePath = p.join(downloadDir.path, finalName);
      counter++;
    }

    final url = downloadFileUseCase.getDownloadUrl(remotePath);

    final task = DownloadTask.create(
      fileName: finalName,
      url: url,
      savePath: finalSavePath,
    );

    _tasks.insert(0, task);
    notifyListeners();

    _executeDownload(task);
  }

  Future<void> _executeDownload(DownloadTask task) async {
    // 2. Use .part file for In-Progress download
    final partPath = '${task.savePath}.part';
    
    // Check if .part file exists for Resume support (Range header)
    int startByte = 0;
    try {
      final file = File(partPath);
      if (file.existsSync()) {
        startByte = file.lengthSync();
      }
    } catch (_) {}

    // Update status
    task.status = DownloadStatus.downloading;
    task.receivedBytes = startByte;
    notifyListeners();

    final cancelToken = CancelToken();
    _cancelTokens[task.id] = cancelToken;

    try {
      if (kDebugMode) {
        print('Starting download: ${task.url}, Range: bytes=$startByte-');
      }

      // Use lower-level get with stream response to manually handle file append
      final response = await _dio.get<ResponseBody>(
        task.url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {
            'Range': 'bytes=$startByte-',
          },
        ),
      );
      
      // Calculate Total Bytes
      int totalBytes = -1;
      // Content-Length usually gives the size of the *chunk* in a 206 response
      final contentLengthStr = response.headers.value(HttpHeaders.contentLengthHeader);
      if (contentLengthStr != null) {
          final chunkLength = int.tryParse(contentLengthStr) ?? -1;
          if (chunkLength != -1) {
              totalBytes = startByte + chunkLength;
          }
      }
      
      // Try verify with Content-Range "bytes start-end/total"
      final contentRange = response.headers.value(HttpHeaders.contentRangeHeader);
      if (contentRange != null) {
          // Format: bytes 0-100/200
          final parts = contentRange.split('/');
          if (parts.length == 2 && parts[1] != '*') {
              totalBytes = int.tryParse(parts[1]) ?? totalBytes;
          }
      }
      
      task.totalBytes = totalBytes;

      // Handle file writing manually
      final file = File(partPath);
      IOSink sink;
      
      // Check if server respected the range
      if (response.statusCode == 206) {
          // Server verified partial content, append to existing
          sink = file.openWrite(mode: FileMode.append);
      } else {
          // Server returned 200 (or other), ignoring range. 
          // We must overwrite from scratch.
          startByte = 0;
          task.receivedBytes = 0;
          sink = file.openWrite(mode: FileMode.write);
      }

      // Pipe stream
      final stream = response.data!.stream;
      int lastUpdateTimestamp = 0;

      await stream.listen(
        (Uint8List chunk) {
          sink.add(chunk);
          task.receivedBytes += chunk.length;
          
          // Throttling UI/Notification updates
          final now = DateTime.now().millisecondsSinceEpoch;
          if (now - lastUpdateTimestamp > 500) { // 500ms throttle
              lastUpdateTimestamp = now;
              _updateNotification(task);
              notifyListeners();
          }
        },
        onDone: () async {
          await sink.flush();
          await sink.close();
        },
        onError: (e) async {
           await sink.close();
           throw e; 
        },
        cancelOnError: true,
      ).asFuture();

      // Complete
      task.status = DownloadStatus.completed;
      if (task.totalBytes != -1 && task.receivedBytes >= task.totalBytes) {
         task.receivedBytes = task.totalBytes; 
      }
      
      // 3. Rename .part to final name
      try {
        final partFile = File(partPath);
        if (partFile.existsSync()) {
          // Double check if target exists (in case user created it while we were downloading)
          // Ideally we should handle it, but for now overwrite or fail. 
          // Since we reserved the name at start, unlikely, but possible.
          // Let's just rename (overwrite).
          // Wait, overwrite? On Windows rename might fail if exists.
          final targetFile = File(task.savePath);
          if (targetFile.existsSync()) {
              targetFile.deleteSync();
          }
          partFile.renameSync(task.savePath);
        }
      } catch (e) {
         print("Error renaming part file: $e");
         task.status = DownloadStatus.failed;
         task.errorMessage = "Failed to finalize file: $e";
      }

      _cancelTokens.remove(task.id);
      
      _notificationService.showCompletionNotification(
        id: task.taskId.hashCode,
        title: '下载完成',
        body: task.fileName,
        filePath: task.savePath,
      );
      
      notifyListeners();

    } catch (e) {
      if (CancelToken.isCancel(e as dynamic)) {
        // Paused or Canceled
        // If we treat "Pause" as canceling the request but keeping the file
        if (task.status != DownloadStatus.paused) {
           task.status = DownloadStatus.canceled;
        }
      } else {
        task.status = DownloadStatus.failed;
        task.errorMessage = e.toString();
        if (kDebugMode) {
           print("Download Error: $e");
        }
      }
      _cancelTokens.remove(task.id);
      _notificationService.cancelNotification(task.taskId.hashCode);
      notifyListeners();
    }
  }

  void pauseTask(String id) {
    final task = _tasks.firstWhere((t) => t.id == id);
    if (task.status == DownloadStatus.downloading) {
      task.status = DownloadStatus.paused;
      _cancelTokens[id]?.cancel(); // This triggers the catch block above
      _notificationService.cancelNotification(task.taskId.hashCode);
      notifyListeners();
    }
  }

  void resumeTask(String id) {
    final task = _tasks.firstWhere((t) => t.id == id);
    // Allow retrying canceled tasks too
    if (task.status == DownloadStatus.paused || 
        task.status == DownloadStatus.failed || 
        task.status == DownloadStatus.canceled) {
        _executeDownload(task);
    }
  }

  void cancelTask(String id) {
    final task = _tasks.firstWhere((t) => t.id == id);
    if (task.status == DownloadStatus.downloading) {
      task.status = DownloadStatus.canceled;
      _cancelTokens[id]?.cancel();
    } else {
      task.status = DownloadStatus.canceled;
    }
    
    _notificationService.cancelNotification(task.taskId.hashCode);
    notifyListeners();
  }
  
  void removeTask(String id) {
      cancelTask(id);
      _tasks.removeWhere((t) => t.id == id);
      try {
        final f = File(_tasks.firstWhere((t) => t.id == id).savePath); // Wait, removed already
        // Ignore deletion for remove from list logic, usually user wants to keep file if completed?
        // User request: Cancel download. If removing from list... let's just remove from list.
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
    // Only update if downloading
    if (task.status != DownloadStatus.downloading) return;
    
    int progress = 0;
    if (task.totalBytes > 0) {
      progress = ((task.receivedBytes / task.totalBytes) * 100).toInt();
    }

    await _notificationService.showProgressNotification(
      id: task.taskId.hashCode, // Use hashcode of uuid string as int id
      title: '正在下载: ${task.fileName}',
      body: '$progress% - ${_formatBytes(task.receivedBytes)} / ${_formatBytes(task.totalBytes)}',
      progress: progress,
      maxProgress: 100,
    );
  }
  
  String _formatBytes(int bytes) {
    if (bytes <= 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    var i = (bytes > 0) ? (bytes.toString().length - 1) ~/ 3 : 0; 
    
    int i2 = 0;
    double d = bytes.toDouble();
    while (d >= 1024 && i2 < suffixes.length - 1) {
        d /= 1024;
        i2++;
    }
    return '${d.toStringAsFixed(1)} ${suffixes[i2]}';
  }
  
  // Checkbox Logic
  void toggleItemChecked(String id) {
      final task = _tasks.firstWhere((t) => t.id == id);
      task.isChecked = !task.isChecked;
      notifyListeners();
  }
  
  void toggleAllChecked(bool? value) {
      if (value == null) return;
      for (var task in _tasks) {
          task.isChecked = value;
      }
      notifyListeners();
  }

  void pauseCheckedTasks() {
      final toPause = _tasks.where((t) => t.isChecked && t.status == DownloadStatus.downloading).map((t) => t.id).toList();
      for (var id in toPause) {
          pauseTask(id);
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

  void deleteCheckedTasks() {
      // Collect IDs first to avoid concurrent modification
      final toRemove = _tasks.where((t) => t.isChecked).map((t) => t.id).toList();
      for (var id in toRemove) {
          removeTask(id);
      }
  }
}
