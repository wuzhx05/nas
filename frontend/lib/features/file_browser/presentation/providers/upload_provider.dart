import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/services/security_service.dart';
import '../../domain/entities/upload_task.dart';
import '../../domain/usecases/upload_file_usecase.dart';

class UploadProvider with ChangeNotifier {
  late UploadFileUseCase uploadFileUseCase;

  final Dio _dio = Dio();
  final List<UploadTask> _tasks = [];
  final Map<String, CancelToken> _cancelTokens = {};

  List<UploadTask> get tasks => _tasks;

  UploadProvider({required this.uploadFileUseCase}) {
    _initDio();
  }

  void _initDio() {
    (_dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
      final client = HttpClient(context: SecurityService.instance.securityContext);
      client.badCertificateCallback = (cert, host, port) => true;
      return client;
    };
  }

  Future<void> pickAndQueueUploads(String targetPath) async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: kIsWeb,
    );

    if (result == null || result.files.isEmpty) {
      return;
    }

    final normalizedTarget = _normalizeTargetPath(targetPath);

    for (final file in result.files) {
      final bytes = file.bytes;
      final localPath = file.path;
      final totalBytes = file.size;

      if (!kIsWeb && (localPath == null || localPath.isEmpty)) {
        continue;
      }

      if (kIsWeb && (bytes == null || bytes.isEmpty)) {
        continue;
      }

      final task = UploadTask.create(
        fileName: file.name,
        targetPath: normalizedTarget,
        localPath: localPath,
        bytes: bytes,
        totalBytes: totalBytes,
      );

      task.status = UploadStatus.pending;
      _tasks.add(task);
    }

    _sortTasks();
    notifyListeners();
    _processUploadQueue();
  }

  void _processUploadQueue() {
    final activeCount = _tasks.where((t) => t.status == UploadStatus.uploading).length;

    if (activeCount < 3) {
      try {
        final pendingTask = _tasks.firstWhere((t) => t.status == UploadStatus.pending);
        _executeUpload(pendingTask);
      } catch (e) {
        // No pending tasks
      }
    }
  }

  Future<void> _executeUpload(UploadTask task) async {
    task.status = UploadStatus.uploading;
    task.errorMessage = null;
    notifyListeners();

    final cancelToken = CancelToken();
    _cancelTokens[task.id] = cancelToken;

    try {
      final multipart = await _buildMultipart(task);
      final formData = FormData.fromMap({
        'file': multipart,
      });

      final url = uploadFileUseCase.getUploadUrl(task.targetPath);

      await _dio.post(
        url,
        data: formData,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) {
          task.sentBytes = sent;
          if (total > 0) {
            task.totalBytes = total;
          }
          notifyListeners();
        },
      );

      task.status = UploadStatus.completed;
      task.sentBytes = task.totalBytes;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        if (task.status == UploadStatus.canceled || task.status == UploadStatus.paused) {
          return;
        }
      }
      task.status = UploadStatus.failed;
      task.errorMessage = e.message;
    } catch (e) {
      task.status = UploadStatus.failed;
      task.errorMessage = e.toString();
    } finally {
      _cancelTokens.remove(task.id);
      notifyListeners();
      _processUploadQueue();
    }
  }

  Future<MultipartFile> _buildMultipart(UploadTask task) async {
    if (task.bytes != null) {
      return MultipartFile.fromBytes(
        task.bytes!,
        filename: task.fileName,
      );
    }

    if (task.localPath != null) {
      return MultipartFile.fromFile(
        task.localPath!,
        filename: task.fileName,
      );
    }

    throw Exception('Missing upload source');
  }

  String _normalizeTargetPath(String targetPath) {
    final trimmed = targetPath.trim();
    if (trimmed.isEmpty) {
      return '/';
    }
    return trimmed.replaceAll('\\', '/');
  }

  void pauseTask(String taskId) {
    final task = _tasks.firstWhere((t) => t.id == taskId);
    if (task.status == UploadStatus.uploading || task.status == UploadStatus.pending) {
      task.status = UploadStatus.paused;
      _cancelTokens[taskId]?.cancel('paused');
      notifyListeners();
      _processUploadQueue();
    }
  }

  void resumeTask(String taskId) {
    final task = _tasks.firstWhere((t) => t.id == taskId);
    if (task.status == UploadStatus.paused || task.status == UploadStatus.failed) {
      task.status = UploadStatus.pending;
      task.errorMessage = null;
      notifyListeners();
      _processUploadQueue();
    }
  }

  void cancelTask(String taskId) {
    final task = _tasks.firstWhere((t) => t.id == taskId);
    task.status = UploadStatus.canceled;
    _cancelTokens[taskId]?.cancel('canceled');
    notifyListeners();
    _processUploadQueue();
  }

  void deleteTask(String taskId) {
    _cancelTokens[taskId]?.cancel('deleted');
    _cancelTokens.remove(taskId);
    _tasks.removeWhere((t) => t.id == taskId);
    notifyListeners();
  }

  void toggleItemChecked(String taskId) {
    final task = _tasks.firstWhere((t) => t.id == taskId);
    task.isChecked = !task.isChecked;
    notifyListeners();
  }

  void toggleAllChecked(bool checked) {
    for (final task in _tasks) {
      task.isChecked = checked;
    }
    notifyListeners();
  }

  void pauseCheckedTasks() {
    final targets = _tasks.where((t) => t.isChecked).toList();
    for (final task in targets) {
      pauseTask(task.id);
    }
  }

  void resumeCheckedTasks() {
    final targets = _tasks.where((t) => t.isChecked).toList();
    for (final task in targets) {
      resumeTask(task.id);
    }
  }

  void cancelCheckedTasks() {
    final targets = _tasks.where((t) => t.isChecked).toList();
    for (final task in targets) {
      cancelTask(task.id);
    }
  }

  void deleteCheckedTasks() {
    _tasks.removeWhere((t) => t.isChecked);
    notifyListeners();
  }

  void clearCompleted() {
    _tasks.removeWhere((t) => t.status == UploadStatus.completed);
    notifyListeners();
  }

  void _sortTasks() {
    _tasks.sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }
}
