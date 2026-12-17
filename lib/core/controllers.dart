import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:androidtv_direct/androidtv_direct.dart' hide TvDevice;
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'models.dart';
import 'net.dart';
import 'store.dart';
import 'wol.dart';

/// Ném ra khi TV cần ghép nối (nhập PIN/mã hiển thị trên TV).
class PairingRequired implements Exception {
  @override
  String toString() => 'Cần ghép nối với TV';
}

Map<RemoteKey, T> _digits<T>(T Function(int) f) => {
      for (var i = 0; i < 10; i++) RemoteKeyX.digit(i): f(i),
    };

HttpClient _insecureClient() {
  final c = HttpClient();
  c.badCertificateCallback = (cert, host, port) => true;
  return c;
}

abstract class TvController {
  TvController(this.device, this.persist);
  final TvDevice device;

  /// Gọi khi `device.extra` thay đổi (token, key…) để lưu lại.
  final Future<void> Function() persist;

  /// Bảng ánh xạ phím → mã của hãng. Phím không có trong bảng sẽ bị làm mờ trên giao diện.
  Map<RemoteKey, Object> get keyMap;
  Set<RemoteKey> get supported => keyMap.keys.toSet();

  Future<void> connect();
  Future<void> send(RemoteKey key);
  Future<void> dispose() async {}

  Future<void> startPairing() async {}
  Future<void> finishPairing(String code) async {}

  // ── Tự kết nối lại ──
  Future<void>? _reconnecting;

  /// Kết nối lại, các lời gọi đồng thời dùng chung một lần kết nối.
  Future<void> reconnect() => _reconnecting ??= connect().whenComplete(() => _reconnecting = null);

  /// Chạy [f]; nếu lỗi thì kết nối lại một lần rồi thử lại.
  Future<T> withRetry<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on PairingRequired {
      rethrow;
    } catch (_) {
      await reconnect();
      return f();
    }
  }

  Future<void> sendSafe(RemoteKey key) => withRetry(() => send(key));

  // ── Bật TV từ xa ──
  Future<bool> wake() async {
    final macs = [device.extra['mac'], device.extra['mac2']]
        .whereType<String>()
        .where((m) => m.isNotEmpty)
        .toList();
    if (macs.isEmpty) return false;
    for (final m in macs) {
      await Wol.send(m, ip: device.ip);
    }
    return true;
  }

  /// Thử đoán MAC của TV từ bảng ARP nếu chưa có.
  Future<void> captureMac() async {
    if ((device.extra['mac'] ?? '').isNotEmpty) return;
    final m = await Arp.lookup(device.ip);
    if (m != null) {
      device.extra['mac'] = m;
      await persist();
    }
  }

  // ── Gõ chữ lên TV ──
  bool get supportsText => false;
  bool get supportsBackspace => false;
  Future<void> sendText(String text) async => throw 'Hãng TV này chưa hỗ trợ gõ chữ từ điện thoại.';
  Future<void> sendBackspace() async {}
  Future<void> sendEnter() => send(RemoteKey.ok);

  // ── Mở nhanh ứng dụng ──
  Set<String> get supportedApps => const {};
  Future<void> launchApp(String appId) async => throw 'Hãng TV này chưa hỗ trợ mở ứng dụng nhanh.';

  static TvController create(TvDevice d, Future<void> Function() persist) => switch (d.brand) {
        TvBrand.androidTv => AndroidTvController(d, persist),
        TvBrand.samsung => SamsungController(d, persist),
        TvBrand.lg => LgController(d, persist),
        TvBrand.roku => RokuController(d, persist),
        TvBrand.sony => SonyController(d, persist),
        TvBrand.vizio => VizioController(d, persist),
        TvBrand.philips => PhilipsController(d, persist),
        TvBrand.panasonic => PanasonicController(d, persist),
      };
}

// ───────────────────────── Roku (HTTP ECP, cổng 8060) ─────────────────────────
class RokuController extends TvController {
  RokuController(super.d, super.p);

  static final _map = <RemoteKey, String>{
    RemoteKey.power: 'Power', RemoteKey.home: 'Home', RemoteKey.back: 'Back',
    RemoteKey.up: 'Up', RemoteKey.down: 'Down', RemoteKey.left: 'Left', RemoteKey.right: 'Right',
    RemoteKey.ok: 'Select', RemoteKey.menu: 'Info', RemoteKey.info: 'Info', RemoteKey.search: 'Search',
    RemoteKey.volUp: 'VolumeUp', RemoteKey.volDown: 'VolumeDown', RemoteKey.mute: 'VolumeMute',
    RemoteKey.chUp: 'ChannelUp', RemoteKey.chDown: 'ChannelDown',
    RemoteKey.play: 'Play', RemoteKey.pause: 'Play', RemoteKey.rewind: 'Rev',
    RemoteKey.fastForward: 'Fwd', RemoteKey.prev: 'InstantReplay',
    ..._digits((i) => 'Lit_$i'),
  };
  @override
  Map<RemoteKey, String> get keyMap => _map;

