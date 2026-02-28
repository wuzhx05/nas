import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/download_provider.dart';
import 'download_task_item.dart';

class DownloadTaskList extends StatelessWidget {
  const DownloadTaskList({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Consumer<DownloadProvider>(
            builder: (context, provider, child) {
              final allChecked = provider.tasks.isNotEmpty &&
                  provider.tasks.every((t) => t.isChecked);
              return Row(
                children: [
                  Checkbox(
                    value: allChecked,
                    onChanged: (val) => provider.toggleAllChecked(val ?? false),
                  ),
                  const Text('全选'),
                ],
              );
            },
          ),
        ),
        Expanded(
          child: Consumer<DownloadProvider>(
            builder: (context, provider, child) {
              if (provider.tasks.isEmpty) {
                return const Center(child: Text('暂无下载任务'));
              }
              return ListView.builder(
                itemCount: provider.tasks.length,
                itemBuilder: (context, index) {
                  return DownloadTaskItem(task: provider.tasks[index]);
                },
              );
            },
          ),
        ),
        Consumer<DownloadProvider>(
          builder: (context, provider, child) {
            final hasChecked = provider.tasks.any((t) => t.isChecked);
            if (!hasChecked) return const SizedBox.shrink();

            return Container(
              color: Theme.of(context).colorScheme.surfaceVariant,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    icon: const Icon(Icons.play_arrow),
                    tooltip: '开始/继续选中',
                    onPressed: () => provider.resumeCheckedTasks(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.pause),
                    tooltip: '暂停选中',
                    onPressed: () => provider.pauseCheckedTasks(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.stop),
                    tooltip: '取消选中',
                    onPressed: () => provider.cancelCheckedTasks(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete),
                    tooltip: '删除选中',
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('确认删除'),
                          content: const Text('确定要删除选中的任务吗？已下载的文件不会被物理删除。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () {
                                provider.deleteCheckedTasks();
                                Navigator.pop(ctx);
                              },
                              child: const Text('删除'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
