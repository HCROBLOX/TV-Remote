import 'dart:async';
import 'dart:io';

/// Wake-on-LAN: gửi "magic packet" để bật TV đang ở chế độ chờ mạng.
class Wol {
  /// Trả về 12 ký tự hex viết hoa, hoặc null nếu MAC không hợp lệ.
  static String? normalize(String mac) {
    final hex = mac.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
    return hex.length == 12 ? hex : null;
  }

  static String format(String mac) {
    final hex = normalize(mac);
    if (hex == null) return mac;
    return [for (var i = 0; i < 12; i += 2) hex.substring(i, i + 2)].join(':');
  }

  static Future<void> send(String mac, {String? ip}) async {
    final hex = normalize(mac);
    if (hex == null) throw 'Địa chỉ MAC không hợp lệ';
    final macBytes = [for (var i = 0; i < 12; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)];
    final packet = <int>[...List.filled(6, 0xFF), for (var i = 0; i < 16; i++) ...macBytes];

    final targets = <String>{'255.255.255.255'};
    final parts = ip?.split('.');
    if (parts != null && parts.length == 4) targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');

    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    try {
      for (var round = 0; round < 3; round++) {
        for (final t in targets) {
          for (final port in const [9, 7]) {
            socket.send(packet, InternetAddress(t), port);
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      socket.close();
    }
  }
}

/// Đọc bảng ARP của điện thoại để đoán MAC của TV (chỉ hoạt động trên một số bản Android).
class Arp {
  static Future<String?> lookup(String ip) async {
    try {
      final lines = await File('/proc/net/arp').readAsLines();
      for (final line in lines.skip(1)) {
        final cols = line.trim().split(RegExp(r'\s+'));
        if (cols.length >= 4 && cols[0] == ip) {
          final mac = cols[3].toUpperCase();
          if (mac != '00:00:00:00:00:00' && Wol.normalize(mac) != null) return mac;
        }
      }
    } catch (_) {}
    return null;
  }
}