  @override
  Future<void> connect() => httpRequest('GET', 'http://${device.ip}:8060/query/device-info');

  @override
  Future<void> send(RemoteKey key) =>
      httpRequest('POST', 'http://${device.ip}:8060/keypress/${_map[key]}');

  @override
  Future<bool> wake() async {
    try {
      await httpRequest('POST', 'http://${device.ip}:8060/keypress/PowerOn');
      return true;
    } catch (_) {
      return super.wake();
    }
  }

  @override
  bool get supportsText => true;
  @override
  bool get supportsBackspace => true;

  @override
  Future<void> sendText(String text) async {
    for (final r in text.runes) {
      final ch = Uri.encodeComponent(String.fromCharCode(r));
      await httpRequest('POST', 'http://${device.ip}:8060/keypress/Lit_$ch');
    }
  }

  @override
  Future<void> sendBackspace() => httpRequest('POST', 'http://${device.ip}:8060/keypress/Backspace');

  @override
  Future<void> sendEnter() => httpRequest('POST', 'http://${device.ip}:8060/keypress/Enter');

  static const _apps = {
    'netflix': '12',
    'youtube': '837',
    'prime': '13',
    'disney': '291097',
    'spotify': '22297',
  };

  @override
  Set<String> get supportedApps => _apps.keys.toSet();

  @override
  Future<void> launchApp(String appId) =>
      httpRequest('POST', 'http://${device.ip}:8060/launch/${_apps[appId]}');
}

// ───────────────────────── Samsung Tizen (WebSocket) ─────────────────────────
class SamsungController extends TvController {
  SamsungController(super.d, super.p);
  WebSocketChannel? _ch;

  static final _map = <RemoteKey, String>{
    RemoteKey.power: 'KEY_POWER', RemoteKey.home: 'KEY_HOME', RemoteKey.back: 'KEY_RETURN',
    RemoteKey.up: 'KEY_UP', RemoteKey.down: 'KEY_DOWN', RemoteKey.left: 'KEY_LEFT', RemoteKey.right: 'KEY_RIGHT',
    RemoteKey.ok: 'KEY_ENTER', RemoteKey.menu: 'KEY_MENU', RemoteKey.info: 'KEY_INFO',
    RemoteKey.guide: 'KEY_GUIDE', RemoteKey.exit: 'KEY_EXIT', RemoteKey.settings: 'KEY_TOOLS',
    RemoteKey.input: 'KEY_SOURCE', RemoteKey.subtitles: 'KEY_CAPTION',
    RemoteKey.volUp: 'KEY_VOLUP', RemoteKey.volDown: 'KEY_VOLDOWN', RemoteKey.mute: 'KEY_MUTE',
    RemoteKey.chUp: 'KEY_CHUP', RemoteKey.chDown: 'KEY_CHDOWN', RemoteKey.prevCh: 'KEY_PRECH',
    RemoteKey.play: 'KEY_PLAY', RemoteKey.pause: 'KEY_PAUSE', RemoteKey.stop: 'KEY_STOP',
    RemoteKey.rewind: 'KEY_REWIND', RemoteKey.fastForward: 'KEY_FF',
    RemoteKey.red: 'KEY_RED', RemoteKey.green: 'KEY_GREEN', RemoteKey.yellow: 'KEY_YELLOW', RemoteKey.blue: 'KEY_CYAN',
    ..._digits((i) => 'KEY_$i'),
  };
  @override
  Map<RemoteKey, String> get keyMap => _map;

  @override
  Future<void> connect() async {
    await dispose();
    final name = base64Encode(utf8.encode('Rain TV Remote'));
    final token = device.extra['token'];
    final url = 'wss://${device.ip}:8002/api/v2/channels/samsung.remote.control?name=$name'
        '${token != null ? '&token=$token' : ''}';
    final ready = Completer<void>();
    final ch = IOWebSocketChannel.connect(
      url,
      customClient: _insecureClient(),
      pingInterval: const Duration(seconds: 10),
    );
    _ch = ch;
    ch.stream.listen((m) {
      final j = jsonDecode(m as String) as Map<String, dynamic>;
      final event = j['event'];
      if (event == 'ms.channel.connect') {
        final t = (j['data'] as Map?)?['token']?.toString();
        if (t != null && t != device.extra['token']) {
          device.extra['token'] = t;
          persist();
        }
        if (!ready.isCompleted) ready.complete();
      } else if (event == 'ms.channel.unauthorized' && !ready.isCompleted) {
        ready.completeError('TV đã từ chối. Hãy chọn "Cho phép" trên màn hình TV.');
      }
    }, onError: (e) {
      if (!ready.isCompleted) ready.completeError(e);
    }, onDone: () {
      if (!ready.isCompleted) ready.completeError('Kết nối bị đóng');
      if (identical(_ch, ch)) _ch = null;
    });
    // Lần đầu TV hiện hộp thoại "Cho phép" nên chờ khá lâu.
    await ready.future.timeout(const Duration(seconds: 30));
    unawaited(_fetchMac());
  }

