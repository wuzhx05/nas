// ignore_for_file: constant_identifier_names

import 'package:uuid/uuid.dart';

enum DownloadStatus {
  pending,
  downloading,
  paused,
  completed,
  failed,
  canceled
}

class DownloadTask {
  final String id;
  final String taskId; // For internal tracking (e.g. notifications)
  final String fileName;
  final String url;
  final String savePath;
  int receivedBytes;
  int totalBytes;
  DownloadStatus status;
  String? errorMessage;
  DateTime createdAt;
  bool isChecked;

  double get progress => totalBytes > 0 ? receivedBytes / totalBytes : 0.0;

  DownloadTask({
    required this.id,
    required this.fileName,
    required this.url,
    required this.savePath,
    this.taskId = '',
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.status = DownloadStatus.pending,
    this.errorMessage,
    required this.createdAt,
    this.isChecked = false,
  });

  factory DownloadTask.create({
    required String fileName,
    required String url,
    required String savePath,
  }) {
    return DownloadTask(
      id: const Uuid().v4(),
      taskId: const Uuid().v4().hashCode.toString(), // Simplified int-like ID for notifications
      fileName: fileName,
      url: url,
      savePath: savePath,
      createdAt: DateTime.now(),
    );
  }
}
