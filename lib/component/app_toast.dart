import 'dart:async';
import 'package:flutter/material.dart';

enum ToastType { success, error, info }

class AppToast {
  static OverlayEntry? _entry;
  static String? _currentMessage;
  static ToastType? _currentType;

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
      }) => showOn(
    Overlay.of(context, rootOverlay: true),
    message,
    type: type,
    duration: duration,
  );

  /// Use this when the widget's context may be gone after an await.
  static void showOn(
      OverlayState overlay,
      String message, {
        ToastType type = ToastType.info,
        Duration duration = const Duration(seconds: 2),
      }) {
    if (!overlay.mounted) return;

    // Same toast is already on the screen: do not stack / restart it.
    if (_entry != null && _currentMessage == message && _currentType == type) {
      return;
    }

    _remove(); // old toast

    late final OverlayEntry entry;
    entry = OverlayEntry(
      // No new Key here: the overlay calls this builder again whenever a
      // screen opens or the keyboard moves. A new key every time made a NEW
      // toast (animation + timer restarted) so it never closed.
      builder: (_) => _ToastView(
        message: message,
        type: type,
        duration: duration,
        onDismissed: () => _dismiss(entry),
      ),
    );

    _entry = entry;
    _currentMessage = message;
    _currentType = type;
    overlay.insert(entry);
  }

  /// Called by the toast itself after its animation is over.
  static void _dismiss(OverlayEntry entry) {
    // an older toast must never close a newer one
    if (!identical(_entry, entry)) return;
    _remove();
  }

  static void _remove() {
    final entry = _entry;
    _entry = null;
    _currentMessage = null;
    _currentType = null;
    if (entry == null) return;

    if (entry.mounted) entry.remove();
    entry.dispose();
  }
}

class _ToastView extends StatefulWidget {
  const _ToastView({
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
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(widget.duration, () async {
      if (!mounted) return;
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
      ToastType.success => (
      Icons.check_circle_rounded,
      const Color(0xFF22C55E),
      ),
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
            position: Tween(
              begin: const Offset(0, -0.4),
              end: Offset.zero,
            ).animate(_curve),
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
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