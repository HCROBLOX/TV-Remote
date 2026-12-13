import 'package:flutter/widgets.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// Tất cả phím mà giao diện remote có thể gửi.
enum RemoteKey {
  power, home, back, up, down, left, right, ok,
  menu, info, guide, exit, settings, input, search, subtitles,
  volUp, volDown, mute, chUp, chDown, prevCh,
  play, pause, stop, rewind, fastForward, prev, next,
  red, green, yellow, blue,
  n0, n1, n2, n3, n4, n5, n6, n7, n8, n9,
}

extension RemoteKeyX on RemoteKey {
  static RemoteKey digit(int d) => RemoteKey.values[RemoteKey.n0.index + d];
}

enum TvBrand {
  androidTv('Android TV / Google TV', 'Sony, TCL, Xiaomi, Philips, Hisense Android, Nvidia Shield…', FontAwesomeIcons.android),
  samsung('Samsung', 'Smart TV Tizen (2016 trở lên)', FontAwesomeIcons.tv),
  lg('LG', 'webOS', FontAwesomeIcons.tv),
  roku('Roku', 'Roku TV / Roku Player (TCL, Hisense, Philips Roku…)', FontAwesomeIcons.tv),
  sony('Sony Bravia', 'IP Control – cần Pre-Shared Key', FontAwesomeIcons.tv),
  vizio('Vizio', 'SmartCast (ghép nối bằng PIN)', FontAwesomeIcons.tv),
  philips('Philips', 'JointSpace (đời cũ, không Android)', FontAwesomeIcons.tv),
  panasonic('Panasonic', 'Viera (đời cũ)', FontAwesomeIcons.tv);

  const TvBrand(this.label, this.note, this.icon);
  final String label;
  final String note;
  final IconData icon;
}

class TvDevice {
  TvDevice({required this.ip, required this.brand, required this.name, Map<String, String>? extra})
      : extra = extra ?? {};

  final String ip;
  final TvBrand brand;
  String name;

  /// Dữ liệu riêng của từng hãng: token Samsung, client-key LG, PSK Sony, auth Vizio, fingerprint Android TV…
  final Map<String, String> extra;

  String get id => '${brand.name}@$ip';

  Map<String, dynamic> toJson() => {'ip': ip, 'brand': brand.name, 'name': name, 'extra': extra};

  factory TvDevice.fromJson(Map<String, dynamic> j) => TvDevice(
        ip: j['ip'] as String,
        brand: TvBrand.values.byName(j['brand'] as String),
        name: j['name'] as String,
        extra: Map<String, String>.from(j['extra'] as Map? ?? {}),
      );
}
