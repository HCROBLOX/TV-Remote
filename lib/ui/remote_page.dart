import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../core/controllers.dart';
import '../core/app_settings.dart';
import '../core/models.dart';
import '../core/net.dart';
import '../core/store.dart';
import 'key_button.dart';
import 'theme.dart';

enum _Status { connecting, ok, error }

class RemotePage extends StatefulWidget {
  const RemotePage({super.key, required this.device});
  final TvDevice device;
  @override
  State<RemotePage> createState() => _RemotePageState();
}

class _RemotePageState extends State<RemotePage> {
  late final TvController _c = TvController.create(widget.device, Store.i.save);
  _Status _status = _Status.connecting;
  String _msg = '';
  int _tab = 0;
  Offset _touchStart = Offset.zero;

  bool get _compact => MediaQuery.sizeOf(context).height < 760;
  double get _keySize => _compact ? 46 : 52;
  double get _sectionGap => _compact ? 12 : 16;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _fail(Object e) {
    if (mounted) setState(() {
      _status = _Status.error;
      _msg = friendlyError(e);
    });
  }

  Future<void> _connect() async {
    setState(() {
      _status = _Status.connecting;
      _msg = '';
    });
    try {
      await _c.connect();
      if (mounted) setState(() => _status = _Status.ok);
    } on PairingRequired {
      await _pair();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _pair() async {
    try {
      await _c.startPairing();
    } catch (e) {
      return _fail(e);
    }
    if (!mounted) return;
    final code = await _askCode();
    if (code == null || code.isEmpty) return _fail('Chưa ghép nối với TV.');
    try {
      await _c.finishPairing(code);
      await _connect();
    } catch (e) {
      _fail('Ghép nối thất bại (mã không đúng hoặc đã hết hạn). Bấm kết nối lại để thử lần nữa.');
    }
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
      await _c.send(k);
    } catch (e) {
      _fail(e);
    }
  }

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
                      Icon(Icons.open_with, size: 42, color: Theme.of(context).colorScheme.primary.withOpacity(.9)),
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
      child: Row(children: [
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
        if (!connecting) TextButton(onPressed: _connect, child: const Text('Thử lại')),
      ]),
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
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.device.name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text('${widget.device.brand.label} · ${widget.device.ip}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ]),
        actions: [
          IconButton(
            tooltip: 'Kết nối lại',
            onPressed: _connect,
            icon: const FaIcon(FontAwesomeIcons.arrowsRotate, size: 18),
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
          NavigationDestination(icon: Icon(Icons.gamepad_outlined), label: 'Phím bấm'),
          NavigationDestination(icon: Icon(Icons.dialpad), label: 'Bàn phím số'),
          NavigationDestination(icon: Icon(Icons.swipe), label: 'Cảm ứng'),
        ],
      ),
    );
  }
}
