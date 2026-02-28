import 'package:flutter/material.dart';
import '../widgets/download_task_list.dart';
import '../widgets/upload_task_list.dart';

class TransferListScreen extends StatelessWidget {
  const TransferListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('传输任务'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.download), text: '下载'),
              Tab(icon: Icon(Icons.upload), text: '上传'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            DownloadTaskList(),
            UploadTaskList(),
          ],
        ),
      ),
    );
  }
}
