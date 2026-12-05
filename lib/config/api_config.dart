import 'package:flutter/foundation.dart';

/// API接続先の設定。
///
/// 実行時に `--dart-define=API_BASE_URL=http://xxx:8080` を渡すと上書きできる。
/// 指定がない場合は実行環境に応じて自動で切り替える。
class ApiConfig {
  ApiConfig._();

  static const String _overrideBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Androidエミュレータからホストマシンを指すアドレス
  static const String androidEmulatorBaseUrl = 'http://10.0.2.2:8080';

  /// iOSシミュレータ / Flutter Web から見たローカルホスト
  static const String localhostBaseUrl = 'http://localhost:8080';

  /// リクエストのタイムアウト
  /// （ジャンク検証で大量データを DL するため、1 分にしている）
  static const Duration timeout = Duration(minutes: 1);

  static String get baseUrl {
    if (_overrideBaseUrl.isNotEmpty) return _overrideBaseUrl;
    if (kIsWeb) return localhostBaseUrl;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return androidEmulatorBaseUrl;
    }
    return localhostBaseUrl;
  }
}
