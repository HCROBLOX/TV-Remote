enum Festive { none, christmas, tet }

/// Mùa lễ: Giáng sinh (1/12 – 5/1) và Tết Nguyên Đán (30 ngày trước đến 7 ngày sau Mùng 1).
class Season {
  /// Ngày Mùng 1 Tết (dương lịch) các năm tới. Thêm năm mới vào đây.
  static final _tet = <DateTime>[
    DateTime(2027, 2, 6),
    DateTime(2028, 1, 26),
    DateTime(2029, 2, 13),
    DateTime(2030, 2, 3),
    DateTime(2031, 1, 23),
  ];

  static DateTime _day(DateTime n) => DateTime(n.year, n.month, n.day);

  static bool isChristmas([DateTime? now]) {
    final n = now ?? DateTime.now();
    return n.month == 12 || (n.month == 1 && n.day <= 5);
  }

  /// Mùng 1 Tết gần nhất nằm trong cửa sổ lễ, hoặc null.
  static DateTime? _activeTet(DateTime now) {
    final today = _day(now);
    for (final t in _tet) {
      final days = t.difference(today).inDays;
      if (days <= 30 && days >= -7) return t;
    }
    return null;
  }

  static bool isTet([DateTime? now]) => _activeTet(now ?? DateTime.now()) != null;

  /// (tiêu đề, dòng phụ) cho banner Giáng sinh.
  static (String, String) greeting([DateTime? now]) {
    final n = now ?? DateTime.now();
    if (n.month == 1) return ('Chúc mừng năm mới!', 'Một năm mới thật nhiều niềm vui bên gia đình.');
    if (n.day == 25) return ('Giáng sinh vui vẻ!', 'Chúc bạn một mùa Noel ấm áp và bình an.');
    if (n.day > 25) return ('Giáng sinh an lành!', 'Chúc bạn và gia đình những ngày lễ thật vui.');
    final days = DateTime(n.year, 12, 25).difference(DateTime(n.year, n.month, n.day)).inDays;
    return ('Giáng sinh đang đến gần!', 'Còn $days ngày nữa là đến Noel.');
  }

  /// (tiêu đề, dòng phụ) cho banner Tết.
  static (String, String) tetGreeting([DateTime? now]) {
    final n = now ?? DateTime.now();
    final t = _activeTet(n);
    if (t == null) return ('Chúc mừng năm mới!', 'Vạn sự như ý, an khang thịnh vượng.');
    final days = t.difference(_day(n)).inDays;
    if (days > 0) return ('Tết đang đến gần!', 'Còn $days ngày nữa là Tết Nguyên Đán.');
    if (days == 0) return ('Chúc mừng năm mới!', 'Mùng 1 Tết – vạn sự như ý, an khang thịnh vượng.');
    return ('Cung chúc tân xuân!', 'Phát tài phát lộc, sức khoẻ dồi dào.');
  }
}
