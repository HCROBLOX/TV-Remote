import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

import 'app_settings.dart';

class ButtonFeedback {
  ButtonFeedback._();

  static final ButtonFeedback i = ButtonFeedback._();
  AudioPool? _soundPool;

  Future<void> init() async {
    try {
      _soundPool = await AudioPool.createFromAsset(
        path: 'sounds/tap_tap.wav',
        minPlayers: 1,
        maxPlayers: 3,
      );
    } on AudioPlayerException catch (error) {
      debugPrint('Could not preload button sound: $error');
    } on PlatformException catch (error) {
      debugPrint('Could not preload button sound: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Could not preload button sound: $error');
    }
  }

  Future<void> play() async {
    final settings = AppSettings.i;
    await Future.wait([
      if (settings.hapticsEnabled) _vibrate(),
      if (settings.soundsEnabled) _playSound(),
    ]);
  }

  Future<void> _vibrate() async {
    try {
      await Vibration.vibrate(duration: 45, amplitude: 180);
    } on PlatformException catch (error) {
      debugPrint('Button vibration unavailable: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Button vibration unavailable: $error');
    }
  }

  Future<void> _playSound() async {
    final pool = _soundPool;
    if (pool == null) {
      debugPrint('Button sound unavailable: sound pool did not initialize.');
      return;
    }
    try {
      await pool.start(volume: 0.8);
    } on AudioPlayerException catch (error) {
      debugPrint('Button sound unavailable: $error');
    } on PlatformException catch (error) {
      debugPrint('Button sound unavailable: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Button sound unavailable: $error');
    }
  }
}
