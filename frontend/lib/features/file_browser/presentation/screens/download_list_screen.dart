import 'package:flutter/material.dart';
import '../widgets/download_task_list.dart';

class DownloadListScreen extends StatelessWidget {
  const DownloadListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('下载任务'),
      ),
      body: Column(
        children: const [
          Expanded(child: DownloadTaskList()),
        ],
      ),
    );
  }
}
