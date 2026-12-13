import 'dart:async';
import 'dart:io';

class Wol {
  static String? normalize(String mac) {
    final hex = mac.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
    return hex.length == 12 ? hex : null;
  }

  static String format(String mac) {
    final hex = normalize(mac);
    if (hex == null) return mac;
    return [for (var index = 0; index < 12; index += 2) hex.substring(index, index + 2)].join(':');
  }

  static Future<void> send(String mac, {String? ip}) async {
    final hex = normalize(mac);
    if (hex == null) throw const FormatException('Địa chỉ MAC không hợp lệ.');
    final bytes = [for (var index = 0; index < 12; index += 2) int.parse(hex.substring(index, index + 2), radix: 16)];
    final packet = <int>[...List<int>.filled(6, 0xFF), for (var index = 0; index < 16; index++) ...bytes];
    final targets = <String>{'255.255.255.255'};
    final parts = ip?.split('.');
    if (parts != null && parts.length == 4) targets.add('${parts[0]}.${parts[1]}.${parts[2]}.255');

    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    try {
      for (var round = 0; round < 3; round++) {
        for (final target in targets) {
          for (final port in const [9, 7]) {
            socket.send(packet, InternetAddress(target), port);
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      socket.close();
    }
  }
}