  Future<void> _fetchMac() async {
    if ((device.extra['mac'] ?? '').isNotEmpty) return;
    try {
      final x = await httpRequest('GET', 'http://${device.ip}:8001/api/v2/', timeout: const Duration(seconds: 3));
      final mac = ((jsonDecode(x) as Map)['device'] as Map?)?['wifiMac']?.toString();
      if (mac != null && Wol.normalize(mac) != null) {
        device.extra['mac'] = Wol.format(mac);
        await persist();
      }
    } catch (_) {}
  }

  @override
  Future<void> send(RemoteKey key) async {
    final ch = _ch;
    if (ch == null) throw 'Mất kết nối, hãy bấm nút kết nối lại.';
    ch.sink.add(jsonEncode({
      'method': 'ms.remote.control',
      'params': {'Cmd': 'Click', 'DataOfCmd': _map[key], 'Option': 'false', 'TypeOfRemote': 'SendRemoteKey'},
    }));
  }

  @override
  Future<void> dispose() async {
    await _ch?.sink.close();
    _ch = null;
  }

  void _emit(Map<String, dynamic> msg) {
    final ch = _ch;
    if (ch == null) throw 'Mất kết nối, hãy bấm nút kết nối lại.';
    ch.sink.add(jsonEncode(msg));
  }

  @override
  bool get supportsText => true;

  @override
  Future<void> sendText(String text) async => _emit({
        'method': 'ms.remote.control',
        'params': {
          'Cmd': base64Encode(utf8.encode(text)),
          'DataOfCmd': 'base64',
          'TypeOfRemote': 'SendInputString',
        },
      });

  static const _apps = {
    'netflix': '11101200001',
    'youtube': '111299001912',
    'prime': '3201910019365',
    'disney': '3201901017640',
    'spotify': '3201606009684',
  };

  @override
  Set<String> get supportedApps => _apps.keys.toSet();

  @override
  Future<void> launchApp(String appId) async => _emit({
        'method': 'ms.channel.emit',
        'params': {
          'event': 'ed.apps.launch',
          'to': 'host',
          'data': {'action_type': 'DEEP_LINK', 'appId': _apps[appId]},
        },
      });
}

// ───────────────────────── LG webOS (SSAP + pointer socket) ─────────────────────────
class LgController extends TvController {
  LgController(super.d, super.p);
  WebSocketChannel? _ctl, _ptr;
  bool _muted = false;

  static const _buttons = <RemoteKey, String>{
    RemoteKey.home: 'HOME', RemoteKey.back: 'BACK', RemoteKey.up: 'UP', RemoteKey.down: 'DOWN',
    RemoteKey.left: 'LEFT', RemoteKey.right: 'RIGHT', RemoteKey.ok: 'ENTER', RemoteKey.menu: 'MENU',
    RemoteKey.info: 'INFO', RemoteKey.guide: 'GUIDE', RemoteKey.exit: 'EXIT',
    RemoteKey.chUp: 'CHANNELUP', RemoteKey.chDown: 'CHANNELDOWN', RemoteKey.prevCh: 'FLASHBACK',
    RemoteKey.play: 'PLAY', RemoteKey.pause: 'PAUSE', RemoteKey.stop: 'STOP',
    RemoteKey.rewind: 'REWIND', RemoteKey.fastForward: 'FASTFORWARD',
    RemoteKey.red: 'RED', RemoteKey.green: 'GREEN', RemoteKey.yellow: 'YELLOW', RemoteKey.blue: 'BLUE',
  };
  static final _map = <RemoteKey, String>{
    ..._buttons,
    RemoteKey.power: 'ssap://system/turnOff',
    RemoteKey.volUp: 'ssap://audio/volumeUp',
    RemoteKey.volDown: 'ssap://audio/volumeDown',
    RemoteKey.mute: 'ssap://audio/setMute',
    ..._digits((i) => '$i'),
  };
  @override
  Map<RemoteKey, String> get keyMap => _map;

  /// LG đời mới dùng wss cổng 3001, đời cũ dùng ws cổng 3000.
  Future<WebSocketChannel> _openSocket(HttpClient client) async {
    for (final url in ['wss://${device.ip}:3001', 'ws://${device.ip}:3000']) {
      final ch = IOWebSocketChannel.connect(
        url,
        customClient: client,
        pingInterval: const Duration(seconds: 10),
      );
      try {
        await ch.ready.timeout(const Duration(seconds: 4));
        return ch;
      } catch (_) {
        try {
          await ch.sink.close();
        } catch (_) {}
      }
    }
    throw const SocketException('Không kết nối được tới LG webOS');
  }

