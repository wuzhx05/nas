// ignore_for_file: constant_identifier_names

import 'dart:typed_data';
import 'package:uuid/uuid.dart';

enum UploadStatus {
  pending,
  uploading,
  paused,
  completed,
  failed,
  canceled
}

class UploadTask {
  final String id;
  final String taskId;
  final String fileName;
  final String targetPath;
  final String? localPath;
  final Uint8List? bytes;
  int sentBytes;
  int totalBytes;
  UploadStatus status;
  String? errorMessage;
  DateTime createdAt;
  bool isChecked;

  double get progress => totalBytes > 0 ? sentBytes / totalBytes : 0.0;

  UploadTask({
    required this.id,
    required this.taskId,
    required this.fileName,
    required this.targetPath,
    this.localPath,
    this.bytes,
    this.sentBytes = 0,
    this.totalBytes = 0,
    this.status = UploadStatus.pending,
    this.errorMessage,
    required this.createdAt,
    this.isChecked = false,
  });

  factory UploadTask.create({
    required String fileName,
    required String targetPath,
    String? localPath,
    Uint8List? bytes,
    int totalBytes = 0,
  }) {
    return UploadTask(
      id: const Uuid().v4(),
      taskId: const Uuid().v4().hashCode.toString(),
      fileName: fileName,
      targetPath: targetPath,
      localPath: localPath,
      bytes: bytes,
      totalBytes: totalBytes,
      createdAt: DateTime.now(),
    );
  }
}
