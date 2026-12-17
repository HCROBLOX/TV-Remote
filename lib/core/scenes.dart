import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'apps.dart';
import 'models.dart';

/// Một bước trong cảnh. type: wake | delay | key | app | vol
/// value: delay = số giây; key = tên RemoteKey; app = id ứng dụng; vol = +N / -N lần.
class SceneStep {
  const SceneStep(this.type, [this.value = '']);
  final String type;
  final String value;

  Map<String, dynamic> toJson() => {'t': type, 'v': value};
  factory SceneStep.fromJson(Map<String, dynamic> j) => SceneStep(j['t'] as String, (j['v'] ?? '') as String);

  String get label {
    switch (type) {
      case 'wake':
        return 'Bật TV';
      case 'delay':
        return 'Chờ $value giây';
      case 'app':
        final a = kApps.where((a) => a.id == value).firstOrNull;
        return 'Mở ${a?.name ?? value}';
      case 'vol':
        final n = int.tryParse(value) ?? 0;
        return n >= 0 ? 'Tăng âm lượng $n lần' : 'Giảm âm lượng ${-n} lần';
      case 'key':
        return 'Phím: ${keyLabels[value] ?? value}';
    }
    return type;
  }
}

const keyLabels = <String, String>{
  'power': 'Nguồn',
  'home': 'Home',
  'back': 'Quay lại',
  'ok': 'OK',
  'menu': 'Menu',
  'input': 'Nguồn vào',
  'mute': 'Tắt tiếng',
  'chUp': 'Kênh +',
  'chDown': 'Kênh -',
  'guide': 'Hướng dẫn',
};

class Scene {
  Scene({required this.id, required this.name, required this.steps});
  final String id;
  String name;
  List<SceneStep> steps;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'steps': steps.map((e) => e.toJson()).toList()};
  factory Scene.fromJson(Map<String, dynamic> j) => Scene(
        id: j['id'] as String,
        name: j['name'] as String,
        steps: (j['steps'] as List).map((e) => SceneStep.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      );
}

/// Danh sách cảnh (macro) của người dùng, lưu trên máy.
class SceneStore extends ChangeNotifier {
  SceneStore._();
  static final SceneStore i = SceneStore._();

  late SharedPreferences _p;
  List<Scene> scenes = [];

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    final raw = _p.getString('scenes');
    if (raw != null) {
      try {
        scenes = (jsonDecode(raw) as List).map((e) => Scene.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      } catch (_) {
        scenes = [];
      }
    }
  }

  Future<void> upsert(Scene s) async {
    final i = scenes.indexWhere((e) => e.id == s.id);
    if (i >= 0) {
      scenes[i] = s;
    } else {
      scenes.add(s);
    }
    await _save();
  }

  Future<void> remove(Scene s) async {
    scenes.removeWhere((e) => e.id == s.id);
    await _save();
  }

  Future<void> _save() async {
    await _p.setString('scenes', jsonEncode(scenes.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  /// Gợi ý sẵn khi người dùng chưa có cảnh nào.
  static Scene starter() => Scene(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: 'Xem phim',
        steps: const [SceneStep('wake'), SceneStep('delay', '8'), SceneStep('app', 'netflix')],
      );
}

RemoteKey? keyByName(String name) {
  for (final k in RemoteKey.values) {
    if (k.name == name) return k;
  }
  return null;
}
