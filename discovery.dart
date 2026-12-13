import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'net.dart';

/// Tự dò TV trong mạng LAN: quét các cổng điều khiển đặc trưng của từng hãng
/// trên toàn dải /24 của Wi‑Fi hiện tại, rồi xác minh bằng 1 request nhỏ.
class Discovery {
  static const _ports = [8060, 8001, 3001, 6466, 1925, 7345, 9000, 55000, 80];
  static const _batch = 12; // giới hạn số socket mở cùng lúc (iOS giới hạn ~256)

  static Stream<TvDevice> scan({void Function(double progress)? onProgress}) {
    final ctrl = StreamController<TvDevice>();
    () async {
      final prefix = await _subnetPrefix();
      if (prefix == null) {
        await ctrl.close();
        return;
      }
      var done = 0;
      for (var s = 1; s <= 254 && !ctrl.isClosed; s += _batch) {
        final ips = [for (var i = s; i < s + _batch && i <= 254; i++) '$prefix.$i'];
        await Future.wait(ips.map((ip) async {
          final d = await _probe(ip);
          if (d != null && !ctrl.isClosed) ctrl.add(d);
        }));
        done += ips.length;
        onProgress?.call(done / 254);
      }
      await ctrl.close();
    }();
    return ctrl.stream;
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
        if (j['device'] != null) return mk(TvBrand.samsung, (j['device'] as Map)['name']?.toString());
      }
    } catch (_) {}

    if (open.contains(3001)) return mk(TvBrand.lg, 'LG webOS TV ($ip)');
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
