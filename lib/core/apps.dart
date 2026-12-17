import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// Ứng dụng có nút mở nhanh. Mỗi hãng TV có mã riêng cho từng app (xem controllers.dart).
class TvApp {
  const TvApp(this.id, this.name, this.icon, this.color);
  final String id;
  final String name;
  final FaIconData icon;
  final Color color;
}

const kApps = <TvApp>[
  TvApp('netflix', 'Netflix', FontAwesomeIcons.film, Color(0xFFD81F26)),
  TvApp('youtube', 'YouTube', FontAwesomeIcons.youtube, Color(0xFFE62117)),
  TvApp('prime', 'Prime Video', FontAwesomeIcons.amazon, Color(0xFF0A84C6)),
  TvApp('disney', 'Disney+', FontAwesomeIcons.wandMagicSparkles, Color(0xFF1B3FBF)),
  TvApp('spotify', 'Spotify', FontAwesomeIcons.spotify, Color(0xFF179A47)),
];
