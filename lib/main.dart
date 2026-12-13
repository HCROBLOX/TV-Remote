import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_settings.dart';
import 'core/button_feedback.dart';
import 'core/store.dart';
import 'core/vip.dart';
import 'ui/festive.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RainTvApp());
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]).catchError((error) {
    debugPrint('Could not set preferred orientation: $error');
  });
}

class RainTvApp extends StatefulWidget {
  const RainTvApp({super.key});

  @override
  State<RainTvApp> createState() => _RainTvAppState();
}

class _RainTvAppState extends State<RainTvApp> {
  late Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    await Store.i.init();
    await AppSettings.i.init();
    await Vip.i.init();
    unawaited(_initializeFeedback());
  }

  Future<void> _initializeFeedback() async {
    try {
      await ButtonFeedback.i.init();
    } catch (error) {
      debugPrint('Could not initialize button feedback: $error');
    }
  }

  void _retryInitialization() {
    setState(() => _initialization = _initialize());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _initialization,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return MaterialApp(
              title: 'Rain TV Remote',
              debugShowCheckedModeBanner: false,
              theme: buildTheme(const ResolvedTheme('default', AppColors.accent, AppColors.bg, false)),
              home: _StartupScreen(error: snapshot.error, onRetry: _retryInitialization),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return MaterialApp(
              title: 'Rain TV Remote',
              debugShowCheckedModeBanner: false,
              theme: buildTheme(const ResolvedTheme('default', AppColors.accent, AppColors.bg, false)),
              home: const _StartupScreen(),
            );
          }
          return ListenableBuilder(
            listenable: Listenable.merge([AppSettings.i, Vip.i]),
            builder: (context, _) {
              final resolved = resolveTheme();
              return MaterialApp(
                title: 'Rain TV Remote',
                debugShowCheckedModeBanner: false,
                theme: buildTheme(resolved),
                home: const HomePage(),
                builder: (context, child) => Stack(
                  children: [
                    if (child != null) child,
                    if (resolved.christmas && AppSettings.i.snowEnabled)
                      const IgnorePointer(child: SnowLayer()),
                  ],
                ),
              );
            },
          );
        },
      );
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({this.error, this.onRetry});
  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.bg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.tv_rounded, color: AppColors.accent, size: 52),
                const SizedBox(height: 14),
                const Text(
                  'Rain TV Remote',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                if (error == null) ...[
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  const Text('Đang khởi tạo ứng dụng…', style: TextStyle(color: AppColors.muted)),
                ] else ...[
                  Text(
                    'Không thể khởi tạo ứng dụng.\n$error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: onRetry, child: const Text('Thử lại')),
                ],
              ],
            ),
          ),
        ),
      );
}