  void _request(String uri, [Map<String, dynamic>? payload]) => _ctl?.sink.add(jsonEncode({
        'id': 'r${DateTime.now().microsecondsSinceEpoch}',
        'type': 'request',
        'uri': uri,
        if (payload != null) 'payload': payload,
      }));

  @override
  Future<void> connect() async {
    await dispose();
    final client = _insecureClient();
    final ctl = await _openSocket(client);
    _ctl = ctl;
    final done = Completer<void>();

    ctl.stream.listen((raw) async {
      final j = jsonDecode(raw as String) as Map<String, dynamic>;
      final payload = (j['payload'] as Map?) ?? {};
      if (j['id'] == 'netinfo') {
        final wifi = (payload['wifiInfo'] as Map?)?['macAddress']?.toString();
        final wired = (payload['wiredInfo'] as Map?)?['macAddress']?.toString();
        final macs = [wifi, wired]
            .whereType<String>()
            .where((m) => Wol.normalize(m) != null)
            .map(Wol.format)
            .toList();
        if (macs.isNotEmpty && device.extra['mac'] != macs.first) {
          device.extra['mac'] = macs.first;
          if (macs.length > 1) device.extra['mac2'] = macs[1];
          persist();
        }
      } else if (j['type'] == 'registered') {
        final key = payload['client-key']?.toString();
        if (key != null && key != device.extra['client-key']) {
          device.extra['client-key'] = key;
          persist();
        }
        ctl.sink.add(jsonEncode({
          'id': 'sock',
          'type': 'request',
          'uri': 'ssap://com.webos.service.networkinput/getPointerInputSocket',
        }));
        ctl.sink.add(jsonEncode({
          'id': 'netinfo',
          'type': 'request',
          'uri': 'ssap://com.webos.service.connectionmanager/getinfo',
        }));
      } else if (j['id'] == 'sock' && payload['socketPath'] != null) {
        try {
          final ptr = IOWebSocketChannel.connect(
            payload['socketPath'].toString(),
            customClient: client,
            pingInterval: const Duration(seconds: 10),
          );
          await ptr.ready.timeout(const Duration(seconds: 6));
          _ptr = ptr;
          if (!done.isCompleted) done.complete();
        } catch (e) {
          if (!done.isCompleted) done.completeError(e);
        }
      } else if (j['type'] == 'error' && !done.isCompleted) {
        done.completeError(j['error']?.toString() ?? 'LG báo lỗi');
      }
    }, onError: (e) {
      if (!done.isCompleted) done.completeError(e);
    }, onDone: () {
      if (!done.isCompleted) done.completeError('Kết nối bị đóng');
      if (identical(_ctl, ctl)) _ctl = null;
    });

    ctl.sink.add(jsonEncode({
      'id': 'register_0',
      'type': 'register',
      'payload': {
        'forcePairing': false,
        'pairingType': 'PROMPT',
        if (device.extra['client-key'] != null) 'client-key': device.extra['client-key'],
        'manifest': {
          'manifestVersion': 1,
          'appVersion': '1.1',
          'permissions': [
            'LAUNCH', 'LAUNCH_WEBAPP', 'APP_TO_APP', 'CLOSE', 'TEST_OPEN', 'TEST_PROTECTED',
            'CONTROL_AUDIO', 'CONTROL_DISPLAY', 'CONTROL_INPUT_JOYSTICK', 'CONTROL_INPUT_MEDIA_PLAYBACK',
            'CONTROL_INPUT_TV', 'CONTROL_POWER', 'CONTROL_MOUSE_AND_KEYBOARD', 'CONTROL_INPUT_TEXT',
            'READ_APP_STATUS', 'READ_CURRENT_CHANNEL', 'READ_INPUT_DEVICE_LIST', 'READ_NETWORK_STATE',
            'READ_RUNNING_APPS', 'READ_TV_CHANNEL_LIST', 'READ_POWER_STATE', 'WRITE_NOTIFICATION_TOAST',
          ],
        },
      },
    }));
    // Lần đầu TV hiện hộp thoại xác nhận.
    await done.future.timeout(const Duration(seconds: 60));
  }

  @override
  Future<void> send(RemoteKey key) async {
    final code = _map[key]!;
    if (code.startsWith('ssap://')) {
      if (_ctl == null) throw 'Mất kết nối, hãy bấm nút kết nối lại.';
      if (key == RemoteKey.mute) {
        _muted = !_muted;
        _request(code, {'mute': _muted});
      } else {
        _request(code);
      }
      return;
    }
    final ptr = _ptr;
    if (ptr == null) throw 'Mất kết nối, hãy bấm nút kết nối lại.';
    ptr.sink.add('type:button\nname:$code\n\n');
  }

