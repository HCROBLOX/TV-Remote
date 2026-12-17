import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'net.dart';
import 'wol.dart';

/// Tự dò TV trong mạng LAN: quét các cổng điều khiển đặc trưng của từng hãng
/// trên toàn dải /24 của Wi‑Fi hiện tại, rồi xác minh bằng 1 request nhỏ.
class Discovery {
  static const _ports = [8060, 8001, 3001, 3000, 6466, 1925, 7345, 9000, 55000, 80];
  static const _batch = 12; // giới hạn số socket mở cùng lúc (iOS giới hạn ~256)

  static Stream<TvDevice> scan({void Function(double progress)? onProgress}) {
    final ctrl = StreamController<TvDevice>();
    () async {
      final prefix = await _subnetPrefix();
      if (prefix == null) {
        await ctrl.close();
        return;
      }
      // Bước 1 (nhanh, ~4 giây): hỏi SSDP, TV nào trả lời thì kiểm tra ngay.
      final seen = <String>{};
      final hits = await _ssdp();
      onProgress?.call(.1);
      await Future.wait(hits.where((ip) => ip.startsWith('$prefix.')).map((ip) async {
        seen.add(ip);
        final d = await _probe(ip);
        if (d != null && !ctrl.isClosed) ctrl.add(d);
      }));

      // Bước 2: quét cổng toàn dải để bắt những TV không trả lời SSDP.
      var done = 0;
      for (var s = 1; s <= 254 && !ctrl.isClosed; s += _batch) {
        final ips = [for (var i = s; i < s + _batch && i <= 254; i++) '$prefix.$i'].where((ip) => !seen.contains(ip)).toList();
        await Future.wait(ips.map((ip) async {
          final d = await _probe(ip);
          if (d != null && !ctrl.isClosed) ctrl.add(d);
        }));
        done += _batch;
        onProgress?.call(.1 + .9 * (done / 254).clamp(0, 1));
      }
      await ctrl.close();
    }();
    return ctrl.stream;
  }

  /// Gửi M-SEARCH và gom địa chỉ các thiết bị trả lời trong ~3,5 giây.
  static Future<Set<String>> _ssdp() async {
    final ips = <String>{};
    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock.broadcastEnabled = true;
      final s = sock;
      final sub = s.listen((e) {
        if (e == RawSocketEvent.read) {
          final d = s.receive();
          if (d != null) ips.add(d.address.address);
        }
      });
      const msg = 'M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\n'
          'MAN: "ssdp:discover"\r\nMX: 2\r\nST: ssdp:all\r\n\r\n';
      for (var i = 0; i < 2; i++) {
        s.send(utf8.encode(msg), InternetAddress('239.255.255.250'), 1900);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      await sub.cancel();
    } catch (_) {
      // Không có multicast: bỏ qua, bước quét cổng vẫn chạy.
    } finally {
      sock?.close();
    }
    return ips;
  }

  static Future<String?> _subnetPrefix() async {
    final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    for (final i in ifaces) {
      for (final a in i.addresses) {
        final ip = a.address;
        if (ip.startsWith('169.254.')) continue;
        return ip.substring(0, ip.lastIndexOf('.'));
      }
    }
    return null;
  }

  static Future<bool> _open(String ip, int port) async {
    try {
      final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 700));
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<TvDevice?> _probe(String ip) async {
    final d = await _detect(ip);
    if (d == null) return null;
    if ((d.extra['mac'] ?? '').isEmpty) {
      final mac = await Arp.lookup(ip);
      if (mac != null) d.extra['mac'] = mac;
    }
    return d;
  }

  /// LG đời cũ: cổng 3000 nhận kết nối WebSocket.
  static Future<bool> _isLgOld(String ip) async {
    try {
      final ws = await WebSocket.connect('ws://$ip:3000').timeout(const Duration(seconds: 2));
      await ws.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<TvDevice?> _detect(String ip) async {
    final r = await Future.wait(_ports.map((p) => _open(ip, p)));
    final open = {for (var i = 0; i < _ports.length; i++) if (r[i]) _ports[i]};
    if (open.isEmpty) return null;

    TvDevice mk(TvBrand b, [String? name]) =>
        TvDevice(ip: ip, brand: b, name: name ?? '${b.label} ($ip)');

    try {
      if (open.contains(8060)) {
        final x = await httpRequest('GET', 'http://$ip:8060/query/device-info', timeout: const Duration(seconds: 2));
        final n = RegExp(r'<(?:user-device-name|friendly-device-name)>(.*?)</').firstMatch(x)?.group(1);
        return mk(TvBrand.roku, n);
      }
      if (open.contains(8001)) {
        final x = await httpRequest('GET', 'http://$ip:8001/api/v2/', timeout: const Duration(seconds: 2));
        final j = jsonDecode(x) as Map<String, dynamic>;
        if (j['device'] != null) {
          final dev = j['device'] as Map;
          final d = mk(TvBrand.samsung, dev['name']?.toString());
          final mac = dev['wifiMac']?.toString();
          if (mac != null && Wol.normalize(mac) != null) d.extra['mac'] = Wol.format(mac);
          return d;
        }
      }
    } catch (_) {}

    if (open.contains(3001)) return mk(TvBrand.lg, 'LG webOS TV ($ip)');
    if (open.contains(3000) && await _isLgOld(ip)) return mk(TvBrand.lg, 'LG webOS TV ($ip)');
    if (open.contains(6466)) return mk(TvBrand.androidTv, 'Android TV ($ip)');
    if (open.contains(7345)) return mk(TvBrand.vizio);

    try {
      if (open.contains(9000)) {
        final x = await httpRequest('GET', 'https://$ip:9000/state/device/deviceinfo', timeout: const Duration(seconds: 2))
            .catchError((_) => '');
        if (x.contains('STATUS')) return mk(TvBrand.vizio);
      }
      if (open.contains(55000)) return mk(TvBrand.panasonic);
      if (open.contains(1925)) {
        final x = await httpRequest('GET', 'http://$ip:1925/6/system', timeout: const Duration(seconds: 2));
        final n = (jsonDecode(x) as Map<String, dynamic>)['name']?.toString();
        return mk(TvBrand.philips, n);
      }
      if (open.contains(80)) {
        final x = await httpRequest('POST', 'http://$ip/sony/system',
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'method': 'getInterfaceInformation', 'id': 33, 'params': [], 'version': '1.0'}),
            timeout: const Duration(seconds: 2));
        if (x.contains('interfaceVersion')) {
          final model = RegExp(r'"modelName"\s*:\s*"([^"]+)"').firstMatch(x)?.group(1);
          return mk(TvBrand.sony, model != null ? 'Sony $model' : null);
        }
      }
    } catch (_) {}
    return null;
  }
}
