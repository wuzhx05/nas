import 'package:flutter/material.dart';
import '../../domain/entities/download_task.dart';
import '../providers/download_provider.dart';
import 'package:provider/provider.dart';

class DownloadTaskItem extends StatelessWidget {
  final DownloadTask task;

  const DownloadTaskItem({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<DownloadProvider>(context, listen: false);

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
                _buildActionButtons(context, task, provider),
              ],
            ),
            if (task.status == DownloadStatus.downloading ||
                task.status == DownloadStatus.paused)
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

  Widget _buildActionButtons(
      BuildContext context, DownloadTask task, DownloadProvider provider) {
    if (task.status == DownloadStatus.completed) {
      return IconButton(
        icon: const Icon(Icons.folder_open, color: Colors.blue),
        onPressed: () => provider.openTaskFile(task.id),
      );
    }
    
    if (task.status == DownloadStatus.failed || task.status == DownloadStatus.canceled) {
      return IconButton(
        icon: const Icon(Icons.refresh, color: Colors.orange),
        onPressed: () => provider.resumeTask(task.id),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (task.status == DownloadStatus.downloading || task.status == DownloadStatus.pending)
          IconButton(
            icon: const Icon(Icons.pause, color: Colors.amber),
            onPressed: () => provider.pauseTask(task.id),
          ),
        if (task.status == DownloadStatus.paused)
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

  String _getStatusText(DownloadTask task) {
    switch (task.status) {
      case DownloadStatus.pending:
        return '排队中...';
      case DownloadStatus.downloading:
        return '${(task.progress * 100).toStringAsFixed(1)}%';
      case DownloadStatus.paused:
        return '已暂停';
      case DownloadStatus.completed:
        return '已完成';
      case DownloadStatus.failed:
        return '下载失败: ${task.errorMessage ?? ""}';
      case DownloadStatus.canceled:
        return '已取消';
    }
  }

  Color _getStatusColor(DownloadStatus status) {
    switch (status) {
      case DownloadStatus.completed:
        return Colors.green;
      case DownloadStatus.failed:
        return Colors.red;
      case DownloadStatus.paused:
        return Colors.amber;
      case DownloadStatus.pending:
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }
}
