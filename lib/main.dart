import 'package:flutter/material.dart';

import 'pages/todo_list_page.dart';

void main() {
  runApp(const DlTodoApp());
}

class DlTodoApp extends StatelessWidget {
  const DlTodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DL Todo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.orange),
        useMaterial3: true,
      ),
      // 起動直後に Todo 一覧（ローカルDBへのDL画面）を表示する
      home: const TodoListPage(),
    );
  }
}
