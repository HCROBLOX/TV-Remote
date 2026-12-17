import 'package:flutter/services.dart';

/// Nhận phím âm lượng vật lý của điện thoại (chỉ Android, cần MainActivity tuỳ chỉnh do workflow tạo).
class VolumeKeys {
  static const _ch = MethodChannel('rain_tv/volume');

  /// [onVol] nhận +1 (tăng) hoặc -1 (giảm). Truyền `on: false` để trả lại phím cho hệ thống.
  static Future<void> enable(bool on, {void Function(int dir)? onVol}) async {
    _ch.setMethodCallHandler(on
        ? (call) async {
            if (call.method == 'vol') onVol?.call(call.arguments as int);
          }
        : null);
    try {
      await _ch.invokeMethod<void>('enable', on);
    } on MissingPluginException {
      // Bản build không có phần Android tuỳ chỉnh: bỏ qua.
    } on PlatformException {
      // Bỏ qua.
    }
  }
}
