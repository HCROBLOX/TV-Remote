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
  ThemePreset('tet', 'Tết', Color(0xFFFFC857), vip: false, bg: Color(0xFF1B0A0A)),
  ThemePreset('cyan', 'Rain Glow', Color(0xFF15D9E8)),
  ThemePreset('purple', 'Tím neon', Color(0xFF9B6BFF)),
  ThemePreset('green', 'Xanh Matrix', Color(0xFF2ECC71)),
  ThemePreset('orange', 'Hoàng hôn', Color(0xFFFF8A3D)),
  ThemePreset('pink', 'Sakura', Color(0xFFFF6FA8)),
  ThemePreset('gold', 'Vàng Gold', Color(0xFFFFC857)),
];

class ResolvedTheme {
  const ResolvedTheme(this.id, this.accent, this.bg);
  final String id;
  final Color accent;
  final Color bg;

  Festive get festive => switch (id) {
        'christmas' => Festive.christmas,
        'tet' => Festive.tet,
        _ => Festive.none,
      };
  bool get christmas => festive == Festive.christmas;
  bool get festiveOn => festive != Festive.none;
}

/// Gộp cài đặt + trạng thái VIP + mùa lễ thành giao diện đang dùng thật sự.
ResolvedTheme resolveTheme() {
  final s = AppSettings.i;
  final vip = Vip.i.isVip;
  var id = s.themeId;
  if (id == 'default') {
    if (s.autoChristmas && Season.isChristmas()) {
      id = 'christmas';
    } else if (s.autoTet && Season.isTet()) {
      id = 'tet';
    }
  }
  if (id == 'custom' && !vip) id = 'default';

  ThemePreset? preset;
  for (final p in kPresets) {
    if (p.id == id) preset = p;
  }
  if (id != 'custom' && (preset == null || (preset.vip && !vip))) {
    id = 'default';
    preset = kPresets.first;
  }

  final accent = id == 'custom' ? Color(s.customColor) : preset!.accent;
  final bg = (vip && s.amoled) ? Colors.black : (preset?.bg ?? AppColors.bg);
  return ResolvedTheme(id, accent, bg);
}

ThemeData buildTheme(ResolvedTheme t) {
  final scheme = ColorScheme.fromSeed(
    seedColor: t.accent,
    brightness: Brightness.dark,
  ).copyWith(surface: AppColors.surface, primary: t.accent);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: t.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: t.accent.withValues(alpha: .28),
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
