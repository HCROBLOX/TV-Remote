/// Nhật ký lỗi gọn trong bộ nhớ, để người dùng sao chép gửi cho nhà phát triển.
class AppLog {
  static final List<String> _lines = [];

  static void add(String message) {
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    _lines.add('${two(t.hour)}:${two(t.minute)}:${two(t.second)}  $message');
    if (_lines.length > 300) _lines.removeRange(0, _lines.length - 300);
  }

  static bool get isEmpty => _lines.isEmpty;

  static String dump() =>
      _lines.isEmpty ? '(Chưa có lỗi nào được ghi lại)' : _lines.join('\n');

  static void clear() => _lines.clear();
}
