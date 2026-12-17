import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_log.dart';
import 'core/app_settings.dart';
import 'core/scenes.dart';
import 'core/season.dart';
import 'core/store.dart';
import 'core/vip.dart';
import 'ui/festive.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) {
    AppLog.add('FlutterError: ${d.exceptionAsString()}');
    FlutterError.presentError(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    AppLog.add('Lỗi chưa bắt: $e');
    return true;
  };
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Store.i.init();
  await AppSettings.i.init();
  await Vip.i.init();
  await SceneStore.i.init();
  runApp(const TvRemoteApp());
}

class TvRemoteApp extends StatelessWidget {
  const TvRemoteApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppSettings.i, Vip.i]),
        builder: (context, _) {
          final t = resolveTheme();
          final snow = t.festiveOn && AppSettings.i.snowEnabled;
          return MaterialApp(
            title: 'Rain TV Remote',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(t),
            home: const HomePage(),
            builder: (context, child) => Stack(children: [
              child ?? const SizedBox.shrink(),
              if (snow) Positioned.fill(child: IgnorePointer(child: SnowLayer(kind: t.festive))),
            ]),
          );
        },
      );
}
