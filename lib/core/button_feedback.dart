import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

import 'app_settings.dart';

class ButtonFeedback {
  ButtonFeedback._();

  static final ButtonFeedback i = ButtonFeedback._();
  final Map<String, Future<AudioPool?>> _soundPools = {};

  Future<void> init() async {
    await Future.wait(AppSettings.clickSounds.map((sound) => _poolFor(sound.id)));
  }

  Future<void> play() async {
    final settings = AppSettings.i;
    await Future.wait([
      if (settings.hapticsEnabled) _vibrate(),
      if (settings.soundsEnabled) _playSound(settings.clickSoundId, settings.clickSoundVolume),
    ]);
  }

  Future<bool> preview(String soundId) =>
      _playSound(soundId, AppSettings.i.clickSoundVolume, waitUntilComplete: true);

  Future<void> _vibrate() async {
    try {
      await Vibration.vibrate(duration: 45, amplitude: 180);
    } on PlatformException catch (error) {
      debugPrint('Button vibration unavailable: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Button vibration unavailable: $error');
    }
  }

  Future<AudioPool?> _poolFor(String soundId) {
    final existing = _soundPools[soundId];
    if (existing != null) return existing;
    final sound = AppSettings.clickSounds.where((option) => option.id == soundId);
    if (sound.isEmpty) throw ArgumentError.value(soundId, 'soundId', 'Unknown click sound');
    return _soundPools[soundId] = _createPool(sound.first.assetPath);
  }

  Future<AudioPool?> _createPool(String assetPath) async {
    try {
      return await AudioPool.createFromAsset(
        path: assetPath,
        minPlayers: 1,
        maxPlayers: 3,
      );
    } on AudioPlayerException catch (error) {
      debugPrint('Could not load click sound "$assetPath": $error');
    } on PlatformException catch (error) {
      debugPrint('Could not load click sound "$assetPath": $error');
    } on MissingPluginException catch (error) {
      debugPrint('Could not load click sound "$assetPath": $error');
    }
    return null;
  }

  Future<bool> _playSound(
    String soundId,
    double volume, {
    bool waitUntilComplete = false,
  }) async {
    final pool = await _poolFor(soundId);
    if (pool == null) {
      return false;
    }
    try {
      final duration = waitUntilComplete ? await pool.getDuration() : null;
      await pool.start(volume: volume);
      if (duration != null) await Future<void>.delayed(duration);
      return true;
    } on AudioPlayerException catch (error) {
      debugPrint('Button sound unavailable: $error');
    } on PlatformException catch (error) {
      debugPrint('Button sound unavailable: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Button sound unavailable: $error');
    }
    return false;
  }
}
