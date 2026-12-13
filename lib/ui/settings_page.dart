import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/button_feedback.dart';
import 'theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? _previewingSoundId;
  double? _volumePreview;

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

  Future<void> _previewSound(String soundId) async {
    if (_previewingSoundId != null) return;
    setState(() => _previewingSoundId = soundId);
    try {
      final played = await ButtonFeedback.i.preview(soundId);
      if (!mounted || played) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không phát được âm thanh này. Hãy kiểm tra âm lượng thiết bị rồi thử lại.')),
      );
    } catch (error) {
      debugPrint('Could not preview click sound: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Có lỗi khi nghe thử âm thanh.')),
      );
    } finally {
      if (mounted) setState(() => _previewingSoundId = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppSettings.i,
        builder: (context, _) {
          final settings = AppSettings.i;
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
                      subtitle: const Text('Phát âm thanh đã chọn mỗi lần bấm'),
                      value: settings.soundsEnabled,
                      onChanged: (value) => _setSetting(
                        context,
                        () => settings.setSoundsEnabled(value),
                      ),
                    ),
                  ],
                ),
              ),
              const _SectionTitle('Chọn âm thanh click'),
              Card(
                child: RadioGroup<String>(
                  groupValue: settings.clickSoundId,
                  onChanged: (id) {
                    if (id == null) return;
                    _setSetting(context, () => settings.setClickSoundId(id));
                  },
                  child: Column(
                    children: [
                      for (final sound in AppSettings.clickSounds)
                        RadioListTile<String>(
                          value: sound.id,
                          title: Text(sound.title),
                          subtitle: Text(sound.description),
                          secondary: IconButton(
                            tooltip: 'Nghe thử ${sound.title}',
                            onPressed: _previewingSoundId == null
                                ? () => unawaited(_previewSound(sound.id))
                                : null,
                            icon: _previewingSoundId == sound.id
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.play_circle_outline),
                          ),
                        ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.volume_down_outlined, size: 20),
                                const SizedBox(width: 10),
                                const Expanded(child: Text('Âm lượng tiếng click')),
                                Text('${((_volumePreview ?? settings.clickSoundVolume) * 100).round()}%'),
                              ],
                            ),
                            Slider(
                              value: _volumePreview ?? settings.clickSoundVolume,
                              onChanged: (value) => setState(() => _volumePreview = value),
                              onChangeEnd: (value) {
                                setState(() => _volumePreview = null);
                                unawaited(_setSetting(
                                  context,
                                  () => settings.setClickSoundVolume(value),
                                ));
                              },
                            ),
                          ],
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
