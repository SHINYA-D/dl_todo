// TODO(ジャンク調査): Timeline の目印用。調査が終わったら目印と一緒に削除する
import 'dart:developer' show Timeline, TimelineTask;
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../config/api_config.dart';
import '../db/app_database.dart';
import '../models/todo.dart';
import '../models/todo_list_item.dart';
import '../services/todo_api.dart';

/// ローカルDB保存時のエラー（画面表示用のメッセージを持つ）
class TodoLocalDbException implements Exception {
  const TodoLocalDbException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 【実験】DL処理のどこまでを別Isolateで行うか
enum DownloadMode {
  /// 通信・JSON解析・DB保存をすべてメインIsolateで行う（修正前）
  allInMain('main'),

  /// 通信・JSON解析・DB保存をまとめて別Isolateで行う（修正後）
  allInIsolate('isolate');

  const DownloadMode(this.label);

  /// 画面に表示する名前
  final String label;
}

/// DL処理の結果（保存件数と、計測した処理時間）
class TodoDownloadResult {
  const TodoDownloadResult({
    required this.count,
    required this.mode,
    required this.apiElapsed,
    required this.parseElapsed,
    required this.dbSaveElapsed,
  });

  /// ローカルDBに保存した件数
  final int count;

  /// どのモードでDLしたか
  final DownloadMode mode;

  /// API通信にかかった時間（レスポンス受信まで）
  final Duration apiElapsed;

  /// JSON解析にかかった時間
  final Duration parseElapsed;

  /// ローカルDBへの保存（トランザクション）にかかった時間
  final Duration dbSaveElapsed;
}

/// APIとローカルDB(SQLite)の橋渡しをするリポジトリ。
///
/// 画面はこのリポジトリ経由でローカルDBのデータのみを表示する。
class TodoRepository {
  TodoRepository({
    TodoApi? api,
    Future<Database> Function()? openDb,
    Future<TodoDownloadResult> Function()? downloadInIsolate,
  })  : _api = api ?? TodoApi(),
        _openDb = openDb ?? (() => AppDatabase.instance),
        _downloadInIsolate =
            downloadInIsolate ?? downloadTodosInBackgroundIsolate;

  final TodoApi _api;
  final Future<Database> Function() _openDb;

  /// [DownloadMode.allInIsolate] のときに使う処理（テストでは差し替える）
  final Future<TodoDownloadResult> Function() _downloadInIsolate;

  /// APIからTodo一覧を取得し、トランザクション内でローカルDBへ保存（DL）する。
  ///
  /// 既存データを全削除 → 取得データを一括INSERT を1トランザクションで行うため、
  /// 途中で失敗した場合はロールバックされ、DL前のデータがそのまま残る。
  /// 戻り値は保存件数と、API取得・JSON解析・DB保存それぞれの処理時間。
  ///
  /// [mode] で、メインIsolateで行うか、別Isolateで行うかを切り替える（[DownloadMode] を参照）。
  /// 別Isolateは画面描画を止めないための仕組みで、処理自体が速くなるとは限らない。
  Future<TodoDownloadResult> downloadTodos({
    DownloadMode mode = DownloadMode.allInMain,
  }) async {
    return switch (mode) {
      DownloadMode.allInMain => downloadAndSaveTodos(
          api: _api,
          openDb: _openDb,
          mode: mode,
        ),
      DownloadMode.allInIsolate => _downloadInIsolate(),
    };
  }

  /// ローカルDBのTodoをすべて削除する。戻り値は削除した件数。
  ///
  /// サーバー（API側のDB）のデータは消えないので、再度DLすれば元に戻る。
  Future<int> deleteAllLocalTodos() async {
    final db = await _openDb();
    try {
      return await db.delete(AppDatabase.todosTable);
    } on DatabaseException catch (e) {
      throw TodoLocalDbException('ローカルDBの削除に失敗しました\n$e');
    }
  }

  /// 一覧に表示するメモの先頭の文字数
  static const int memoPreviewLength = 40;

  /// ローカルDBから一覧表示用のTodoを取得する（ID昇順）。
  ///
  /// メモ全文は読まず、先頭 [memoPreviewLength] 文字と文字数だけを SQL で計算して受け取る。
  /// （SQLite の substr / length は TEXT を文字＝コードポイント単位で扱うので、
  ///   絵文字の途中で切れず、文字数も `String.runes.length` と一致する）
  /// メモ全文を MethodChannel で受け取ると、メイン Isolate の UTF-8 デコードが重くなり
  /// ジャンクになるため、一覧ではこちらを使う。
  Future<List<TodoListItem>> getLocalTodoListItems() async {
    // TODO(ジャンク調査): 修正前と比べられるよう、getLocalTodos と同じ「ML_DB_READ」の目印を使う。調査後に削除する
    final dbReadTask = TimelineTask()..start('ML_DB_READ');
    final List<Map<String, Object?>> rows;
    try {
      final db = await _openDb();
      rows = await db.rawQuery('''
        SELECT id, title, done, created_at,
               substr(memo, 1, $memoPreviewLength) AS memo_preview,
               length(memo) AS memo_length
        FROM ${AppDatabase.todosTable}
        ORDER BY id ASC
      ''');
    } finally {
      dbReadTask.finish();
    }
    // TODO(ジャンク調査): 修正前と比べられるよう、同じ「ML_DB_ROW_TO_TODO」の目印を使う。調査後に削除する
    return Timeline.timeSync(
      'ML_DB_ROW_TO_TODO',
      () => rows
          .map((row) =>
              TodoListItem.fromRow(row, previewLength: memoPreviewLength))
          .toList(),
    );
  }

