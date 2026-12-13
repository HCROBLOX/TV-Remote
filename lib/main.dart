import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_settings.dart';
import 'core/button_feedback.dart';
import 'core/store.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Store.i.init();
  await AppSettings.i.init();
  await ButtonFeedback.i.init();
  runApp(const TvRemoteApp());
}

class TvRemoteApp extends StatelessWidget {
  const TvRemoteApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppSettings.i,
        builder: (context, _) => MaterialApp(
          title: 'Rain TV Remote',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(vipTheme: AppSettings.i.vipThemePreviewEnabled),
          home: const HomePage(),
        ),
      );
}
