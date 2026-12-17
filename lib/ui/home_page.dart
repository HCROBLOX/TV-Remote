import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../core/discovery.dart';
import '../core/models.dart';
import '../core/season.dart';
import '../core/store.dart';
import 'festive.dart';
import 'remote_page.dart';
import 'settings_page.dart';
import 'theme.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _found = <TvDevice>[];
  bool _scanning = false;
  double _progress = 0;
  int _tab = 0;
  StreamSubscription<TvDevice>? _sub;

  @override
  void initState() {
    super.initState();
    if (Store.i.devices.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _scan() {
    _sub?.cancel();
    setState(() {
      _found.clear();
      _scanning = true;
      _progress = 0;
    });
    _sub = Discovery.scan(onProgress: (p) {
      if (mounted) setState(() => _progress = p);
    }).listen(
      (d) {
        if (mounted && !Store.i.has(d.ip, d.brand)) setState(() => _found.add(d));
      },
      onDone: () {
        if (mounted) setState(() => _scanning = false);
      },
    );
  }

  Future<void> _open(TvDevice d) async {
    await Store.i.add(d);
    if (!mounted) return;
    setState(() => _found.removeWhere((e) => e.id == d.id));
    Navigator.push(context, MaterialPageRoute(builder: (_) => RemotePage(device: d)));
  }

  void _manual() => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => _ManualSheet(onSubmit: _open),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.asset('logo.png', width: 36, height: 36, fit: BoxFit.cover),
          ),
          const SizedBox(width: 10),
          const Text('Rain TV Remote', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        ]),
        bottom: resolveTheme().festiveOn
            ? PreferredSize(
                preferredSize: const Size.fromHeight(kFestiveStripHeight),
                child: FestiveStrip(kind: resolveTheme().festive),
              )
            : null,
        actions: [
          if (_tab == 0)
            IconButton(
              tooltip: 'Quét lại',
              onPressed: _scanning ? null : _scan,
              icon: const FaIcon(FontAwesomeIcons.arrowsRotate, size: 18),
            ),
        ],
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _manual,
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Colors.white,
              icon: const FaIcon(FontAwesomeIcons.plus, size: 16),
              label: const Text('Thêm thủ công'),
            )
          : null,
      body: _tab == 0
          ? ListenableBuilder(
              listenable: Store.i,
              builder: (context, _) {
                final saved = Store.i.devices;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    if (resolveTheme().festiveOn) _FestiveBanner(resolveTheme().festive),
                    if (saved.isNotEmpty) ...[
                      const _Section('Thiết bị của bạn'),
                      for (final d in saved)
                        Dismissible(
                          key: ValueKey(d.id),
                          direction: DismissDirection.endToStart,
                          onDismissed: (_) => Store.i.remove(d),
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 24),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(20)),
                            child: const FaIcon(FontAwesomeIcons.trash, color: Colors.white),
                          ),
                          child: _DeviceCard(
                            d,
                            trailing: const FaIcon(FontAwesomeIcons.chevronRight, size: 14, color: AppColors.muted),
                            onTap: () => Navigator.push(
                                context, MaterialPageRoute(builder: (_) => RemotePage(device: d))),
                          ),
                        ),
                    ],
                    _Section(_scanning ? 'Đang dò TV trong mạng… ${(_progress * 100).round()}%' : 'Tìm thấy trên mạng'),
                    if (_scanning)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(value: _progress, minHeight: 6, backgroundColor: AppColors.surface2),
                        ),
                      ),
                    for (final d in _found)
                      _DeviceCard(d,
                          trailing: FilledButton(onPressed: () => _open(d), child: const Text('Kết nối')),
                          onTap: () => _open(d)),
                    if (!_scanning && _found.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Chưa thấy TV nào. Hãy bật TV, kết nối cùng Wi‑Fi với điện thoại rồi bấm quét lại, hoặc thêm thủ công bằng địa chỉ IP.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted, height: 1.5),
                        ),
                      ),
                  ],
                );
              },
            )
          : const SettingsPage(),
      bottomNavigationBar: NavigationBar(
        height: 66,
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: FaIcon(FontAwesomeIcons.tv, size: 18), label: 'Thiết bị'),
          NavigationDestination(icon: FaIcon(FontAwesomeIcons.gear, size: 18), label: 'Cài đặt'),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
        child: Text(text.toUpperCase(),
            style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
      );
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard(this.d, {required this.trailing, required this.onTap});
  final TvDevice d;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [accent, const Color(0xFF7B61FF)]),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(child: FaIcon(d.brand.icon, size: 20, color: Colors.white)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 2),
                Text('${d.brand.label} · ${d.ip}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ]),
            ),
            trailing,
          ]),
        ),
      ),
    );
  }
}

class _ManualSheet extends StatefulWidget {
  const _ManualSheet({required this.onSubmit});
  final Future<void> Function(TvDevice) onSubmit;
  @override
  State<_ManualSheet> createState() => _ManualSheetState();
}

class _ManualSheetState extends State<_ManualSheet> {
  final _form = GlobalKey<FormState>();
  final _ip = TextEditingController();
  final _name = TextEditingController();
  final _psk = TextEditingController();
  TvBrand _brand = TvBrand.samsung;

  static final _ipRe = RegExp(r'^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$');

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final ip = _ip.text.trim();
    Navigator.pop(context);
    widget.onSubmit(TvDevice(
      ip: ip,
      brand: _brand,
      name: _name.text.trim().isEmpty ? '${_brand.label} ($ip)' : _name.text.trim(),
      extra: {if (_brand == TvBrand.sony) 'psk': _psk.text.trim()},
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Thêm TV thủ công', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            DropdownButtonFormField<TvBrand>(
              value: _brand,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Hãng TV'),
              items: [for (final b in TvBrand.values) DropdownMenuItem(value: b, child: Text(b.label))],
              onChanged: (v) => setState(() => _brand = v!),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 12),
              child: Text(_brand.note, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
            TextFormField(
              controller: _ip,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Địa chỉ IP của TV', hintText: '192.168.1.50'),
              validator: (v) => _ipRe.hasMatch((v ?? '').trim()) ? null : 'Địa chỉ IP không hợp lệ',
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Tên gợi nhớ (tuỳ chọn)')),
            if (_brand == TvBrand.sony) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _psk,
                decoration: const InputDecoration(labelText: 'Pre-Shared Key (đặt trong cài đặt TV)'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Sony cần Pre-Shared Key' : null,
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const FaIcon(FontAwesomeIcons.link, size: 16),
                label: const Text('Lưu và kết nối'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}


class _FestiveBanner extends StatelessWidget {
  const _FestiveBanner(this.kind);
  final Festive kind;

  @override
  Widget build(BuildContext context) {
    final tet = kind == Festive.tet;
    final (title, sub) = tet ? Season.tetGreeting() : Season.greeting();
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: tet
              ? const [Color(0xFFB3202D), Color(0xFFC98A0B)]
              : const [Color(0xFFB3202D), Color(0xFF176B3A)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        FaIcon(tet ? FontAwesomeIcons.star : FontAwesomeIcons.tree, color: Colors.white, size: 30),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Colors.white)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ]),
        ),
        const FaIcon(FontAwesomeIcons.gift, color: Colors.white70, size: 22),
      ]),
    );
  }
}
