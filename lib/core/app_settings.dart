import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ClickSoundOption {
  const ClickSoundOption({
    required this.id,
    required this.title,
    required this.description,
    required this.assetPath,
  });

  final String id;
  final String title;
  final String description;
  final String assetPath;
}

class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings i = AppSettings._();

  static const clickSounds = [
    ClickSoundOption(
      id: 'click',
      title: 'Click gốc',
      description: 'Âm thanh từ tệp click.wav của bạn',
      assetPath: 'assets/sounds/click.wav',
    ),
    ClickSoundOption(
      id: 'tap_tap',
      title: 'Tách tách',
      description: 'Hai tiếng click ngắn liên tiếp',
      assetPath: 'assets/sounds/tap_tap.wav',
    ),
  ];

  late SharedPreferences _preferences;
  bool hapticsEnabled = true;
  bool soundsEnabled = true;
  bool snowEnabled = true;
  bool autoChristmas = true;
  bool amoled = false;
  String themeId = 'default';
  int customColor = 0xFFB36BFF;
  String clickSoundId = 'click';
  double clickSoundVolume = 0.8;

  Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
    hapticsEnabled = _preferences.getBool('settings_haptics') ?? true;
    soundsEnabled = _preferences.getBool('settings_sounds') ?? true;
    snowEnabled = _preferences.getBool('settings_snow') ?? true;
    autoChristmas = _preferences.getBool('settings_auto_christmas') ?? true;
    amoled = _preferences.getBool('settings_amoled') ?? false;
    themeId = _preferences.getString('settings_theme') ?? 'default';
    customColor = _preferences.getInt('settings_custom_color') ?? 0xFFB36BFF;
    final savedSoundId = _preferences.getString('settings_click_sound') ?? 'click';
    clickSoundId = clickSounds.any((sound) => sound.id == savedSoundId) ? savedSoundId : 'click';
    final savedVolume = _preferences.getDouble('settings_click_volume') ?? 0.8;
    clickSoundVolume = savedVolume.isFinite && savedVolume >= 0 && savedVolume <= 1 ? savedVolume : 0.8;
  }

  Future<void> setHapticsEnabled(bool enabled) =>
      _setBool('settings_haptics', enabled, () => hapticsEnabled, (value) => hapticsEnabled = value);

  Future<void> setSoundsEnabled(bool enabled) =>
      _setBool('settings_sounds', enabled, () => soundsEnabled, (value) => soundsEnabled = value);

  Future<void> setSnowEnabled(bool enabled) =>
      _setBool('settings_snow', enabled, () => snowEnabled, (value) => snowEnabled = value);

  Future<void> setAutoChristmas(bool enabled) => _setBool(
        'settings_auto_christmas',
        enabled,
        () => autoChristmas,
        (value) => autoChristmas = value,
      );

  Future<void> setAmoled(bool enabled) =>
      _setBool('settings_amoled', enabled, () => amoled, (value) => amoled = value);

  Future<void> setThemeId(String id) =>
      _setValue('settings_theme', id, () => themeId, (value) => themeId = value);

  Future<void> setCustomColor(int color) => _setValue(
        'settings_custom_color',
        color,
        () => customColor,
        (value) => customColor = value,
      );

  Future<void> setClickSoundId(String id) async {
    if (!clickSounds.any((sound) => sound.id == id)) {
      throw ArgumentError.value(id, 'id', 'Unknown click sound');
    }
    final previous = clickSoundId;
    if (previous == id) return;
    clickSoundId = id;
    notifyListeners();
    try {
      if (!await _preferences.setString('settings_click_sound', id)) {
        throw StateError('Could not save setting: settings_click_sound');
      }
    } catch (_) {
      clickSoundId = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setClickSoundVolume(double volume) async {
    if (!volume.isFinite || volume < 0 || volume > 1) {
      throw ArgumentError.value(volume, 'volume', 'Volume must be between 0 and 1');
    }
    final previous = clickSoundVolume;
    if (previous == volume) return;
    clickSoundVolume = volume;
    notifyListeners();
    try {
      if (!await _preferences.setDouble('settings_click_volume', volume)) {
        throw StateError('Could not save setting: settings_click_volume');
      }
    } catch (_) {
      clickSoundVolume = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _setBool(
    String key,
    bool value,
    bool Function() read,
    void Function(bool) write,
  ) async {
    await _setValue(key, value, read, write);
  }

  Future<void> _setValue<T>(
    String key,
    T value,
    T Function() read,
    void Function(T) write,
  ) async {
    final previous = read();
    if (previous == value) return;
    write(value);
    notifyListeners();
    try {
      final saved = switch (value) {
        bool v => await _preferences.setBool(key, v),
        int v => await _preferences.setInt(key, v),
        String v => await _preferences.setString(key, v),
        _ => throw ArgumentError.value(value, 'value', 'Unsupported setting type'),
      };
      if (!saved) {
        throw StateError('Could not save setting: $key');
      }
    } catch (_) {
      write(previous);
      notifyListeners();
      rethrow;
    }
  }
}
