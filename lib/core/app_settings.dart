import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings i = AppSettings._();

  late SharedPreferences _p;
  bool hapticsEnabled = true;
  bool soundsEnabled = true;
  bool snowEnabled = true;
  bool autoChristmas = true;
  bool autoTet = true;
  bool volumeKeys = false;
  bool amoled = false;
  String themeId = 'default';
  int customColor = 0xFFB36BFF;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    hapticsEnabled = _p.getBool('settings_haptics') ?? true;
    soundsEnabled = _p.getBool('settings_sounds') ?? true;
    snowEnabled = _p.getBool('settings_snow') ?? true;
    autoChristmas = _p.getBool('settings_auto_christmas') ?? true;
    autoTet = _p.getBool('settings_auto_tet') ?? true;
    volumeKeys = _p.getBool('settings_volume_keys') ?? false;
    amoled = _p.getBool('settings_amoled') ?? false;
    themeId = _p.getString('settings_theme') ?? 'default';
    customColor = _p.getInt('settings_custom_color') ?? 0xFFB36BFF;
  }

  Future<void> setHapticsEnabled(bool v) => _set('settings_haptics', v, () => hapticsEnabled = v);
  Future<void> setSoundsEnabled(bool v) => _set('settings_sounds', v, () => soundsEnabled = v);
  Future<void> setSnowEnabled(bool v) => _set('settings_snow', v, () => snowEnabled = v);
  Future<void> setAutoChristmas(bool v) => _set('settings_auto_christmas', v, () => autoChristmas = v);
  Future<void> setAutoTet(bool v) => _set('settings_auto_tet', v, () => autoTet = v);
  Future<void> setVolumeKeys(bool v) => _set('settings_volume_keys', v, () => volumeKeys = v);
  Future<void> setAmoled(bool v) => _set('settings_amoled', v, () => amoled = v);
  Future<void> setThemeId(String v) => _set('settings_theme', v, () => themeId = v);
  Future<void> setCustomColor(int v) => _set('settings_custom_color', v, () => customColor = v);

  Future<void> _set(String key, Object value, void Function() apply) async {
    apply();
    notifyListeners();
    try {
      if (value is bool) {
        await _p.setBool(key, value);
      } else if (value is int) {
        await _p.setInt(key, value);
      } else if (value is String) {
        await _p.setString(key, value);
      }
    } catch (e) {
      debugPrint('Không lưu được cài đặt $key: $e');
    }
  }
}
