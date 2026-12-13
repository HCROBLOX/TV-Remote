import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/season.dart';
import '../core/vip.dart';

class AppColors {
  static const bg = Color(0xFF0D1117);
  static const surface = Color(0xFF161B26);
  static const surface2 = Color(0xFF212838);
  static const accent = Color(0xFF4F8CFF);
  static const danger = Color(0xFFFF4D5E);
  static const ok = Color(0xFF2ECC71);
  static const muted = Color(0xFF8B94A7);
}

class ThemePreset {
  const ThemePreset(this.id, this.name, this.accent, {this.vip = true, this.bg});
  final String id;
  final String name;
  final Color accent;
  final bool vip;
  final Color? bg;
}

const kPresets = <ThemePreset>[
  ThemePreset('default', 'Mặc định', Color(0xFF4F8CFF), vip: false),
  ThemePreset('christmas', 'Giáng sinh', Color(0xFFE5484D), vip: false, bg: Color(0xFF0A1410)),
  ThemePreset('cyan', 'Rain Glow', Color(0xFF15D9E8)),
  ThemePreset('purple', 'Tím neon', Color(0xFF9B6BFF)),
  ThemePreset('green', 'Xanh Matrix', Color(0xFF2ECC71)),
  ThemePreset('orange', 'Hoàng hôn', Color(0xFFFF8A3D)),
  ThemePreset('pink', 'Sakura', Color(0xFFFF6FA8)),
  ThemePreset('gold', 'Vàng Gold', Color(0xFFFFC857)),
];

class ResolvedTheme {
  const ResolvedTheme(this.id, this.accent, this.bg, this.christmas);
  final String id;
  final Color accent;
  final Color bg;
  final bool christmas;
}

ResolvedTheme resolveTheme() {
  final settings = AppSettings.i;
  final vip = Vip.i.isVip;
  var id = settings.themeId;
  if (id == 'default' && settings.autoChristmas && Season.isChristmas()) id = 'christmas';
  if (id == 'custom' && !vip) id = 'default';
  ThemePreset? preset;
  for (final candidate in kPresets) {
    if (candidate.id == id) preset = candidate;
  }
  if (id != 'custom' && (preset == null || (preset.vip && !vip))) {
    id = 'default';
    preset = kPresets.first;
  }
  return ResolvedTheme(
    id,
    id == 'custom' ? Color(settings.customColor) : preset!.accent,
    vip && settings.amoled ? Colors.black : (preset?.bg ?? AppColors.bg),
    id == 'christmas',
  );
}

ThemeData buildTheme(ResolvedTheme resolved) {
  final scheme = ColorScheme.fromSeed(
    seedColor: resolved.accent,
    brightness: Brightness.dark,
  ).copyWith(surface: AppColors.surface, primary: resolved.accent);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: resolved.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: resolved.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: resolved.accent.withValues(alpha: .28),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
  );
}
