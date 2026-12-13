import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings i = AppSettings._();

  late SharedPreferences _preferences;
  bool hapticsEnabled = true;
  bool soundsEnabled = true;
  bool vipThemePreviewEnabled = false;

  Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
    hapticsEnabled = _preferences.getBool('settings_haptics') ?? true;
    soundsEnabled = _preferences.getBool('settings_sounds') ?? true;
    vipThemePreviewEnabled = _preferences.getBool('vip_theme_preview') ?? false;
  }

  Future<void> setHapticsEnabled(bool enabled) =>
      _setBool('settings_haptics', enabled, () => hapticsEnabled, (value) => hapticsEnabled = value);

  Future<void> setSoundsEnabled(bool enabled) =>
      _setBool('settings_sounds', enabled, () => soundsEnabled, (value) => soundsEnabled = value);

  Future<void> setVipThemePreviewEnabled(bool enabled) =>
      _setBool('vip_theme_preview', enabled, () => vipThemePreviewEnabled, (value) => vipThemePreviewEnabled = value);

  Future<void> _setBool(
    String key,
    bool value,
    bool Function() read,
    void Function(bool) write,
  ) async {
    final previous = read();
    if (previous == value) return;
    write(value);
    notifyListeners();
    try {
      if (!await _preferences.setBool(key, value)) {
        throw StateError('Could not save setting: $key');
      }
    } catch (_) {
      write(previous);
      notifyListeners();
      rethrow;
    }
  }
}
