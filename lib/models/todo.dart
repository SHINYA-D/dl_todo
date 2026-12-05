class Todo {
  const Todo({
    required this.id,
    required this.title,
    required this.done,
    required this.memo,
    required this.createdAt,
  });

  final int id;
  final String title;
  final bool done;
  final String? memo;

  /// UTCの日時（表示時に toLocal() で端末のローカル時刻に変換する）
  final DateTime createdAt;

  factory Todo.fromJson(Map<String, dynamic> json) {
    return Todo(
      id: json['id'] as int,
      title: json['title'] as String,
      done: json['done'] as bool,
      memo: json['memo'] as String?,
      createdAt: _parseUtc(json['createdAt'] as String),
    );
  }

  /// SQLiteの行から生成する
  factory Todo.fromMap(Map<String, Object?> map) {
    return Todo(
      id: map['id'] as int,
      title: map['title'] as String,
      done: (map['done'] as int) == 1,
      memo: map['memo'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  /// SQLiteへ保存する形式に変換する
  /// （bool は 0/1、日時は UTC の ISO 8601 文字列で保存）
  Map<String, Object?> toMap() {
    return {
      'id': id,
      'title': title,
      'done': done ? 1 : 0,
      'memo': memo,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  /// BEはタイムゾーンなしのISO 8601（値はUTC）で返すため、UTCとして解釈する。
  /// 念のため、すでにタイムゾーン指定がある場合はそのまま解釈する。
  static DateTime _parseUtc(String value) {
    final hasZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(value);
    return DateTime.parse(hasZone ? value : '${value}Z');
  }
}