  @override
  Future<void> dispose() async {
    await _ptr?.sink.close();
    await _ctl?.sink.close();
    _ptr = _ctl = null;
  }

  void _needCtl() {
    if (_ctl == null) throw 'Mất kết nối, hãy bấm nút kết nối lại.';
  }

  @override
  bool get supportsText => true;
  @override
  bool get supportsBackspace => true;

  @override
  Future<void> sendText(String text) async {
    _needCtl();
    _request('ssap://com.webos.service.ime/insertText', {'text': text, 'replace': 0});
  }

  @override
  Future<void> sendBackspace() async {
    _needCtl();
    _request('ssap://com.webos.service.ime/deleteCharacters', {'count': 1});
  }

  @override
  Future<void> sendEnter() async {
    _needCtl();
    _request('ssap://com.webos.service.ime/sendEnterKey');
  }

  static const _apps = {
    'netflix': 'netflix',
    'youtube': 'youtube.leanback.v4',
    'prime': 'amazon',
    'disney': 'com.disney.disneyplus-prod',
    'spotify': 'spotify-beehive',
  };

  @override
  Set<String> get supportedApps => _apps.keys.toSet();

  @override
  Future<void> launchApp(String appId) async {
    _needCtl();
    _request('ssap://system.launcher/launch', {'id': _apps[appId]});
  }
}

// ───────────────────────── Sony Bravia (IRCC qua HTTP + PSK) ─────────────────────────
const _b64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
String _sc(int n) => 'AAAAAQAAAAEAAAA${_b64[n]}Aw==';

class SonyController extends TvController {
  SonyController(super.d, super.p);

  static final _map = <RemoteKey, String>{
    RemoteKey.power: _sc(21), RemoteKey.home: 'AAAAAQAAAAEAAABgAw==', RemoteKey.back: 'AAAAAgAAAJcAAAAjAw==',
    RemoteKey.up: 'AAAAAQAAAAEAAAB0Aw==', RemoteKey.down: 'AAAAAQAAAAEAAAB1Aw==',
    RemoteKey.left: _sc(52), RemoteKey.right: _sc(51), RemoteKey.ok: 'AAAAAQAAAAEAAABlAw==',
    RemoteKey.menu: 'AAAAAgAAAJcAAAA2Aw==', RemoteKey.info: _sc(58), RemoteKey.guide: 'AAAAAgAAAKQAAABbAw==',
    RemoteKey.input: _sc(37),
    RemoteKey.volUp: _sc(18), RemoteKey.volDown: _sc(19), RemoteKey.mute: _sc(20),
    RemoteKey.chUp: _sc(16), RemoteKey.chDown: _sc(17),
    RemoteKey.play: 'AAAAAgAAAJcAAAAaAw==', RemoteKey.pause: 'AAAAAgAAAJcAAAAZAw==',
    RemoteKey.stop: 'AAAAAgAAAJcAAAAYAw==', RemoteKey.rewind: 'AAAAAgAAAJcAAAAbAw==',
    RemoteKey.fastForward: 'AAAAAgAAAJcAAAAcAw==', RemoteKey.prev: 'AAAAAgAAAJcAAAA8Aw==',
    RemoteKey.next: 'AAAAAgAAAJcAAAA9Aw==',
    RemoteKey.red: 'AAAAAgAAAJcAAAAlAw==', RemoteKey.green: 'AAAAAgAAAJcAAAAmAw==',
    RemoteKey.yellow: 'AAAAAgAAAJcAAAAnAw==', RemoteKey.blue: 'AAAAAgAAAJcAAAAkAw==',
    ..._digits((i) => _sc(i == 0 ? 9 : i - 1)),
  };
  @override
  Map<RemoteKey, String> get keyMap => _map;

  Map<String, String> get _auth => {'X-Auth-PSK': device.extra['psk'] ?? ''};

