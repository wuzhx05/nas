import 'package:flutter/material.dart';
import '../widgets/upload_task_list.dart';

class UploadListScreen extends StatelessWidget {
  const UploadListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('上传任务'),
      ),
      body: const Column(
        children: [
          Expanded(child: UploadTaskList()),
        ],
      ),
    );
  }
}
