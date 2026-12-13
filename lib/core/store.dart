import 'dart:convert';

import 'package:androidtv_direct/androidtv_direct.dart' hide TvDevice;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Lưu danh sách TV đã thêm + khóa ghép nối Android TV (trong kho bảo mật).
class Store extends ChangeNotifier {
  Store._();
  static final Store i = Store._();

  late SharedPreferences _p;
  final _secure = const FlutterSecureStorage();
  List<TvDevice> devices = [];

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    final raw = _p.getString('devices');
    if (raw != null) {
      devices = (jsonDecode(raw) as List)
          .map((e) => TvDevice.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }
  }

  Future<void> save() async {
    await _p.setString('devices', jsonEncode(devices.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  Future<void> add(TvDevice d) async {
    devices.removeWhere((e) => e.id == d.id);
    devices.add(d);
    await save();
  }

  Future<void> remove(TvDevice d) async {
    devices.removeWhere((e) => e.id == d.id);
    await save();
  }

  bool has(String ip, TvBrand b) => devices.any((e) => e.ip == ip && e.brand == b);

  /// Danh tính của app với Android TV: tạo 1 lần, dùng cho mọi TV.
  Future<TvClientIdentity> identity() async {
    final pem = await _secure.read(key: 'atv_identity');
    if (pem != null) return TvClientIdentity.fromPem(pem);
    final id = await TvClientIdentity.generate(now: DateTime.now());
    await _secure.write(key: 'atv_identity', value: id.toPem());
    return id;
  }
}
