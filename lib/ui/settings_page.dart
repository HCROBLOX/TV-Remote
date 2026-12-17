import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../core/app_log.dart';
import '../core/app_settings.dart';
import '../core/season.dart';
import '../core/vip.dart';
import 'theme.dart';

const _gold = Color(0xFFFFC857);

/// Hộp thoại nhập mã VIP. Dùng chung cho trang cài đặt và các màu bị khoá.
Future<void> showVipDialog(BuildContext context) async {
  final ctl = TextEditingController();
  String? error;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Row(children: [
          FaIcon(FontAwesomeIcons.crown, color: _gold, size: 20),
          SizedBox(width: 10),
          Text('Kích hoạt VIP'),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Nhập mã VIP (dạng L-ABC123-4F5A6B).'),
          const SizedBox(height: 12),
          TextField(
            controller: ctl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(hintText: 'X-XXXXXX-XXXXXX', errorText: error),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(
            onPressed: () async {
              final err = await Vip.i.activate(ctl.text);
              if (!ctx.mounted) return;
              if (err != null) {
                setState(() => error = err);
                return;
              }
              Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đã kích hoạt ${Vip.i.label}. Cảm ơn bạn!')),
                );
              }
            },
            child: const Text('Kích hoạt'),
          ),
        ],
      ),
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppSettings.i, Vip.i]),
        builder: (context, _) {
          final s = AppSettings.i;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _SectionTitle('Trải nghiệm'),
              Card(
                child: Column(children: [
                  SwitchListTile(
                    secondary: const FaIcon(FontAwesomeIcons.mobileScreenButton, size: 18),
                    title: const Text('Rung khi bấm nút'),
                    subtitle: const Text('Phản hồi xúc giác trên điện thoại'),
                    value: s.hapticsEnabled,
                    onChanged: s.setHapticsEnabled,
                  ),
                  const Divider(height: 1, indent: 64),
                  SwitchListTile(
                    secondary: const FaIcon(FontAwesomeIcons.volumeHigh, size: 18),
                    title: const Text('Âm thanh khi bấm nút'),
                    subtitle: const Text('Phát tiếng click của hệ thống'),
                    value: s.soundsEnabled,
                    onChanged: s.setSoundsEnabled,
                  ),
                  const Divider(height: 1, indent: 64),
                  SwitchListTile(
                    secondary: const FaIcon(FontAwesomeIcons.sliders, size: 18),
                    title: const Text('Nút âm lượng điện thoại'),
                    subtitle: const Text('Dùng nút cứng chỉnh âm lượng TV khi đang ở màn hình điều khiển (Android)'),
                    value: s.volumeKeys,
                    onChanged: s.setVolumeKeys,
                  ),
                ]),
              ),
              const _SectionTitle('Dịp lễ'),
              Card(
                child: Column(children: [
                  SwitchListTile(
                    secondary: const FaIcon(FontAwesomeIcons.tree, size: 18, color: Color(0xFF2ECC71)),
                    title: const Text('Tự bật giao diện Giáng sinh'),
                    subtitle: const Text('Từ 1/12 đến 5/1 hằng năm'),
                    value: s.autoChristmas,
                    onChanged: s.setAutoChristmas,
                  ),
                  const Divider(height: 1, indent: 64),
                  SwitchListTile(
                    secondary: const FaIcon(FontAwesomeIcons.star, size: 18, color: Color(0xFFFFC857)),
                    title: const Text('Tự bật giao diện Tết'),
                    subtitle: const Text('30 ngày trước đến 7 ngày sau Mùng 1 Tết'),
                    value: s.autoTet,
                    onChanged: s.setAutoTet,
                  ),
                  const Divider(height: 1, indent: 64),
                  SwitchListTile(
                    secondary: const FaIcon(FontAwesomeIcons.snowflake, size: 18, color: Color(0xFF9FD8FF)),
                    title: const Text('Hiệu ứng rơi'),
                    subtitle: const Text('Tuyết (Giáng sinh) hoặc cánh hoa mai (Tết)'),
                    value: s.snowEnabled,
                    onChanged: s.setSnowEnabled,
                  ),
                ]),
              ),
              const _SectionTitle('Giao diện'),
              const _ThemeCard(),
              const _SectionTitle('Gói VIP'),
              const _VipCard(),
              const _SectionTitle('Hỗ trợ'),
              Card(
                child: Column(children: [
                  ListTile(
                    leading: const FaIcon(FontAwesomeIcons.copy, size: 18),
                    title: const Text('Sao chép nhật ký lỗi'),
                    subtitle: const Text('Dán gửi cho nhà phát triển khi app gặp sự cố'),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: AppLog.dump()));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã sao chép nhật ký lỗi.')),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1, indent: 64),
                  ListTile(
                    leading: const FaIcon(FontAwesomeIcons.trash, size: 18),
                    title: const Text('Xoá nhật ký'),
                    onTap: () {
                      AppLog.clear();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đã xoá nhật ký.')),
                      );
                    },
                  ),
                ]),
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

class _ThemeCard extends StatelessWidget {
  const _ThemeCard();

