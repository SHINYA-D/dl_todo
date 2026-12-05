import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// アプリ全体で共有する SQLite データベース。
class AppDatabase {
  AppDatabase._();

  static const String _dbName = 'dl_todo.db';
  static const int _dbVersion = 1;

  static const String todosTable = 'todos';

  static Database? _db;

  /// DBファイルの場所
  static Future<String> get path async =>
      join(await getDatabasesPath(), _dbName);

  /// DBを開く（初回のみオープンし、以降は同じインスタンスを返す）
  static Future<Database> get instance async {
    final db = _db;
    if (db != null && db.isOpen) return db;
    return _db = await openDatabase(
      await path,
      version: _dbVersion,
      onCreate: _onCreate,
    );
  }

  /// 別Isolateで使うための、専用の接続を開く。
  ///
  /// メインIsolateの接続（[instance]）とは別の接続になるよう `singleInstance: false` にする。
  /// 使い終わったら呼び出し側で close する。
  static Future<Database> openSeparateConnection(String path) {
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      singleInstance: false,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $todosTable (
        id         INTEGER PRIMARY KEY,
        title      TEXT    NOT NULL,
        done       INTEGER NOT NULL,
        memo       TEXT,
        created_at TEXT    NOT NULL
      )
    ''');
  }

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
