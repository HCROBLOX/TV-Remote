import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../core/app_log.dart';
import '../core/apps.dart';
import '../core/controllers.dart';
import '../core/app_settings.dart';
import '../core/models.dart';
import '../core/net.dart';
import '../core/scenes.dart';
import '../core/volume_keys.dart';
import '../core/wol.dart';
import '../core/store.dart';
import 'festive.dart';
import 'key_button.dart';
import 'theme.dart';

enum _Status { connecting, ok, error }

class RemotePage extends StatefulWidget {
  const RemotePage({super.key, required this.device});
  final TvDevice device;
  @override
  State<RemotePage> createState() => _RemotePageState();
}

class _RemotePageState extends State<RemotePage> with WidgetsBindingObserver {
  late final TvController _c = TvController.create(widget.device, Store.i.save);
  _Status _status = _Status.connecting;
  String _msg = '';
  int _tab = 0;
  Offset _touchStart = Offset.zero;

  bool get _compact => MediaQuery.sizeOf(context).height < 760;
  double get _keySize => _compact ? 46 : 52;
  double get _sectionGap => _compact ? 12 : 16;

  bool _pairing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppSettings.i.addListener(_syncVolumeKeys);
    _syncVolumeKeys();
    _connect();
  }

  /// Bật/tắt việc dùng nút âm lượng vật lý để chỉnh âm lượng TV.
  void _syncVolumeKeys() {
    VolumeKeys.enable(
      AppSettings.i.volumeKeys,
      onVol: (dir) => _send(dir > 0 ? RemoteKey.volUp : RemoteKey.volDown),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppSettings.i.removeListener(_syncVolumeKeys);
    VolumeKeys.enable(false);
    _c.dispose();
    super.dispose();
  }

  /// Quay lại app sau khi tắt màn hình / chuyển app: tự kết nối lại âm thầm.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && !_pairing) _connect(silent: true);
  }

  void _fail(Object e) {
    AppLog.add('[${widget.device.brand.label}] $e');
    if (mounted) setState(() {
      _status = _Status.error;
      _msg = friendlyError(e);
    });
  }

  Future<void> _connect({bool silent = false}) async {
    if (!mounted) return;
    if (!silent || _status != _Status.ok) {
      setState(() {
        _status = _Status.connecting;
        _msg = '';
      });
    }
    try {
      await _c.reconnect();
      if (mounted) setState(() => _status = _Status.ok);
      unawaited(_c.captureMac());
    } on PairingRequired {
      await _pair();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _pair() async {
    if (_pairing) return;
    _pairing = true;
    try {
      try {
        await _c.startPairing();
      } catch (e) {
        _fail(e);
        return;
      }
      if (!mounted) return;
      final code = await _askCode();
      if (code == null || code.isEmpty) {
        _fail('Chưa ghép nối với TV.');
        return;
      }
      try {
        await _c.finishPairing(code);
      } catch (e) {
        _fail('Ghép nối thất bại (mã không đúng hoặc đã hết hạn). Bấm kết nối lại để thử lần nữa.');
        return;
      }
    } finally {
      _pairing = false;
    }
    await _connect();
  }

  Future<String?> _askCode() {
    final atv = widget.device.brand == TvBrand.androidTv;
    final ctl = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Ghép nối với TV'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(atv
              ? 'Nhập mã 6 ký tự đang hiển thị trên màn hình TV.'
              : 'Nhập mã PIN đang hiển thị trên màn hình TV.'),
          const SizedBox(height: 14),
          TextField(
            controller: ctl,
            autofocus: true,
            maxLength: atv ? 6 : 4,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontSize: 26, letterSpacing: 8, fontWeight: FontWeight.w700),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, atv ? ctl.text.trim().toUpperCase() : ctl.text.trim()),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
  }

  void _feedback() => unawaited(_playFeedback());

  Future<void> _playFeedback() async {
    try {
      final settings = AppSettings.i;
      await Future.wait([
        if (settings.hapticsEnabled) HapticFeedback.lightImpact(),
        if (settings.soundsEnabled) SystemSound.play(SystemSoundType.click),
      ]);
    } on PlatformException catch (e) {
      debugPrint('Button feedback unavailable: $e');
    } on MissingPluginException catch (e) {
      debugPrint('Button feedback unavailable: $e');
    }
  }

  void _sendFromTouch(RemoteKey key) {
    _feedback();
    unawaited(_send(key));
  }

  Future<void> _send(RemoteKey k) async {
    try {
      await _c.sendSafe(k);
    } on PairingRequired {
      await _pair();
    } catch (e) {
      _fail(e);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Chạy một thao tác, lỗi thì báo bằng snackbar (không đổi trạng thái kết nối).
  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      _snack(friendlyError(e));
    }
  }

  // ───────────── Bật TV (Wake-on-LAN) ─────────────
  Future<String?> _askMac({String? initial}) {
    final ctl = TextEditingController(text: initial ?? '');
    String? error;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Địa chỉ MAC của TV'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'Dùng để bật TV từ xa (Wake-on-LAN). Xem trong Cài đặt › Mạng › Thông tin mạng trên TV. '
              'TV cần bật tuỳ chọn "Bật bằng thiết bị di động / Wake on LAN".',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(hintText: 'AA:BB:CC:DD:EE:FF', errorText: error),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            FilledButton(
              onPressed: () {
                final t = ctl.text.trim();
                if (t.isNotEmpty && Wol.normalize(t) == null) {
                  setSt(() => error = 'MAC gồm 12 ký tự hex, ví dụ AA:BB:CC:DD:EE:FF');
                  return;
                }
                Navigator.pop(ctx, t.isEmpty ? '' : Wol.format(t));
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editMac() async {
    final mac = await _askMac(initial: widget.device.extra['mac']);
    if (mac == null) return;
    if (mac.isEmpty) {
      widget.device.extra.remove('mac');
    } else {
      widget.device.extra['mac'] = mac;
    }
    await Store.i.save();
    _snack(mac.isEmpty ? 'Đã xoá địa chỉ MAC.' : 'Đã lưu địa chỉ MAC.');
  }

  Future<void> _wake() async {
    try {
      var sent = await _c.wake();
      if (!sent) {
        final mac = await _askMac();
        if (mac == null || mac.isEmpty) return;
        widget.device.extra['mac'] = mac;
        await Store.i.save();
        sent = await _c.wake();
      }
      if (!sent) return;
      _snack('Đã gửi tín hiệu bật TV. Đang chờ TV khởi động…');
      if (mounted) setState(() => _status = _Status.connecting);
      for (var i = 0; i < 8 && mounted; i++) {
        await Future<void>.delayed(const Duration(seconds: 5));
        if (!mounted) return;
        try {
          await _c.reconnect();
          if (mounted) setState(() => _status = _Status.ok);
          return;
        } on PairingRequired {
          await _pair();
          return;
        } catch (_) {}
      }
      _fail('TV chưa phản hồi. Kiểm tra TV đã bật tuỳ chọn "Bật bằng thiết bị di động / Wake on LAN" và MAC đúng.');
    } catch (e) {
      _fail(e);
    }
  }

  // ───────────── Gõ chữ lên TV ─────────────
  void _keyboardSheet() {
    if (!_c.supportsText) {
      _snack('Hãng TV này chưa hỗ trợ gõ chữ từ điện thoại.');
      return;
    }
    final ctl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Gõ chữ lên TV', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text(
            'Hãy chọn ô nhập chữ trên TV trước (ví dụ ô tìm kiếm), rồi gõ ở đây và bấm Gửi.',
            style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: ctl,
            autofocus: true,
            textInputAction: TextInputAction.send,
            decoration: const InputDecoration(hintText: 'Nhập nội dung…'),
            onSubmitted: (_) async {
              final t = ctl.text;
              if (t.isEmpty) return;
              await _guard(() => _c.sendText(t));
              ctl.clear();
            },
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (_c.supportsBackspace)
              OutlinedButton.icon(
                onPressed: () => _guard(_c.sendBackspace),
                icon: const FaIcon(FontAwesomeIcons.deleteLeft, size: 14),
                label: const Text('Xoá lùi'),
              ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _guard(_c.sendEnter),
              icon: const FaIcon(FontAwesomeIcons.arrowTurnDown, size: 14),
              label: const Text('Enter'),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: () async {
                final t = ctl.text;
                if (t.isEmpty) return;
                await _guard(() => _c.sendText(t));
                ctl.clear();
              },
              icon: const FaIcon(FontAwesomeIcons.paperPlane, size: 14),
              label: const Text('Gửi'),
            ),
          ]),
        ]),
      ),
    );
  }

  // ───────────── Cảnh (macro) ─────────────
  Future<void> _runScene(Scene sc) async {
    var skipped = 0;
    _snack('Đang chạy cảnh "${sc.name}"…');
    try {
      for (final st in sc.steps) {
        if (!mounted) return;
        switch (st.type) {
          case 'wake':
            if (_status != _Status.ok) await _wake();
          case 'delay':
            await Future<void>.delayed(Duration(seconds: int.tryParse(st.value) ?? 1));
          case 'key':
            final k = keyByName(st.value);
            if (k == null || !_c.supported.contains(k)) {
              skipped++;
            } else {
              await _c.sendSafe(k);
              await Future<void>.delayed(const Duration(milliseconds: 350));
            }
          case 'app':
            if (!_c.supportedApps.contains(st.value)) {
              skipped++;
            } else {
              await _c.withRetry(() => _c.launchApp(st.value));
              await Future<void>.delayed(const Duration(milliseconds: 500));
            }
          case 'vol':
            final n = int.tryParse(st.value) ?? 0;
            final k = n >= 0 ? RemoteKey.volUp : RemoteKey.volDown;
            if (!_c.supported.contains(k)) {
              skipped++;
            } else {
              for (var i = 0; i < n.abs(); i++) {
                await _c.sendSafe(k);
                await Future<void>.delayed(const Duration(milliseconds: 180));
              }
            }
        }
      }
      _snack(skipped == 0
          ? 'Đã chạy xong cảnh "${sc.name}".'
          : 'Đã chạy cảnh "${sc.name}", bỏ qua $skipped bước TV này không hỗ trợ.');
    } on PairingRequired {
      await _pair();
    } catch (e) {
      AppLog.add('Cảnh "${sc.name}": $e');
      _snack(friendlyError(e));
    }
  }

  static const _addItems = <String, String>{
    'wake': 'Bật TV',
    'delay:2': 'Chờ 2 giây',
    'delay:5': 'Chờ 5 giây',
    'delay:10': 'Chờ 10 giây',
    'app:netflix': 'Mở Netflix',
    'app:youtube': 'Mở YouTube',
    'app:prime': 'Mở Prime Video',
    'app:disney': 'Mở Disney+',
    'app:spotify': 'Mở Spotify',
    'vol:5': 'Tăng âm lượng 5 lần',
    'vol:-5': 'Giảm âm lượng 5 lần',
    'vol:10': 'Tăng âm lượng 10 lần',
    'vol:-10': 'Giảm âm lượng 10 lần',
    'key:power': 'Phím: Nguồn',
    'key:home': 'Phím: Home',
    'key:back': 'Phím: Quay lại',
    'key:ok': 'Phím: OK',
    'key:input': 'Phím: Nguồn vào',
    'key:mute': 'Phím: Tắt tiếng',
  };

  void _editScene([Scene? existing]) {
    final scene = existing ??
        (SceneStore.i.scenes.isEmpty
            ? SceneStore.starter()
            : Scene(id: DateTime.now().microsecondsSinceEpoch.toString(), name: '', steps: []));
    final name = TextEditingController(text: scene.name);
    final steps = [...scene.steps];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(existing == null ? 'Tạo cảnh' : 'Sửa cảnh',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Một nút chạy nhiều lệnh liên tiếp. Bước nào TV không hỗ trợ sẽ được bỏ qua.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4)),
            const SizedBox(height: 12),
            TextField(controller: name, decoration: const InputDecoration(hintText: 'Tên cảnh, ví dụ: Xem phim')),
            const SizedBox(height: 8),
            for (var i = 0; i < steps.length; i++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 12,
                  backgroundColor: AppColors.surface2,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 11)),
                ),
                title: Text(steps[i].label),
                trailing: IconButton(
                  icon: const FaIcon(FontAwesomeIcons.xmark, size: 14),
                  onPressed: () => setSt(() => steps.removeAt(i)),
                ),
              ),
            Row(children: [
              PopupMenuButton<String>(
                onSelected: (v) {
                  final parts = v.split(':');
                  setSt(() => steps.add(SceneStep(parts[0], parts.length > 1 ? parts.sublist(1).join(':') : '')));
                },
                itemBuilder: (_) => [
                  for (final e in _addItems.entries) PopupMenuItem(value: e.key, child: Text(e.value)),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    FaIcon(FontAwesomeIcons.plus, size: 14),
                    SizedBox(width: 8),
                    Text('Thêm bước'),
                  ]),
                ),
              ),
              const Spacer(),
              if (existing != null)
                TextButton(
                  onPressed: () {
                    SceneStore.i.remove(existing);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Xoá', style: TextStyle(color: AppColors.danger)),
                ),
              FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty || steps.isEmpty) {
                    _snack('Hãy đặt tên và thêm ít nhất một bước.');
                    return;
                  }
                  scene.name = name.text.trim();
                  scene.steps = steps;
                  SceneStore.i.upsert(scene);
                  Navigator.pop(ctx);
                },
                child: const Text('Lưu'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  // ───────────── Tab ứng dụng & cảnh ─────────────
  Widget _appsTab() {
    final list = kApps.where((a) => _c.supportedApps.contains(a.id)).toList();
    return ListenableBuilder(
      listenable: SceneStore.i,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('CẢNH CỦA TÔI',
              style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final sc in SceneStore.i.scenes)
              GestureDetector(
                onLongPress: () => _editScene(sc),
                child: ActionChip(
                  avatar: const FaIcon(FontAwesomeIcons.play, size: 12),
                  label: Text(sc.name),
                  onPressed: () {
                    _feedback();
                    _runScene(sc);
                  },
                ),
              ),
            ActionChip(
              avatar: const FaIcon(FontAwesomeIcons.plus, size: 12),
              label: const Text('Tạo cảnh'),
              onPressed: _editScene,
            ),
          ]),
          if (SceneStore.i.scenes.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Giữ lâu vào một cảnh để sửa hoặc xoá.',
                  style: TextStyle(color: AppColors.muted, fontSize: 11)),
            ),
          const SizedBox(height: 22),
          const Text('ỨNG DỤNG',
              style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
          const SizedBox(height: 10),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Hãng TV này chưa hỗ trợ mở ứng dụng nhanh từ điện thoại.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.5),
              ),
            )
          else
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 1.5,
              children: [for (final a in list) _appTile(a)],
            ),
        ],
      ),
    );
  }

  Widget _appTile(TvApp a) => Material(
        color: a.color,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            _feedback();
            _guard(() => _c.withRetry(() => _c.launchApp(a.id)));
          },
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            FaIcon(a.icon, size: 30, color: Colors.white),
            const SizedBox(height: 10),
            Text(a.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ]),
        ),
      );

  Widget _actionChip(FaIconData icon, String label, VoidCallback onTap) => GestureDetector(
        onTap: () {
          _feedback();
          onTap();
        },
        child: Container(
          width: 104,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(17),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            FaIcon(icon, size: 13),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ]),
        ),
      );

  // ───────────── helpers dựng nút ─────────────
  Widget _k(RemoteKey k, {FaIconData? icon, String? label, double? size, double iconSize = 18, bool repeat = false, Color? color}) =>
      KeyButton(
        rkey: k,
        size: size ?? _keySize,
        color: color,
        repeat: repeat,
        enabled: _c.supported.contains(k),
        onKey: _send,
        onPress: _feedback,
        child: label != null ? Text(label) : FaIcon(icon!, size: iconSize),
      );

  Widget _chip(RemoteKey k, FaIconData icon, String label) => KeyButton(
        rkey: k,
        size: 44,
        width: 104,
        circle: false,
        enabled: _c.supported.contains(k),
        onKey: _send,
        onPress: _feedback,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          FaIcon(icon, size: 13),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 13)),
        ]),
      );

  Widget _pill({required RemoteKey up, required RemoteKey down, required FaIconData upIcon, required FaIconData downIcon, required String label}) =>
      Container(
        width: _compact ? 66 : 72,
        padding: EdgeInsets.symmetric(vertical: _compact ? 5 : 8),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(40)),
        child: Column(children: [
          _k(up, icon: upIcon, size: _compact ? 42 : 48, repeat: true),
          Padding(
            padding: EdgeInsets.symmetric(vertical: _compact ? 7 : 10),
            child: Text(label, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, letterSpacing: 1)),
          ),
          _k(down, icon: downIcon, size: _compact ? 42 : 48, repeat: true),
        ]),
      );

  Widget _dpad() {
    final size = _compact ? 206.0 : 224.0;
    return SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface,
              border: Border.all(color: AppColors.surface2, width: 2),
            ),
          ),
          Align(alignment: Alignment.topCenter, child: Padding(padding: const EdgeInsets.only(top: 10), child: _arrow(RemoteKey.up, FontAwesomeIcons.chevronUp))),
          Align(alignment: Alignment.bottomCenter, child: Padding(padding: const EdgeInsets.only(bottom: 10), child: _arrow(RemoteKey.down, FontAwesomeIcons.chevronDown))),
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 10), child: _arrow(RemoteKey.left, FontAwesomeIcons.chevronLeft))),
          Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(right: 10), child: _arrow(RemoteKey.right, FontAwesomeIcons.chevronRight))),
          _k(RemoteKey.ok, label: 'OK', size: _compact ? 78 : 86, color: Theme.of(context).colorScheme.primary),
        ]),
      );
  }

  Widget _arrow(RemoteKey k, FaIconData i) => _k(k, icon: i, size: _compact ? 46 : 50, repeat: true, color: Colors.transparent);

  Widget _row(List<Widget> c, {MainAxisAlignment a = MainAxisAlignment.spaceEvenly}) =>
      Row(mainAxisAlignment: a, children: c);

  Widget _controls() => Column(children: [
        _row([
          _k(RemoteKey.power, icon: FontAwesomeIcons.powerOff, color: AppColors.danger),
          _k(RemoteKey.input, icon: FontAwesomeIcons.rightToBracket),
          _k(RemoteKey.settings, icon: FontAwesomeIcons.gear),
          _k(RemoteKey.search, icon: FontAwesomeIcons.magnifyingGlass),
        ]),
        SizedBox(height: _sectionGap),
        _dpad(),
        SizedBox(height: _sectionGap),
        _row([
          _k(RemoteKey.back, icon: FontAwesomeIcons.arrowLeft),
          _k(RemoteKey.home, icon: FontAwesomeIcons.house),
          _k(RemoteKey.menu, icon: FontAwesomeIcons.bars),
          _k(RemoteKey.exit, icon: FontAwesomeIcons.xmark),
        ]),
        SizedBox(height: _sectionGap),
        _row([
          _pill(up: RemoteKey.volUp, down: RemoteKey.volDown, upIcon: FontAwesomeIcons.plus, downIcon: FontAwesomeIcons.minus, label: 'VOL'),
          Column(children: [
            _k(RemoteKey.mute, icon: FontAwesomeIcons.volumeXmark),
            SizedBox(height: _compact ? 8 : 12),
            _k(RemoteKey.prevCh, icon: FontAwesomeIcons.rotateLeft),
            SizedBox(height: _compact ? 8 : 12),
            _k(RemoteKey.info, icon: FontAwesomeIcons.circleInfo),
          ]),
          _pill(up: RemoteKey.chUp, down: RemoteKey.chDown, upIcon: FontAwesomeIcons.chevronUp, downIcon: FontAwesomeIcons.chevronDown, label: 'CH'),
        ]),
        SizedBox(height: _sectionGap),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 10, children: [
          _k(RemoteKey.prev, icon: FontAwesomeIcons.backwardStep, size: 46, iconSize: 15),
          _k(RemoteKey.rewind, icon: FontAwesomeIcons.backward, size: 46, iconSize: 15),
          _k(RemoteKey.play, icon: FontAwesomeIcons.play, size: 46, iconSize: 15),
          _k(RemoteKey.pause, icon: FontAwesomeIcons.pause, size: 46, iconSize: 15),
          _k(RemoteKey.stop, icon: FontAwesomeIcons.stop, size: 46, iconSize: 15),
          _k(RemoteKey.fastForward, icon: FontAwesomeIcons.forward, size: 46, iconSize: 15),
          _k(RemoteKey.next, icon: FontAwesomeIcons.forwardStep, size: 46, iconSize: 15),
        ]),
        SizedBox(height: _sectionGap),
        _colors(),
        SizedBox(height: _sectionGap),
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
          _chip(RemoteKey.guide, FontAwesomeIcons.tableList, 'Hướng dẫn'),
          _chip(RemoteKey.subtitles, FontAwesomeIcons.closedCaptioning, 'Phụ đề'),
          _chip(RemoteKey.info, FontAwesomeIcons.circleInfo, 'Thông tin'),
          _actionChip(FontAwesomeIcons.keyboard, 'Bàn phím', _keyboardSheet),
        ]),
      ]);

  Widget _colors() => _row([
        for (final e in {
          RemoteKey.red: const Color(0xFFE5484D),
          RemoteKey.green: const Color(0xFF30A46C),
          RemoteKey.yellow: const Color(0xFFF5C518),
          RemoteKey.blue: const Color(0xFF3E63DD),
        }.entries)
          KeyButton(
            rkey: e.key,
            size: 34,
            width: 64,
            circle: false,
            color: e.value,
            enabled: _c.supported.contains(e.key),
            onKey: _send,
            onPress: _feedback,
            child: const SizedBox.shrink(),
          ),
      ]);

  Widget _numpad() => Column(children: [
        for (final r in [[1, 2, 3], [4, 5, 6], [7, 8, 9]]) ...[
          _row([for (final n in r)           _k(RemoteKeyX.digit(n), label: '$n', size: _compact ? 64 : 70)]),
          SizedBox(height: _compact ? 8 : 10),
        ],
        _row([
          _k(RemoteKey.prevCh, icon: FontAwesomeIcons.rotateLeft, size: _compact ? 64 : 70),
          _k(RemoteKey.n0, label: '0', size: _compact ? 64 : 70),
          _k(RemoteKey.exit, icon: FontAwesomeIcons.xmark, size: _compact ? 64 : 70),
        ]),
        SizedBox(height: _sectionGap),
        _colors(),
        SizedBox(height: _sectionGap),
        _row([
          _pill(up: RemoteKey.volUp, down: RemoteKey.volDown, upIcon: FontAwesomeIcons.plus, downIcon: FontAwesomeIcons.minus, label: 'VOL'),
          _k(RemoteKey.mute, icon: FontAwesomeIcons.volumeXmark),
          _pill(up: RemoteKey.chUp, down: RemoteKey.chDown, upIcon: FontAwesomeIcons.chevronUp, downIcon: FontAwesomeIcons.chevronDown, label: 'CH'),
        ]),
      ]);

  Widget _touchpad() => Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            const Text(
              'Vuốt để điều khiển',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Vuốt lên, xuống, trái hoặc phải. Chạm để chọn OK.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _sendFromTouch(RemoteKey.ok),
                onPanStart: (details) => _touchStart = details.localPosition,
                onPanEnd: (details) {
                  final delta = details.localPosition - _touchStart;
                  if (delta.distance < 28) return;
                  final key = delta.dx.abs() > delta.dy.abs()
                      ? (delta.dx > 0 ? RemoteKey.right : RemoteKey.left)
                      : (delta.dy > 0 ? RemoteKey.down : RemoteKey.up);
                  _sendFromTouch(key);
                },
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppColors.surface2, width: 2),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FaIcon(FontAwesomeIcons.upDownLeftRight, size: 40, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 12),
                      const Text('KHU VỰC CẢM ỨNG', style: TextStyle(color: AppColors.muted, letterSpacing: 1.4)),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _k(RemoteKey.ok, label: 'OK', size: 58, color: Theme.of(context).colorScheme.primary),
          ],
        ),
      );

  Widget _banner() {
    final connecting = _status == _Status.connecting;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: connecting ? AppColors.surface : AppColors.danger.withOpacity(.15),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: [
        Row(children: [
          if (connecting)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else
            const FaIcon(FontAwesomeIcons.circleExclamation, size: 18, color: AppColors.danger),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              connecting
                  ? 'Đang kết nối… (lần đầu hãy bấm "Cho phép" trên TV nếu TV hỏi)'
                  : _msg,
              style: const TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
        ]),
        if (!connecting)
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton.icon(
              onPressed: _wake,
              icon: const FaIcon(FontAwesomeIcons.powerOff, size: 13),
              label: const Text('Bật TV'),
            ),
            TextButton(onPressed: () => _connect(), child: const Text('Thử lại')),
          ]),
      ]),
    );
  }

  /// Chạm vào tên TV để chuyển nhanh sang TV khác đã lưu.
  Widget _titleSwitcher(Color dot) {
    final others = Store.i.devices.where((d) => d.id != widget.device.id).toList();
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Flexible(
          child: Text(widget.device.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
        if (others.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(left: 6),
            child: FaIcon(FontAwesomeIcons.chevronDown, size: 11, color: AppColors.muted),
          ),
      ]),
      Row(children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text('${widget.device.brand.label} · ${widget.device.ip}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]),
    ]);
    if (others.isEmpty) return title;
    return PopupMenuButton<TvDevice>(
      tooltip: 'Chuyển TV',
      onSelected: (d) => Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => RemotePage(device: d)),
      ),
      itemBuilder: (_) => [
        for (final d in others) PopupMenuItem(value: d, child: Text('${d.name} · ${d.brand.label}')),
      ],
      child: title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ok = _status == _Status.ok;
    final dot = switch (_status) {
      _Status.ok => AppColors.ok,
      _Status.connecting => Colors.amber,
      _Status.error => AppColors.danger,
    };
    return Scaffold(
      appBar: AppBar(
        title: _titleSwitcher(dot),
        bottom: resolveTheme().festiveOn
            ? PreferredSize(
                preferredSize: const Size.fromHeight(kFestiveStripHeight),
                child: FestiveStrip(kind: resolveTheme().festive),
              )
            : null,
        actions: [
          IconButton(
            tooltip: 'Kết nối lại',
            onPressed: () => _connect(),
            icon: const FaIcon(FontAwesomeIcons.arrowsRotate, size: 18),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'wake') _wake();
              if (v == 'mac') _editMac();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'wake', child: Text('Bật TV (Wake-on-LAN)')),
              PopupMenuItem(value: 'mac', child: Text('Địa chỉ MAC của TV')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          if (!ok) _banner(),
          Expanded(
            child: AbsorbPointer(
              absorbing: !ok,
              child: AnimatedOpacity(
                opacity: ok ? 1 : 0.45,
                duration: const Duration(milliseconds: 200),
                child: IndexedStack(
                  index: _tab,
                  children: [
                    SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                      child: _controls(),
                    ),
                    SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                      child: _numpad(),
                    ),
                    _touchpad(),
                    _appsTab(),
                  ],
                ),
              ),
            ),
          ),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        height: 66,
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: FaIcon(FontAwesomeIcons.gamepad, size: 18), label: 'Phím bấm'),
          NavigationDestination(icon: FaIcon(FontAwesomeIcons.hashtag, size: 18), label: 'Phím số'),
          NavigationDestination(icon: FaIcon(FontAwesomeIcons.handPointer, size: 18), label: 'Cảm ứng'),
          NavigationDestination(icon: FaIcon(FontAwesomeIcons.grip, size: 18), label: 'Ứng dụng'),
        ],
      ),
    );
  }
}