  void _pick(BuildContext context, String id, {required bool vipOnly}) {
    final s = AppSettings.i;
    if (vipOnly && !Vip.i.isVip) {
      showVipDialog(context);
      return;
    }
    if (id == 'default' && ((s.autoChristmas && Season.isChristmas()) || (s.autoTet && Season.isTet()))) {
      s.setAutoChristmas(false);
      s.setAutoTet(false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã tắt tự động giao diện dịp lễ.')),
      );
    }
    s.setThemeId(id);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.i;
    final vip = Vip.i.isVip;
    final current = resolveTheme();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 14, runSpacing: 16, children: [
            for (final p in kPresets)
              _Dot(
                label: p.name,
                color: p.accent,
                selected: current.id == p.id,
                locked: p.vip && !vip,
                onTap: () => _pick(context, p.id, vipOnly: p.vip),
              ),
            _Dot(
              label: 'Màu riêng',
              color: Color(s.customColor),
              gradient: true,
              selected: current.id == 'custom',
              locked: !vip,
              onTap: () => _pick(context, 'custom', vipOnly: true),
            ),
          ]),
          if (vip && s.themeId == 'custom') ...[
            const SizedBox(height: 18),
            _ColorSliders(color: Color(s.customColor), onChanged: (c) => s.setCustomColor(c.toARGB32())),
          ],
          const SizedBox(height: 8),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const FaIcon(FontAwesomeIcons.moon, size: 18),
            title: const Text('Nền đen AMOLED'),
            subtitle: Text(vip ? 'Tiết kiệm pin trên màn hình AMOLED' : 'Cần gói VIP'),
            value: vip && s.amoled,
            onChanged: (v) => vip ? s.setAmoled(v) : showVipDialog(context),
          ),
        ]),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.label,
    required this.color,
    required this.selected,
    required this.locked,
    required this.onTap,
    this.gradient = false,
  });
  final String label;
  final Color color;
  final bool selected, locked, gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 64,
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: gradient ? null : color,
                  gradient: gradient
                      ? const SweepGradient(colors: [
                          Color(0xFFFF4D5E), Color(0xFFFFC857), Color(0xFF2ECC71),
                          Color(0xFF15D9E8), Color(0xFF9B6BFF), Color(0xFFFF4D5E),
                        ])
                      : null,
                  border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 3),
                ),
                child: selected
                    ? const Center(child: FaIcon(FontAwesomeIcons.check, size: 16, color: Colors.white))
                    : null,
              ),
              if (locked)
                const Positioned(
                  right: -4,
                  top: -4,
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: AppColors.surface2,
                    child: FaIcon(FontAwesomeIcons.crown, size: 10, color: _gold),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ]),
        ),
      );
}

class _ColorSliders extends StatelessWidget {
  const _ColorSliders({required this.color, required this.onChanged});
  final Color color;
  final ValueChanged<Color> onChanged;

  @override
  Widget build(BuildContext context) {
    final hsv = HSVColor.fromColor(color);
    Widget row(String label, double value, double min, double max, ValueChanged<double> set) => Row(children: [
          SizedBox(width: 72, child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12))),
          Expanded(child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: set)),
        ]);
    return Column(children: [
      row('Sắc độ', hsv.hue, 0, 360, (v) => onChanged(hsv.withHue(v).toColor())),
      row('Độ đậm', hsv.saturation, .25, 1, (v) => onChanged(hsv.withSaturation(v).toColor())),
      row('Độ sáng', hsv.value, .45, 1, (v) => onChanged(hsv.withValue(v).toColor())),
    ]);
  }
}

class _VipCard extends StatelessWidget {
  const _VipCard();

  @override
  Widget build(BuildContext context) {
    final vip = Vip.i;
    final active = vip.isVip;
    final days = vip.daysLeft;
    final subtitle = !active
        ? 'Mở khoá màu giao diện riêng và nền AMOLED.'
        : vip.isLifetime
            ? 'Không giới hạn thời gian.'
            : 'Còn ${days ?? 0} ngày.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const FaIcon(FontAwesomeIcons.crown, color: _gold),
            const SizedBox(width: 12),
            Expanded(
              child: Text(active ? vip.label : 'Rain TV VIP',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            ),
            if (active) const FaIcon(FontAwesomeIcons.circleCheck, color: AppColors.ok, size: 20),
          ]),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 14),
          const _Perk('6 màu giao diện có sẵn: Rain Glow, Tím neon, Xanh Matrix…'),
          const _Perk('Màu riêng: tự chọn bất kỳ màu nào bạn thích'),
          const _Perk('Nền đen AMOLED'),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: active
                ? OutlinedButton.icon(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Huỷ kích hoạt VIP?'),
                        content: const Text('VIP sẽ bị tắt trên máy này. Bạn có thể nhập lại mã mới sau.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Giữ lại')),
                          FilledButton(
                            onPressed: () {
                              Vip.i.deactivate();
                              Navigator.pop(ctx);
                            },
                            child: const Text('Huỷ VIP'),
                          ),
                        ],
                      ),
                    ),
                    icon: const FaIcon(FontAwesomeIcons.ban, size: 14),
                    label: const Text('Huỷ kích hoạt trên máy này'),
                  )
                : FilledButton.icon(
                    onPressed: () => showVipDialog(context),
                    icon: const FaIcon(FontAwesomeIcons.key, size: 14),
                    label: const Text('Nhập mã kích hoạt'),
                  ),
          ),
          if (!active) ...[
            const SizedBox(height: 10),
            const Text(
              'Gói: Tuần · Tháng · Năm · Trọn đời. Thanh toán trong ứng dụng chưa được kết nối, '
              'hiện kích hoạt bằng mã do nhà phát triển cấp.',
              style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
            ),
          ],
        ]),
      ),
    );
  }
}

class _Perk extends StatelessWidget {
  const _Perk(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: FaIcon(FontAwesomeIcons.check, size: 12, color: AppColors.ok),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35))),
        ]),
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
