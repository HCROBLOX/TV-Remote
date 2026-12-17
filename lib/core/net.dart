import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// HTTP/HTTPS tới TV (TV dùng chứng chỉ tự ký nên bỏ qua kiểm tra chứng chỉ – chỉ dùng trong mạng LAN).
Future<String> httpRequest(
  String method,
  String url, {
  Map<String, String>? headers,
  String? body,
  Duration timeout = const Duration(seconds: 5),
}) async {
  final client = HttpClient();
  client.badCertificateCallback = (cert, host, port) => true;
  client.connectionTimeout = timeout;
  try {
    final uri = Uri.parse(url);
    final req = await client.openUrl(method, uri);
    headers?.forEach((k, v) => req.headers.set(k, v));
    if (body != null) {
      final bytes = utf8.encode(body);
      req.contentLength = bytes.length;
      req.add(bytes);
    }
    final res = await req.close().timeout(timeout);
    final text = await res.transform(utf8.decoder).join().timeout(timeout);
    if (res.statusCode >= 400) throw HttpException('HTTP ${res.statusCode}', uri: uri);
    return text;
  } finally {
    client.close(force: true);
  }
}

String friendlyError(Object e) {
  if (e is SocketException || e is TimeoutException) {
    return 'Không kết nối được tới TV. Hãy bật TV và kiểm tra điện thoại cùng mạng Wi‑Fi.';
  }
  if (e is HttpException) {
    return 'TV từ chối lệnh (${e.message}). Có thể cần ghép nối hoặc bật điều khiển qua mạng trong cài đặt TV.';
  }
  return e.toString().replaceFirst('Exception: ', '');
}
