import 'dart:async';

import 'package:flutter/material.dart';

import '../core/models.dart';
import 'theme.dart';

/// Nút remote: có hiệu ứng nhấn, tự lặp khi giữ (âm lượng, mũi tên…), làm mờ nếu hãng không hỗ trợ.
class KeyButton extends StatefulWidget {
  const KeyButton({
    super.key,
    required this.rkey,
    required this.child,
    required this.onKey,
    this.enabled = true,
    this.repeat = false,
    this.onPress,
    this.size = 56,
    this.width,
    this.circle = true,
    this.color,
  });

  final RemoteKey rkey;
  final Widget child;
  final void Function(RemoteKey) onKey;
  final VoidCallback? onPress;
  final bool enabled, repeat, circle;
  final double size;
  final double? width;
  final Color? color;

  @override
  State<KeyButton> createState() => _KeyButtonState();
}

class _KeyButtonState extends State<KeyButton> {
  bool _down = false;
  Timer? _t;

  void _press() {
    if (!widget.enabled) return;
    setState(() => _down = true);
    widget.onPress?.call();
    widget.onKey(widget.rkey);
    if (widget.repeat) {
      _t = Timer(const Duration(milliseconds: 450), () {
        _t = Timer.periodic(const Duration(milliseconds: 130), (_) => widget.onKey(widget.rkey));
      });
    }
  }

  void _release() {
    _t?.cancel();
    _t = null;
    if (mounted) setState(() => _down = false);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _press(),
      onTapUp: (_) => _release(),
      onTapCancel: _release,
      child: Opacity(
        opacity: widget.enabled ? 1 : 0.3,
        child: AnimatedScale(
          scale: _down ? 0.92 : 1,
          duration: const Duration(milliseconds: 90),
          child: Container(
            width: widget.width ?? widget.size,
            height: widget.size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _down
                  ? Color.lerp(widget.color ?? AppColors.surface2, Colors.white, 0.12)
                  : widget.color ?? AppColors.surface2,
              shape: widget.circle && widget.width == null ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: widget.circle && widget.width == null ? null : BorderRadius.circular(widget.size / 2.6),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 3))],
            ),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
              child: IconTheme.merge(data: const IconThemeData(color: Colors.white), child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
