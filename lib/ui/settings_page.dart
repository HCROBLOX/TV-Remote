import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/button_feedback.dart';
import '../core/season.dart';
import '../core/vip.dart';
import 'theme.dart';

const _gold = Color(0xFFFFC857);

Future<void> showVipDialog(BuildContext context) async {
  final controller = TextEditingController();
  String? error;
  try {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Kích hoạt Rain TV VIP'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Nhập mã kích hoạt do nhà phát triển cấp.'),
            const SizedBox(height: 8),
            const Text(
              'Mã này được kiểm tra ngoại tuyến. Đây không phải thanh toán trong ứng dụng và không chống giả mạo.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(hintText: 'X-XXXXXX-XXXXXX', errorText: error),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Huỷ')),
            FilledButton(
              onPressed: () async {
                try {
                  final message = await Vip.i.activate(controller.text);
                  if (!dialogContext.mounted) return;
                  if (message != null) {
                    setDialogState(() => error = message);
                    return;
                  }
                  Navigator.pop(dialogContext);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Đã kích hoạt ${Vip.i.label}.')),
                    );
                  }
                } catch (exception) {
                  if (dialogContext.mounted) {
                    setDialogState(() => error = 'Không lưu được mã kích hoạt: $exception');
                  }
                }
              },
              child: const Text('Kích hoạt'),
            ),
          ],
        ),
      ),
    );
  } finally {
    controller.dispose();
  }
}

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

  void _pickTheme(BuildContext context, String id, {required bool vipOnly}) {
    if (vipOnly && !Vip.i.isVip) {
      showVipDialog(context);
      return;
    }
    if (id == 'default' && AppSettings.i.autoChristmas && Season.isChristmas()) {
      _setSetting(context, () => AppSettings.i.setAutoChristmas(false));
    }
    _setSetting(context, () => AppSettings.i.setThemeId(id));
  }

  Widget _themeCard(BuildContext context) {
    final settings = AppSettings.i;
    final vip = Vip.i.isVip;
    final current = resolveTheme();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final preset in kPresets)
                _ThemeOption(
                  label: preset.name,
                  color: preset.accent,
                  selected: current.id == preset.id,
                  locked: preset.vip && !vip,
                  onTap: () => _pickTheme(context, preset.id, vipOnly: preset.vip),
                ),
              _ThemeOption(
                label: 'Màu riêng',
                color: Color(settings.customColor),
                selected: current.id == 'custom',
                locked: !vip,
                onTap: () => _pickTheme(context, 'custom', vipOnly: true),
              ),
            ],
          ),
          if (vip && settings.themeId == 'custom') ...[
            const SizedBox(height: 16),
            _ColorControls(
              color: Color(settings.customColor),
              onChanged: (color) => _setSetting(context, () => settings.setCustomColor(color.toARGB32())),
            ),
          ],
          const Divider(height: 28),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.dark_mode_outlined),
            title: const Text('Nền đen AMOLED'),
            subtitle: Text(vip ? 'Giảm vùng sáng trên màn hình AMOLED' : 'Cần kích hoạt VIP'),
            value: vip && settings.amoled,
            onChanged: vip ? (value) => _setSetting(context, () => settings.setAmoled(value)) : (_) => showVipDialog(context),
          ),
        ]),
      ),
    );
  }

  Widget _vipCard(BuildContext context) {
    final vip = Vip.i;
    final detail = !vip.isVip
        ? 'Mở khoá theme VIP, màu riêng và nền AMOLED.'
        : vip.isLifetime
            ? 'Đã kích hoạt trọn đời trên thiết bị này.'
            : 'Còn ${vip.daysLeft ?? 0} ngày trên thiết bị này.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.workspace_premium_outlined, color: _gold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(vip.isVip ? vip.label : 'Rain TV VIP',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            ),
            if (vip.isVip) const Icon(Icons.verified_outlined, color: AppColors.ok),
          ]),
          const SizedBox(height: 8),
          Text(detail, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 10),
          const Text(
            'Kích hoạt ngoại tuyến bằng mã. Không có bản dùng thử hoặc thanh toán trong ứng dụng. '
            'Vì mã được xác thực trên thiết bị, đây chỉ là khoá mềm và không phù hợp để bán giấy phép.',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: vip.isVip
                ? OutlinedButton(
                    onPressed: () => _setSetting(context, vip.deactivate),
                    child: const Text('Huỷ kích hoạt trên thiết bị này'),
                  )
                : FilledButton.icon(
                    onPressed: () => showVipDialog(context),
                    icon: const Icon(Icons.key, size: 18),
                    label: const Text('Nhập mã kích hoạt'),
                  ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppSettings.i, Vip.i]),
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
              const _SectionTitle('Mùa lễ'),
              Card(
                child: Column(children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.park_outlined, color: Color(0xFF2ECC71)),
                    title: const Text('Tự bật giao diện Giáng sinh'),
                    subtitle: const Text('Từ ngày 1/12 đến 5/1'),
                    value: settings.autoChristmas,
                    onChanged: (value) => _setSetting(context, () => settings.setAutoChristmas(value)),
                  ),
                  const Divider(height: 1, indent: 64),
                  SwitchListTile(
                    secondary: const Icon(Icons.ac_unit, color: Color(0xFF9FD8FF)),
                    title: const Text('Hiệu ứng tuyết rơi'),
                    subtitle: const Text('Chỉ hiện khi giao diện Giáng sinh đang bật'),
                    value: settings.snowEnabled,
                    onChanged: (value) => _setSetting(context, () => settings.setSnowEnabled(value)),
                  ),
                ]),
              ),
              const _SectionTitle('Giao diện'),
              _themeCard(context),
              const _SectionTitle('Gói VIP'),
              _vipCard(context),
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

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.label,
    required this.color,
    required this.selected,
    required this.locked,
    required this.onTap,
  });
  final String label;
  final Color color;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 68,
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 3),
                ),
                child: selected ? const Icon(Icons.check, color: Colors.white) : null,
              ),
              if (locked)
                const Positioned(
                  right: -3,
                  top: -3,
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: AppColors.surface2,
                    child: Icon(Icons.lock, size: 10, color: _gold),
                  ),
                ),
            ]),
            const SizedBox(height: 5),
            Text(label, textAlign: TextAlign.center, maxLines: 2,
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
        ),
      );
}

class _ColorControls extends StatelessWidget {
  const _ColorControls({required this.color, required this.onChanged});
  final Color color;
  final ValueChanged<Color> onChanged;

  @override
  Widget build(BuildContext context) {
    final hsv = HSVColor.fromColor(color);
    Widget slider(String label, double value, double min, double max, ValueChanged<double> change) => Row(children: [
          SizedBox(width: 64, child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12))),
          Expanded(child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: change)),
        ]);
    return Column(children: [
      slider('Sắc độ', hsv.hue, 0, 360, (value) => onChanged(hsv.withHue(value).toColor())),
      slider('Độ đậm', hsv.saturation, .25, 1, (value) => onChanged(hsv.withSaturation(value).toColor())),
      slider('Độ sáng', hsv.value, .45, 1, (value) => onChanged(hsv.withValue(value).toColor())),
    ]);
  }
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