  /// ローカルDBからTodo一覧を取得する（ID昇順・メモ全文を含む）。
  ///
  /// メモ全文を読むため、件数やメモが多いと重い。一覧表示には [getLocalTodoListItems] を使う。
  Future<List<Todo>> getLocalTodos() async {
    // TODO(ジャンク調査): DevTools の Timeline Events に「ML_DB_READ」と表示させる目印。
    // 非同期処理なので TimelineTask を使う（DBへの問い合わせ〜結果の受け取りまでが1本の棒になる）。調査後に削除する
    final dbReadTask = TimelineTask()..start('ML_DB_READ');
    final List<Map<String, Object?>> rows;
    try {
      final db = await _openDb();
      rows = await db.query(AppDatabase.todosTable, orderBy: 'id ASC');
    } finally {
      dbReadTask.finish();
    }
    // TODO(ジャンク調査): DevTools の Timeline Events に「ML_DB_ROW_TO_TODO」と表示させる目印。
    // 読み込んだ行を Todo に変換する時間がわかる。調査後に削除する
    return Timeline.timeSync(
      'ML_DB_ROW_TO_TODO',
      () => rows.map(Todo.fromMap).toList(),
    );
  }

  void close() => _api.close();
}

/// 通信 → JSON解析 → DB保存 を行う本体。
///
/// メインIsolateからも、別Isolateからも同じ処理を呼べるよう、クラスの外に置いている。
/// どのIsolateで動いたかは、DevTools の Timeline Events で
/// 「ML_API_FETCH」「ML_JSON_PARSE」「ML_DB_SAVE」の目印がどの行に出るかで確かめられる。
Future<TodoDownloadResult> downloadAndSaveTodos({
  required TodoApi api,
  required Future<Database> Function() openDb,
  required DownloadMode mode,
}) async {
  // 通信はトランザクションの外で行う（DBロックを長時間保持しないため）
  final apiWatch = Stopwatch()..start();
  // TODO(ジャンク調査): DevTools の Timeline Events に「ML_API_FETCH」と表示させる目印。調査後に削除する
  final apiTask = TimelineTask()..start('ML_API_FETCH');
  final Uint8List bodyBytes;
  try {
    bodyBytes = await api.fetchTodosBytes();
  } finally {
    apiTask.finish();
  }
  apiWatch.stop();

  final parseWatch = Stopwatch()..start();
  // 「ML_JSON_PARSE」の目印は parseTodos の中にある（どのモードでも記録される）
  final todos = parseTodos(bodyBytes);
  parseWatch.stop();

  final dbWatch = Stopwatch()..start();
  // TODO(ジャンク調査): DevTools の Timeline Events に「ML_DB_SAVE」と表示させる目印。
  // 非同期処理なので TimelineTask を使う（開始〜完了までが1本の棒になる）。調査後に削除する
  final dbSaveTask = TimelineTask()..start('ML_DB_SAVE');
  try {
    final db = await openDb();
    await db.transaction((txn) async {
      await txn.delete(AppDatabase.todosTable);
      final batch = txn.batch();
      for (final todo in todos) {
        batch.insert(
          AppDatabase.todosTable,
          todo.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  } on DatabaseException catch (e) {
    throw TodoLocalDbException('ローカルDBへの保存に失敗しました\n$e');
  } finally {
    // TODO(ジャンク調査): 「ML_DB_SAVE」の目印の終わり。調査後に削除する
    dbSaveTask.finish();
  }
  dbWatch.stop();

  return TodoDownloadResult(
    count: todos.length,
    mode: mode,
    apiElapsed: apiWatch.elapsed,
    parseElapsed: parseWatch.elapsed,
    dbSaveElapsed: dbWatch.elapsed,
  );
}

/// 通信 → JSON解析 → DB保存 をまとめて別Isolateで行う（[DownloadMode.allInIsolate]）。
///
/// メインIsolateに戻ってくるのは、件数と処理時間だけ。
/// 大きなデータ（レスポンス本文や Todo の一覧）は、メインIsolateを一度も通らない。
///
/// sqflite を別Isolateから使うときの注意（sqflite の doc/usage_recommendations.md より）:
/// - 別Isolateでは `singleInstance: false` で専用の接続を開く（メインの接続は使い回さない）
/// - トランザクションの仕組みは、複数のIsolateから同時に使うことを想定していない。
///   そのため、DL中は画面のボタンを押せないようにして、メイン側からDBに触らないようにしている
Future<TodoDownloadResult> downloadTodosInBackgroundIsolate() async {
  // 別Isolateからプラグイン（sqflite の MethodChannel）を使うための鍵。メインIsolateでしか取れない
  final token = RootIsolateToken.instance!;
  final baseUrl = ApiConfig.baseUrl;
  final dbPath = await AppDatabase.path;

  // Isolate.run に渡す関数が持ち込むのは、上の3つ（送れる値）だけにする
  return Isolate.run(() async {
    BackgroundIsolateBinaryMessenger.ensureInitialized(token);
    final api = TodoApi(baseUrl: baseUrl);
    Database? db;
    try {
      return await downloadAndSaveTodos(
        api: api,
        openDb: () async =>
            db = await AppDatabase.openSeparateConnection(dbPath),
        mode: DownloadMode.allInIsolate,
      );
    } finally {
      api.close();
      // singleInstance: false で開いた、このIsolate専用の接続なので、閉じてもメイン側には影響しない
      await db?.close();
    }
  });
}
