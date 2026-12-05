import 'dart:async';
import 'package:flutter/material.dart';

enum ToastType { success, error, info }

class AppToast {
  static OverlayEntry? _entry;

  /// Pass this to MaterialApp(navigatorKey: ...).
  static final navigatorKey = GlobalKey<NavigatorState>();

  /// For code without a BuildContext (API handler, providers, services).
  static void global(
      String message, {
        ToastType type = ToastType.info,
        Duration duration = const Duration(seconds: 2),
      }) {
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) {
      debugPrint('Toast skipped (navigatorKey not attached): $message');
      return;
    }
    showOn(overlay, message, type: type, duration: duration);
  }

  static void show(
      BuildContext context,
      String message, {
        ToastType type = ToastType.info,
        Duration duration = const Duration(seconds: 2),
      }) =>
      showOn(Overlay.of(context, rootOverlay: true), message,
          type: type, duration: duration);

  /// Use this when the widget's context may be gone after an await.
  static void showOn(
      OverlayState overlay,
      String message, {
        ToastType type = ToastType.info,
        Duration duration = const Duration(seconds: 2),
      }) {
    if (!overlay.mounted) return;
    _remove(); // old toast

    _entry = OverlayEntry(
      builder: (_) => _ToastView(
        key: UniqueKey(),
        message: message,
        type: type,
        duration: duration,
        onDismissed: _remove,
      ),
    );
    overlay.insert(_entry!);
  }

  static void _remove() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }
}

class _ToastView extends StatefulWidget {
  const _ToastView({
    super.key,
    required this.message,
    required this.type,
    required this.duration,
    required this.onDismissed,
  });

  final String message;
  final ToastType type;
  final Duration duration;
  final VoidCallback onDismissed;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  late final Animation<double> _curve =
  CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(widget.duration, () async {
      await _controller.reverse();
      if (mounted) widget.onDismissed();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final (icon, color) = switch (widget.type) {
      ToastType.success => (Icons.check_circle_rounded, const Color(0xFF22C55E)),
      ToastType.error => (Icons.error_rounded, const Color(0xFFEF4444)),
      ToastType.info => (Icons.info_rounded, const Color(0xFF3B82F6)),
    };

    return Positioned(
      left: 24,
      right: 24,
      top: media.padding.top + 16,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _curve,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, -0.4), end: Offset.zero)
                .animate(_curve),
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F2937),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: color, size: 20),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            widget.message,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}