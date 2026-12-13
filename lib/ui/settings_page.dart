import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../core/app_settings.dart';
import 'theme.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _setSetting(
    BuildContext context,
    Future<void> Function() update,
  ) async {
    try {
      await update();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không lưu được cài đặt: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppSettings.i,
        builder: (context, _) {
          final settings = AppSettings.i;
          final vipThemeEnabled = settings.vipThemePreviewEnabled;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _SectionTitle('Trải nghiệm'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.vibration),
                      title: const Text('Rung khi bấm nút'),
                      subtitle: const Text('Phản hồi xúc giác trên điện thoại'),
                      value: settings.hapticsEnabled,
                      onChanged: (value) => _setSetting(
                        context,
                        () => settings.setHapticsEnabled(value),
                      ),
                    ),
                    const Divider(height: 1, indent: 64),
                    SwitchListTile(
                      secondary: const Icon(Icons.volume_up_outlined),
                      title: const Text('Âm thanh khi bấm nút'),
                      subtitle: const Text('Phát tiếng click của hệ thống'),
                      value: settings.soundsEnabled,
                      onChanged: (value) => _setSetting(
                        context,
                        () => settings.setSoundsEnabled(value),
                      ),
                    ),
                  ],
                ),
              ),
              const _SectionTitle('Rain TV VIP'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const FaIcon(FontAwesomeIcons.crown, color: Color(0xFFFFC857)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              vipThemeEnabled ? 'Theme VIP đang dùng thử' : 'Theme Rain Glow',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                            ),
                          ),
                          if (vipThemeEnabled)
                            const Icon(Icons.check_circle, color: AppColors.ok),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Trải nghiệm giao diện điều khiển với điểm nhấn xanh cyan.',
                        style: TextStyle(color: AppColors.muted, height: 1.4),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Bản minh hoạ: không thanh toán và không phát sinh giao dịch.',
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: vipThemeEnabled
                            ? OutlinedButton.icon(
                                onPressed: () => _setSetting(
                                  context,
                                  () => settings.setVipThemePreviewEnabled(false),
                                ),
                                icon: const Icon(Icons.palette_outlined),
                                label: const Text('Tắt theme dùng thử'),
                              )
                            : FilledButton.icon(
                                onPressed: () => _setSetting(
                                  context,
                                  () => settings.setVipThemePreviewEnabled(true),
                                ),
                                icon: const Icon(Icons.lock_open),
                                label: const Text('Dùng thử theme VIP'),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Các tuỳ chọn được lưu trên thiết bị này.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          );
        },
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Text(
          title.toUpperCase(),
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
      );
}
