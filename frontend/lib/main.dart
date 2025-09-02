import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'screens/file_browser_screen.dart';
import 'services/file_browser_provider.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => FileBrowserProvider(),
      child: MaterialApp(
        title: 'File Browser',
        theme: ThemeData(
          primarySwatch: Colors.blue,
          useMaterial3: true,
        ),
        home: const FileBrowserScreen(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
