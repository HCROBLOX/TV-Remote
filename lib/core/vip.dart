import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum VipPlan {
  week('W', 'VIP Tuần', 7),
  month('M', 'VIP Tháng', 30),
  year('Y', 'VIP Năm', 365),
  lifetime('L', 'VIP Trọn đời', 0);

  const VipPlan(this.letter, this.label, this.days);
  final String letter;
  final String label;
  final int days; // 0 = không hết hạn

  static VipPlan fromLetter(String l) => values.firstWhere((p) => p.letter == l);
}

/// Gói VIP kích hoạt bằng mã (kiểm tra ngoại tuyến).
///
/// Lưu ý: đây là cơ chế "khoá mềm" cho app cá nhân. Khoá bí mật nằm trong mã nguồn nên
/// không chống được người đọc code. Muốn bán gói VIP thật cần Google Play Billing
/// (gói `in_app_purchase`) và đưa app lên Google Play; chỉ cần thay phần `activate` này.
class Vip extends ChangeNotifier {
  Vip._();
  static final Vip i = Vip._();

  static const _secret = 'rain-tv-remote-2026';

  late SharedPreferences _p;
  String? _plan;
  int _until = 0; // mili-giây epoch; 0 = trọn đời
  List<String> _used = [];

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    _plan = _p.getString('vip_plan');
    _until = _p.getInt('vip_until') ?? 0;
    _used = _p.getStringList('vip_used') ?? [];
  }

  bool get isVip =>
      _plan != null && (_until == 0 || DateTime.now().millisecondsSinceEpoch < _until);

  bool get isLifetime => isVip && _until == 0;

  String get label => _plan == null ? 'Chưa kích hoạt' : VipPlan.fromLetter(_plan!).label;

  int? get daysLeft {
    if (!isVip || _until == 0) return null;
    final ms = _until - DateTime.now().millisecondsSinceEpoch;
    return (ms / Duration.millisecondsPerDay).ceil();
  }

  static String _sig(String plan, String id) =>
      sha256.convert('$_secret|$plan|$id'.codeUnits).toString().substring(0, 6).toUpperCase();

  /// Dùng khi tạo mã (xem README): `L-ABC123-<chữ ký>`.
  static String makeCode(VipPlan plan, String id) => '${plan.letter}-$id-${_sig(plan.letter, id)}';

  /// Trả về thông báo lỗi, hoặc null nếu kích hoạt thành công.
  Future<String?> activate(String raw) async {
    final code = raw.trim().toUpperCase().replaceAll(' ', '');
    final m = RegExp(r'^([WMYL])-([A-Z0-9]{6})-([A-F0-9]{6})$').firstMatch(code);
    if (m == null) return 'Mã không đúng định dạng.';
    if (m[3] != _sig(m[1]!, m[2]!)) return 'Mã không hợp lệ.';
    if (_used.contains(code)) return 'Mã này đã được dùng trên máy này.';
    if (isLifetime) return 'Bạn đã có VIP trọn đời rồi.';

    final plan = VipPlan.fromLetter(m[1]!);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (plan.days == 0) {
      _until = 0;
    } else {
      final base = (isVip && _until > now) ? _until : now;
      _until = base + plan.days * Duration.millisecondsPerDay;
    }
    _plan = plan.letter;
    _used = [..._used, code];
    await _p.setString('vip_plan', _plan!);
    await _p.setInt('vip_until', _until);
    await _p.setStringList('vip_used', _used);
    notifyListeners();
    return null;
  }

  Future<void> deactivate() async {
    _plan = null;
    _until = 0;
    await _p.remove('vip_plan');
    await _p.remove('vip_until');
    notifyListeners();
  }
}
