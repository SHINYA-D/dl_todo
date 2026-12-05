/// 一覧表示用の Todo（メモは全文ではなく、先頭部分と文字数だけを持つ）。
///
/// メモ全文を DB から読むと、sqflite の結果受け取り（MethodChannel）で
/// メイン Isolate の UTF-8 デコードが重くなり、ジャンクの原因になる。
/// そのため、先頭部分と文字数は SQL 側（substr / length）で計算して受け取る。
class TodoListItem {
  const TodoListItem({
    required this.id,
    required this.title,
    required this.done,
    required this.memoPreview,
    required this.memoLength,
    required this.createdAt,
  });

  final int id;
  final String title;
  final bool done;

  /// メモの先頭部分（メモ全文が長い場合は末尾に「…」が付く）。メモなしは null
  final String? memoPreview;

  /// メモの文字数（コードポイント単位 ＝ `String.runes.length` と同じ）。メモなしは null
  final int? memoLength;

  /// UTCの日時（表示時に toLocal() で端末のローカル時刻に変換する）
  final DateTime createdAt;

  /// [TodoRepository.getLocalTodoListItems] の SQL の結果行から生成する。
  ///
  /// [previewLength] は SQL の substr で切り出した文字数。
  /// 全文がそれより長ければ「…」を付ける。
  factory TodoListItem.fromRow(
    Map<String, Object?> row, {
    required int previewLength,
  }) {
    final preview = row['memo_preview'] as String?;
    final length = row['memo_length'] as int?;
    return TodoListItem(
      id: row['id'] as int,
      title: row['title'] as String,
      done: (row['done'] as int) == 1,
      memoPreview: preview != null && length != null && length > previewLength
          ? '$preview…'
          : preview,
      memoLength: length,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }
}