  @override
  Future<void> connect() async {
    if ((device.extra['psk'] ?? '').isEmpty) {
      throw 'Chưa có Pre-Shared Key. Trên TV: Cài đặt › Mạng › Thiết lập mạng gia đình › Điều khiển IP › Pre-Shared Key.';
    }
    await httpRequest('POST', 'http://${device.ip}/sony/system',
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'method': 'getPowerStatus', 'id': 1, 'params': [], 'version': '1.0'}));
  }

  Future<String> _rest(String service, String method, List<Object> params) => httpRequest(
        'POST',
        'http://${device.ip}/sony/$service',
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'method': method, 'id': 1, 'params': params, 'version': '1.0'}),
      );

  @override
  Future<bool> wake() async {
    try {
      await _rest('system', 'setPowerStatus', [
        {'status': true}
      ]);
      return true;
    } catch (_) {
      return super.wake();
    }
  }

  static const _appKeywords = {
    'netflix': 'netflix',
    'youtube': 'youtube',
    'prime': 'prime',
    'disney': 'disney',
    'spotify': 'spotify',
  };

  @override
  Set<String> get supportedApps => _appKeywords.keys.toSet();

  @override
  Future<void> launchApp(String appId) async {
    final r = jsonDecode(await _rest('appControl', 'getApplicationList', [])) as Map<String, dynamic>;
    final list = ((r['result'] as List).first as List).cast<Map>();
    final kw = _appKeywords[appId]!;
    final app = list.where((a) => (a['title']?.toString().toLowerCase() ?? '').contains(kw)).firstOrNull;
    if (app == null) throw 'TV chưa cài ứng dụng này.';
    await _rest('appControl', 'setActiveApp', [
      {'uri': app['uri']}
    ]);
  }

  @override
  Future<void> send(RemoteKey key) => httpRequest(
        'POST',
        'http://${device.ip}/sony/IRCC',
        headers: {
          ..._auth,
          'Content-Type': 'text/xml; charset=UTF-8',
          'SOAPACTION': '"urn:schemas-sony-com:service:IRCC:1#X_SendIRCC"',
        },
        body: '<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
            's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
            '<u:X_SendIRCC xmlns:u="urn:schemas-sony-com:service:IRCC:1">'
            '<IRCCCode>${_map[key]}</IRCCCode></u:X_SendIRCC></s:Body></s:Envelope>',
      );
}

// ───────────────────────── Vizio SmartCast (HTTPS + PIN) ─────────────────────────
class VizioController extends TvController {
  VizioController(super.d, super.p);
  static const _deviceId = 'flutter-tv-remote';
  Object? _token;

  static final _map = <RemoteKey, (int, int)>{
    RemoteKey.power: (11, 2), RemoteKey.volUp: (5, 1), RemoteKey.volDown: (5, 0), RemoteKey.mute: (5, 4),
    RemoteKey.chUp: (8, 1), RemoteKey.chDown: (8, 0), RemoteKey.prevCh: (8, 2), RemoteKey.input: (7, 1),
    RemoteKey.menu: (4, 8), RemoteKey.info: (4, 6), RemoteKey.home: (4, 15), RemoteKey.back: (4, 0),
    RemoteKey.exit: (9, 0), RemoteKey.up: (3, 8), RemoteKey.down: (3, 0), RemoteKey.left: (3, 1),
    RemoteKey.right: (3, 7), RemoteKey.ok: (3, 2),
    RemoteKey.play: (2, 3), RemoteKey.pause: (2, 2), RemoteKey.rewind: (2, 1), RemoteKey.fastForward: (2, 0),
  };
  @override
  Map<RemoteKey, (int, int)> get keyMap => _map;

  Future<String> _v(String method, String path, {Object? body, String? auth}) async {
    final saved = int.tryParse(device.extra['port'] ?? '');
    final ports = <int>{if (saved != null) saved, 7345, 9000};
    Object? last;
    for (final p in ports) {
      try {
        final r = await httpRequest(method, 'https://${device.ip}:$p$path',
            headers: {'Content-Type': 'application/json', if (auth != null) 'AUTH': auth},
            body: body == null ? null : jsonEncode(body));
        if (device.extra['port'] != '$p') {
          device.extra['port'] = '$p';
          await persist();
        }
        return r;
      } on SocketException catch (e) {
        last = e;
      }
    }
    throw last ?? Exception('Không kết nối được tới Vizio');
  }

  @override
  Future<void> connect() async {
    final auth = device.extra['auth'];
    if (auth == null) {
      await _v('GET', '/state/device/deviceinfo').catchError((_) => '');
      throw PairingRequired();
    }
    try {
      await _v('GET', '/state/device/power_mode', auth: auth);
    } on HttpException {
      device.extra.remove('auth');
      await persist();
      throw PairingRequired();
    }
  }

  @override
  Future<void> startPairing() async {
    final r = jsonDecode(await _v('PUT', '/pairing/start',
        body: {'DEVICE_NAME': 'Flutter Remote', 'DEVICE_ID': _deviceId})) as Map<String, dynamic>;
    _token = (r['ITEM'] as Map)['PAIRING_REQ_TOKEN'];
  }

  @override
  Future<void> finishPairing(String code) async {
    final r = jsonDecode(await _v('PUT', '/pairing/pair', body: {
      'DEVICE_ID': _deviceId,
      'CHALLENGE_TYPE': 1,
      'RESPONSE_VALUE': code,
      'PAIRING_REQ_TOKEN': _token,
    })) as Map<String, dynamic>;
    final auth = (r['ITEM'] as Map?)?['AUTH_TOKEN']?.toString();
    if (auth == null) throw 'Mã PIN không đúng';
    device.extra['auth'] = auth;
    await persist();
  }

