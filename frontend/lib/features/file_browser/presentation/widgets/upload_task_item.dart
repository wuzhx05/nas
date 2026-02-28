import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../domain/entities/upload_task.dart';
import '../providers/upload_provider.dart';

class UploadTaskItem extends StatelessWidget {
  final UploadTask task;

  const UploadTaskItem({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<UploadProvider>(context, listen: false);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Checkbox(
                  value: task.isChecked,
                  onChanged: (val) => provider.toggleItemChecked(task.id),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.fileName,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _getStatusText(task),
                        style: TextStyle(
                          fontSize: 12,
                          color: _getStatusColor(task.status),
                        ),
                      ),
                    ],
                  ),
                ),
                _buildActionButtons(task, provider),
              ],
            ),
            if (task.status == UploadStatus.uploading ||
                task.status == UploadStatus.paused)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(
                  value: task.progress,
                  backgroundColor: Colors.grey[200],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(UploadTask task, UploadProvider provider) {
    if (task.status == UploadStatus.completed) {
      return IconButton(
        icon: const Icon(Icons.check_circle, color: Colors.green),
        onPressed: () => provider.deleteTask(task.id),
      );
    }

    if (task.status == UploadStatus.failed || task.status == UploadStatus.canceled) {
      return IconButton(
        icon: const Icon(Icons.refresh, color: Colors.orange),
        onPressed: () => provider.resumeTask(task.id),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (task.status == UploadStatus.uploading || task.status == UploadStatus.pending)
          IconButton(
            icon: const Icon(Icons.pause, color: Colors.amber),
            onPressed: () => provider.pauseTask(task.id),
          ),
        if (task.status == UploadStatus.paused)
          IconButton(
            icon: const Icon(Icons.play_arrow, color: Colors.green),
            onPressed: () => provider.resumeTask(task.id),
          ),
        IconButton(
          icon: const Icon(Icons.close, color: Colors.red),
          onPressed: () => provider.cancelTask(task.id),
        ),
      ],
    );
  }

  String _getStatusText(UploadTask task) {
    switch (task.status) {
      case UploadStatus.pending:
        return '排队中...';
      case UploadStatus.uploading:
        return '${(task.progress * 100).toStringAsFixed(1)}%';
      case UploadStatus.paused:
        return '已暂停';
      case UploadStatus.completed:
        return '已完成';
      case UploadStatus.failed:
        return '上传失败: ${task.errorMessage ?? ""}';
      case UploadStatus.canceled:
        return '已取消';
    }
  }

  Color _getStatusColor(UploadStatus status) {
    switch (status) {
      case UploadStatus.completed:
        return Colors.green;
      case UploadStatus.failed:
        return Colors.red;
      case UploadStatus.paused:
        return Colors.amber;
      case UploadStatus.pending:
        return Colors.blue;
      case UploadStatus.uploading:
        return Colors.blueAccent;
      case UploadStatus.canceled:
        return Colors.grey;
    }
  }
}
