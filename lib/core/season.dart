class Season {
  static bool isChristmas([DateTime? now]) {
    final date = now ?? DateTime.now();
    return date.month == 12 || (date.month == 1 && date.day <= 5);
  }

  static (String, String) greeting([DateTime? now]) {
    final date = now ?? DateTime.now();
    if (date.month == 1) {
      return ('Chúc mừng năm mới!', 'Một năm mới thật nhiều niềm vui bên gia đình.');
    }
    if (date.day == 25) return ('Giáng sinh vui vẻ!', 'Chúc bạn một mùa Noel ấm áp và bình an.');
    if (date.day > 25) return ('Giáng sinh an lành!', 'Chúc bạn và gia đình những ngày lễ thật vui.');
    final days = DateTime(date.year, 12, 25).difference(DateTime(date.year, date.month, date.day)).inDays;
    return ('Giáng sinh đang đến gần!', 'Còn $days ngày nữa là đến Noel.');
  }
}