  @override
  Future<void> send(RemoteKey key) async {
    final k = _map[key]!;
    await _v('PUT', '/key_command/', auth: device.extra['auth'], body: {
      'KEYLIST': [
        {'CODESET': k.$1, 'CODE': k.$2, 'ACTION': 'KEYPRESS'}
      ]
    });
  }
}

// ───────────────────────── Philips JointSpace (HTTP, đời cũ) ─────────────────────────
class PhilipsController extends TvController {
  PhilipsController(super.d, super.p);

  static final _map = <RemoteKey, String>{
    RemoteKey.power: 'Standby', RemoteKey.home: 'Home', RemoteKey.back: 'Back',
    RemoteKey.up: 'CursorUp', RemoteKey.down: 'CursorDown', RemoteKey.left: 'CursorLeft', RemoteKey.right: 'CursorRight',
    RemoteKey.ok: 'Confirm', RemoteKey.menu: 'Options', RemoteKey.info: 'Info', RemoteKey.settings: 'Adjust',
    RemoteKey.input: 'Source', RemoteKey.subtitles: 'Subtitle', RemoteKey.search: 'Find',
    RemoteKey.volUp: 'VolumeUp', RemoteKey.volDown: 'VolumeDown', RemoteKey.mute: 'Mute',
    RemoteKey.chUp: 'ChannelStepUp', RemoteKey.chDown: 'ChannelStepDown',
    RemoteKey.play: 'PlayPause', RemoteKey.pause: 'Pause', RemoteKey.stop: 'Stop',
    RemoteKey.rewind: 'Rewind', RemoteKey.fastForward: 'FastForward', RemoteKey.prev: 'Previous', RemoteKey.next: 'Next',
    RemoteKey.red: 'RedColour', RemoteKey.green: 'GreenColour', RemoteKey.yellow: 'YellowColour', RemoteKey.blue: 'BlueColour',
    ..._digits((i) => 'Digit$i'),
  };
  @override
  Map<RemoteKey, String> get keyMap => _map;

  @override
  Future<void> connect() => httpRequest('GET', 'http://${device.ip}:1925/6/system');

  @override
  Future<void> send(RemoteKey key) => httpRequest('POST', 'http://${device.ip}:1925/6/input/key',
      headers: {'Content-Type': 'application/json'}, body: jsonEncode({'key': _map[key]}));
}

// ───────────────────────── Panasonic Viera (SOAP, đời cũ) ─────────────────────────
class PanasonicController extends TvController {
  PanasonicController(super.d, super.p);

  static final _map = <RemoteKey, String>{
    RemoteKey.power: 'POWER', RemoteKey.home: 'HOME', RemoteKey.back: 'RETURN',
    RemoteKey.up: 'UP', RemoteKey.down: 'DOWN', RemoteKey.left: 'LEFT', RemoteKey.right: 'RIGHT',
    RemoteKey.ok: 'ENTER', RemoteKey.menu: 'MENU', RemoteKey.info: 'INFO', RemoteKey.guide: 'GUIDE',
    RemoteKey.exit: 'CANCEL', RemoteKey.input: 'CHG_INPUT', RemoteKey.subtitles: 'STTL',
    RemoteKey.volUp: 'VOLUP', RemoteKey.volDown: 'VOLDOWN', RemoteKey.mute: 'MUTE',
    RemoteKey.chUp: 'CH_UP', RemoteKey.chDown: 'CH_DOWN',
    RemoteKey.play: 'PLAY', RemoteKey.pause: 'PAUSE', RemoteKey.stop: 'STOP',
    RemoteKey.rewind: 'REW', RemoteKey.fastForward: 'FF',
    RemoteKey.red: 'RED', RemoteKey.green: 'GREEN', RemoteKey.yellow: 'YELLOW', RemoteKey.blue: 'BLUE',
    ..._digits((i) => 'D$i'),
  };
  @override
  Map<RemoteKey, String> get keyMap => _map;

  Future<String> _soap(String event) => httpRequest(
        'POST',
        'http://${device.ip}:55000/nrc/control_0',
        headers: {
          'Content-Type': 'text/xml; charset="utf-8"',
          'SOAPACTION': '"urn:panasonic-com:service:p00NetworkControl:1#X_SendKey"',
        },
        body: '<?xml version="1.0" encoding="utf-8"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
            's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
            '<u:X_SendKey xmlns:u="urn:panasonic-com:service:p00NetworkControl:1">'
            '<X_KeyEvent>NRC_$event-ONOFF</X_KeyEvent></u:X_SendKey></s:Body></s:Envelope>',
      );

