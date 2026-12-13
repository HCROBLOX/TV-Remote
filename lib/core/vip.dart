import 'dart:convert';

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
  final int days;

  static VipPlan fromLetter(String letter) => values.firstWhere((plan) => plan.letter == letter);
}

/// Offline activation is a soft lock, not a payment or tamper-resistant license.
class Vip extends ChangeNotifier {
  Vip._();
  static final Vip i = Vip._();

  static const _secret = 'rain-tv-remote-2026';
  late SharedPreferences _preferences;
  String? _plan;
  int _until = 0;
  List<String> _used = [];

  Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
    final raw = _preferences.getString('vip_state');
    if (raw == null) return;
    final state = jsonDecode(raw);
    if (state is! Map<String, dynamic>) {
      throw const FormatException('VIP activation data is malformed.');
    }
    final plan = state['plan'];
    final until = state['until'];
    final used = state['used'];
    if (plan is! String || until is! int || used is! List || used.any((code) => code is! String)) {
      throw const FormatException('VIP activation data is malformed.');
    }
    if (!VipPlan.values.any((candidate) => candidate.letter == plan)) {
      throw const FormatException('VIP activation plan is invalid.');
    }
    _plan = plan;
    _until = until;
    _used = used.cast<String>();
  }

  bool get isVip => _plan != null && (_until == 0 || DateTime.now().millisecondsSinceEpoch < _until);
  bool get isLifetime => isVip && _until == 0;
  String get label => _plan == null ? 'Chưa kích hoạt' : VipPlan.fromLetter(_plan!).label;

  int? get daysLeft {
    if (!isVip || _until == 0) return null;
    return ((_until - DateTime.now().millisecondsSinceEpoch) / Duration.millisecondsPerDay).ceil();
  }

  static String _signature(String plan, String id) =>
      sha256.convert('$_secret|$plan|$id'.codeUnits).toString().substring(0, 6).toUpperCase();

  static String makeCode(VipPlan plan, String id) =>
      '${plan.letter}-$id-${_signature(plan.letter, id)}';

  static String makeCode(VipPlan plan, String id) =>
      '${plan.letter}-$id-${_signature(plan.letter, id)}';

  Future<String?> activate(String raw) async {
    final code = raw.trim().toUpperCase().replaceAll(' ', '');
    final match = RegExp(r'^([WMYL])-([A-Z0-9]{6})-([A-F0-9]{6})$').firstMatch(code);
    if (match == null) return 'Mã không đúng định dạng.';
    if (match[3] != _signature(match[1]!, match[2]!)) return 'Mã không hợp lệ.';
    if (_used.contains(code)) return 'Mã này đã được dùng trên máy này.';
    if (isLifetime) return 'Bạn đã có VIP trọn đời rồi.';

    final plan = VipPlan.fromLetter(match[1]!);
    final now = DateTime.now().millisecondsSinceEpoch;
    final until = plan.days == 0
        ? 0
        : (isVip && _until > now ? _until : now) + plan.days * Duration.millisecondsPerDay;
    final used = [..._used, code];

    final saved = await _preferences.setString(
      'vip_state',
      jsonEncode({'plan': plan.letter, 'until': until, 'used': used}),
    );
    if (!saved) throw StateError('Could not save VIP activation.');
    _plan = plan.letter;
    _until = until;
    _used = used;
    notifyListeners();
    return null;
  }

  Future<void> deactivate() async {
    final removed = await _preferences.remove('vip_state');
    if (!removed) throw StateError('Could not deactivate VIP.');
    _plan = null;
    _until = 0;
    notifyListeners();
  }
}
