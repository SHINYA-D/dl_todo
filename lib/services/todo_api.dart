import 'dart:async';
import 'dart:convert';
// TODO(ジャンク調査): Timeline の目印用。調査が終わったら目印と一緒に削除する
import 'dart:developer' show Timeline;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/todo.dart';

/// Todo API呼び出し時のエラー（画面表示用のメッセージを持つ）
class TodoApiException implements Exception {
  const TodoApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TodoApi {
  TodoApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? ApiConfig.baseUrl;

  final http.Client _client;
  final String _baseUrl;

  /// GET /api/todos（通信 + JSON解析）
  Future<List<Todo>> fetchTodos() async {
    return parseTodos(await fetchTodosBytes());
  }

  /// GET /api/todos のレスポンス本文（未解析のバイト列）を取得する。
  /// 通信とJSON解析の時間を分けて計測するために、通信部分だけを切り出している。
  Future<Uint8List> fetchTodosBytes() async {
    final uri = Uri.parse('$_baseUrl/api/todos');
    final http.Response res;
    try {
      res = await _client.get(uri).timeout(ApiConfig.timeout);
    } on TimeoutException {
      throw TodoApiException(
          'タイムアウトしました（${ApiConfig.timeout.inSeconds}秒）\n$uri');
    } on http.ClientException catch (e) {
      // 接続拒否（BE未起動）など。IO環境では SocketException もこれに包まれる。
      throw TodoApiException('サーバーに接続できませんでした\n$uri\n${e.message}');
    }

    if (res.statusCode != 200) {
      throw TodoApiException('HTTPエラー: ${res.statusCode}\n$uri');
    }
    return res.bodyBytes;
  }

  void close() => _client.close();
}

/// レスポンス本文（バイト列）を Todo 一覧に変換する。
///
/// 別Isolate（「isolate」モードの `Isolate.run` の中）からも呼ぶため、クラスの外（トップレベル関数）に定義している。
List<Todo> parseTodos(Uint8List bodyBytes) {
  // TODO(ジャンク調査): DevTools の Timeline Events に「ML_JSON_PARSE」と表示させる目印。
  // 関数の中に置いているので、Isolate ON/OFF どちらでも記録される。
  //   OFF → 1.ui（メイン）の行に出る ＝ 画面を描くスレッドを塞いでいる
  //   ON  → DartWorker の行に出る    ＝ 裏方で動いていて、画面は止まらない
  // 調査後に削除する
  return Timeline.timeSync('ML_JSON_PARSE', () {
    try {
      // 日本語の文字化け対策として bodyBytes を UTF-8 でデコードする
      final decoded = jsonDecode(utf8.decode(bodyBytes)) as List<dynamic>;
      return decoded
          .map((e) => Todo.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw TodoApiException('レスポンスの解析に失敗しました\n$e');
    }
  });
}