  @override
  Future<void> connect() async {
    await httpRequest('GET', 'http://${device.ip}:55000/nrc/ddd.xml');
  }

  @override
  Future<void> send(RemoteKey key) => _soap(_map[key]!);
}

// ───────────────────────── Android TV / Google TV (Remote v2) ─────────────────────────
class AndroidTvController extends TvController {
  AndroidTvController(super.d, super.p);
  TvRemote? _r;
  TvPairing? _pairing;

  static final _map = <RemoteKey, TvKey>{
    RemoteKey.power: TvKey.power, RemoteKey.home: TvKey.home, RemoteKey.back: TvKey.back,
    RemoteKey.up: TvKey.dpadUp, RemoteKey.down: TvKey.dpadDown, RemoteKey.left: TvKey.dpadLeft,
    RemoteKey.right: TvKey.dpadRight, RemoteKey.ok: TvKey.dpadCenter,
    RemoteKey.menu: TvKey.menu, RemoteKey.info: TvKey.info, RemoteKey.guide: TvKey.guide,
    RemoteKey.settings: TvKey.settings, RemoteKey.input: TvKey.tvInput, RemoteKey.search: TvKey.search,
    RemoteKey.subtitles: TvKey.captions,
    RemoteKey.volUp: TvKey.volumeUp, RemoteKey.volDown: TvKey.volumeDown, RemoteKey.mute: TvKey.volumeMute,
    RemoteKey.chUp: TvKey.channelUp, RemoteKey.chDown: TvKey.channelDown, RemoteKey.prevCh: TvKey.lastChannel,
    RemoteKey.play: TvKey.mediaPlay, RemoteKey.pause: TvKey.mediaPause, RemoteKey.stop: TvKey.mediaStop,
    RemoteKey.rewind: TvKey.mediaRewind, RemoteKey.fastForward: TvKey.mediaFastForward,
    RemoteKey.prev: TvKey.mediaPrevious, RemoteKey.next: TvKey.mediaNext,
    RemoteKey.red: TvKey.progRed, RemoteKey.green: TvKey.progGreen,
    RemoteKey.yellow: TvKey.progYellow, RemoteKey.blue: TvKey.progBlue,
    RemoteKey.n0: TvKey.digit0, RemoteKey.n1: TvKey.digit1, RemoteKey.n2: TvKey.digit2,
    RemoteKey.n3: TvKey.digit3, RemoteKey.n4: TvKey.digit4, RemoteKey.n5: TvKey.digit5,
    RemoteKey.n6: TvKey.digit6, RemoteKey.n7: TvKey.digit7, RemoteKey.n8: TvKey.digit8,
    RemoteKey.n9: TvKey.digit9,
  };
  @override
  Map<RemoteKey, TvKey> get keyMap => _map;

  @override
  Future<void> connect() async {
    await dispose();
    final fp = device.extra['fp'];
    if (fp == null) throw PairingRequired();
    try {
      _r = await TvRemote.connect(
        device.ip,
        identity: await Store.i.identity(),
        fingerprint: fp,
        features: {...TvFeature.defaults, TvFeature.ime},
      );
    } on TvNotPairedException {
      device.extra.remove('fp');
      await persist();
      throw PairingRequired();
    }
  }

  @override
  Future<void> startPairing() async {
    _pairing = await TvPairing.start(device.ip, identity: await Store.i.identity(), clientName: 'Rain TV Remote');
  }

  @override
  Future<void> finishPairing(String code) async {
    final p = _pairing;
    if (p == null) throw 'Chưa bắt đầu ghép nối';
    final result = await p.finish(code);
    device.extra['fp'] = result.fingerprint;
    await persist();
  }

  @override
  Future<void> send(RemoteKey key) async {
    final r = _r;
    if (r == null) throw 'Mất kết nối, hãy bấm nút kết nối lại.';
    r.press(_map[key]!);
  }

  @override
  Future<void> dispose() async {
    await _r?.close();
    _r = null;
  }

  @override
  bool get supportsText => true;

  @override
  Future<void> sendText(String text) async {
    final f = _r?.textField;
    if (f == null) throw 'TV chưa mở ô nhập chữ. Hãy chọn ô tìm kiếm trên TV rồi gõ lại.';
    await f.setText(text);
  }

  static const _links = {
    'netflix': 'https://www.netflix.com',
    'youtube': 'https://www.youtube.com',
    'prime': 'https://www.primevideo.com',
    'disney': 'https://www.disneyplus.com',
    'spotify': 'https://open.spotify.com',
  };

  @override
  Set<String> get supportedApps => _links.keys.toSet();

  @override
  Future<void> launchApp(String appId) async {
    final r = _r;
    if (r == null) throw 'Mất kết nối, hãy bấm nút kết nối lại.';
    await r.openLink(_links[appId]!);
  }
}
