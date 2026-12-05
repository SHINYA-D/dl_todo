// TODO(ジャンク調査): Timeline の目印用。調査が終わったら目印と一緒に削除する
import 'dart:developer' show TimelineTask;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/api_config.dart';
import '../models/todo_list_item.dart';
import '../repositories/todo_repository.dart';

class TodoListPage extends StatefulWidget {
  const TodoListPage({super.key, this.repository});

  /// テスト等で差し替える場合に指定する
  final TodoRepository? repository;

  @override
  State<TodoListPage> createState() => _TodoListPageState();
}

class _TodoListPageState extends State<TodoListPage> {
  late final TodoRepository _repository = widget.repository ?? TodoRepository();

  bool _loading = false;

  /// 【実験】DL処理のどこまでを別Isolateで行うか
  DownloadMode _mode = DownloadMode.allInMain;
  String? _error;
  List<TodoListItem>? _todos;

  @override
  void initState() {
    super.initState();
    // 画面表示時は、前回DLしたローカルDBのデータを表示する
    _loadLocal();
  }

  @override
  void dispose() {
    _repository.close();
    super.dispose();
  }

  Future<void> _loadLocal() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final todos = await _repository.getLocalTodoListItems();
      if (!mounted) return;
      setState(() => _todos = todos);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'ローカルDBの読み込みに失敗しました\n$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// APIから取得 → ローカルDBへ保存（トランザクション） → ローカルDBから再表示
  Future<void> _download() async {
    // 【計測】DLボタン押下 〜 画面にデータが描画されるまで
    final totalWatch = Stopwatch()..start();
    // TODO(ジャンク調査): DevTools の Timeline Events に「ML_DOWNLOAD」と表示させる目印。
    // DLボタン押下 〜 一覧が画面に描かれるまでを1本の棒で囲む。
    // この棒の範囲だけを拡大して見れば、DL中の様子を ON/OFF で同じように比べられる。
    // Slice Details の Arguments に mode（allInMain / allInIsolate）が出る。調査後に削除する
    final downloadTask = TimelineTask()
      ..start('ML_DOWNLOAD', arguments: {'mode': _mode.name});
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _repository.downloadTodos(mode: _mode);

      final dbReadWatch = Stopwatch()..start();
      final todos = await _repository.getLocalTodoListItems();
      dbReadWatch.stop();

      if (!mounted) {
        // TODO(ジャンク調査): 「ML_DOWNLOAD」の目印の終わり（画面を閉じた場合）。調査後に削除する
        downloadTask.finish();
        return;
      }
      setState(() => _todos = todos);

      // setState 後、次のフレームの描画が終わった時点を「画面に表示された」とみなす
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // TODO(ジャンク調査): 「ML_DOWNLOAD」の目印の終わり（成功時）。調査後に削除する
        downloadTask.finish();
        totalWatch.stop();
        debugPrint('[DL計測] ${result.count}件 / '
            'モード: ${result.mode.label} / '
            'API通信: ${result.apiElapsed.inMilliseconds}ms / '
            'JSON解析: ${result.parseElapsed.inMilliseconds}ms / '
            'DB保存: ${result.dbSaveElapsed.inMilliseconds}ms / '
            'DB読込: ${dbReadWatch.elapsedMilliseconds}ms / '
            '合計（押下〜表示）: ${totalWatch.elapsedMilliseconds}ms');
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${result.count}件をローカルDBに保存しました')),
      );
    } catch (e) {
      // TODO(ジャンク調査): 「ML_DOWNLOAD」の目印の終わり（失敗時）。調査後に削除する
      downloadTask.finish();
      // 失敗時はロールバックされているため、表示中のローカルデータはそのまま残す
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// ローカルDBのデータをすべて削除する（確認ダイアログで OK のときだけ）
  Future<void> _deleteAllLocal() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ローカルDBを全削除'),
        content: const Text('端末に保存したTodoをすべて削除します。\n'
            'サーバーのデータは消えないので、DLすれば元に戻ります。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('削除する'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final count = await _repository.deleteAllLocalTodos();
      if (!mounted) return;
      setState(() => _todos = const []);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ローカルDBから$count件を削除しました')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Todo一覧'),
        backgroundColor: theme.colorScheme.inversePrimary,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('DL処理をどこで行うか（実験用：計測結果を比較）',
                    style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                SegmentedButton<DownloadMode>(
                  segments: [
                    for (final mode in DownloadMode.values)
                      ButtonSegment(value: mode, label: Text(mode.label)),
                  ],
                  selected: {_mode},
                  showSelectedIcon: false,
                  onSelectionChanged: _loading
                      ? null
                      : (selected) => setState(() => _mode = selected.first),
                ),
                const SizedBox(height: 4),
                Text(
                  switch (_mode) {
                    DownloadMode.allInMain => '通信・JSON解析・DB保存をすべてメインIsolateで行う',
                    DownloadMode.allInIsolate =>
                      '通信・JSON解析・DB保存をまとめて別Isolateで行う',
                  },
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : _download,
                  icon: const Icon(Icons.download),
                  label: const Text('DL（APIから取得してローカルDBに保存）'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _deleteAllLocal,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('ローカルDBのデータをすべて削除'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '接続先: ${ApiConfig.baseUrl}/api/todos\n表示データ: ローカルDB（SQLite）',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildBody(theme)),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    final todos = _todos;
    final Widget list;
    if (todos == null) {
      list = const SizedBox.shrink();
    } else if (todos.isEmpty) {
      list = const Center(
        child: Text('ローカルDBにTodoはありません\nDLボタンを押して取得してください',
            textAlign: TextAlign.center),
      );
    } else {
      list = ListView.separated(
        itemCount: todos.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) => _TodoTile(todo: todos[index]),
      );
    }
    if (error == null) return list;

    // エラー時もローカルDBのデータは表示し続ける
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: theme.colorScheme.errorContainer,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.error_outline, color: theme.colorScheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: list),
      ],
    );
  }
}

class _TodoTile extends StatelessWidget {
  const _TodoTile({required this.todo});

  final TodoListItem todo;

  static final NumberFormat _numberFormat = NumberFormat('#,###');
  static final DateFormat _dateFormat = DateFormat('yyyy/MM/dd HH:mm:ss');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 先頭部分と文字数は DB（SQL）で計算済み。
    // build のたびに長いメモを runes で数え直すと、スクロール時のジャンクになるため
    final memo = todo.memoPreview;
    final memoLength = todo.memoLength;
    return ListTile(
      leading: Icon(
        todo.done ? Icons.check_circle : Icons.radio_button_unchecked,
        color: todo.done ? Colors.green : theme.colorScheme.outline,
      ),
      title: Text('#${todo.id}  ${todo.title}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Text('状態: ${todo.done ? '完了' : '未完了'}'),
          if (memo == null)
            const Text('メモ: なし')
          else ...[
            Text(
              'メモ: $memo',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text('（${_numberFormat.format(memoLength ?? 0)}文字）'),
          ],
          Text('作成日時: ${_dateFormat.format(todo.createdAt.toLocal())}'),
        ],
      ),
      isThreeLine: true,
    );
  }
}
