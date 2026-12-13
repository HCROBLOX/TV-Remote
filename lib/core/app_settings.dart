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
      assetPath: 'sounds/click.wav',
    ),
    ClickSoundOption(
      id: 'tap_tap',
      title: 'Tách tách',
      description: 'Hai tiếng click ngắn liên tiếp',
      assetPath: 'sounds/tap_tap.wav',
    ),
  ];

  late SharedPreferences _preferences;
  bool hapticsEnabled = true;
  bool soundsEnabled = true;
  String clickSoundId = 'click';
  double clickSoundVolume = 0.8;

  Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
    hapticsEnabled = _preferences.getBool('settings_haptics') ?? true;
    soundsEnabled = _preferences.getBool('settings_sounds') ?? true;
    final savedSoundId = _preferences.getString('settings_click_sound') ?? 'click';
    clickSoundId = clickSounds.any((sound) => sound.id == savedSoundId) ? savedSoundId : 'click';
    final savedVolume = _preferences.getDouble('settings_click_volume') ?? 0.8;
    clickSoundVolume = savedVolume.isFinite && savedVolume >= 0 && savedVolume <= 1 ? savedVolume : 0.8;
  }

  Future<void> setHapticsEnabled(bool enabled) =>
      _setBool('settings_haptics', enabled, () => hapticsEnabled, (value) => hapticsEnabled = value);

  Future<void> setSoundsEnabled(bool enabled) =>
      _setBool('settings_sounds', enabled, () => soundsEnabled, (value) => soundsEnabled = value);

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
