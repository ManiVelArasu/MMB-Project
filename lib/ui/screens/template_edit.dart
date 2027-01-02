import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_svg/flutter_svg.dart' as svg;
import 'package:flutter_svg/svg.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/network/provider/custom_screen_provider.dart';
import 'package:mmb_app/ui/industry/widgets/frame_images.dart';
// NOTE: path-a unga project-la ai_help_write.dart irukkura idathukku maathunga
import 'package:mmb_app/ui/screens/ai_help_write.dart';
import 'package:mmb_app/ui/screens/widget/ai_top_up_sheet.dart';
import 'package:mmb_app/ui/screens/widget/whatsapp_share.dart';
import 'package:url_launcher/url_launcher.dart';
// NOTE: path-a unga project-ku match pannunga (ai_hub_provider.dart irukkura idam)
import '../../network/provider/ai_hub_provider.dart';
import 'package:gal/gal.dart';
import 'package:lottie/lottie.dart';
import 'package:mmb_app/global/native_picker.dart';
import 'package:mmb_app/ui/screens/widget/canva_color_picker.dart';
import 'package:mmb_app/ui/screens/widget/dwonload_widget.dart';
import 'package:mmb_app/ui/screens/widget/empty_state.dart';
import 'package:mmb_app/ui/screens/video_widget/editor_video.dart'
    show
        kExportVideoSeekers,
        kExportVideoLengthsMs,
        preloadEditorVideo,
        disposePreloadedEditorVideos;
import 'package:mmb_app/ui/screens/widget/subscriotion_refresh.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart' hide XFile;
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import '../../Api Model/editor_model.dart';
import '../../Repository/freePic.dart';
import '../../Repository/project.dart';
import '../../Repository/template_edit_repository.dart';
import 'package:mmb_app/ui/screens/widget/editor_size_language_sheet.dart';
import '../../component/custom_widget.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/editor_provider.dart';
import '../../network/provider/plan_provider.dart';
import '../industry/widgets/active_brand_frame.dart';
import '../industry/widgets/animation.dart';
import '../industry/widgets/editable.dart';
import '../industry/widgets/canva_crop.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/prpject_provider.dart';
import '../../network/provider/businessprofile_provider.dart';
import 'dart:core';

import '../industry/widgets/gif.dart';
import '../industry/widgets/text_effect.dart';
import 'package:mmb_app/ui/industry/widgets/frame_content.dart';
import 'package:mmb_app/ui/industry/widgets/brand_profile_resolver.dart';
import 'package:mmb_app/network/provider/business_provider.dart';

/// Height of every editor bottom sheet (fraction of the screen).
/// Change this one value to make all sheets taller or shorter.
/// The image mask picker is a docked panel and does not use it.
const double _kSheetHeightFactor = 0.5;

/// Taller sheets with long scrolling content (Templates, Media / Elements,
/// Background). Change this one value to make them taller or shorter.
const double _kBigSheetHeightFactor = 0.5;

// ---- Premium style shared by the Media and Background sheets ----
const Color _kBrandRed = Color(0xFFED1C24);
const LinearGradient _kBrandGradient = LinearGradient(
  colors: [Color(0xFFFF4B4B), _kBrandRed],
);

BoxDecoration _premiumSearchBox(bool isDark) => BoxDecoration(
  color: isDark ? const Color(0xFF24262B) : const Color(0xFFF4F5F7),
  borderRadius: BorderRadius.circular(16),
);

BoxDecoration _premiumChip(bool selected, bool isDark) => BoxDecoration(
  gradient: selected ? _kBrandGradient : null,
  color: selected
      ? null
      : (isDark ? const Color(0xFF24262B) : const Color(0xFFF4F5F7)),
  borderRadius: BorderRadius.circular(24),
  boxShadow: selected
      ? const [
          BoxShadow(
            color: Color(0x40ED1C24),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ]
      : null,
);

TextStyle _premiumChipText(bool selected, bool isDark) => TextStyle(
  color: selected
      ? Colors.white
      : (isDark ? Colors.white70 : const Color(0xFF3A3D45)),
  fontSize: AppFontSize.fontSize13,
  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
);

/// Drag handle + big title + soft round close button.
Widget _premiumHeader({
  required String title,
  required bool isDark,
  required VoidCallback onClose,
  VoidCallback? onBack,
}) {
  final fg = isDark ? Colors.white : const Color(0xFF15161A);
  final soft = isDark ? const Color(0xFF24262B) : const Color(0xFFF2F3F5);
  Widget round(IconData icon, VoidCallback onTap) => InkResponse(
    onTap: onTap,
    radius: 22,
    child: Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: soft, shape: BoxShape.circle),
      child: Icon(icon, size: 19, color: fg),
    ),
  );
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(height: 8),
      Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: isDark ? Colors.white24 : const Color(0xFFDADCE1),
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
        child: Row(
          children: [
            if (onBack != null) ...[
              round(Icons.arrow_back_rounded, onBack),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: AppText(
                title,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: fg,
                ),
              ),
            ),
            round(Icons.close_rounded, onClose),
          ],
        ),
      ),
    ],
  );
}

/// Rounded track that holds the segmented tabs.
Widget _premiumTabs(bool isDark, List<Widget> tabs) => Container(
  height: 40,
  margin: const EdgeInsets.symmetric(horizontal: 14),
  padding: const EdgeInsets.all(4),
  decoration: BoxDecoration(
    color: isDark ? const Color(0xFF24262B) : const Color(0xFFF2F3F5),
    borderRadius: BorderRadius.circular(14),
  ),
  child: Row(children: tabs),
);

/// Visible height of every open editor sheet (logical px from screen bottom).
final Map<Object, double> _openSheets = <Object, double>{};
final ValueNotifier<double> _sheetInset = ValueNotifier<double>(0);

void _reportSheet(Object key, double? height) {
  if (height == null) {
    _openSheets.remove(key);
  } else {
    _openSheets[key] = height;
  }
  _sheetInset.value = _openSheets.values.fold<double>(0, math.max);
}

/// Bottom sheet WITHOUT the modal barrier: the editor above the sheet stays
/// touchable (move / resize / edit image and text) and the sheet stays open.
class _EditorSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _EditorSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    super.capturedThemes,
    super.backgroundColor,
    super.isDismissible,
    super.enableDrag,
    super.sheetAnimationStyle,
  });

  @override
  Widget buildModalBarrier() => const SizedBox.shrink();
}

/// Center of the bottom tool that was just tapped (global position). The sheet
/// opened by that tap shrinks back into this point when it closes.
Offset? _sheetOrigin;

/// Button that opened the color picker (the picker lives in another file).
Offset? _colorOrigin;

/// Editor sheets that are open now.
final List<ModalRoute<dynamic>> _editorSheetRoutes = <ModalRoute<dynamic>>[];

/// [showModalBottomSheet] with the common editor sheet height.
Future<T?> _showEditorSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  Color? backgroundColor,
  // Not used: the editor sheets have no barrier.
  Color? barrierColor,
  // true = sheet height follows its content (capped at the common height).
  bool fitContent = false,
  double heightFactor = _kSheetHeightFactor,
}) {
  final navigator = Navigator.of(context);
  final origin = _sheetOrigin;
  _sheetOrigin = null;

  // Opened from the editor (not from inside a sheet): close the old sheet,
  // so sheets do not pile up on each other.
  if (ModalRoute.of(context) is! _EditorSheetRoute) {
    for (final old in List.of(_editorSheetRoutes)) {
      if (old.isActive) old.navigator?.removeRoute(old);
    }
    _editorSheetRoutes.clear();
  }

  final route = _EditorSheetRoute<T>(
    // Needed so the sheet can take the height we give it.
    isScrollControlled: true,
    // Only the sheet's close button (or phone back) closes it.
    isDismissible: false,
    enableDrag: false,
    sheetAnimationStyle: AnimationStyle(
      // A little slower when growing from / shrinking into a button.
      duration: Duration(milliseconds: origin == null ? 300 : 340),
      reverseDuration: Duration(milliseconds: origin == null ? 220 : 340),
    ),
    backgroundColor: backgroundColor,
    capturedThemes: InheritedTheme.capture(
      from: context,
      to: navigator.context,
    ),
    builder: (_) => _SheetReporter(
      origin: origin,
      child: _FixedHeightSheet(
        fitContent: fitContent,
        heightFactor: heightFactor,
        child: Builder(builder: builder),
      ),
    ),
  );
  _editorSheetRoutes.add(route);
  return navigator.push<T>(route).whenComplete(
    () => _editorSheetRoutes.remove(route),
  );
}

/// Tells the editor the sheet height ONCE when it opens and once when it
/// closes (no per-frame relayout = no lag), and draws the "floating card"
/// open / close effect.
class _SheetReporter extends StatefulWidget {
  final Widget child;

  /// The sheet grows from and shrinks into this point. null = normal slide.
  final Offset? origin;

  const _SheetReporter({required this.child, this.origin});

  @override
  State<_SheetReporter> createState() => _SheetReporterState();
}

class _SheetReporterState extends State<_SheetReporter> {
  Animation<double>? _animation;
  Size _size = Size.zero;
  Offset? _origin;

  @override
  void initState() {
    super.initState();
    _origin = widget.origin; // kept while the sheet closes
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ModalRoute.of(context)?.animation;
    if (next != _animation) {
      _animation?.removeStatusListener(_onStatus);
      _animation = next;
      _animation?.addStatusListener(_onStatus);
    }
    _reportAfterFrame();
  }

  void _onStatus(AnimationStatus status) => _report();

  void _reportAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  void _report() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    // "dismissed" must also count as closed: it fires at the end of the close
    // animation, and reporting the full height there replayed the zoom.
    _size = box.size;
    final status = _animation?.status;
    final closing =
        status == AnimationStatus.reverse ||
        status == AnimationStatus.dismissed;
    _reportSheet(this, closing ? 0 : box.size.height);
  }

  @override
  void dispose() {
    _animation?.removeStatusListener(_onStatus);
    final key = this;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _reportSheet(key, null),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Content / keyboard changes can change the height.
    final content = NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _reportAfterFrame();
        return false;
      },
      // RepaintBoundary: the sheet is painted once, then only transformed.
      child: SizeChangedLayoutNotifier(
        child: RepaintBoundary(child: widget.child),
      ),
    );
    // A narrow card rises from the bottom and widens to full width.
    return AnimatedBuilder(
      animation: _animation ?? kAlwaysCompleteAnimation,
      child: content,
      builder: (context, child) {
        final value = (_animation?.value ?? 1.0).clamp(0.0, 1.0).toDouble();
        final origin = _origin;

        // Open (and normal close): a narrow card that widens to full width.
        final t = Curves.easeOutCubic.transform(value);
        var move = Offset.zero;
        var scaleX = 0.84 + 0.16 * t;
        var scaleY = 0.94 + 0.06 * t;
        var alignment = Alignment.bottomCenter;
        var opacity = 1.0;

        // Opened from a button: grow out of it, and shrink back into it.
        if (origin != null && _size.isEmpty) {
          opacity = 0; // not measured yet (first frame)
        } else if (origin != null) {
          final screen = MediaQuery.of(context).size;
          // Opening: quick start, soft landing. Closing: smooth both ends.
          final p = _animation?.status == AnimationStatus.forward
              ? 1 - Curves.easeOutCubic.transform(value)
              : Curves.easeInOutCubic.transform(1 - value);
          // The route itself also slides the sheet down (with this curve).
          // Cancel that, otherwise the sheet never reaches the button.
          final slide =
              _size.height * (1 - Easing.legacyDecelerate.transform(value));
          final from = Offset(
            screen.width / 2,
            screen.height - _size.height / 2,
          );
          move = (origin - from) * p - Offset(0, slide);
          scaleX = ui.lerpDouble(1, 62 / _size.width, p)!;
          scaleY = ui.lerpDouble(1, 52 / _size.height, p)!;
          alignment = Alignment.center;
          // Solid most of the way, faded only next to the button.
          opacity = (value / 0.35).clamp(0.0, 1.0).toDouble();
        }

        // Always the same widget tree, so the sheet content keeps its state.
        return Transform.translate(
          offset: move,
          child: Transform(
            alignment: alignment,
            transform: Matrix4.diagonal3Values(scaleX, scaleY, 1),
            child: Opacity(opacity: opacity, child: child),
          ),
        );
      },
    );
  }
}

/// Shrinks the editor into the space left above the open sheet.
class _SheetAwareBody extends StatefulWidget {
  final Widget child;

  /// Design size, used to work out how big the canvas really is on screen.
  final Size canvas;

  const _SheetAwareBody({required this.canvas, required this.child});

  @override
  State<_SheetAwareBody> createState() => _SheetAwareBodyState();
}

class _SheetAwareBodyState extends State<_SheetAwareBody>
    with SingleTickerProviderStateMixin {
  final GlobalKey _key = GlobalKey();
  late final AnimationController _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: 1,
  );
  double _bottom = 0;
  double _fromScale = 1;
  double _fromDy = 0;

  @override
  void initState() {
    super.initState();
    _sheetInset.addListener(_onSheet);
  }

  @override
  void dispose() {
    _sheetInset.removeListener(_onSheet);
    _zoom.dispose();
    super.dispose();
  }

  void _onSheet() {
    final box = _key.currentContext?.findRenderObject();
    if (!mounted || box is! RenderBox || !box.hasSize) return;
    final screenH = MediaQuery.of(context).size.height;
    final bodyBottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    // Only the part of the sheet that really covers the editor.
    final covered = _sheetInset.value - (screenH - bodyBottom);
    final next = covered
        .clamp(0.0, math.max(0.0, box.size.height - 120))
        .toDouble();
    if (next == _bottom) return;
    // On-screen scale of the canvas for a given free height (same fit as the
    // zoom viewport: 28px padding on every side).
    double fit(double height) => math.max(
      0.01,
      math.min(
        (box.size.width - 56) / widget.canvas.width,
        (height - 56) / widget.canvas.height,
      ),
    );
    final oldH = box.size.height - _bottom;
    final newH = box.size.height - next;
    setState(() {
      // First frame looks exactly like the old one, then glides to the new.
      _fromScale = fit(oldH) / fit(newH);
      _fromDy = (oldH - newH) / 2;
      _bottom = next;
    });
    _zoom.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      key: _key,
      child: Padding(
        padding: EdgeInsets.only(bottom: _bottom),
        child: AnimatedBuilder(
          animation: _zoom,
          child: RepaintBoundary(child: widget.child),
          builder: (_, child) {
            final t = Curves.easeOutCubic.transform(_zoom.value);
            return Transform.translate(
              offset: Offset(0, _fromDy * (1 - t)),
              child: Transform.scale(
                scale: _fromScale + (1 - _fromScale) * t,
                child: child,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FixedHeightSheet extends StatelessWidget {
  final Widget child;
  final bool fitContent;
  final double heightFactor;

  const _FixedHeightSheet({
    required this.child,
    this.fitContent = false,
    this.heightFactor = _kSheetHeightFactor,
  });

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    // Read the status bar from the view: the sheet route removes the top
    // padding from MediaQuery, and a full height sheet would go under it.
    final statusBar = MediaQueryData.fromView(View.of(context)).viewPadding.top;
    final available = mq.size.height - keyboard - statusBar;

    // The sheet moves above the keyboard, so search fields stay visible.
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        width: double.infinity,
        height: fitContent
            ? null
            : math.min(mq.size.height * heightFactor, available),
        constraints: fitContent
            ? BoxConstraints(
                maxHeight: math.min(mq.size.height * heightFactor, available),
              )
            : null,
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: child,
        ),
      ),
    );
  }
}

/// Plays once when the editor first appears (after the loader):
/// fade + slide (+ optional zoom). Later rebuilds do not replay it.
class _EditorEntrance extends StatefulWidget {
  final Widget child;

  /// Start position, in logical px from the final position.
  final Offset offset;
  final double beginScale;

  /// 0..1: how late this part starts, so the screen builds up in steps.
  final double delay;

  const _EditorEntrance({
    required this.child,
    required this.offset,
    this.beginScale = 1,
    this.delay = 0,
  });

  @override
  State<_EditorEntrance> createState() => _EditorEntranceState();
}

class _EditorEntranceState extends State<_EditorEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(widget.delay, 1, curve: Curves.easeOutCubic),
    reverseCurve: Curves.easeOutCubic,
  );
  Animation<double>? _route;

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ModalRoute.of(context)?.animation;
    if (next != _route) {
      _route?.removeStatusListener(_onRoute);
      _route = next;
      _route?.addStatusListener(_onRoute);
    }
  }

  /// Leaving the editor plays the entrance backwards.
  void _onRoute(AnimationStatus status) {
    if (status == AnimationStatus.reverse) {
      _controller.reverse();
    } else if (status == AnimationStatus.forward) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _route?.removeStatusListener(_onRoute);
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (_, child) {
        final t = _curve.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(
            offset: widget.offset * (1 - t),
            child: Transform.scale(
              scale: widget.beginScale + (1 - widget.beginScale) * t,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class TemplateEditScreen extends StatelessWidget {
  final String? resizeSize;
  final String? templateUid;

  final double? canvasWidth;
  final double? canvasHeight;

  /// Open an EXISTING project (Download screen -> Edit).
  final String? projectUid;
  final String? projectName;
  final String? projectContent;
  final int? projectTemplateId;

  /// The last save started while the editor closes. The Download screen waits
  /// for it before reloading the project list.
  static Future<dynamic>? exitSave;

  const TemplateEditScreen({
    super.key,
    this.resizeSize,
    this.templateUid,
    this.canvasWidth,
    this.canvasHeight,
    this.projectUid,
    this.projectName,
    this.projectContent,
    this.projectTemplateId,
  });

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;

    String resolvedResizeSize = resizeSize ?? '';
    double? resolvedCanvasWidth = canvasWidth;
    double? resolvedCanvasHeight = canvasHeight;

    String? resolvedTemplateUid = templateUid;
    if (args is String && args.trim().isNotEmpty) {
      resolvedResizeSize = args.trim();
    }

    if (args is Map) {
      final resizeValue = args['resizeSize'] ?? args['resize_size'];

      if (resizeValue != null && resizeValue.toString().trim().isNotEmpty) {
        resolvedResizeSize = resizeValue.toString().trim();
      }

      final widthValue =
          args['width'] ?? args['canvasWidth'] ?? args['canvas_width'];

      final heightValue =
          args['height'] ?? args['canvasHeight'] ?? args['canvas_height'];

      resolvedCanvasWidth =
          double.tryParse(widthValue?.toString() ?? '') ?? resolvedCanvasWidth;

      resolvedCanvasHeight =
          double.tryParse(heightValue?.toString() ?? '') ??
          resolvedCanvasHeight;

      final uid = args['templateUid'] ?? args['template_uid'] ?? args['uid'];

      if (uid != null && uid.toString().trim().isNotEmpty) {
        resolvedTemplateUid = uid.toString().trim();
      }
    }

    String? resolvedProjectUid = projectUid;
    String? resolvedProjectName = projectName;
    String? resolvedProjectContent = projectContent;
    if (args is Map) {
      final pu = args['projectUid'] ?? args['project_uid'];
      if (pu != null && pu.toString().trim().isNotEmpty) {
        resolvedProjectUid = pu.toString().trim();
      }
      final pn = args['projectName'] ?? args['project_name'];
      if (pn != null) resolvedProjectName = pn.toString();
      final pc = args['projectContent'] ?? args['project_content'];
      if (pc != null) resolvedProjectContent = pc.toString();
    }

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => EditorProvider()),

        ChangeNotifierProvider(create: (_) => ProjectProvider()),
        ChangeNotifierProvider(
          create: (_) => BusinessProfileProvider(autoInit: false),
        ),
      ],
      child: Scaffold(
        body: SafeArea(
          child: EditorView(
            resizeSize: resolvedResizeSize,
            canvasWidth: resolvedCanvasWidth,
            canvasHeight: resolvedCanvasHeight,
            templateUid: resolvedTemplateUid,
            projectUid: resolvedProjectUid,
            projectName: resolvedProjectName,
            projectContent: resolvedProjectContent,
            projectTemplateId: projectTemplateId,
          ),
        ),
      ),
    );
  }
}

class EditorView extends StatefulWidget {
  final String resizeSize;
  final String? templateUid;
  final double? canvasWidth;
  final double? canvasHeight;
  final String? projectUid;
  final String? projectName;
  final String? projectContent;
  final int? projectTemplateId;

  const EditorView({
    super.key,
    required this.resizeSize,
    this.templateUid,
    this.canvasWidth,
    this.canvasHeight,
    this.projectUid,
    this.projectName,
    this.projectContent,
    this.projectTemplateId,
  });

  @override
  State<EditorView> createState() => _EditorViewState();
}

class _EditorViewState extends State<EditorView> {
  /// AI background removal (REMOVE BG tool).
  final AiHubProvider _ai = AiHubProvider();
  bool _isRemovingBg = false;

  /// Top toast. Safe to call after an await.
  void _toast(String message, [ToastType type = ToastType.info]) {
    if (!mounted) return;
    AppToast.show(context, message, type: type);
  }

  bool _showFlipOptions = false;
  // Image whose mask is being moved / resized (EDIT MASK toolbar).
  String? _maskEditItemId;
  // Image whose MASK picker panel is open at the bottom.
  String? _maskPickerItemId;
  String _shapeTab = 'style';
  // Image whose OUTLINE editor (shape-style inline panel) is open.
  String? _imageOutlineItemId;
  bool _showImageFilters = false;

  /// When equal to the selected item id, the ANIMATE panel is docked at the bottom.
  String? _animatePanelItemId;

  /// 0 = Effects (text only), 1 = Animate.
  int _animatePanelTab = 1;

  /// MP4 / GIF length in seconds. Default 5, user can raise it up to 10.
  static const int _kMinExportSeconds = 5;
  static const int _kMaxExportSeconds = 10;
  int _exportSeconds = _kMinExportSeconds;
  // Compact docked panel so the canvas stays big while an animation plays.
  bool _animatePanelCollapsed = false;

  /// Button that opened the panel; it grows from / shrinks into this point.
  Offset? _panelOrigin;

  // GROUP animation (multi-select) settings.
  ItemAnimationType _grpType = ItemAnimationType.none;
  ItemAnimationMode _grpMode = ItemAnimationMode.entrance;
  ItemAnimDirection _grpDir = ItemAnimation.empty.direction;
  ItemAnimAxis _grpAxis = ItemAnimation.empty.axis;
  double _grpDelay = 0.0;
  double _grpStagger = 0.2;
  bool _grpCollapsed = false;
  final AudioPlayer _musicPlayer = AudioPlayer();
  StreamSubscription<Duration>? _musicPositionSubscription;
  StreamSubscription<Duration>? _musicDurationSubscription;
  StreamSubscription<void>? _musicCompleteSubscription;
  StreamSubscription<PlayerState>? _musicStateSubscription;

  Size _getCanvasSize() {
    if (widget.canvasWidth != null &&
        widget.canvasHeight != null &&
        widget.canvasWidth! > 0 &&
        widget.canvasHeight! > 0) {
      return Size(widget.canvasWidth!, widget.canvasHeight!);
    }

    final size = widget.resizeSize.toLowerCase();

    if (size.contains('4:5')) {
      return const Size(1080, 1350);
    }
    if (size.contains('9:16')) {
      return const Size(1080, 1920);
    }
    if (size.contains('horizontal')) {
      return const Size(1200, 628);
    }
    if (size.contains('portrait')) {
      return const Size(1080, 1350);
    }
    return const Size(1080, 1350);
  }

  bool _isCanvasBackground(EditorItem item) {
    // Keep the provider as the single source of truth. It knows about both
    // editor-created bg_ layers and API/Fabric template background IDs.
    return context.read<EditorProvider>().isCanvasBackgroundItem(item);
  }

  /// Page background OR a canvas-sized picture lying at the page origin
  /// (template images that were not tracked as the background). Both behave
  /// like the Canva background: no crop screen, single tap does nothing,
  /// double tap shows the resize frame.
  bool _isBackgroundLike(EditorItem item) {
    final provider = context.read<EditorProvider>();
    if (provider.isPageGradientRect(item)) return true;
    if (provider.isCanvasBackgroundItem(item)) return true;
    final t = (item.type ?? '').trim().toLowerCase();
    if ((t != 'image' && t != 'video') || item.id == null) return false;
    final sc = item.scale.isFinite && item.scale.abs() > 0 ? item.scale : 1.0;
    final w = item.width * sc;
    final h = item.height * sc;
    final coversPage =
        item.position.dx.abs() <= 12 &&
        item.position.dy.abs() <= 12 &&
        w >= provider.canvasWidth * 0.95 &&
        h >= provider.canvasHeight * 0.95;
    if (!coversPage) return false;
    // A canvas-sized PNG with transparent areas (person / sticker cut-out)
    // is a NORMAL image, not a background. Only an (almost) fully opaque
    // picture counts. Not decoded yet -> treat as normal.
    if (t == 'image') {
      final url = (item.contentUrl ?? '').trim();
      if (url.isEmpty) return false;
      final f = ItemAlphaCache.opaqueFraction(url);
      if (f == null || f < 0.9) return false;
    }
    return true;
  }

  Future<String?> _prepareCropSource(String source) async {
    if (!source.startsWith('http://') && !source.startsWith('https://')) {
      return source;
    }

    try {
      final client = HttpClient();
      final request = await client.getUrl(Uri.parse(source));
      final response = await request.close();
      if (response.statusCode != 200) return null;
      final bytes = await response.fold<List<int>>(
        <int>[],
        (buffer, data) => buffer..addAll(data),
      );
      client.close();
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/editor_crop_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Double-tap router. The item that is REALLY under the finger (topmost
  /// visible pixel, same picker as single tap) decides what opens:
  ///  * text  -> text editor (never the crop screen of an image behind it)
  ///  * image -> crop screen of THAT image (not another one lying below it)
  Future<void> _handleItemDoubleTap(
    BuildContext context,
    EditorProvider provider,
    String reportedId,
  ) async {
    var targetId = reportedId;
    final tapAt = _lastTapCanvasPos;
    if (tapAt != null) {
      final picked = _pickItemAt(provider, tapAt);
      if (picked != null) targetId = picked;
    }
    final matching = provider.items.where((e) => e.id == targetId);
    if (matching.isEmpty) return;
    final target = matching.first;
    if (_isCanvasBackground(target)) return;
    // Grouped element: the first double tap steps into the group and selects
    // just this element; the next one runs the normal action (edit text ...).
    final inGroup = provider.groupIdOf(targetId);
    if (inGroup != null && provider.enteredGroupId != inGroup) {
      provider.selectItemInGroup(targetId);
      return;
    }
    if (_isBackgroundLike(target)) {
      // Background-like picture: double tap only selects it (resize frame,
      // zoom / move / rotate). NEVER the crop screen. No canvas zoom either.
      _bgDoubleTapMs = DateTime.now().millisecondsSinceEpoch;
      if (provider.isItemLocked(targetId)) return;
      if (provider.selectedItemId != targetId) {
        provider.setSelectedItem(target.type, targetId);
      }
      return;
    }

    final t = (target.type ?? '').trim().toLowerCase();
    final isText =
        t == 'text' || t == 'textbox' || t == 'i-text' || t == 'itext';

    if (isText) {
      if (provider.isItemLocked(targetId)) return;
      if (provider.selectedItemId != targetId) {
        provider.setSelectedItem(target.type, targetId);
      }
      await EditableItemWidget.showTextEditor(
        context,
        provider,
        targetId,
        target.text ?? '',
      );
      return;
    }

    if (t == 'image' || t == 'video') {
      if (provider.isItemLocked(targetId)) return;
      // EDIT MASK already open for this picture: nothing to do.
      if (provider.clipEditItemId == targetId) return;
      if (provider.selectedItemId != targetId) {
        provider.setSelectedItem(target.type, targetId);
      }
      // Released mask (empty mask layer): double tap = put a picture in it.
      if (provider.isMaskPlaceholder(targetId)) {
        provider.beginReplaceImage(targetId);
        _showMediaBottomSheet(
          context,
          provider,
          Theme.of(context).brightness == Brightness.dark,
        );
        return;
      }
      // Mask irukku -> EDIT MASK
      if (provider.hasEditableMask(targetId)) {
        provider.beginClipEdit(targetId);
        return;
      }
      // Mask illa -> MASK options (pick a mask)
      _showApiMaskSheet(context, provider, targetId);
    }
    // Shapes / anything else: double tap does nothing.
  }

  /// Canva-style crop (Auto / Aspect ratio / Rotate / Expand).
  Future<void> _cropSelectedImage(
    BuildContext context,
    EditorProvider provider,
    String itemId,
  ) async {
    final matching = provider.items.where((e) => e.id == itemId);
    if (matching.isEmpty) return;
    final item = matching.first;
    // Background (or background-like picture): no crop screen, ever.
    if (_isBackgroundLike(item)) return;
    if (provider.isMaskPlaceholder(itemId)) return;
    final source = (item.contentUrl ?? '').trim();
    if (item.type != 'image' || source.isEmpty) return;
    if (provider.isItemLocked(itemId)) return;

    final result = await Navigator.of(context, rootNavigator: true)
        .push<CanvaCropResult>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => CanvaCropScreen(source: source),
          ),
        );
    if (result == null || !mounted) return;

    // The picture was shown filling the item box, so 1 source px =
    // item.width / srcWidth canvas units.
    final kx = item.width / result.srcWidth;
    final ky = item.height / result.srcHeight;
    final newW = result.cropWidth * kx;
    final newH = result.cropHeight * ky;

    // New centre = old centre + (frame centre - picture centre), carried
    // through the item's own rotation and scale.
    final local = Offset(
      result.centerShift.dx * kx,
      result.centerShift.dy * ky,
    );
    final cs = math.cos(item.rotation), sn = math.sin(item.rotation);
    final shift =
        Offset(local.dx * cs - local.dy * sn, local.dx * sn + local.dy * cs) *
        item.scale;
    final oldCentre =
        item.position + Offset(item.width, item.height) * item.scale / 2;
    final newCentre = oldCentre + shift;
    final newPos = newCentre - Offset(newW, newH) * item.scale / 2;

    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/editor_crop_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(result.png, flush: true);
      if (!mounted) return;
      provider.applyImageCrop(
        itemId,
        file.path,
        newSize: Size(newW, newH),
        newPosition: newPos,
      );
    } catch (_) {
      _toast('Unable to save cropped image', ToastType.error);
    }
  }

  Future<Size?> _resolveNetworkVideoSize(String url) async {
    VideoPlayerController? controller;
    try {
      controller = VideoPlayerController.networkUrl(Uri.parse(url));
      await controller.initialize().timeout(const Duration(seconds: 15));
      final size = controller.value.size;
      if (size.width > 0 && size.height > 0) {
        return size;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      await controller?.dispose();
    }
  }

  /// Slide sheet -> slide mudinjathum remove start aagum.
  Future<void> _showRemoveBgSheet(
    BuildContext context,
    EditorProvider provider,
    String itemId,
    bool isDark,
  ) async {
    if (_isRemovingBg) return;
    var slid = false;
    // Latest balance and cost; the sheet updates when they arrive.
    _ai.loadCredits();
    _ai.loadAiOperations();
    await _showEditorSheet<void>(
      context: context,
      fitContent: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RemoveBackgroundSlideSheet(
        ai: _ai,
        isDark: isDark,
        onSlideComplete: () => slid = true,
      ),
    );
    // Sheet close aana PINNADI thaan start pannanum (illana sheet-oda
    // pop() namma loader dialog-ah close pannidum).
    if (!slid || !mounted || _isRemovingBg) return;

    _isRemovingBg = true; // blocks a second tap while checking
    await _ai.loadCredits();
    _isRemovingBg = false;
    if (!mounted) return;

    final cost = _ai.bgCredits ?? _ai.creditsPerImage;
    if (_ai.creditsLoaded &&
        !_ai.isUnlimitedCredits &&
        _ai.availableCredits < cost) {
      // Credits illa -> AI top up sheet. Vaangina udane remove bg thodarum.
      final bought = await AiTopUp.show(this.context);
      if (!bought || !mounted) return;
      await _ai.loadCredits();
      if (!mounted) return;
      if (!_ai.isUnlimitedCredits && _ai.availableCredits < cost) return;
    }
    await _removeItemBackground(provider, itemId);
  }

  /// Canvas-la antha item irukkura rectangle (screen coordinates).
  Rect? _itemScreenRect(EditorProvider provider, EditorItem item) {
    final box = _canvasKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final origin = box.localToGlobal(Offset.zero);
    final canvasW = provider.canvasWidth > 0 ? provider.canvasWidth : 1080.0;
    final s = box.size.width / canvasW;
    return Rect.fromLTWH(
      origin.dx + item.position.dx * s,
      origin.dy + item.position.dy * s,
      item.width * item.scale * s,
      item.height * item.scale * s,
    );
  }

  /// Item image -> local File (network-na download pannum).
  Future<File> _itemImageFile(String source) async {
    if (source.startsWith('http')) {
      final pathPart = Uri.tryParse(source)?.path.toLowerCase() ?? '';
      final ext = RegExp(r'\.(png|jpe?g|webp)$').firstMatch(pathPart)?.group(1);
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/bgremove_src_${DateTime.now().millisecondsSinceEpoch}'
          '.${ext ?? 'png'}';
      await Dio().download(source, path);
      return File(path);
    }
    final path = source.startsWith('file://')
        ? Uri.parse(source).toFilePath()
        : source;
    final file = File(path);
    if (!await file.exists()) throw Exception('Image file not found');
    return file;
  }

  Future<void> _removeItemBackground(
    EditorProvider provider,
    String itemId,
  ) async {
    if (_isRemovingBg) return;

    final matching = provider.items.where((e) => e.id == itemId);
    if (matching.isEmpty) return;
    final item = matching.first;
    final source = (item.contentUrl ?? '').trim();
    if (item.type != 'image' || source.isEmpty) {
      _toast('Select an image first', ToastType.info);
      return;
    }
    if (provider.isMaskPlaceholder(itemId)) return;
    if (provider.isItemLocked(itemId)) {
      _toast('Unlock the image first', ToastType.info);
      return;
    }
    final rect = _itemScreenRect(provider, item);
    final rotation = item.rotation.isFinite ? item.rotation : 0.0;
    final navigator = Navigator.of(context, rootNavigator: true);

    _isRemovingBg = true;
    var dialogOpen = true;

    // Full-screen modal: antha image mela mattum loader, matha ellam
    // tap / back button / scroll - onnum work aagathu.
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black26,
      useRootNavigator: true,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (_, __, ___) {
        return PopScope(
          canPop: false, // phone back button block
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                if (rect != null)
                  Positioned(
                    left: rect.left,
                    top: rect.top,
                    width: rect.width,
                    height: rect.height,
                    child: Transform.rotate(
                      angle: rotation,
                      child: _bgRemoveLoaderBox(),
                    ),
                  )
                else
                  Positioned.fill(child: _bgRemoveLoaderBox()),
              ],
            ),
          ),
        );
      },
    ).then((_) => dialogOpen = false);

    String? error;
    File? result;
    try {
      final file = await _itemImageFile(source);
      _ai.selectedBgImage =
          file; // removeImageBackground() idha thaan use pannum
      _ai.removedBgImage = null;
      final ok = await _ai.removeImageBackground();
      result = ok ? _ai.removedBgImage : null;
      if (result == null)
        error = _ai.bgErrorMessage ?? 'Background removal failed.';
    } catch (e) {
      debugPrint('Editor remove bg error: $e');
      error = 'Unable to load the image.';
    } finally {
      _isRemovingBg = false;
      _ai.selectedBgImage = null;
      if (dialogOpen) navigator.pop();
    }

    if (!mounted) return;
    if (result == null) {
      _toast(error ?? 'Background removal failed.', ToastType.error);
      return;
    }

    // Remove aagura nerathula item delete/maathirukkalam - mirubadiyum edukkurom.
    final current = provider.items.where((e) => e.id == itemId);
    if (current.isEmpty) return;
    final it = current.first;
    // Same size + same position-la pudhu (transparent) image.
    provider.applyImageCrop(
      itemId,
      result.path,
      newSize: Size(it.width, it.height),
      newPosition: it.position,
    );
    setState(() {});
    _toast('Background removed', ToastType.success);
  }

  /// Image mela varra loader (status text: UPLOADING / REMOVING).
  Widget _bgRemoveLoaderBox() {
    return AnimatedBuilder(
      animation: _ai,
      builder: (_, __) {
        final label = _ai.bgStatus.isEmpty
            ? 'REMOVING BACKGROUND...'
            : _ai.bgStatus;
        return Container(
          decoration: BoxDecoration(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 34,
                    height: 34,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<bool> _confirmReplaceBackground(
    BuildContext context,
    EditorProvider provider,
    String imageUrl, {
    String? selectedItemId,
  }) async {
    final replace = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const AppText('Replace Background?'),
        content: const AppText(
          'The current background will be removed and this image will become the full-size background.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const AppText('CANCEL'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const AppText('REPLACE BACKGROUND'),
          ),
        ],
      ),
    );

    if (replace == true) {
      if (selectedItemId != null) {
        // Media image -> full-size background.
        // This also removes the selected media item so it is not rendered twice.
        final canvasSize = Size(provider.canvasWidth, provider.canvasHeight);
        // Replace immediately. Do NOT wait for the remote image dimensions.
        // The provider already sizes the background to the current canvas and
        // the renderer uses cover behavior.
        provider.replaceBackgroundImage(
          imageUrl,
          selectedItemId,
          canvasWidth: canvasSize.width,
          canvasHeight: canvasSize.height,
        );
      } else {
        // Background/stock image -> full-size background.
        // setBackgroundImage creates/selects the new bg_ layer.
        final canvasSize = Size(provider.canvasWidth, provider.canvasHeight);
        // Replace immediately. Do NOT wait for the remote image dimensions.
        provider.setBackgroundImage(
          imageUrl,
          canvasWidth: canvasSize.width,
          canvasHeight: canvasSize.height,
        );
      }

      // Repaint immediately so the newly selected/replaced background is
      // visible at once, without waiting for the bottom sheet to close.
      if (mounted) setState(() {});

      // Close the selection sheet, then keep the new background selected.
      // The image editor bottom toolbar is driven by selectedItemType.
      final bgItems = provider.items.where(_isCanvasBackground).toList();

      if (bgItems.isNotEmpty) {
        final bg = bgItems.first;
        provider.setSelectedItem(bg.type, bg.id);
      }

      if (mounted) {
        setState(() {
          _bottomNavIndex = 3;
        });
      }

      return true;
    }
    return false;
  }

  int _bottomNavIndex = 0;
  bool _isInitialized = false;
  final GlobalKey _canvasKey = GlobalKey();

  // Canvas-level tap picking: a tap anywhere inside an item's box selects it,
  // even when the item's own gesture detector misses (clips, rings, overlaps).
  Offset? _tapDownPos;
  int _tapDownMs = 0;
  bool _tapSelectedByCanvas = false;
  Offset? _lastTapCanvasPos;

  String? _pickItemAt(EditorProvider provider, Offset canvasPoint) {
    // Shared geometry: is the point inside the item's (rotated) box?
    bool inBox(EditorItem it, double pad) {
      final t = (it.type ?? '').trim().toLowerCase();
      final isText =
          t == 'text' || t == 'textbox' || t == 'i-text' || t == 'itext';
      final sc = it.scale.isFinite && it.scale.abs() > 0
          ? it.scale.clamp(0.01, 10.0).toDouble()
          : 1.0;
      final Size body = isText
          ? EditableItemWidget.measureTextBox(it, provider)
          : Size(math.max(1.0, it.width), math.max(1.0, it.height));
      var local = (canvasPoint - it.position) / sc;
      final centre = Offset(body.width / 2, body.height / 2);
      final rel = local - centre;
      final a = -(it.rotation.isFinite ? it.rotation : 0.0);
      final rx = rel.dx * math.cos(a) - rel.dy * math.sin(a);
      final ry = rel.dx * math.sin(a) + rel.dy * math.cos(a);
      local = Offset(rx, ry) + centre;
      return Rect.fromLTWH(
        0,
        0,
        body.width,
        body.height,
      ).inflate(pad / sc).contains(local);
    }

    // Pass 1: topmost item whose VISIBLE pixel is under the finger
    // (transparent parts of an image never steal the tap).
    for (final it in provider.items.reversed) {
      if (it.id == null || _isBackgroundLike(it)) continue;
      if (!inBox(it, 0)) continue;
      if (EditableItemWidget.isVisibleAt(
        it,
        provider,
        canvasPoint - it.position,
      )) {
        return it.id;
      }
    }

    // Pass 2 (nothing visible there, e.g. hole of a ring / thin stroke):
    // fall back to the smallest box around the point, with touch slack.
    EditorItem? best;
    double bestArea = double.infinity;
    for (final it in provider.items.reversed) {
      if (it.id == null || _isBackgroundLike(it)) continue;
      if (!inBox(it, 6.0)) continue;
      final sc = it.scale.isFinite && it.scale.abs() > 0
          ? it.scale.clamp(0.01, 10.0).toDouble()
          : 1.0;
      final area = it.width * it.height * sc * sc;
      if (area < bestArea) {
        bestArea = area;
        best = it;
      }
    }
    return best?.id;
  }

  Timer? _projectSaveTimer;
  // Cached so dispose() can do the final save without touching `context`.
  EditorProvider? _editorRef;
  ProjectProvider? _projectRef;
  bool _projectSaveListenerAttached = false;
  bool _projectAutoSaveReady = false;
  bool _projectSaveRunning = false;
  bool _projectSaveQueued = false;
  String _projectSaveStatus = '';
  String? _lastQueuedContent;
  int _projectSaveRetries = 0;
  int _lastPageCount = 1;

  // Small preview of every page, keyed by the page's stable id. A page's
  // preview is refreshed whenever the Pages sheet opens while it is open.
  final Map<String, Uint8List> _pageThumbs = {};

  Future<void> _captureCurrentPageThumb(EditorProvider provider) async {
    try {
      final boundary = _canvasKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return;
      final w = boundary.size.width;
      if (w <= 0) return;
      final image = await boundary.toImage(pixelRatio: 720 / w);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data != null) {
          _pageThumbs[provider.pageIdAt(provider.currentPageIndex)] = data
              .buffer
              .asUint8List();
        }
      } finally {
        image.dispose();
      }
    } catch (_) {}
  }

  // ───────────────── PAGES (slider + page menu) ─────────────────

  /// Blank page tap -> floating pill (add / delete / more).
  bool _pageBarOpen = false;

  /// +1 = next page slides in from the right, -1 = from the left.
  int _pageSlideDir = 1;

  /// Page picked with "Copy page" (stable id).
  String? _copiedPageId;

  int _canvasPointers = 0;
  bool _canvasMultiTouch = false;

  /// Page swipe: the page follows the finger. Global positions are used
  /// because the canvas itself moves during the drag.
  final ValueNotifier<({double dx, bool animate})> _swipe = ValueNotifier((
    dx: 0.0,
    animate: false,
  ));
  Offset? _swipeStart;
  int? _swipePointer;
  int _swipeStartMs = 0;
  bool _swiping = false;

  /// True while the page is sliding to its place after the finger lifts.
  bool _turningPage = false;
  static const double _pageGap = 20;

  bool _canSwipePages(EditorProvider provider) =>
      !_turningPage &&
      provider.pageCount > 1 &&
      provider.selectedItemId == null &&
      !provider.multiSelectMode &&
      _canvasZoom <= 1.01;

  /// Swipe is tracked on the whole editor area (page AND the grey space
  /// around it), by the first finger only.
  void _swipeDown(PointerDownEvent e) {
    if (_swipePointer != null) {
      // second finger = pinch zoom, not a page swipe
      _cancelSwipe();
      return;
    }
    _swipePointer = e.pointer;
    _swipeStart = e.position;
    _swipeStartMs = DateTime.now().millisecondsSinceEpoch;
  }

  void _cancelSwipe() {
    _swipeStart = null;
    if (!_swiping) return;
    _swiping = false;
    _swipe.value = (dx: 0.0, animate: true);
  }

  void _updateSwipe(EditorProvider provider, Offset position) {
    final start = _swipeStart;
    if (start == null || !_canSwipePages(provider)) return;
    var dx = position.dx - start.dx;
    if (!_swiping) {
      final dy = position.dy - start.dy;
      if (dx.abs() < 12 || dx.abs() < dy.abs() * 1.5) return;
      _swiping = true;
    }
    // First / last page: pull only a little, like a rubber band.
    final index = provider.currentPageIndex;
    if ((dx > 0 && index == 0) ||
        (dx < 0 && index == provider.pageCount - 1)) {
      dx *= 0.25;
    }
    _swipe.value = (dx: dx, animate: false);
  }

  /// Distance between two pages. Big enough to keep the next page just
  /// outside the screen while nothing is being dragged.
  double _pageStep(double viewWidth, double pageWidth) =>
      math.max(pageWidth + _pageGap, (viewWidth + pageWidth) / 2 + 1);

  Future<void> _endSwipe(EditorProvider provider, Offset position) async {
    final start = _swipeStart;
    final wasSwiping = _swiping;
    _swipeStart = null;
    _swiping = false;
    if (start == null || !wasSwiping) return;
    final dx = position.dx - start.dx;
    final quick = DateTime.now().millisecondsSinceEpoch - _swipeStartMs < 300;
    final far = dx.abs() > MediaQuery.sizeOf(context).width * 0.22;
    final next = provider.currentPageIndex + (dx < 0 ? 1 : -1);
    if (!((far || (quick && dx.abs() > 40)) &&
        next >= 0 &&
        next < provider.pageCount)) {
      _swipe.value = (dx: 0.0, animate: true);
      return;
    }

    _turningPage = true;
    try {
      final nextId = provider.pageIdAt(next);
      final step = _pageStep(_zoomViewSize.width, _zoomFit.width);
      // 1. Finish the slide so the next page reaches the centre.
      _swipe.value = (dx: dx < 0 ? -step : step, animate: true);
      await Future.wait([
        _captureCurrentPageThumb(provider),
        Future<void>.delayed(const Duration(milliseconds: 210)),
      ]);
      if (!mounted) return;
      if (next >= provider.pageCount || provider.pageIdAt(next) != nextId) {
        _swipe.value = (dx: 0.0, animate: true);
        return;
      }
      // 2. Swap to the real page in the same frame, without a second slide.
      _pageSlideDir = 0;
      provider.clearSelection();
      provider.switchPage(next);
      _swipe.value = (dx: 0.0, animate: false);
      setState(() => _pageBarOpen = false);
    } finally {
      _turningPage = false;
    }
  }

  /// Picture of the page before / after the current one, shown while swiping.
  Widget _buildNeighbourPage(EditorProvider provider, int side) {
    final index = provider.currentPageIndex + side;
    if (index < 0 || index >= provider.pageCount || _canvasZoom > 1.01) {
      return const Positioned(left: 0, top: 0, child: SizedBox.shrink());
    }
    final thumb = _pageThumbs[provider.pageIdAt(index)];
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, c) {
            final size = _zoomFit;
            if (size.width <= 0) return const SizedBox.shrink();
            return Transform.translate(
              offset: Offset(side * _pageStep(c.maxWidth, size.width), 0),
              child: Center(
                child: Container(
                  width: size.width,
                  height: size.height,
                  color: provider.backgroundColor,
                  child: thumb == null
                      ? Center(child: Text('Page ${index + 1}'))
                      : Image.memory(
                          thumb,
                          fit: BoxFit.fill,
                          gaplessPlayback: true,
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _goToPage(EditorProvider provider, int index) async {
    if (index < 0 ||
        index >= provider.pageCount ||
        index == provider.currentPageIndex) {
      return;
    }
    await _captureCurrentPageThumb(provider);
    if (!mounted || index >= provider.pageCount) return;
    _pageSlideDir = index > provider.currentPageIndex ? 1 : -1;
    provider.clearSelection();
    provider.switchPage(index);
    setState(() => _pageBarOpen = false);
  }

  void _afterPageChange(EditorProvider provider) {
    _lastPageCount = provider.pageCount;
    setState(() => _pageBarOpen = false);
    _saveProjectNow(force: true);
  }

  void _addNewPage(EditorProvider provider) {
    _pageSlideDir = 1;
    provider.clearSelection();
    provider.addPage();
    _afterPageChange(provider);
  }

  void _duplicateCurrentPage(EditorProvider provider) {
    _pageSlideDir = 1;
    provider.clearSelection();
    provider.duplicatePageAt(provider.currentPageIndex);
    _afterPageChange(provider);
  }

  void _copyPage(EditorProvider provider) {
    _copiedPageId = provider.pageIdAt(provider.currentPageIndex);
    _toast('Page copied. Go to another page and paste.', ToastType.success);
  }

  int _copiedPageIndex(EditorProvider provider) {
    for (var i = 0; i < provider.pageCount; i++) {
      if (provider.pageIdAt(i) == _copiedPageId) return i;
    }
    return -1;
  }

  /// Copied page is added right after the page on screen.
  void _pastePage(EditorProvider provider) {
    final source = _copiedPageIndex(provider);
    if (source < 0) return;
    final anchorId = provider.pageIdAt(provider.currentPageIndex);
    _pageSlideDir = 1;
    provider.clearSelection();
    provider.duplicatePageAt(source);
    final from = provider.currentPageIndex;
    var anchor = 0;
    while (anchor < provider.pageCount - 1 &&
        provider.pageIdAt(anchor) != anchorId) {
      anchor++;
    }
    // Same index rule as ReorderableListView.onReorder.
    if (from != anchor + 1) provider.reorderPage(from, anchor + 1);
    _afterPageChange(provider);
  }

  Future<void> _deleteCurrentPage(EditorProvider provider, bool isDark) async {
    if (provider.pageCount <= 1) {
      _toast('The last page cannot be deleted', ToastType.info);
      return;
    }
    final index = provider.currentPageIndex;
    final id = provider.pageIdAt(index);
    final ok = await _confirmDeletePage(
      context,
      provider.pageNameAt(index),
      isDark,
    );
    if (!ok || !mounted) return;
    if (index >= provider.pageCount || provider.pageIdAt(index) != id) return;
    provider.clearSelection();
    provider.deletePageAt(index);
    _pageThumbs.remove(id);
    _afterPageChange(provider);
  }

  void _togglePageHidden(EditorProvider provider) {
    final id = provider.pageIdAt(provider.currentPageIndex);
    provider.togglePageHidden(id);
    setState(() => _pageBarOpen = false);
    _saveProjectNow(force: true);
  }

  Future<void> _showPageMenuSheet(EditorProvider provider, bool isDark) async {
    final fg = isDark ? Colors.white : const Color(0xFF1B1B1B);
    final id = provider.pageIdAt(provider.currentPageIndex);
    final hidden = provider.isPageHidden(id);

    final action = await _showEditorSheet<String>(
      context: context,
      fitContent: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        Widget row(
          String value,
          IconData icon,
          String label, {
          bool enabled = true,
        }) {
          final color = enabled ? fg : Colors.grey;
          return InkWell(
            onTap: enabled
                ? () => Navigator.of(sheetContext).pop(value)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 13,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: color),
                  const SizedBox(width: 16),
                  AppText(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF17191E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade500,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 12, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppText(
                            'Page ${provider.currentPageIndex + 1} of '
                            '${provider.pageCount}',
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize18,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ),
                        _sheetCloseButton(sheetContext, isDark: isDark),
                      ],
                    ),
                  ),
                  row('add', Icons.note_add_outlined, 'Add page'),
                  row('copy', Icons.copy_rounded, 'Copy page'),
                  row(
                    'paste',
                    Icons.content_paste_rounded,
                    'Paste page',
                    enabled: _copiedPageIndex(provider) >= 0,
                  ),
                  row('duplicate', Icons.library_add_outlined, 'Duplicate page'),
                  row(
                    'delete',
                    Icons.delete_outline_rounded,
                    'Delete page',
                    enabled: provider.pageCount > 1,
                  ),
                  row(
                    'hide',
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    hidden ? 'Show page' : 'Hide page',
                  ),
                  if (provider.pageCount > 1)
                    row('all', Icons.view_list_rounded, 'Reorder pages'),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (action == null || !mounted) return;
    switch (action) {
      case 'add':
        _addNewPage(provider);
      case 'copy':
        _copyPage(provider);
      case 'paste':
        _pastePage(provider);
      case 'duplicate':
        _duplicateCurrentPage(provider);
      case 'delete':
        await _deleteCurrentPage(provider, isDark);
      case 'hide':
        _togglePageHidden(provider);
      case 'all':
        await _captureCurrentPageThumb(provider);
        if (!mounted) return;
        _showPagesSheet(context, provider, isDark);
    }
  }

  /// Floating pill on top of the page: add / delete / more.
  Widget _buildPagePill(EditorProvider provider, bool isDark) {
    if (!_pageBarOpen ||
        provider.selectedItemId != null ||
        provider.multiSelectMode) {
      return const SizedBox.shrink();
    }
    final fg = isDark ? Colors.white : Colors.black;
    Widget button(IconData icon, String tooltip, VoidCallback onTap) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(icon, color: fg, size: 22),
        );
    return Material(
      color: isDark ? const Color(0xFF2A2C32) : Colors.white,
      elevation: 4,
      borderRadius: BorderRadius.circular(30),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button(
              Icons.note_add_outlined,
              'Add page',
              () => _addNewPage(provider),
            ),
            button(
              Icons.delete_outline_rounded,
              'Delete page',
              () => _deleteCurrentPage(provider, isDark),
            ),
            button(
              Icons.more_horiz_rounded,
              'Page options',
              () => _showPageMenuSheet(provider, isDark),
            ),
          ],
        ),
      ),
    );
  }

  /// Slider dots under the page. Active page = long dot.
  Widget _buildPageDots(EditorProvider provider, bool isDark) {
    if (provider.pageCount <= 1) return const SizedBox.shrink();
    final on = isDark ? Colors.white : const Color(0xFF6B7280);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < provider.pageCount; i++)
          Flexible(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _goToPage(provider, i),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 8,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: i == provider.currentPageIndex ? 20 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == provider.currentPageIndex
                        ? on
                        : on.withAlpha(
                            provider.isPageHidden(provider.pageIdAt(i))
                                ? 30
                                : 80,
                          ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String? _lastSavedProjectContent;

  /// App bar-la user maathina project name (null = maathala).
  String? _customProjectName;

  /// Changes when the canvas JSON changes OR the user edits anything.
  /// Template info + lock flag stored INSIDE the project content
  /// (`metadata.premium`, `metadata.template.uid`). The editor's own JSON
  /// export has no metadata, so every autosave used to wipe it and a saved
  /// project could no longer tell whether its template was locked.
  Map<String, dynamic>? _projectMeta;

  Map<String, dynamic> _projectJson(EditorProvider editor) {
    final json = editor.exportCurrentPageJson();
    var meta = _projectMeta;
    if (meta == null && !_isOpeningProject) {
      final uid = widget.templateUid?.trim() ?? '';
      final items = editor.templateDetail?.data.items;
      if (uid.isNotEmpty && items != null && items.isNotEmpty) {
        final dynamic item = items.first;
        var premium = false;
        var family = '';
        try {
          premium = (item.isLocked as bool?) ?? (item.isPremium == true);
        } catch (_) {}
        try {
          family = (item.familyUid as String?)?.trim() ?? '';
        } catch (_) {}
        meta = _projectMeta = {
          'premium': premium,
          'template': {'uid': uid, 'familyUid': family},
        };
      }
    }
    if (meta != null && json['metadata'] is! Map) json['metadata'] = meta;
    return json;
  }

  String _projectSignature(EditorProvider provider, String content) =>
      '${provider.editRevision}|$content';

  void _onBrandFrameChangedForProjectSave() {
    if (!_projectAutoSaveReady || !mounted) return;
    _editorRef?.markEdited();
  }

  void _attachProjectAutoSaveListener() {
    if (_projectSaveListenerAttached || !mounted) return;
    final editorProvider = context.read<EditorProvider>();
    editorProvider.addListener(_onEditorChangedForProjectSave);
    ActiveBrandFrame.instance.addListener(_onBrandFrameChangedForProjectSave);
    _projectSaveListenerAttached = true;
  }

  void _onEditorChangedForProjectSave() {
    if (!_projectAutoSaveReady || !mounted) return;

    // Drag / resize / rotate running: do NOT jsonEncode the whole page and
    // setState the whole screen on every tick (this made the masked image
    // blink). commitTransform() notifies once at the end, and that call
    // schedules the save.
    if (context.read<EditorProvider>().isTransforming) return;

    // EditorProvider notifies for UI-only changes too (upload progress,
    // media gallery refresh, selection panels, etc.). Only schedule a save
    // when the canvas JSON changed or the user made an edit.
    final editorProvider = context.read<EditorProvider>();
    final currentContent = _projectSignature(
      editorProvider,
      jsonEncode(_projectJson(editorProvider)),
    );
    if (currentContent == _lastQueuedContent) return;

    _lastQueuedContent = currentContent;
    _projectSaveRetries = 0;
    _projectSaveTimer?.cancel();
    _projectSaveStatus = 'Saving...';
    setState(() {});

    // A page was added / deleted -> call PATCH project/{id} right away
    // instead of waiting for the normal 500 ms debounce.
    final pageCountChanged = editorProvider.pageCount != _lastPageCount;
    _lastPageCount = editorProvider.pageCount;
    if (pageCountChanged) {
      _saveProjectNow();
      return;
    }

    _projectSaveTimer = Timer(const Duration(milliseconds: 500), () {
      _saveProjectNow();
    });
  }

  Future<String?> _getThumbnailBase64(EditorProvider provider) async {
    try {
      if (!mounted) return null;

      setState(() {
        _isCapturingThumbnail = true;
      });

      // Wait for selection overlay to disappear.
      await WidgetsBinding.instance.endOfFrame;

      final context = _canvasKey.currentContext;
      if (context == null) return null;

      final boundary = context.findRenderObject() as RenderRepaintBoundary?;

      if (boundary == null) return null;

      final image = await boundary.toImage(pixelRatio: 1.0 / _canvasZoom);

      try {
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

        if (byteData == null) return null;

        final bytes = byteData.buffer.asUint8List();

        return 'data:image/png;base64,${base64Encode(bytes)}';
      } finally {
        image.dispose();
      }
    } catch (e, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _isCapturingThumbnail = false;
        });
      }
    }
  }

  Future<void> _saveProjectNow({bool force = false}) async {
    if (!_projectAutoSaveReady || !mounted) return;

    final projectProvider = context.read<ProjectProvider>();
    final editorProvider = context.read<EditorProvider>();
    final uid = projectProvider.projectUid?.trim() ?? '';

    if (uid.isEmpty) return;

    if (_projectSaveRunning) {
      _projectSaveQueued = true;
      return;
    }

    _projectSaveRunning = true;
    _projectSaveQueued = false;

    if (mounted) {
      setState(() => _projectSaveStatus = 'Saving...');
    }

    var forceThis = force;
    try {
      do {
        _projectSaveQueued = false;

        // Export the latest canvas content without truncating text.
        final content = jsonEncode(_projectJson(editorProvider));

        final signature = _projectSignature(editorProvider, content);

        // `force` = a page was deleted / duplicated from the Pages sheet:
        // always call PATCH project/{id}, even when the open page's JSON
        // did not change.
        if (!forceThis && signature == _lastSavedProjectContent) {
          _projectSaveStatus = 'Saved';
          if (mounted) setState(() {});
          continue;
        }
        forceThis = false;
        final thumbnailBase64 = await _getThumbnailBase64(editorProvider);
        final saveResult = await ProjectRepository.instance.updateProject(
          projectUid: uid,
          name:
              _customProjectName ??
              projectProvider.projectName ??
              'Untitled design',
          content: content,
          thumbnailBase64: thumbnailBase64, // ✅ Correct
        );

        final success = saveResult.when(
          success: (_) => true,
          failure: (error) {
            return false;
          },
        );

        if (!mounted) return;

        if (success) {
          _lastSavedProjectContent = signature;
          _projectSaveRetries = 0;
          _projectSaveStatus = 'Saved';
        } else {
          _projectSaveStatus = 'Save failed';
          _retryProjectSave();
        }

        setState(() {});
      } while (_projectSaveQueued && mounted);
    } catch (e, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() => _projectSaveStatus = 'Save failed');
        _retryProjectSave();
      }
    } finally {
      _projectSaveRunning = false;
    }
  }

  /// A failed save is tried again (3 times), without waiting for a new edit.
  void _retryProjectSave() {
    if (_projectSaveRetries >= 3) return;
    _projectSaveRetries++;
    _projectSaveTimer?.cancel();
    _projectSaveTimer = Timer(const Duration(seconds: 5), _saveProjectNow);
  }

  Future<void> _showPlanRequiredDialog() async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        // Phone back button behaves exactly like "Go Back": close the dialog
        // AND leave the editor (no editing allowed once the limit is hit).
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            Navigator.of(dialogContext).pop();
            if (mounted) Navigator.of(context).maybePop();
          },
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const AppText(
              'Plan Limit Reached',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            content: const AppText(
              'You have reached your Business Posts Templates limit. '
              'Please upgrade your plan or buy a top-up to continue.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  Navigator.of(context).maybePop();
                },
                child: const AppText('Go Back'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final planProvider = PlanProvider();
                  final hasActivePlan = await planProvider
                      .fetchMySubscription();
                  if (!dialogContext.mounted) return;
                  if (hasActivePlan) {
                    await Navigator.pushNamed(
                      dialogContext,
                      '/MySubscriptionScreen',
                    );
                  } else {
                    await Navigator.pushNamed(
                      dialogContext,
                      '/FreePlanScreen',
                      arguments: {'showSkip': true},
                    );
                  }
                },
                child: const AppText('Buy Plan'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// True when an asset (mask / shape / element) is premium. Reads every
  /// field the API may use, so a differently-named flag still works.
  bool _isPremiumItem(dynamic item) {
    bool truthy(dynamic v) =>
        v == true || v == 1 || v?.toString().toLowerCase() == 'true';
    bool read(dynamic Function() f) {
      try {
        return truthy(f());
      } catch (_) {
        return false;
      }
    }

    return read(() => item.isLocked) ||
        read(() => item.isPremium) ||
        read(() => item.is_locked) ||
        read(() => item.locked);
  }

  /// Preview image of a mask when its real file key is hidden (premium).
  String _maskPreviewUrl(dynamic mask) {
    try {
      final v = (mask.previewKey ?? '').toString().trim();
      if (v.isEmpty) return '';
      if (v.startsWith('http://') || v.startsWith('https://')) return v;
      return '${FreePikService.assetCdnBaseUrl}/${v.replaceFirst(RegExp(r'^/+'), '')}';
    } catch (_) {
      return '';
    }
  }

  /// Small white circle with a red gem – marks premium (locked) items.
  Widget _premiumBadge({double size = 18}) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(blurRadius: 3, color: Color(0x33000000))],
      ),
      child: Icon(
        Icons.diamond_rounded,
        size: size * 0.65,
        color: const Color(0xFFE53935),
      ),
    );
  }

  /// Locked mask / shape / element tapped. Returns true when the user opened
  /// the plan screen and came back.
  Future<bool> _showPremiumDialog(
    BuildContext context, {
    required String kind,
    String name = '',
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kindTitle = kind.isEmpty
        ? kind
        : '${kind[0].toUpperCase()}${kind.substring(1)}';
    final message = name.trim().isEmpty
        ? 'This $kind is part of the premium collection. Upgrade your plan to use it in your designs.'
        : '"$name" is part of the premium collection. Upgrade your plan to use it in your designs.';
    final visited = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.diamond_rounded,
                    color: Color(0xFFE53935),
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppText(
                      'Premium $kindTitle',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppText(
                message,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: AppText(
                      'Not now',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark ? Colors.white : Colors.black,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      elevation: 0,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () async {
                      final planProvider = PlanProvider();
                      final hasActivePlan = await planProvider
                          .fetchMySubscription();
                      if (!dialogContext.mounted) return;
                      if (hasActivePlan) {
                        await Navigator.pushNamed(
                          dialogContext,
                          '/MySubscriptionScreen',
                        );
                      } else {
                        await Navigator.pushNamed(
                          dialogContext,
                          '/FreePlanScreen',
                          arguments: {'showSkip': true},
                        );
                      }
                    },
                    child: const AppText('Upgrade to premium'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return visited == true;
  }

  void _enableProjectAutoSave() {
    if (!mounted) return;

    // Establish the initial canvas as the baseline. Creating/opening a project
    // should not immediately trigger an extra PATCH because of provider
    // notifications that happen during screen setup.
    final editorProvider = context.read<EditorProvider>();
    _editorRef = editorProvider;
    _projectRef = context.read<ProjectProvider>();
    final initialContent = jsonEncode(_projectJson(editorProvider));
    final initialSignature = _projectSignature(editorProvider, initialContent);
    _lastQueuedContent = initialSignature;
    _lastSavedProjectContent = initialSignature;
    _lastPageCount = editorProvider.pageCount;

    _projectAutoSaveReady = true;
    _attachProjectAutoSaveListener();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadTemplateJsonAndInitEditor();
      });
      _isInitialized = true;
    }
  }

  Future<void> _loadTemplateJsonAndInitEditor() async {
    try {
      await _loadTemplateJsonAndInitEditorImpl();
    } finally {
      // Whatever happened (success, error, early return) the init phase is
      // over. Blank designs never started preloading, so start it now.
      _initDone = true;
      if (mounted) {
        setState(() {});
        unawaited(_preloadCanvasAssets());
      }
    }
  }

  Future<void> _loadTemplateJsonAndInitEditorImpl() async {
    final editorProvider = Provider.of<EditorProvider>(context, listen: false);

    final projectProvider = Provider.of<ProjectProvider>(
      context,
      listen: false,
    );

    final hasExplicitResize = widget.resizeSize.trim().isNotEmpty;
    final resizeCanvas = hasExplicitResize ? _getCanvasSize() : null;
    final uid = widget.templateUid?.trim() ?? '';

    // EXISTING PROJECT (Download screen -> Edit)
    final openProjectUid = widget.projectUid?.trim() ?? '';
    if (openProjectUid.isNotEmpty) {
      await _openExistingProject(
        editorProvider,
        projectProvider,
        openProjectUid,
      );
      return;
    }

    // TEMPLATE DESIGN
    if (uid.isNotEmpty) {
      final templateSuccess = await editorProvider.loadTemplateByUid(
        uid,
        canvasWidth: resizeCanvas?.width,
        canvasHeight: resizeCanvas?.height,
      );

      if (!mounted) return;

      if (!templateSuccess) {
        _toast(
          editorProvider.templateDetailError ?? 'Unable to load template',
          ToastType.error,
        );
        return;
      }

      // Template items are imported now: start downloading every image in
      // parallel with the project-create call below.
      unawaited(_preloadCanvasAssets());

      final detail = editorProvider.templateDetail;

      if (detail == null || detail.data.items.isEmpty) {
        return;
      }

      // Template API response
      final data = detail.data.items.first;

      // The API's template id is an integer (for example 32). Keep it as a
      // string in ProjectProvider because the update repository accepts a
      // nullable string templateId. Do not use uid/familyUid here.
      final int? templateId = int.tryParse(data.id ?? '');
      final templateName = data.name?.toString().trim().isNotEmpty == true
          ? data.name.toString().trim()
          : 'Untitled design';

      // The template API's content is Fabric JSON. loadTemplateByUid() has
      // already imported that Fabric JSON into EditorProvider. Project APIs
      // must receive the app's editor JSON schema instead, so export the
      // loaded canvas and JSON-encode it exactly once.
      final selectedSize =
          resizeCanvas ??
          Size(editorProvider.canvasWidth, editorProvider.canvasHeight);
      if (selectedSize.width > 0 && selectedSize.height > 0) {
        editorProvider.setCanvasSize(selectedSize.width, selectedSize.height);
      }
      // Same body as the web editor: the template's own Fabric JSON (srcs
      // rewritten to templates/<uid>/..., template info in metadata) and the
      // template's numeric `id` as template_id. When the user picked a
      // different canvas size the objects were not re-laid-out, so keep the
      // exported editor JSON for that case.
      final webContent = hasExplicitResize
          ? null
          : _buildWebProjectContent(data, uid);
      final templateContent =
          webContent ?? jsonEncode(_projectJson(editorProvider));

      final projectName = webContent != null
          ? _webProjectName(templateName, selectedSize)
          : templateName;

      final projectSuccess = await projectProvider.createProject(
        name: projectName,
        content: templateContent,
        id: templateId,
      );

      if (!mounted) return;

      if (!projectSuccess) {
        if (projectProvider.isQuotaExceeded) {
          await _showPlanRequiredDialog();
        } else {
          _toast(
            projectProvider.errorMessage ?? 'Unable to create project',
            ToastType.error,
          );
        }

        return;
      }

      // Preserve the template's numeric API id for every subsequent project
      // update/autosave. Blank projects explicitly keep this value null.
      projectProvider.setTemplateId(templateId);
    } else {
      // CREATE NEW / BLANK DESIGN
      final canvasSize = resizeCanvas ?? _getCanvasSize();

      editorProvider.setCanvasSize(canvasSize.width, canvasSize.height);

      final projectName = _getProjectNameFromSize(widget.resizeSize);

      final now = DateTime.now().toUtc().toIso8601String();
      final blankDesignId = 'blank-${DateTime.now().microsecondsSinceEpoch}';
      final blankContent = jsonEncode({
        'version': 1,
        'metadata': {
          'id': blankDesignId,
          'name': '$projectName / Untitled design',
          'createdAt': now,
          'updatedAt': now,
        },
        'preset': 'blank',
        'pages': [
          {
            'id': 'page-1',
            'name': 'Page 1',
            'width': canvasSize.width.toInt(),
            'height': canvasSize.height.toInt(),
            'fabric': {'objects': <dynamic>[], 'background': '#ffffff'},
          },
        ],
        'assets': <dynamic>[],
        'fonts': <dynamic>[],
      });

      final projectSuccess = await projectProvider.createProject(
        name: projectName,
        content: blankContent,
        id: null, // Blank projects must not send template_id: 0.
      );

      if (!mounted) return;

      if (!projectSuccess) {
        _toast(
          projectProvider.errorMessage ?? 'Unable to create project',
          ToastType.error,
        );
        return;
      }

      // Blank project has no template ID.
      projectProvider.setTemplateId(null);
    }

    _enableProjectAutoSave();

    editorProvider.fetchFreePikAssets('furniture');
    editorProvider.fetchFreePikStickers('stickers');
  }

  /// "Post Portrait 1080 x 1350 - <template name>" (web naming).
  String _webProjectName(String templateName, Size size) {
    final w = size.width.round();
    final h = size.height.round();
    final shape = w == h ? 'Square' : (w > h ? 'Landscape' : 'Portrait');
    return 'Post $shape $w x $h - $templateName';
  }

  /// Builds the project `content` exactly like the web editor does: the
  /// template's Fabric JSON, asset URLs pointing at templates/<uid>/<file>,
  /// plus metadata.template / metadata.premium. Returns null on any problem
  /// (the caller then falls back to the exported editor JSON).
  String? _buildWebProjectContent(dynamic item, String templateUid) {
    try {
      final raw = (item.content as String?)?.trim() ?? '';
      if (raw.isEmpty || templateUid.isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final root = Map<String, dynamic>.from(decoded);

      String fixUrl(String url) =>
          EditorProvider.templateAssetUrl(url, templateUid);

      dynamic walk(dynamic node) {
        if (node is Map) {
          return node.map((k, v) {
            if ((k == 'src' ||
                    k == 'sourceUrl' ||
                    k == 'videoUrl' ||
                    k == 'posterUrl') &&
                v is String) {
              return MapEntry(k, fixUrl(v));
            }
            return MapEntry(k, walk(v));
          });
        }
        if (node is List) return node.map(walk).toList();
        return node;
      }

      final fixed = Map<String, dynamic>.from(walk(root) as Map);

      var familyUid = '';
      var premium = false;
      try {
        familyUid = (item.familyUid as String?)?.trim() ?? '';
      } catch (_) {}
      try {
        premium = (item.isLocked as bool?) ?? (item.isPremium == true);
      } catch (_) {}

      final meta = fixed['metadata'] is Map
          ? Map<String, dynamic>.from(fixed['metadata'] as Map)
          : <String, dynamic>{};
      meta['premium'] = premium;
      meta['template'] = {'uid': templateUid, 'familyUid': familyUid};
      fixed['metadata'] = meta;

      return jsonEncode(fixed);
    } catch (e) {
      debugPrint('web project content build failed: $e');
      return null;
    }
  }

  bool _projectOpened = false;
  String? _projectOpenError;

  bool get _isOpeningProject => (widget.projectUid?.trim() ?? '').isNotEmpty;

  /// Loads a saved project into the editor, then calls the UPDATE project API.
  Future<void> _openExistingProject(
    EditorProvider editorProvider,
    ProjectProvider projectProvider,
    String projectUid,
  ) async {
    final content = widget.projectContent?.trim() ?? '';

    if (content.isEmpty) {
      if (mounted) {
        setState(() => _projectOpenError = 'Project content not available');
      }
      return;
    }

    final fallbackSize = _getCanvasSize();
    final ok = editorProvider.loadProjectContent(
      content,
      canvasWidth: fallbackSize.width,
      canvasHeight: fallbackSize.height,
    );

    if (!mounted) return;

    if (!ok) {
      setState(() => _projectOpenError = 'Unable to open this project');
      return;
    }

    projectProvider.setExistingProject(
      uid: projectUid,
      name: widget.projectName,
      templateId: widget.projectTemplateId,
    );

    // Keep the project's metadata so autosave writes it back every time.
    try {
      final decoded = jsonDecode(content);
      if (decoded is Map && decoded['metadata'] is Map) {
        _projectMeta = Map<String, dynamic>.from(decoded['metadata'] as Map);
      }
    } catch (_) {}

    _enableProjectAutoSave();
    unawaited(_preloadCanvasAssets());
    // Only the project API ran here, so ask the template API for the CURRENT
    // lock state of the template this project was made from.
    unawaited(_refreshProjectLock(content));
    setState(() => _projectOpened = true);

    editorProvider.fetchFreePikAssets('furniture');
    editorProvider.fetchFreePikStickers('stickers');

    // UPDATE PROJECT API on open. The content is sent exactly as it was
    // loaded (not re-exported), so nothing in the project can change; the
    // thumbnail is not sent either (the canvas is still loading images).
    setState(() => _projectSaveStatus = 'Saving...');
    try {
      final name =
          _customProjectName ??
          ((widget.projectName?.trim().isNotEmpty ?? false)
              ? widget.projectName!.trim()
              : (projectProvider.projectName ?? 'Untitled design'));

      final result = await ProjectRepository.instance.updateProject(
        projectUid: projectUid,
        name: name,
        content: content,
      );

      final success = result.when(
        success: (_) => true,
        failure: (error) {
          return false;
        },
      );

      if (!mounted) return;
      setState(() => _projectSaveStatus = success ? 'Saved' : 'Save failed');
    } catch (e, st) {
      if (mounted) setState(() => _projectSaveStatus = 'Save failed');
    }
  }

  String _getProjectNameFromSize(String size) {
    switch (size.trim()) {
      case "Post Square (1:1)":
        return "Post Square / Untitled design";
      case "Post Portrait (4:5)":
        return "Post Portrait / Untitled design";
      case "Story / Reel (9:16)":
        return "Story / Untitled design";
      case "Post Horizontal (16:9)":
        return "Post Horizontal / Untitled design";
      default:
        return "Post Square / Untitled design";
    }
  }

  Future<void> _addRemoteShape(
    BuildContext context,
    EditorProvider provider,
    String url,
  ) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) {
        throw Exception('Invalid shape URL');
      }

      final client = HttpClient();
      try {
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.acceptHeader, '*/*');
        final response = await request.close().timeout(
          const Duration(seconds: 20),
        );

        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception('Shape request failed: ${response.statusCode}');
        }

        final bytes = await response.fold<List<int>>(
          <int>[],
          (buffer, data) => buffer..addAll(data),
        );

        final contentType =
            response.headers.contentType?.mimeType.toLowerCase() ?? '';
        final pathPart = uri.path.toLowerCase();
        final isSvg = contentType.contains('svg') || pathPart.endsWith('.svg');

        if (!isSvg) {
          final dir = await getTemporaryDirectory();
          final ext = contentType.contains('webp')
              ? 'webp'
              : contentType.contains('jpeg') || contentType.contains('jpg')
              ? 'jpg'
              : 'png';
          final file = File(
            '${dir.path}/shape_${DateTime.now().microsecondsSinceEpoch}.$ext',
          );
          await file.writeAsBytes(bytes, flush: true);
          provider.addShape(file.path, isLocal: true);
          return;
        }

        final svgText = utf8.decode(bytes, allowMalformed: true);
        final pictureInfo = await vg.loadPicture(
          svg.SvgStringLoader(svgText),
          null,
        );

        const outputSize = 512.0;
        final sourceWidth = pictureInfo.size.width > 0
            ? pictureInfo.size.width
            : outputSize;
        final sourceHeight = pictureInfo.size.height > 0
            ? pictureInfo.size.height
            : outputSize;

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final scale = math.min(
          outputSize / sourceWidth,
          outputSize / sourceHeight,
        );

        canvas.translate(
          (outputSize - sourceWidth * scale) / 2,
          (outputSize - sourceHeight * scale) / 2,
        );
        canvas.scale(scale);
        canvas.drawPicture(pictureInfo.picture);

        final picture = recorder.endRecording();
        final image = await picture.toImage(
          outputSize.toInt(),
          outputSize.toInt(),
        );
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

        pictureInfo.picture.dispose();
        picture.dispose();
        image.dispose();

        if (byteData == null) {
          throw Exception('Unable to render SVG shape');
        }

        final dir = await getTemporaryDirectory();
        final file = File(
          '${dir.path}/shape_${DateTime.now().microsecondsSinceEpoch}.png',
        );
        await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

        // Render remote SVG as a real local PNG image layer. The existing
        // canvas renderer supports image layers, so the selected shape is
        // immediately visible on the canvas.
        provider.addShape(file.path, isLocal: true);

      } finally {
        client.close(force: true);
      }
    } catch (e) {
      if (context.mounted) {
        _toast('Unable to add shape', ToastType.error);
      }
    }
  }

  Future<void> _addLocalShape(
    BuildContext context,
    EditorProvider provider,
    String assetPath,
  ) async {
    try {
      final pictureInfo = await vg.loadPicture(
        svg.SvgAssetLoader(assetPath),
        null,
      );

      const outputSize = 512.0;

      final sourceSize = pictureInfo.size;

      final sourceWidth = sourceSize.width > 0 ? sourceSize.width : outputSize;

      final sourceHeight = sourceSize.height > 0
          ? sourceSize.height
          : outputSize;

      final recorder = ui.PictureRecorder();

      final canvas = Canvas(recorder);

      final scale = math.min(
        outputSize / sourceWidth,
        outputSize / sourceHeight,
      );

      canvas.translate(
        (outputSize - sourceWidth * scale) / 2,
        (outputSize - sourceHeight * scale) / 2,
      );

      canvas.scale(scale);

      canvas.drawPicture(pictureInfo.picture);

      final picture = recorder.endRecording();

      final image = await picture.toImage(
        outputSize.toInt(),
        outputSize.toInt(),
      );

      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

      pictureInfo.picture.dispose();
      picture.dispose();
      image.dispose();

      if (byteData == null) {
        throw Exception('Unable to render SVG');
      }

      final dir = await getTemporaryDirectory();

      final file = File(
        "${dir.path}/shape_${DateTime.now().microsecondsSinceEpoch}.png",
      );

      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);

      provider.addShape(file.path, isLocal: true);

    } catch (_) {
      if (context.mounted) {
        _toast("Unable to add shape", ToastType.error);
      }
    }
  }

  String _frameUid(dynamic f) {
    try {
      return (f.uid ?? '').toString().trim();
    } catch (_) {
      return '';
    }
  }

  String _frameThumb(dynamic f) {
    try {
      final key = (f.thumbnailS3Key ?? '').toString().trim();
      return key.isEmpty ? '' : '${ApiEndpoints.cdnImageUrl}/$key';
    } catch (_) {
      return '';
    }
  }

  /// The frame already drawn on the canvas (applied here or on the
  /// Business Frames screen).
  bool _isFrameApplied(String uid) {
    final active = ActiveBrandFrame.instance;
    return uid.isNotEmpty && active.isActive && active.uid == uid;
  }

  /// Brand frame ON / OFF (editor toggle). Static: the choice stays while
  /// the app is running, even if the editor is closed and opened again.
  static final ValueNotifier<bool> _showBrandFrame = ValueNotifier<bool>(true);

  void _setBrandFrameVisible(bool value) {
    if (_showBrandFrame.value == value) return;
    _showBrandFrame.value = value;
    // The page preview changed -> save the project again.
    if (_projectAutoSaveReady) _editorRef?.markEdited();
  }

  /// "Edit" in the frames sheet -> Business Frames screen.
  Future<void> _openBusinessFrames(BusinessProfileProvider bp) async {
    final before = ActiveBrandFrame.instance.uid;

    await Navigator.pushNamed(
      context,
      "/BusinessFrameScreen",
      arguments: {'frameUid': before},
    );
    if (!mounted) return;

    // A different frame was chosen there -> show it.
    if (ActiveBrandFrame.instance.uid != before) _setBrandFrameVisible(true);
    bp.loadMyFrames(forceRefresh: true);
    setState(() {});
  }

  /// true = frame applied (sheet can close).
  Future<bool> _applyMineFrame(
    BusinessProfileProvider bp,
    dynamic frame,
  ) async {
    final uid = _frameUid(frame);
    if (uid.isEmpty) return false;

    // Same frame already on the screen -> do not select again.
    if (_isFrameApplied(uid)) {
      // Hidden by the toggle -> just switch it back on.
      if (!_showBrandFrame.value) {
        _setBrandFrameVisible(true);
        return true;
      }
      _toast('This frame is already applied', ToastType.info);
      return false;
    }

    await bp.loadFrameDetail(uid);
    if (!mounted) return false;

    // frame assets (logo / whatsapp / web svg) are looked up with these
    final versionInfo = bp.frameDetail?['version'];
    FrameContent.assetPrefix = versionInfo is Map
        ? (versionInfo['asset_prefix'] ?? '').toString()
        : '';
    FrameContent.frameUid = (bp.frameDetail?['uid'] ?? uid).toString();

    // `content` can be a JSON string or an already decoded object
    final rawContent = bp.frameDetail?['content'];
    final content = rawContent == null
        ? ''
        : (rawContent is String ? rawContent : jsonEncode(rawContent));
    if (content.isEmpty) {
      _toast(bp.frameDetailError ?? 'Unable to load frame', ToastType.error);
      return false;
    }

    String clean(dynamic v) => (v ?? '').toString().trim();

    // loadSavedBusinessName() is async and was only started (not awaited)
    // when the sheet opened. A quick tap on a frame used the still-empty
    // phone / website, so the number never showed. Wait for it here.
    if (clean(bp.savedPhone).isEmpty) {
      try {
        await bp.loadSavedBusinessName();
      } catch (_) {}
      if (!mounted) return false;
    }

    final logoKey = clean(bp.logoS3Key ?? bp.profileS3Key);
    final freshLogoUrl = logoKey.isEmpty
        ? ''
        : '${ApiEndpoints.cdnImageUrl}/$logoKey';

    // Values already on the active frame (set on the Business Frames
    // screen) are kept whenever the profile has nothing newer, so an
    // active number is never replaced by an empty one.
    final prev = ActiveBrandFrame.instance;
    String pick(dynamic fresh, String key) {
      final v = clean(fresh);
      return v.isNotEmpty ? v : (prev.slotTexts[key] ?? '');
    }

    // Same sources as the Business Frames screen: saved values first, then
    // the business / profile model (the saved values are empty until the
    // profile was saved once, so the frame kept its sample number).
    final resolver = BrandProfileResolver(
      profile: bp,
      business: context.read<BusinessProvider>(),
    );

    String first(String a, String b) => clean(a).isNotEmpty ? a : b;

    final email = pick(resolver.email, 'email');

    ActiveBrandFrame.instance.update(
      uid: uid,
      contentJson: content,
      enabled: true,
      slotTexts: {
        'phone': pick(first(bp.savedPhone, resolver.phone), 'phone'),
        'web': pick(first(bp.savedWebsite, resolver.website), 'web'),
        'name': pick(first(bp.businessName, resolver.name), 'name'),
        if (email.isNotEmpty) 'email': email,
      },
      logoFile: bp.selectedLogoFile ?? prev.logoFile,
      logoUrl: freshLogoUrl.isNotEmpty ? freshLogoUrl : prev.logoUrl,
    );

    _setBrandFrameVisible(true);
    if (mounted) setState(() {});
    return true;
  }

  Widget _brandFrameSwitch() {
    const accent = Color(0xFFFF252D);

    return ListenableBuilder(
      listenable: Listenable.merge([
        ActiveBrandFrame.instance,
        _showBrandFrame,
      ]),
      builder: (context, child) {
        if (!ActiveBrandFrame.instance.isActive) {
          return const SizedBox.shrink();
        }

        return Transform.scale(
          scale: 0.85,
          child: Switch(
            value: _showBrandFrame.value,
            activeTrackColor: accent,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: _setBrandFrameVisible,
          ),
        );
      },
    );
  }

  Widget _brandFrameActions({
    required BuildContext sheetContext,
    required BusinessProfileProvider bp,
    required bool hasFrames,
    required Color textColor,
  }) {
    return ListenableBuilder(
      listenable: ActiveBrandFrame.instance,
      builder: (context, child) {
        final isActive = ActiveBrandFrame.instance.isActive;

        if (!hasFrames && !isActive) {
          return const SizedBox.shrink();
        }

        return InkWell(
          onTap: () {
            Navigator.pop(sheetContext);
            _openBusinessFrames(bp);
          },
          child: Image.asset(
            'assets/images/edit_profile1.png',
            width: 25,
            height: 25,
          ),
        );
      },
    );
  }

  void _showFramesBottomSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final bp = context.read<BusinessProfileProvider>();
    final bgColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF1B1B1B);
    final mutedColor = isDark ? Colors.white54 : const Color(0xFF9A9A9A);
    final cardBorder = isDark ? Colors.white24 : const Color(0xFFE2E2E2);
    const accent = Color(0xFFFF252D);

    // frames/mine API (skipped when already loaded).
    bp.loadMyFrames();
    bp.loadSavedBusinessName(); // phone / website / logo for the slots

    _showEditorSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return ChangeNotifierProvider<BusinessProfileProvider>.value(
          value: bp,
          child: Consumer<BusinessProfileProvider>(
            builder: (sheetContext, p, _) {
              final frames = p.mineFrames;

              Widget frameCard(dynamic frame) {
                final uid = _frameUid(frame);
                final imageUrl = _frameThumb(frame);
                final isApplied = _isFrameApplied(uid);
                final isLoadingThis =
                    p.isFrameDetailLoading && p.frameDetailUid == uid;

                return SizedBox(
                  width: 92,
                  child: GestureDetector(
                    onTap: imageUrl.isEmpty || p.isFrameDetailLoading
                        ? null
                        : () async {
                            final ok = await _applyMineFrame(p, frame);
                          },
                    child: Opacity(
                      opacity: isApplied ? 0.5 : 1,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2C2C2C)
                                    : Colors.white,
                                border: Border.all(
                                  color: isApplied ? accent : cardBorder,
                                  width: isApplied ? 1.8 : 1,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: imageUrl.isEmpty
                                    ? const Center(
                                        child: Icon(
                                          Icons.image_not_supported_rounded,
                                          color: Colors.grey,
                                        ),
                                      )
                                    : CachedNetworkImage(
                                        imageUrl: imageUrl,
                                        fit: BoxFit.contain,
                                        errorWidget: (_, __, ___) =>
                                            const Center(
                                              child: Icon(
                                                Icons
                                                    .image_not_supported_rounded,
                                                color: Colors.grey,
                                              ),
                                            ),
                                      ),
                              ),
                            ),
                          ),
                          if (isApplied)
                            Positioned(
                              top: 5,
                              right: 5,
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: const BoxDecoration(
                                  color: accent,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          if (isLoadingThis)
                            const Positioned.fill(
                              child: Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              Widget body() {
                if (p.isMineLoading && frames.isEmpty) {
                  return const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    ),
                  );
                }
                if (frames.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(
                          p.mineError ?? 'No frames available',
                          style: TextStyle(color: mutedColor, fontSize: 12.5),
                        ),
                        if (p.mineError != null)
                          TextButton(
                            onPressed: () => p.loadMyFrames(forceRefresh: true),
                            child: const AppText('Retry'),
                          ),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(right: 16),
                  itemCount: frames.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => frameCard(frames[i]),
                );
              }

              return Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 0, 8),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white24
                                : const Color(0xFFD6D6D6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: Row(
                          children: [
                            AppText(
                              'My Frames',
                              style: TextStyle(
                                fontSize: AppFontSize.fontSize18,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                            ),

                            const SizedBox(width: 8),

                            _brandFrameSwitch(),

                            const Spacer(),

                            _brandFrameActions(
                              sheetContext: modalContext,
                              bp: p,
                              hasFrames: frames.isNotEmpty,
                              textColor: textColor,
                            ),

                            const SizedBox(width: 8),

                            _sheetCloseButton(modalContext, isDark: isDark),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(height: 132, child: body()),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _showTemplatesBottomSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    // Chips + templates all come from the API through EditorProvider.
    provider.fetchEditorTemplateCategories();
    final chipScroll = ScrollController();
    final searchQuery = ValueNotifier<String>('');
    // Template being loaded now (spinner on its card, blocks double taps).
    final loadingUid = ValueNotifier<String>('');

    _showEditorSheet(
      context: context,
      heightFactor: 1.0, // full screen, up to the status bar
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        // The sheet is a separate route: hand the editor provider down to it.
        return ChangeNotifierProvider<EditorProvider>.value(
          value: provider,
          child: SafeArea(
            child: Consumer<EditorProvider>(
              builder: (sheetContext, p, _) {
                final chips = p.editorTemplateChips;
                final selectedIndex = chips.isEmpty
                    ? 0
                    : p.selectedEditorTemplateCategoryIndex
                          .clamp(0, chips.length - 1)
                          .toInt();
                final templates = p.editorSelectedCategoryTemplates;
                final loadingTemplates = p.isEditorSelectedCategoryLoading;
                final fg = isDark ? Colors.white : Colors.black;
                final borderColor = isDark
                    ? Colors.white24
                    : const Color(0xFFD9D9D9);
                final mutedColor = isDark ? Colors.white60 : Colors.black54;

                Widget chip(int index) {
                  final selected = index == selectedIndex;
                  return GestureDetector(
                    onTap: () => p.selectEditorTemplateCategory(index),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? (isDark
                                  ? const Color(0xFF4A2024)
                                  : const Color(0xFFFFE3E3))
                            : (isDark ? const Color(0xFF24262B) : Colors.white),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: selected ? Colors.redAccent : borderColor,
                        ),
                      ),
                      child: AppText(
                        chips[index].name,
                        maxLines: 1,
                        style: TextStyle(
                          color: selected
                              ? Colors.redAccent
                              : isDark
                              ? Colors.white70
                              : Colors.black87,
                          fontSize: AppFontSize.fontSize14,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  );
                }

                // ‹ › buttons that scroll the chip row.
                Widget arrow(IconData icon, double delta) {
                  return InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      if (!chipScroll.hasClients) return;
                      final target = (chipScroll.offset + delta)
                          .clamp(0.0, chipScroll.position.maxScrollExtent)
                          .toDouble();
                      chipScroll.animateTo(
                        target,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                      );
                    },
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF24262B) : Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: borderColor),
                      ),
                      child: Icon(icon, size: 20, color: fg),
                    ),
                  );
                }

                Widget templateCard(dynamic template) {
                  final uid = _templateStringValue(template, const [
                    'uid',
                    'templateUid',
                    'template_uid',
                  ]);
                  final imageKey = _templateStringValue(template, const [
                    'thumbnailS3Key',
                    'thumbnail_s3_key',
                    'previewS3Key',
                    'preview_s3_key',
                    's3Key',
                    's3_key',
                    'thumbnail',
                    'image',
                    'preview',
                  ]);
                  final imageUrl = _templateImageUrl(imageKey);

                  return GestureDetector(
                    onTap: uid.isEmpty
                        ? null
                        : () async {
                            if (loadingUid.value.isNotEmpty) return;
                            loadingUid.value = uid;
                            final ok = await provider.loadTemplateByUid(uid);
                            if (!mounted) return;
                            if (ok) _onTemplatePicked(provider, uid);
                            setState(() {});
                            // Sheet covers the canvas: close it to show the
                            // new design.
                            if (!modalContext.mounted) return;
                            loadingUid.value = '';
                            if (ok &&
                                (ModalRoute.of(modalContext)?.isCurrent ??
                                    false)) {
                              Navigator.pop(modalContext);
                            }
                          },
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF25272D)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? Colors.grey.shade800
                              : Colors.grey.shade200,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          imageUrl.isEmpty
                          ? const Center(
                              child: Icon(
                                Icons.image_outlined,
                                color: Colors.grey,
                                size: 30,
                              ),
                            )
                          : CachedNetworkImage(
                              imageUrl: imageUrl,
                              memCacheWidth: 800,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  color: Colors.grey,
                                  size: 30,
                                ),
                              ),
                            ),
                          ValueListenableBuilder<String>(
                            valueListenable: loadingUid,
                            builder: (_, loading, __) =>
                                loading == uid && uid.isNotEmpty
                                ? const ColoredBox(
                                    color: Colors.black38,
                                    child: Center(
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                Widget body(String query) {
                  if (chips.isEmpty) {
                    if (p.isLoadingEditorTemplateCategories) {
                      return Center(child: _templatesLoadingLabel(mutedColor));
                    }
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppText(
                            p.editorTemplateCategoryError ??
                                'No categories found',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () =>
                                p.fetchEditorTemplateCategories(force: true),
                            child: const AppText('Retry'),
                          ),
                        ],
                      ),
                    );
                  }

                  // Request running and nothing to show yet.
                  if (loadingTemplates && templates.isEmpty) {
                    return Center(child: _templatesLoadingLabel(mutedColor));
                  }

                  // Request failed: show the real error + Retry instead of
                  // pretending the category is empty.
                  final loadError = p.editorSelectedCategoryError;
                  if (templates.isEmpty && loadError != null) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppText(
                            loadError,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: p.retrySelectedEditorCategory,
                            child: const AppText('Retry'),
                          ),
                        ],
                      ),
                    );
                  }

                  // Request finished, category has no templates.
                  if (templates.isEmpty) {
                    return Align(
                      alignment: Alignment.topCenter,
                      child: CustomPaint(
                        painter: _DashedRRectPainter(
                          color: isDark
                              ? Colors.white24
                              : const Color(0xFFD0D0D0),
                          radius: 14,
                        ),
                        child: Container(
                          width: double.infinity,
                          height: 76,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1E2026)
                                : const Color(0xFFFAFAFA),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: AppText(
                            'No templates in this category yet',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: mutedColor,
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  final needle = query.trim().toLowerCase();
                  final visible = needle.isEmpty
                      ? templates
                      : templates
                            .where(
                              (t) => _templateSearchText(t).contains(needle),
                            )
                            .toList();

                  if (visible.isEmpty) {
                    return Center(
                      child: AppText(
                        'No templates found',
                        style: TextStyle(fontSize: 13, color: mutedColor),
                      ),
                    );
                  }

                  return GridView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 18),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: .8,
                        ),
                    itemCount: visible.length,
                    itemBuilder: (_, index) => templateCard(visible[index]),
                  );
                }

                return Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF17191E) : Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.grey.shade700
                                  : Colors.grey.shade300,
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          const Spacer(),
                          InkWell(
                            onTap: () => Navigator.pop(modalContext),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2A1A1C)
                                    : Colors.red.shade50,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                color: Colors.red,
                                size: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AppText(
                        'Templates',
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize18,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      AppText(
                        'Choose a template to replace the current design',
                        style: TextStyle(fontSize: 12, color: mutedColor),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 42,
                        child: TextField(
                          onChanged: (value) => searchQuery.value = value,
                          textInputAction: TextInputAction.search,
                          textAlignVertical: TextAlignVertical.center,
                          cursorColor: fg,
                          style: TextStyle(fontSize: 13, color: fg),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            hintText: 'Search templates',
                            hintStyle: TextStyle(
                              fontSize: 13,
                              color: mutedColor,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: mutedColor,
                            ),
                            filled: true,
                            fillColor: isDark
                                ? Colors.white12
                                : Colors.grey.shade100,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (chips.isNotEmpty)
                        Row(
                          children: [
                            arrow(Icons.chevron_left_rounded, -180),
                            const SizedBox(width: 6),
                            Expanded(
                              child: SizedBox(
                                height: 38,
                                child: ListView.builder(
                                  controller: chipScroll,
                                  scrollDirection: Axis.horizontal,
                                  itemCount: chips.length,
                                  itemBuilder: (_, index) => chip(index),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            arrow(Icons.chevron_right_rounded, 180),
                          ],
                        ),
                      if (chips.isNotEmpty) const SizedBox(height: 12),
                      Expanded(
                        child: ValueListenableBuilder<String>(
                          valueListenable: searchQuery,
                          builder: (_, query, __) => body(query),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    ).whenComplete(chipScroll.dispose);
  }

  /// Lower-case text of a template that the search box matches against.
  String _templateSearchText(dynamic template) {
    final parts = <String>[];
    for (final read in <dynamic Function()>[
      () => template.name,
      () => template.title,
      () => template.slug,
    ]) {
      try {
        final value = read()?.toString() ?? '';
        if (value.isNotEmpty) parts.add(value);
      } catch (_) {}
    }
    return parts.join(' ').toLowerCase();
  }

  Widget _templatesLoadingLabel(Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        ),
        const SizedBox(width: 8),
        AppText(
          'Loading...',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }

  String _templateStringValue(dynamic item, List<String> keys) {
    if (item is Map) {
      for (final key in keys) {
        final value = item[key];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString().trim();
        }
      }
    }

    for (final key in keys) {
      try {
        dynamic value;
        switch (key) {
          case 'uid':
            value = item.uid;
            break;
          case 'templateUid':
            value = item.templateUid;
            break;
          case 'template_uid':
            value = item.template_uid;
            break;
          case 'thumbnailS3Key':
            value = item.thumbnailS3Key;
            break;
          case 'thumbnail_s3_key':
            value = item.thumbnail_s3_key;
            break;
          case 'previewS3Key':
            value = item.previewS3Key;
            break;
          case 'preview_s3_key':
            value = item.preview_s3_key;
            break;
          case 's3Key':
            value = item.s3Key;
            break;
          case 's3_key':
            value = item.s3_key;
            break;
          case 'thumbnail':
            value = item.thumbnail;
            break;
          case 'image':
            value = item.image;
            break;
          case 'preview':
            value = item.preview;
            break;
        }
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString().trim();
        }
      } catch (_) {}
    }

    return '';
  }

  String _templateImageUrl(String value) {
    final url = value.trim();
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    if (url.startsWith('/')) {
      return '${ApiEndpoints.cdnImageUrl}$url';
    }
    return '${ApiEndpoints.cdnImageUrl}/$url';
  }

  void _showTextStylesBottomSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    _showEditorSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return SafeArea(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppText(
                        "Add Text",
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize18,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.pop(modalContext),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF2A1A1C)
                                : Colors.red.shade50,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close,
                            color: Colors.red,
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ADD HEADLINE
                  _textOptionTile(
                    label: "ADD HEADLINE",
                    fontWeight: FontWeight.w800,
                    isDark: isDark,
                    onTap: () {
                      _addTextCentered(provider, "My Heading");
                    },
                  ),

                  // ADD SUB HEADLINE
                  _textOptionTile(
                    label: "ADD SUB HEADLINE",
                    fontWeight: FontWeight.w700,
                    isDark: isDark,
                    onTap: () {
                      _addTextCentered(provider, "My Sub Title");
                    },
                  ),

                  // ADD DEFAULT TEXT
                  _textOptionTile(
                    label: "ADD DEFAULT TEXT",
                    fontWeight: FontWeight.w400,
                    isDark: isDark,
                    onTap: () {
                      _addTextCentered(provider, "My Text");
                    },
                  ),

                  // HELP ME TO WRITE (red + crown)
                  _textOptionTile(
                    label: "HELP ME TO WRITE",
                    fontWeight: FontWeight.w800,
                    isDark: isDark,
                    textColor: Colors.red,
                    trailing: const Icon(
                      Icons.workspace_premium_rounded, // crown-style icon
                      color: Color(0xFFE8A93B),
                      size: 22,
                    ),
                    onTap: () {
                      Navigator.pop(modalContext);
                      _openHelpMeToWrite(provider);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// HELP ME TO WRITE -> AI screen -> INSERT returns the text -> add it
  /// to the canvas as a text layer.
  Future<void> _openHelpMeToWrite(EditorProvider provider) async {
    final text = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const AiHelpMeWritePage()),
    );
    if (!mounted || text == null || text.trim().isEmpty) return;
    // AI text is long: wrap it inside the page width, line by line.
    _addTextCentered(provider, text.trim(), fitToCanvas: true);
  }

  /// One grey rounded row: left aligned label, optional icon on the right.
  Widget _textOptionTile({
    required String label,
    required FontWeight fontWeight,
    required bool isDark,
    required VoidCallback onTap,
    Color? textColor,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF6F6F6),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  child: AppText(
                    label,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize14,
                      fontWeight: fontWeight,
                      color:
                          textColor ?? (isDark ? Colors.white : Colors.black),
                    ),
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// [fitToCanvas]: long text (AI content) wraps inside 80% of the page width
  /// and its font shrinks until the whole box fits in 80% of the page height,
  /// so nothing goes outside the canvas.
  void _addTextCentered(
    EditorProvider provider,
    String text, {
    bool fitToCanvas = false,
  }) {
    provider.addText(initialText: text);
    final textItems = provider.items
        .where((item) => item.type == 'text' || item.type == 'textbox')
        .toList();

    if (textItems.isEmpty) return;

    final item = textItems.last;
    final id = item.id ?? '';
    final canvasW = provider.canvasWidth > 0 ? provider.canvasWidth : 1080.0;
    final canvasH = provider.canvasHeight > 0 ? provider.canvasHeight : 1080.0;

    // Long text: box width = 80% of the page, text wraps and the height
    // follows (same thing the side handles do when dragged).
    final scale = item.scale.isFinite && item.scale > 0 ? item.scale : 1.0;
    final targetW = canvasW * 0.8;
    final needsWrap = fitToCanvas || item.width * scale > targetW;

    if (fitToCanvas) {
      final maxH = canvasH * 0.8;
      provider.updateItemTransform(
        id,
        width: targetW / scale,
        clampToFrame: false,
        wrapText: true,
      );
      for (var i = 0; i < 8; i++) {
        final cur = provider.items.firstWhere((e) => e.id == id);
        final b = EditableItemWidget.measureTextBox(
          cur,
          provider,
          widthOverride: targetW / scale,
          forceWrap: true,
        );
        final h = b.height * scale;
        if (h <= maxH || cur.fontSize <= 12) break;
        final next = (cur.fontSize * math.sqrt(maxH / h) * 0.97)
            .clamp(12.0, 300.0)
            .toDouble();
        if ((cur.fontSize - next).abs() < 0.5) break;
        provider.updateFontSize(id, next);
      }
    }

    if (needsWrap) {
      provider.updateItemTransform(
        id,
        width: targetW / scale,
        clampToFrame: false,
        wrapText: true,
      );
    }

    // Re-read the item, then measure the real (wrapped) box and centre it.
    final current = provider.items.firstWhere((e) => e.id == id);
    final box = EditableItemWidget.measureTextBox(
      current,
      provider,
      widthOverride: needsWrap ? targetW / scale : null,
      forceWrap: needsWrap,
    );
    final itemWidth = box.width * scale;
    final itemHeight = box.height * scale;

    final centeredX = ((canvasW - itemWidth) / 2)
        .clamp(0.0, math.max(0.0, canvasW - itemWidth))
        .toDouble();
    final centeredY = ((canvasH - itemHeight) / 2)
        .clamp(0.0, math.max(0.0, canvasH - itemHeight))
        .toDouble();

    provider.updateItemTransform(
      id,
      position: Offset(centeredX, centeredY),
      clampToFrame: false,
    );

    if (mounted) {
      setState(() {});
    }
  }

  bool isStickerProxyCategory(String category) {
    final normalized = category.trim().toLowerCase();
    return EditorProvider.isStickerProxyElementCategory(normalized);
  }

  void _showMediaBottomSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark, {
    bool elementsOnly = false,
  }) {
    // 0 uploads, 1 elements, 2 images, 3 videos
    int selectedTab = elementsOnly ? 1 : 0;
    String? expandedCategory;
    bool sheetOpen = true;
    bool elementsInitialLoadScheduled = false;
    bool uploadsInitialLoadScheduled = false;
    bool imagesInitialLoadScheduled = false;
    bool videosInitialLoadScheduled = false;
    // true after the first Images / Videos request finished, so "No ... found"
    // is never shown while that first request has not even started.
    bool imagesInitialLoadDone = false;
    bool videosInitialLoadDone = false;
    // categories whose request finished in this sheet; an empty one is hidden
    final Set<String> elementCategoriesLoaded = <String>{};
    // Default Media > Videos feed: /api/pexels/videos?term=travel+destination
    const defaultVideoQuery = 'travel destination';
    final searchController = TextEditingController();
    final videoSearchController = TextEditingController();

    const categories = <Map<String, String>>[
      {'title': 'Shapes', 'query': 'shapes'},
      // Freepik categories (query = Freepik search term).
      {'title': 'Offers & Badges', 'query': 'offers badges'},
      {'title': 'Ribbons & Banners', 'query': 'ribbons banners'},
      {'title': 'Contact Icons', 'query': 'contact icons'},
      {'title': 'Call to Action', 'query': 'call to action'},
      {'title': 'Arrows & Pointers', 'query': 'arrows pointers'},
      {'title': 'Frames & Borders', 'query': 'frames borders'},
      {'title': 'Festivals & Celebrations', 'query': 'festivals celebrations'},
      {'title': 'Ratings & Trust', 'query': 'ratings trust'},
      {'title': 'Speech Bubbles', 'query': 'speech bubbles'},
      {'title': 'Doodles & Accents', 'query': 'doodles accents'},
    ];

    const imageCategories = <Map<String, String>>[
      {'title': 'Nature', 'query': 'nature landscape'},
      {'title': 'People', 'query': 'people lifestyle'},
      {'title': 'Business', 'query': 'business'},
      {'title': 'Animals', 'query': 'animals'},
      {'title': 'Travel', 'query': 'travel'},
      {'title': 'Food', 'query': 'food'},
      {'title': 'Technology', 'query': 'technology'},
      {'title': 'Fashion', 'query': 'fashion'},
      {'title': 'Architecture', 'query': 'architecture'},
      {'title': 'Background', 'query': 'background'},
    ];

    void loadCategory(
      String query,
      void Function(void Function()) setState, {
      int limit = 4,
      bool force = false,
    }) {
      if (query == 'shapes') {
        if (!force && provider.elementCategoryAssets(query).isNotEmpty) return;
        if (provider.isElementCategoryLoading(query)) return;
        provider.fetchElementCategory(query, limit: limit).then((_) {
          elementCategoriesLoaded.add(query);
          if (!sheetOpen) return;
          setState(() {});
        });
        setState(() {});
        return;
      }
      if (isStickerProxyCategory(query)) {
        if (!force && provider.elementCategoryAssets(query).isNotEmpty) return;
        if (provider.isElementCategoryLoading(query)) return;
        provider.fetchElementCategory(query, limit: limit).then((_) {
          elementCategoriesLoaded.add(query);
          if (!sheetOpen) return;
          setState(() {});
        });
        setState(() {});
        return;
      }
      if (!force && provider.elementCategoryAssets(query).isNotEmpty) {
        return;
      }
      if (provider.isElementCategoryLoading(query)) return;

      provider.fetchElementCategory(query, limit: limit).then((_) {
        elementCategoriesLoaded.add(query);
        if (!sheetOpen) return;
        setState(() {});
      });
      setState(() {});
    }

    _showEditorSheet(
      context: context,
      heightFactor: _kBigSheetHeightFactor,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            // Media > Images / Videos loaders. The sheet is a StatefulBuilder and
            // does NOT listen to the provider, so the sheet is rebuilt here
            // BEFORE the request (spinner) and AFTER it (data). Without this
            // it kept showing "No ... found" until a manual refresh. One
            // automatic retry covers a failed / empty first request.
            Future<void> loadMediaImages() async {
              for (var attempt = 0; attempt < 2; attempt++) {
                final request = provider.fetchMediaImages('');
                if (sheetOpen && sheetContext.mounted) setSheetState(() {});
                await request;
                if (!sheetOpen || !sheetContext.mounted) return;
                if (provider.mediaImageAssets.isNotEmpty) break;
                // user already picked a category / typed a search -> stop
                if (provider.mediaImagesQuery.isNotEmpty) break;
              }
              imagesInitialLoadDone = true;
              if (sheetOpen && sheetContext.mounted) setSheetState(() {});
            }

            Future<void> loadMediaVideos() async {
              for (var attempt = 0; attempt < 2; attempt++) {
                final request = provider.fetchMediaVideos(defaultVideoQuery);
                if (sheetOpen && sheetContext.mounted) setSheetState(() {});
                await request;
                if (!sheetOpen || !sheetContext.mounted) return;
                if (provider.mediaVideoAssets.isNotEmpty) break;
                if (provider.mediaVideosQuery != defaultVideoQuery) break;
              }
              videosInitialLoadDone = true;
              if (sheetOpen && sheetContext.mounted) setSheetState(() {});
            }

            // Trigger MyUploads once after the first Media sheet frame.
            // Rebuild the sheet before and after the request so the loader and
            // fetched images are visible on the very first open.
            if (selectedTab == 0 &&
                !elementsOnly &&
                !uploadsInitialLoadScheduled &&
                !provider.hasFetchedMyUploads &&
                !provider.isLoadingMyUploads) {
              uploadsInitialLoadScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) async {
                if (!sheetOpen || !sheetContext.mounted) return;
                setSheetState(() {});
                await provider.loadMyUploads();
                if (sheetOpen && sheetContext.mounted) {
                  setSheetState(() {});
                }
              });
            }

            // Never start provider requests or call setSheetState directly
            // from the StatefulBuilder build method. fetchElementCategory()
            // calls notifyListeners(), which otherwise causes
            // "setState()/markNeedsBuild() called during build".
            if (selectedTab == 1 &&
                expandedCategory == null &&
                !elementsInitialLoadScheduled) {
              elementsInitialLoadScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!sheetOpen || !sheetContext.mounted) return;

                for (final category in categories) {
                  loadCategory(category['query']!, setSheetState);
                }
              });
            }

            // Initial Images request must also happen after the current
            // StatefulBuilder frame, not while it is building.
            if (selectedTab == 2 && !imagesInitialLoadScheduled) {
              imagesInitialLoadScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!sheetOpen || !sheetContext.mounted) return;
                if (provider.mediaImageAssets.isEmpty &&
                    !provider.isMediaImagesLoading) {
                  loadMediaImages();
                }
              });
            }

            // Initial Videos request, also after the current frame.
            if (selectedTab == 3 && !videosInitialLoadScheduled) {
              videosInitialLoadScheduled = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!sheetOpen || !sheetContext.mounted) return;
                if (provider.mediaVideoAssets.isEmpty &&
                    !provider.isMediaVideosLoading) {
                  loadMediaVideos();
                }
              });
            }

            Widget elementCard(
              String url, {
              bool locked = false,
              VoidCallback? onTap,
              VoidCallback? onLockedTap,
            }) {
              final isLocalShape = url.startsWith('assets/shapes/');
              final bool isSvg = url
                  .toLowerCase()
                  .split('?')
                  .first
                  .endsWith('.svg');

              final Widget preview = url.isEmpty
                  ? const Icon(
                      Icons.image_not_supported_outlined,
                      color: Colors.grey,
                    )
                  : isLocalShape
                  ? SvgPicture.asset(
                      url,
                      fit: BoxFit.contain,
                      width: 58,
                      height: 58,
                      placeholderBuilder: (_) => const Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 1.5),
                        ),
                      ),
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.grey,
                      ),
                    )
                  : isSvg
                  ? SvgPicture.network(
                      url,
                      fit: BoxFit.contain,
                      placeholderBuilder: (_) => const Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 1.5),
                        ),
                      ),
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.image_outlined, color: Colors.grey),
                    )
                  : CachedNetworkImage(
                      imageUrl: url,
                      memCacheWidth: 800,
                      fit: BoxFit.contain,
                      errorWidget: (_, __, ___) =>
                          const Icon(Icons.image_outlined, color: Colors.grey),
                      placeholder: (context, url) {
                        return const Center(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 1.5),
                          ),
                        );
                      },
                    );

              return GestureDetector(
                onTap: locked
                    ? onLockedTap
                    : onTap ??
                          () {
                            if (isLocalShape) {
                              _addLocalShape(modalContext, provider, url);
                            } else {
                              provider.addFreePikElement(url);
                            }
                          },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      height: 58,
                      width: 58,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF24262B)
                            : const Color(0xFFF8F8F8),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: isDark
                              ? Colors.white12
                              : const Color(0xFFE8E8E8),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: preview,
                    ),
                    if (locked)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: _premiumBadge(size: 16),
                      ),
                  ],
                ),
              );
            }

            Widget assetCategoryCard(
              AssetCategoryItem item, {
              bool isShape = false,
            }) {
              final previewUrl = item.previewKey;

              final rawAssetKey = item.s3Key.trim();
              final assetUrl =
                  rawAssetKey.startsWith('http://') ||
                      rawAssetKey.startsWith('https://')
                  ? rawAssetKey
                  : '${FreePikService.assetCdnBaseUrl}/${rawAssetKey.replaceFirst(RegExp(r'^/+'), '')}';

              return elementCard(
                previewUrl,
                locked: item.isLocked,
                onLockedTap: () async {
                  final visited = await _showPremiumDialog(
                    sheetContext,
                    kind: isShape ? 'shape' : 'element',
                    name: (item.name ?? '').toString(),
                  );
                  if (!visited || !sheetOpen || !sheetContext.mounted) {
                    return;
                  }
                  if (isShape) {
                    // Shapes API again, loader while it runs.
                    final reload = provider.reloadShapes();
                    setSheetState(() {});
                    await reload;
                  }
                  if (sheetOpen && sheetContext.mounted) {
                    setSheetState(() {});
                  }
                },
                onTap: item.isLocked
                    ? null
                    : () async {
                        if (isShape) {
                          // Canvas-ல் original SVG-ஐ PNG-ஆக மாற்றி சேர்க்கவும்.
                          await _addRemoteShape(
                            modalContext,
                            provider,
                            assetUrl,
                          );
                        } else {
                          provider.addImage(previewUrl, isLocal: false);

                        }
                      },
              );
            }

            Widget categoryTitle(String title, String query) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: AppText(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF151515),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        provider.resetElementCategoryRequest(query);
                        provider.fetchElementCategoryAll(query).then((_) {
                          if (sheetOpen) setSheetState(() {});
                        });
                        setSheetState(() => expandedCategory = query);
                      },
                      child: const AppText(
                        'View all',
                        style: TextStyle(
                          color: Colors.red,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            // true only after this category's request finished with no items
            bool categoryIsEmpty(String query) {
              if (!elementCategoriesLoaded.contains(query)) return false;
              final bool sticker = isStickerProxyCategory(query);
              final bool loading = sticker
                  ? (provider.isFreePikStickerCategoryLoading[query] ?? false)
                  : provider.isElementCategoryLoading(query);
              if (loading) return false;
              return sticker
                  ? provider.elementCategoryAssets(query).isEmpty
                  : provider.assetCategoryItems(query).isEmpty;
            }

            Widget categorySection(Map<String, String> category) {
              final title = category['title']!;
              final query = category['query']!;

              final bool stickerProxy = isStickerProxyCategory(query);

              final List<AssetCategoryItem> assetItems = stickerProxy
                  ? const <AssetCategoryItem>[]
                  : provider.assetCategoryItems(query);

              final List<String> stickerItems = stickerProxy
                  ? provider.elementCategoryAssets(query)
                  : const <String>[];

              final previewAssets = assetItems.take(4).toList();
              final previewStickers = stickerItems.take(4).toList();

              final bool hasItems = stickerProxy
                  ? previewStickers.isNotEmpty
                  : previewAssets.isNotEmpty;

              final bool isLoading = stickerProxy
                  ? (provider.isFreePikStickerCategoryLoading[query] ?? false)
                  : provider.isElementCategoryLoading(query);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  categoryTitle(title, query),

                  SizedBox(
                    height: 58,
                    child: isLoading
                        ? const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                              ),
                            ),
                          )
                        : !hasItems
                        ? const Center(
                            child: AppText(
                              'No items found',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 11,
                              ),
                            ),
                          )
                        : Row(
                            children: stickerProxy
                                ? previewStickers.map((url) {
                                    return Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 8,
                                        ),
                                        child: elementCard(url),
                                      ),
                                    );
                                  }).toList()
                                : previewAssets.map((item) {
                                    return Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 8,
                                        ),
                                        child: assetCategoryCard(
                                          item,
                                          isShape: query == 'shapes',
                                        ),
                                      ),
                                    );
                                  }).toList(),
                          ),
                  ),

                  const SizedBox(height: 18),
                ],
              );
            }

            Widget elementsView() {
              if (expandedCategory != null) {
                final query = expandedCategory!;
                final title = categories.firstWhere(
                  (e) => e['query'] == query,
                )['title']!;
                final bool stickerProxy = isStickerProxyCategory(query);
                final List<AssetCategoryItem> assetItems = stickerProxy
                    ? const <AssetCategoryItem>[]
                    : provider.assetCategoryItems(query);
                final List<String> stickerItems = stickerProxy
                    ? provider.elementCategoryAssets(query)
                    : const <String>[];
                return Column(
                  children: [
                    Expanded(
                      child:
                          (isStickerProxyCategory(query)
                              ? (provider
                                        .isFreePikStickerCategoryLoading[query] ??
                                    false)
                              : provider.isElementCategoryLoading(query))
                          ? const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : (isStickerProxyCategory(query)
                                ? stickerItems.isEmpty
                                : assetItems.isEmpty)
                          ? const Center(
                              child: AppText(
                                'No items found. Please try again.',
                                style: TextStyle(
                                  color: Colors.grey,
                                  fontSize: 13,
                                ),
                              ),
                            )
                          : GridView.builder(
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 20),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 4,
                                    crossAxisSpacing: 10,
                                    mainAxisSpacing: 10,
                                  ),
                              itemCount: isStickerProxyCategory(query)
                                  ? stickerItems.length
                                  : assetItems.length,
                              itemBuilder: (_, index) =>
                                  isStickerProxyCategory(query)
                                  ? elementCard(stickerItems[index])
                                  : assetCategoryCard(
                                      assetItems[index],
                                      isShape: query == 'shapes',
                                    ),
                            ),
                    ),
                  ],
                );
              }
              final visibleCategories = categories
                  .where((c) => !categoryIsEmpty(c['query']!))
                  .toList();
              if (visibleCategories.isEmpty) {
                return const Center(
                  child: AppText(
                    'No items found',
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 20),
                children: visibleCategories.map(categorySection).toList(),
              );
            }

            Widget uploadsView() {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () async {
                          final image = await ImagePicker().pickImage(
                            source: ImageSource.camera,
                          );
                          if (image == null || !sheetOpen) return;
                          // Start upload without waiting so the bottom sheet
                          // rebuilds immediately and shows local preview + loader.
                          final uploadFuture = provider.uploadPickedMediaImage(
                            File(image.path),
                          );
                          if (sheetContext.mounted && sheetOpen) {
                            setSheetState(() {});
                          }
                          final ok = await uploadFuture;
                          if (!sheetContext.mounted || !sheetOpen) return;
                          setSheetState(() {});
                          _toast(
                            ok ? 'Image uploaded' : 'Image upload failed',
                            ok ? ToastType.success : ToastType.error,
                          );
                        },
                        child: _mediaPickerTile(
                          isDark,
                          Icons.camera_alt,
                          'CAMERA',
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () async {
                          final images = await ImagePicker().pickMultiImage();
                          if (images.isEmpty || !sheetOpen) return;
                          final files = images
                              .map((x) => File(x.path))
                              .toList();
                          // Start uploads without waiting so the bottom sheet
                          // rebuilds immediately and shows local previews + loaders.
                          final uploadFuture = provider.uploadPickedMediaImages(
                            files,
                          );
                          if (sheetContext.mounted && sheetOpen) {
                            setSheetState(() {});
                          }
                          final okCount = await uploadFuture;
                          if (!sheetContext.mounted || !sheetOpen) return;
                          setSheetState(() {});
                          final failed = files.length - okCount;
                          _toast(
                            failed == 0
                                ? '$okCount image${okCount == 1 ? '' : 's'} uploaded'
                                : '$okCount uploaded, $failed failed',
                            failed == 0 ? ToastType.success : ToastType.error,
                          );
                        },
                        child: _mediaPickerTile(
                          isDark,
                          Icons.photo_library,
                          'GALLERY',
                        ),
                      ),
                      if (provider.isUploadingMediaImage) ...[
                        const SizedBox(width: 14),
                        const Padding(
                          padding: EdgeInsets.only(top: 34),
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 18),
                  AppText(
                    'My uploads',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child:
                        provider.isLoadingMyUploads &&
                            provider.uploadedMediaImages.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                        : provider.myUploadsError != null &&
                              provider.uploadedMediaImages.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  provider.myUploadsError!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.grey),
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => provider.loadMyUploads(
                                    forceRefresh: true,
                                  ),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          )
                        : provider.uploadedMediaImages.isEmpty
                        ? const Center(
                            child: Text(
                              'Uploaded images will appear here',
                              style: TextStyle(color: Colors.grey),
                            ),
                          )
                        : GridView.builder(
                            itemCount: provider.uploadedMediaImages.length,
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  childAspectRatio: 0.9,
                                ),
                            itemBuilder: (_, index) {
                              final image = provider.uploadedMediaImages[index];
                              final url = image['url'] ?? '';
                              final localPath = image['localPath'] ?? '';
                              final isUploading = image['uploading'] == 'true';
                              final hasLocalFile =
                                  localPath.isNotEmpty &&
                                  File(localPath).existsSync();
                              return GestureDetector(
                                onTap: isUploading
                                    ? null
                                    : () {
                                        final key = image['key'] ?? '';
                                        if (key.isNotEmpty) {
                                          provider.selectedMediaS3Key = key;
                                        }
                                        final source = url.isNotEmpty
                                            ? url
                                            : localPath;
                                        if (source.isEmpty) return;
                                        provider.addImage(
                                          source,
                                          isLocal: url.isEmpty,
                                        );
                                      },
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (hasLocalFile)
                                        Image.file(
                                          File(localPath),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, error, stackTrace) {
                                            return Container(
                                              color: Colors.black12,
                                              child: const Icon(
                                                Icons.broken_image_outlined,
                                              ),
                                            );
                                          },
                                        )
                                      else if (url.isNotEmpty)
                                        CachedNetworkImage(
                                          imageUrl: url,
                                          fit: BoxFit.cover,
                                          placeholder: (context, url) {
                                            return Container(
                                              color: Colors.black12,
                                              alignment: Alignment.center,
                                              child:
                                                  const CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                  ),
                                            );
                                          },
                                          errorWidget: (_, error, stackTrace) {
                                            return Container(
                                              color: Colors.black12,
                                              child: const Icon(
                                                Icons.broken_image_outlined,
                                              ),
                                            );
                                          },
                                        )
                                      else
                                        Container(
                                          color: Colors.black12,
                                          child: const Icon(
                                            Icons.image_outlined,
                                          ),
                                        ),
                                      if (isUploading)
                                        Container(
                                          color: Colors.black45,
                                          alignment: Alignment.center,
                                          child: const Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2.5,
                                                      color: Colors.white,
                                                    ),
                                              ),
                                              SizedBox(height: 6),
                                              Text(
                                                'Uploading...',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            }

            Widget imagesView() {
              const defaultQuery = '';
              final images = provider.mediaImageAssets;

              // Initial loading is scheduled from the bottom-sheet builder
              // with addPostFrameCallback. Do not notify the provider from
              // this build method.

              Widget imageChip(String title, String query) {
                final selected = provider.mediaImagesQuery == query;
                return GestureDetector(
                  onTap: () {
                    searchController.text = query;
                    provider.fetchMediaImages(query).then((_) {
                      if (sheetOpen) setSheetState(() {});
                    });
                    setSheetState(() {});
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: _premiumChip(selected, isDark),
 child: AppText(
 title,
 style: _premiumChipText(selected, isDark),
                    ),
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 42,
                    decoration: _premiumSearchBox(isDark),
                    child: TextField(
                      controller: searchController,
                      onSubmitted: (value) {
                        provider.fetchMediaImages(
                          value.trim().isEmpty ? defaultQuery : value.trim(),
                        );
                      },
                      onChanged: (value) {
                        if (value.trim().isEmpty) {
                          provider.fetchMediaImages(defaultQuery);
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Search images...',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.search_rounded, size: 20),
                          onPressed: () {
                            final value = searchController.text.trim();
                            provider.fetchMediaImages(
                              value.isEmpty ? defaultQuery : value,
                            );
                          },
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: imageCategories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, index) {
                        final category = imageCategories[index];
                        return imageChip(
                          category['title']!,
                          category['query']!,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child:
                        (provider.isMediaImagesLoading ||
                            (images.isEmpty && !imagesInitialLoadDone))
                        ? const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : images.isEmpty
                        ? const Center(
                            child: AppText(
                              'No images found',
                              style: TextStyle(color: Colors.grey),
                            ),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.only(bottom: 20),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  childAspectRatio: 0.92,
                                ),
                            itemCount: images.length,
                            itemBuilder: (_, index) {
                              return GestureDetector(
                                onTap: () {
                                  provider.addImage(
                                    images[index],
                                    isLocal: false,
                                  );
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF24262B)
                                        : const Color(0xFFF7F7F7),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white12
                                          : const Color(0xFFE6E6E6),
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: CachedNetworkImage(
                                    imageUrl: images[index],
                                    memCacheWidth: 800,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) =>
                                        const SizedBox.shrink(),
                                    placeholder: (context, url) {
                                      return const Center(
                                        child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.6,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            }

            Widget videosView() {
              final videos = provider.mediaVideoAssets;

              void search(String q) {
                final value = q.trim().isEmpty ? defaultVideoQuery : q.trim();
                provider.fetchMediaVideos(value).then((_) {
                  if (sheetOpen && sheetContext.mounted) setSheetState(() {});
                });
                setSheetState(() {});
              }

              Widget videoChip(String title, String query) {
                final selected = provider.mediaVideosQuery == query;
                return GestureDetector(
                  onTap: () {
                    videoSearchController.text = query;
                    search(query);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: _premiumChip(selected, isDark),
 child: AppText(
 title,
 style: _premiumChipText(selected, isDark),
                    ),
                  ),
                );
              }

              Future<void> addToCanvas(PexelsVideoAsset asset) async {
                final canvasW = provider.canvasWidth > 0
                    ? provider.canvasWidth
                    : 1080.0;
                final canvasH = provider.canvasHeight > 0
                    ? provider.canvasHeight
                    : 1080.0;
                var sw = asset.width;
                var sh = asset.height;
                if (sw <= 0 || sh <= 0) {
                  final size = await _resolveNetworkVideoSize(asset.videoUrl);
                  sw = size?.width ?? 16;
                  sh = size?.height ?? 9;
                }
                // Fit inside 80% of the page, keeping the video's own ratio.
                final fit = math.min(canvasW * 0.8 / sw, canvasH * 0.8 / sh);
                provider.addVideo(
                  asset.videoUrl,
                  width: sw * fit,
                  height: sh * fit,
                );
              }

              Widget videoCard(PexelsVideoAsset asset, double ratio) {
                return GestureDetector(
                  onTap: () => addToCanvas(asset),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AspectRatio(
                      aspectRatio: ratio,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            color: isDark
                                ? const Color(0xFF24262B)
                                : const Color(0xFFEDEDED),
                          ),
                          if (asset.thumbnailUrl != null)
                            CachedNetworkImage(
                              imageUrl: asset.thumbnailUrl!,
                              memCacheWidth: 600,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                          if (asset.durationLabel.isNotEmpty)
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: AppText(
                                  asset.durationLabel,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              // Two-column masonry: each card keeps its own video ratio and
              // goes to whichever column is currently shorter.
              Widget masonry() {
                final left = <Widget>[];
                final right = <Widget>[];
                var leftH = 0.0, rightH = 0.0;
                for (final asset in videos) {
                  final ratio =
                      (asset.aspectRatio > 0 ? asset.aspectRatio : 16 / 9)
                          .clamp(0.55, 1.8)
                          .toDouble();
                  final card = Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: videoCard(asset, ratio),
                  );
                  if (leftH <= rightH) {
                    left.add(card);
                    leftH += 1 / ratio;
                  } else {
                    right.add(card);
                    rightH += 1 / ratio;
                  }
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Column(children: left)),
                      const SizedBox(width: 10),
                      Expanded(child: Column(children: right)),
                    ],
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 42,
                    decoration: _premiumSearchBox(isDark),
                    child: TextField(
                      controller: videoSearchController,
                      onSubmitted: search,
                      onChanged: (value) {
                        if (value.trim().isEmpty &&
                            provider.mediaVideosQuery != defaultVideoQuery) {
                          search('');
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Search videos...',
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.search_rounded, size: 20),
                          onPressed: () => search(videoSearchController.text),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: imageCategories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, index) {
                        final category = imageCategories[index];
                        return videoChip(
                          category['title']!,
                          category['query']!,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child:
                        (provider.isMediaVideosLoading ||
                            (videos.isEmpty && !videosInitialLoadDone))
                        ? const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : videos.isEmpty
                        ? const Center(
                            child: AppText(
                              'No videos found',
                              style: TextStyle(color: Colors.grey),
                            ),
                          )
                        : masonry(),
                  ),
                ],
              );
            }

            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF17191E) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    _premiumHeader(
              title: elementsOnly ? 'Elements' : 'Media',
              isDark: isDark,
              onBack: expandedCategory != null
                  ? () => setSheetState(() => expandedCategory = null)
                  : null,
              onClose: () {
                sheetOpen = false;
                Navigator.pop(modalContext);
              },
            ),
            if (expandedCategory == null && !elementsOnly)
              _premiumTabs(isDark, [
_backgroundTab(
                              title: 'UPLOADS',
                              selected: selectedTab == 0,
                              onTap: () {
                                setSheetState(() => selectedTab = 0);
                              },
                            ),
                            
                            _backgroundTab(
                              title: 'IMAGES',
                              selected: selectedTab == 2,
                              onTap: () {
                                setSheetState(() => selectedTab = 2);
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (!sheetOpen || !sheetContext.mounted)
                                    return;
                                  if (provider.mediaImageAssets.isEmpty &&
                                      !provider.isMediaImagesLoading) {
                                    loadMediaImages();
                                  }
                                });
                              },
                            ),
                            
                            _backgroundTab(
                              title: 'VIDEOS',
                              selected: selectedTab == 3,
                              onTap: () {
                                setSheetState(() => selectedTab = 3);
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (!sheetOpen || !sheetContext.mounted) {
                                    return;
                                  }
                                  if (provider.mediaVideoAssets.isEmpty &&
                                      !provider.isMediaVideosLoading) {
                                    loadMediaVideos();
                                  }
                                });
                              },
                            ),
                          ]),
            const SizedBox(height: 12),
            Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: elementsOnly
                            ? elementsView()
                            : selectedTab == 0
                            ? uploadsView()
                            : selectedTab == 3
                            ? videosView()
                            : imagesView(),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      sheetOpen = false;
      searchController.dispose();
      // Sheet closed without picking anything -> leave REPLACE mode.
      provider.cancelReplaceImage();
    });
  }

  Widget _mediaPickerTile(bool isDark, IconData icon, String title) {
    return Container(
      width: 95,
      height: 95,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2A1A1C) : const Color(0xFFFFECEE),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.red, size: 28),
          const SizedBox(height: 6),
          AppText(
            title,
            style: TextStyle(
              color: Colors.red,
              fontSize: AppFontSize.fontSize10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  void _showBackgroundBottomSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    int selectedTab = 0; // 0 images, 1 videos, 2 colors, 3 gradients
    String searchQuery = 'background';
    String videoSearchQuery = 'background';
    bool sheetOpen = true;
    bool backgroundRequestStarted = false;
    final searchController = TextEditingController(text: searchQuery);
    final videoSearchController = TextEditingController(text: videoSearchQuery);

    const chips = <String>[
      'Abstract background',
      'Gradient',
      'Soft background',
      'Minimal',
      'Nature',
      'Texture',
    ];

    bool isInitialBackgroundLoading = true;
    bool isInitialVideoLoading = true;
    bool videoRequestStarted = false;

    const videoChips = <String>[
      'Abstract',
      'Loop',
      'Animation',
      'Nature',
      'Technology',
      'Texture',
    ];

    void fetchImages(String query, void Function(void Function()) setState) {
      final value = query.trim().isEmpty ? 'background' : query.trim();
      searchQuery = value;
      isInitialBackgroundLoading = true;
      setState(() {});

      provider.fetchBackgroundAssets(value).then((_) {
        if (!sheetOpen) return;
        isInitialBackgroundLoading = false;
        setState(() {});
      });
    }

    void fetchVideos(String query, void Function(void Function()) setState) {
      final value = query.trim().isEmpty ? 'background' : query.trim();
      videoSearchQuery = value;
      isInitialVideoLoading = true;
      setState(() {});

      provider.fetchFreePikVideos(value).then((_) {
        if (!sheetOpen) return;
        isInitialVideoLoading = false;
        setState(() {});
      });
    }

    // First time the VIDEOS tab opens: load the default search. When it
    // returns nothing, select the first chip and load that instead.
    Future<void> loadInitialVideos(
      void Function(void Function()) setState,
    ) async {
      isInitialVideoLoading = true;
      await provider.fetchFreePikVideos(videoSearchQuery);
      if (!sheetOpen) return;

      if (provider.pexelsVideoAssets.isEmpty) {
        final first = videoChips.first;
        videoSearchQuery = first;
        videoSearchController.text = first;
        setState(() {});
        await provider.fetchFreePikVideos(first);
        if (!sheetOpen) return;
      }

      isInitialVideoLoading = false;
      setState(() {});
    }

    _showEditorSheet(
      context: context,
      heightFactor: _kBigSheetHeightFactor,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            if (selectedTab == 0 && !backgroundRequestStarted) {
              backgroundRequestStarted = true;
              Future.microtask(() async {
                await provider.fetchBackgroundAssets(searchQuery);
                if (sheetOpen) {
                  isInitialBackgroundLoading = false;
                  setSheetState(() {});
                }
              });
            }

            if (selectedTab == 1 && !videoRequestStarted) {
              videoRequestStarted = true;
              Future.microtask(() => loadInitialVideos(setSheetState));
            }

            Widget searchBox({required bool forVideos}) {
              final controller = forVideos
                  ? videoSearchController
                  : searchController;
              return Container(
                height: 42,
                decoration: _premiumSearchBox(isDark),
                child: TextField(
                  controller: controller,
                  onSubmitted: (value) => forVideos
                      ? fetchVideos(value, setSheetState)
                      : fetchImages(value, setSheetState),
                  onChanged: (value) {
                    if (forVideos) {
                      videoSearchQuery = value;
                    } else {
                      searchQuery = value;
                    }
                    setSheetState(() {});
                  },
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    color: isDark ? Colors.white : const Color(0xFF222222),
                  ),
                  decoration: InputDecoration(
                    hintText: forVideos
                        ? 'Search background videos...'
                        : 'Search background...',
                    hintStyle: TextStyle(
                      color: isDark ? Colors.white54 : const Color(0xFF8A8A8A),
                      fontSize: AppFontSize.fontSize13,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        Icons.search_rounded,
                        size: 21,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF444444),
                      ),
                      onPressed: () => forVideos
                          ? fetchVideos(controller.text, setSheetState)
                          : fetchImages(controller.text, setSheetState),
                    ),
                  ),
                ),
              );
            }

            Widget chip(String title) {
              final selected = searchQuery.toLowerCase() == title.toLowerCase();
              return GestureDetector(
                onTap: () {
                  searchController.text = title;
                  fetchImages(title, setSheetState);
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: _premiumChip(selected, isDark),
 child: AppText(
 title,
 style: _premiumChipText(selected, isDark),
                  ),
                ),
              );
            }

            Widget videoChip(String title) {
              final selected =
                  videoSearchQuery.toLowerCase() == title.toLowerCase();
              return GestureDetector(
                onTap: () {
                  videoSearchController.text = title;
                  fetchVideos(title, setSheetState);
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: _premiumChip(selected, isDark),
 child: AppText(
 title,
 style: _premiumChipText(selected, isDark),
                  ),
                ),
              );
            }

            Widget imageCard(String url, double height) {
              return GestureDetector(
                onTap: () async {
                  final replaced = await _confirmReplaceBackground(
                    context,
                    provider,
                    url,
                  );
                },
                child: Container(
                  height: height,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF24262B)
                        : const Color(0xFFF5F5F5),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: CachedNetworkImage(
                    imageUrl: url,
                    memCacheWidth: 800,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                    placeholder: (context, url) {
                      return const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    },
                  ),
                ),
              );
            }

            Widget imageResults() {
              if (provider.isBackgroundLoading || isInitialBackgroundLoading) {
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              }

              final items = provider.backgroundAssets
                  .where((u) {
                    final uri = Uri.tryParse(u);
                    return uri != null &&
                        (uri.scheme == 'http' || uri.scheme == 'https');
                  })
                  .take(24)
                  .toList();
              if (items.isEmpty) {
                return Center(
                  child: AppText(
                    'No backgrounds found',
                    style: TextStyle(
                      color: isDark ? Colors.white54 : Colors.grey,
                      fontSize: AppFontSize.fontSize13,
                    ),
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 20),
                itemCount: (items.length / 2).ceil(),
                itemBuilder: (_, rowIndex) {
                  final leftIndex = rowIndex * 2;
                  final rightIndex = leftIndex + 1;
                  final rowHeight = rowIndex % 3 == 0
                      ? 170.0
                      : rowIndex % 3 == 1
                      ? 118.0
                      : 145.0;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: imageCard(items[leftIndex], rowHeight)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: rightIndex < items.length
                              ? imageCard(
                                  items[rightIndex],
                                  rowHeight * (rowIndex.isEven ? .78 : 1.18),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  );
                },
              );
            }

            Widget colorsView() {
              final bgc = provider.backgroundColor;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                child: CanvaColorPanel(
                  initial: bgc.a == 0 ? Colors.white : bgc,
                  isDark: isDark,
                  captureCanvas: _captureCanvasForPicker,
                  // Live: the page background follows the picker.
                  onChanged: (c) => provider.setBackgroundColor(c),
                ),
              );
            }

            Widget videosView() {
              if (provider.isVideosLoading || isInitialVideoLoading) {
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              }

              final assets = provider.pexelsVideoAssets;
              if (assets.isEmpty) {
                return const Center(
                  child: AppText(
                    'No videos found',
                    style: TextStyle(color: Colors.grey),
                  ),
                );
              }

              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 20),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.35,
                ),
                itemCount: assets.length,
                itemBuilder: (_, index) {
                  final asset = assets[index];
                  return GestureDetector(
                    onTap: () async {
                      final replace = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const AppText('Replace Background?'),
                          content: const AppText(
                            'The current background will be replaced with this video.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              child: const AppText('CANCEL'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red,
                              ),
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                              child: const AppText('REPLACE'),
                            ),
                          ],
                        ),
                      );
                      if (replace == true) {
                        final canvasSize = Size(
                          provider.canvasWidth > 0
                              ? provider.canvasWidth
                              : 1080.0,
                          provider.canvasHeight > 0
                              ? provider.canvasHeight
                              : 1080.0,
                        );
                        final sourceSize = await _resolveNetworkVideoSize(
                          asset.videoUrl,
                        );
                        provider.setBackgroundVideo(
                          asset.videoUrl,
                          canvasWidth: canvasSize.width,
                          canvasHeight: canvasSize.height,
                          sourceWidth: sourceSize?.width,
                          sourceHeight: sourceSize?.height,
                        );
                        provider.clearSelection();
                        if (mounted) setState(() {});
                      }
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF24262B)
                            : const Color(0xFFF4F4F4),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (asset.thumbnailUrl != null)
                            CachedNetworkImage(
                              imageUrl: asset.thumbnailUrl!,
                              memCacheWidth: 800,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                          Container(color: Colors.black26),
                          const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              size: 42,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            }

            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF17191E) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    _premiumHeader(
              title: 'Background',
              isDark: isDark,
              onClose: () {
                sheetOpen = false;
                Navigator.pop(modalContext);
              },
            ),
            _premiumTabs(isDark, [
_backgroundTab(
                              title: 'IMAGES',
                              selected: selectedTab == 0,
                              onTap: () => setSheetState(() => selectedTab = 0),
                            ),
_backgroundTab(
                              title: 'VIDEOS',
                              selected: selectedTab == 1,
                              onTap: () => setSheetState(() => selectedTab = 1),
                            ),
_backgroundTab(
                              title: 'COLORS',
                              selected: selectedTab == 2,
                              onTap: () => setSheetState(() => selectedTab = 2),
                            ),
_backgroundTab(
                              title: 'GRADIENTS',
                              selected: selectedTab == 3,
                              onTap: () => setSheetState(() => selectedTab = 3),
                            ),
]),
            const SizedBox(height: 10),
            if (selectedTab == 0) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                        child: searchBox(forVideos: false),
                      ),
                      SizedBox(
                        height: 38,
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          scrollDirection: Axis.horizontal,
                          children: chips.map(chip).toList(),
                        ),
                      ),
                    ] else if (selectedTab == 1) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                        child: searchBox(forVideos: true),
                      ),
                      SizedBox(
                        height: 38,
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          scrollDirection: Axis.horizontal,
                          children: videoChips.map(videoChip).toList(),
                        ),
                      ),
                    ],

                    Expanded(
                      child: selectedTab == 0
                          ? imageResults()
                          : selectedTab == 1
                          ? videosView()
                          : selectedTab == 2
                          ? colorsView()
                          : _BackgroundGradientPanel(
                              provider: provider,
                              isDark: isDark,
                              captureCanvas: _captureCanvasForPicker,
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      sheetOpen = false;
      searchController.dispose();
      videoSearchController.dispose();
    });
  }

  Widget _backgroundTab({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            gradient: selected ? _kBrandGradient : null,
            borderRadius: BorderRadius.circular(11),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AppText(
              title,
              style: TextStyle(
                fontSize: AppFontSize.fontSize12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF8A8D96),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Plan was bought while this editor is still open (stack not cleared):
  /// ask the template API again so the watermark + download lock go away.
  void _onSubscriptionChangedInEditor() {
    if (!mounted) return;
    _wmLog('LOCK subscription changed -> refreshing lock');
    unawaited(_refreshLockNow());
  }

  // Guide (grid) lines are shown only while a finger is on the screen.
  final Set<int> _fingers = <int>{};
  final ValueNotifier<bool> _touching = ValueNotifier<bool>(false);

  void _trackFingers(PointerEvent e) {
    if (e is PointerDownEvent) {
      _fingers.add(e.pointer);
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _fingers.remove(e.pointer);
    } else {
      return;
    }
    _touching.value = _fingers.isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_trackFingers);
    // Color picker sheet also moves the editor up, like the other sheets.
    canvaSheetWrapper = (child) =>
        _SheetReporter(origin: _colorOrigin, child: child);

    SubscriptionRefresh.instance.addListener(_onSubscriptionChangedInEditor);

    _musicPositionSubscription = _musicPlayer.onPositionChanged.listen((
      position,
    ) {
      if (!mounted) return;
      context.read<EditorProvider>().setMusicPosition(position);
    });

    _musicDurationSubscription = _musicPlayer.onDurationChanged.listen((
      duration,
    ) {
      if (!mounted) return;
      context.read<EditorProvider>().setMusicDuration(duration);
    });

    _musicCompleteSubscription = _musicPlayer.onPlayerComplete.listen((_) {
      if (!mounted) return;
      final provider = context.read<EditorProvider>();
      provider.setMusicPlaying(false);
      provider.setMusicPosition(Duration.zero);
    });

    // Single source of truth for the play/pause icon: the real player state.
    _musicStateSubscription = _musicPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      context.read<EditorProvider>().setMusicPlaying(
        state == PlayerState.playing,
      );
    });
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_trackFingers);
    _ai.dispose();
    _touching.dispose();
    _swipe.dispose();
    SubscriptionRefresh.instance.removeListener(_onSubscriptionChangedInEditor);
    _projectSaveTimer?.cancel();

    // Final save when the editor closes. dispose() must be synchronous: no
    // await, no setState, no context. Anything pending in the 500 ms debounce
    // (e.g. a mask applied right before pressing back) is flushed here.
    final editor = _editorRef;
    final project = _projectRef;
    if (editor != null && _projectSaveListenerAttached) {
      editor.removeListener(_onEditorChangedForProjectSave);
      ActiveBrandFrame.instance.removeListener(
        _onBrandFrameChangedForProjectSave,
      );
      _projectSaveListenerAttached = false;
    }
    if (_projectAutoSaveReady && editor != null && project != null) {
      try {
        final uid = project.projectUid?.trim() ?? '';
        if (uid.isNotEmpty) {
          final content = jsonEncode(_projectJson(editor));
          if (_projectSignature(editor, content) != _lastSavedProjectContent) {
            TemplateEditScreen.exitSave = ProjectRepository.instance
                .updateProject(
                  projectUid: uid,
                  name:
                      _customProjectName ??
                      project.projectName ??
                      'Untitled design',
                  content: content,
                );
          }
        }
      } catch (e, st) {
        debugPrintStack(stackTrace: st);
      }
    }

    disposePreloadedEditorVideos();
    _musicPositionSubscription?.cancel();
    _musicDurationSubscription?.cancel();
    _musicCompleteSubscription?.cancel();
    _musicStateSubscription?.cancel();
    _musicPlayer.dispose();
    _zoomH.dispose();
    _zoomV.dispose();
    super.dispose();
  }

  bool _isCapturingThumbnail = false;

  // ---------------- EDITOR OPEN: WAIT FOR ALL IMAGES ----------------
  // The canvas is only shown once the template/project is imported AND every
  // image on it is downloaded + decoded, so it opens fully drawn instead of
  // images popping in one by one.
  bool _initDone = false;
  bool _assetsReady = false;
  int _assetsTotal = 0;
  int _assetsLoaded = 0;

  static final RegExp _rasterUrl = RegExp(
    r'\.(png|jpe?g|webp|gif)(\?.*)?$',
    caseSensitive: false,
  );

  bool _assetsPreloading = false;
  final Set<String> _preloadedSources = <String>{};
  final Set<String> _preloadedMasks = <String>{};
  final Set<String> _preloadedFontKeys = <String>{};

  /// Starts downloading the Google Font of every text layer and waits until
  /// all of them are ready. Text is measured with the real font from the very
  /// first frame, so a word never wraps ("SAL" / "E") because the box was
  /// measured with the narrower fallback font.
  Future<void> _preloadFonts(EditorProvider provider) async {
    try {
      var any = false;
      for (final it in provider.allPageItems) {
        if (!EditableItemWidget.isTextType(it.type)) continue;
        final key = '${it.id}|${it.fontFamily}';
        if (!_preloadedFontKeys.add(key)) continue;
        // Building the style is what makes google_fonts start the download.
        EditableItemWidget.buildTextStyle(it, provider);
        any = true;
      }
      if (any) {
        await GoogleFonts.pendingFonts().timeout(const Duration(seconds: 20));
      }
    } catch (_) {}
  }

  static bool _isSvgUrl(String src) {
    final clean = src.toLowerCase().split('?').first.split('#').first;
    return clean.endsWith('.svg') || clean.endsWith('.svgz');
  }

  /// Everything the editor shows that is not loaded yet. Pictures of ALL pages
  /// (so changing page never pops images in), videos of the open page only
  /// (each initialised video holds a native player).
  /// Result: source -> 'image' | 'raster' | 'svgurl' | 'video'.
  Map<String, String> _collectPreloadSources(EditorProvider provider) {
    final out = <String, String>{};
    for (final it in provider.allPageItems) {
      final type = (it.type ?? '').trim().toLowerCase();
      final src = (it.contentUrl ?? '').trim();
      if (src.isEmpty || type == 'video') continue;
      if (_preloadedSources.contains(src)) continue;
      final isHttp = src.startsWith('http://') || src.startsWith('https://');
      if (_isSvgUrl(src)) {
        // Rendered through the cached fallback loader (editable.dart).
        if (isHttp && type == 'image') out[src] = 'svgurl';
        continue;
      }
      if (type == 'image') {
        out[src] = 'image';
      } else if (_rasterUrl.hasMatch(src) ||
          provider.isCanvasBackgroundItem(it)) {
        // svg_group / svg_element rasters, page background (any item type).
        out[src] = 'raster';
      }
    }
    for (final it in provider.items) {
      if ((it.type ?? '').trim().toLowerCase() != 'video') continue;
      final src = (it.contentUrl ?? '').trim();
      if (!src.startsWith('http') || _preloadedSources.contains(src)) continue;
      out[src] = 'video';
    }
    return out;
  }

  Future<void> _preloadCanvasAssets() async {
    if (_assetsPreloading || !mounted) return;
    _assetsPreloading = true;
    try {
      // Decoded pictures must stay in memory until the canvas has used them
      // (the default 100 MB cache would evict big backgrounds again).
      final imageCache = PaintingBinding.instance.imageCache;
      if (imageCache.maximumSizeBytes < 256 * 1024 * 1024) {
        imageCache.maximumSizeBytes = 256 * 1024 * 1024;
      }
      final provider = context.read<EditorProvider>();
      // Items can still arrive while we download (brand frame, project
      // create, other pages): keep going until nothing new is left.
      for (var pass = 0; pass < 6 && mounted; pass++) {
        await _preloadFonts(provider);
        if (!mounted) break;
        final fresh = _collectPreloadSources(provider);
        final maskSources = <String>{};
        for (final it in provider.allPageItems) {
          final m = provider.imageMaskUrl(it.id ?? '')?.trim() ?? '';
          if (m.isNotEmpty && _preloadedMasks.add(m)) maskSources.add(m);
        }
        if (fresh.isEmpty && maskSources.isEmpty) break;
        _preloadedSources.addAll(fresh.keys);
        if (mounted) setState(() => _assetsTotal += fresh.length);

        await Future.wait(
          fresh.entries.map((e) async {
            final src = e.key;
            final kind = e.value;
            try {
              if (!mounted) return;
              if (kind == 'video') {
                await preloadEditorVideo(src);
              } else if (kind == 'svgurl') {
                await preloadFallbackImage(
                  src,
                ).timeout(const Duration(seconds: 20));
              } else {
                // Same provider the canvas uses (Image.network ->
                // NetworkImage), otherwise the canvas downloads it again.
                final ImageProvider p =
                    (src.startsWith('http://') || src.startsWith('https://'))
                    ? NetworkImage(src)
                    : FileImage(
                        File(
                          src.startsWith('file://')
                              ? src.replaceFirst('file://', '')
                              : src,
                        ),
                      );
                await precacheImage(
                  p,
                  context,
                  onError: (_, __) {},
                ).timeout(const Duration(seconds: 25), onTimeout: () {});
                // Alpha mask: until it is ready a canvas-sized picture is
                // treated as a normal layer and would change role
                // (background <-> image) after the editor is visible.
                if (kind == 'image') {
                  await ItemAlphaCache.ensureLoaded(
                    src,
                  ).timeout(const Duration(seconds: 10));
                }
              }
            } catch (_) {}
            if (mounted) setState(() => _assetsLoaded++);
          }),
        );
        await Future.wait(
          maskSources.map(
            (u) => ItemMaskCache.load(u).then<void>((_) {}, onError: (_) {}),
          ),
        );
      }
    } catch (_) {}
    _assetsPreloading = false;
    // Only open the editor once the design is imported (_initDone) AND the
    // last pass found nothing left to download.
    if (mounted && _initDone && !_assetsReady) {
      setState(() => _assetsReady = true);
    }
  }

  Widget _buildEditorLoader(bool isDark) {
    final total = _assetsTotal;
    final done = _assetsLoaded.clamp(0, total == 0 ? 0 : total);
    final String label = total == 0
        ? 'Preparing editor...'
        : 'Hang tight,magic in progress...';
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Lottie.asset(
              'assets/lottie/rocket-fire.json',
              width: 120,
              height: 120,
              fit: BoxFit.contain,
              repeat: true,
            ),
            const SizedBox(height: 12),

            AppText(
              label,
              style: TextStyle(
                fontSize: AppFontSize.fontSize14,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            if (total > 0) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: 180,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    value: done / total,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------- PINCH-ZOOM OF THE SELECTED ELEMENT ----------------
  String _pinchId = '';
  double _pinchStartScale = 1.0;
  Offset _pinchStartCenter = Offset.zero; // canvas units
  Size _pinchBaseSize = const Size(1, 1); // un-scaled layout size

  EditorItem? _selectedZoomItem(EditorProvider provider) {
    final id = provider.selectedItemId;
    if (id == null) return null;
    for (final e in provider.items) {
      if (e.id == id) return _isCanvasBackground(e) ? null : e;
    }
    return null;
  }

  double _pinchStartRotation = 0.0;

  /// Snapshots the selected element so a two-finger gesture on it can resize
  /// (pinch) and rotate (twist) it around its own centre, like Canva.
  /// Returns false when nothing is selected or the element is locked.
  bool _beginItemPinch() {
    final provider = context.read<EditorProvider>();
    final item = _selectedZoomItem(provider);
    if (item == null || provider.isItemLocked(item.id ?? '')) {
      _pinchId = '';
      return false;
    }
    _pinchId = item.id ?? '';
    _pinchStartScale = item.scale.isFinite
        ? item.scale.clamp(0.01, 10.0).toDouble()
        : 1.0;
    _pinchStartRotation = item.rotation.isFinite ? item.rotation : 0.0;
    _pinchBaseSize = EditableItemWidget.isTextType(item.type)
        ? EditableItemWidget.measureTextBox(item, provider)
        : Size(math.max(1.0, item.width), math.max(1.0, item.height));
    // Visual centre stays put while the element grows / shrinks.
    _pinchStartCenter =
        item.position +
        Offset(_pinchBaseSize.width, _pinchBaseSize.height) *
            (_pinchStartScale / 2);
    return true;
  }

  void _updateItemPinch(ScaleUpdateDetails d) {
    if (_pinchId.isEmpty) return;
    final provider = context.read<EditorProvider>();
    final newScale = (_pinchStartScale * d.scale).clamp(0.02, 10.0).toDouble();
    final half =
        Offset(_pinchBaseSize.width, _pinchBaseSize.height) * (newScale / 2);
    provider.updateItemTransform(
      _pinchId,
      scale: newScale,
      rotation: _snapAngle(_pinchStartRotation + d.rotation),
      position: _pinchStartCenter - half,
      clampToFrame: false,
    );
  }

  void _endItemPinch() {
    if (_pinchId.isEmpty) return;
    context.read<EditorProvider>().commitTransform();
    _pinchId = '';
  }

  /// Magnetic snap to 0 / 90 / 180 / 270 degrees while twisting.
  double _snapAngle(double a) {
    const step = math.pi / 2;
    const tolerance = 0.06; // ~3.5 degrees
    final n = (a / step).roundToDouble();
    return (a - n * step).abs() < tolerance ? n * step : a;
  }

  /// Two fingers on the canvas pinch-zoom ONLY the selected element.
  /// One-finger gestures (move / resize / rotate) are untouched.
  // ---------------- CANVAS ZOOM (precise editing of small items) ----------------
  // The canvas is laid out at (fit size * zoom) inside a two-axis scroll view.
  // Because the zoom changes the real layout size (not a Transform), every
  // existing gesture/overlay calculation (which divides by scaleX/scaleY)
  // stays correct, and handles keep their normal on-screen size.
  bool _zoomModeOn = false;

  // While a bottom sheet (e.g. text FORMAT) is open, the canvas is lifted so
  // the selected item stays visible above the sheet.
  double _sheetLift = 0.0;
  final GlobalKey _vpKey = GlobalKey();

  void _setSheetLift(double v) {
    if (!mounted) return;
    if ((v - _sheetLift).abs() < 0.5) return;
    setState(() => _sheetLift = v);
  }

  /// "Hand" tool while zoomed in: one finger always pans the screen, objects
  /// are never moved / resized / rotated. Tapping an object still selects it.
  bool _panMode = false;
  double _canvasZoom = 1.0;
  double _zoomOffH = 0.0;
  double _zoomOffV = 0.0;
  Size _zoomViewSize = Size.zero;
  Size _zoomFit = Size.zero;
  Size _zoomCanvasLogical = const Size(1080, 1080);
  final ScrollController _zoomH = ScrollController();
  final ScrollController _zoomV = ScrollController();
  static const double _zoomMax = 4.0;
  // Breathing room around the page so edge handles stay visible / tappable.
  static const double _zoomPad = 28.0;
  static const List<double> _zoomLevels = <double>[1.0, 1.5, 2.0, 3.0, 4.0];
  double _zoomGestureStart = 1.0;
  Offset _zoomGestureFrac = Offset.zero;

  /// Where the canvas starts inside the scrolled content (it is centred when
  /// smaller than the viewport, plus 16px padding).
  double _zoomOrigin(double canvasLen, double viewLen) =>
      (math.max(viewLen, canvasLen + _zoomPad * 2) -
              (canvasLen + _zoomPad * 2)) /
          2 +
      _zoomPad;

  /// Fraction (0..1 over the canvas) that sits under [viewPoint].
  Offset _zoomFracAt(Offset viewPoint, double zoom) {
    final cw = _zoomFit.width * zoom;
    final ch = _zoomFit.height * zoom;
    return Offset(
      (_zoomOffH + viewPoint.dx - _zoomOrigin(cw, _zoomViewSize.width)) / cw,
      (_zoomOffV + viewPoint.dy - _zoomOrigin(ch, _zoomViewSize.height)) / ch,
    );
  }

  /// Sets the zoom so that canvas fraction [frac] ends up under [viewPoint].
  void _applyZoom(double zoom, Offset frac, Offset viewPoint) {
    if (_zoomFit.isEmpty || _zoomViewSize.isEmpty) return;
    final z = zoom.clamp(1.0, _zoomMax).toDouble();
    final vw = _zoomViewSize.width, vh = _zoomViewSize.height;
    final cw = _zoomFit.width * z, ch = _zoomFit.height * z;
    final maxH = math.max(0.0, math.max(vw, cw + _zoomPad * 2) - vw);
    final maxV = math.max(0.0, math.max(vh, ch + _zoomPad * 2) - vh);
    final h = (_zoomOrigin(cw, vw) + frac.dx * cw - viewPoint.dx)
        .clamp(0.0, maxH)
        .toDouble();
    final v = (_zoomOrigin(ch, vh) + frac.dy * ch - viewPoint.dy)
        .clamp(0.0, maxV)
        .toDouble();
    setState(() {
      _canvasZoom = z;
      _zoomOffH = h;
      _zoomOffV = v;
      if (z > 1.001) _zoomModeOn = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncZoomOffsets());
  }

  /// Pushes the wanted offsets into the scroll controllers (after layout).
  void _syncZoomOffsets() {
    if (!mounted) return;
    void sync(ScrollController c, double want) {
      if (!c.hasClients) return;
      final p = c.position;
      final t = want.clamp(0.0, p.maxScrollExtent).toDouble();
      if ((p.pixels - t).abs() > 0.5) c.jumpTo(t);
    }

    sync(_zoomH, _zoomOffH);
    sync(_zoomV, _zoomOffV);
  }

  /// Canvas fraction to zoom around: the selected item's centre when there is
  /// one, otherwise the middle of what is currently on screen.
  Offset _zoomAnchorFrac(EditorProvider p) {
    final id = p.selectedItemId;
    if (id != null) {
      for (final e in p.items) {
        if (e.id != id || _isCanvasBackground(e)) continue;
        final base = EditableItemWidget.isTextType(e.type)
            ? EditableItemWidget.measureTextBox(e, p)
            : Size(math.max(1.0, e.width), math.max(1.0, e.height));
        final sc = e.scale.isFinite
            ? e.scale.clamp(0.01, 10.0).toDouble()
            : 1.0;
        final c =
            e.position + Offset(base.width * sc / 2, base.height * sc / 2);
        return Offset(
          c.dx / _zoomCanvasLogical.width,
          c.dy / _zoomCanvasLogical.height,
        );
      }
    }
    return _zoomFracAt(
      Offset(_zoomViewSize.width / 2, _zoomViewSize.height / 2),
      _canvasZoom,
    );
  }

  void _stepZoom(EditorProvider p, int dir) {
    final cur = _canvasZoom;
    final next = dir > 0
        ? _zoomLevels.firstWhere((l) => l > cur + 0.01, orElse: () => _zoomMax)
        : _zoomLevels.lastWhere((l) => l < cur - 0.01, orElse: () => 1.0);
    _applyZoom(
      next,
      _zoomAnchorFrac(p),
      Offset(_zoomViewSize.width / 2, _zoomViewSize.height / 2),
    );
  }

  bool _gestureOnItem = false;
  // After lifting a finger from an element pinch the rest of that gesture is
  // ignored, so the canvas does not suddenly start panning.
  bool _gestureSuppressed = false;

  /// True when [viewPoint] (viewport coordinates) is on / right next to the
  /// selected element.
  bool _isOverSelectedItem(Offset viewPoint) {
    final provider = context.read<EditorProvider>();
    final item = _selectedZoomItem(provider);
    if (item == null || _zoomFit.isEmpty) return false;

    final frac = _zoomFracAt(viewPoint, _canvasZoom);
    final point = Offset(
      frac.dx * _zoomCanvasLogical.width,
      frac.dy * _zoomCanvasLogical.height,
    );

    // Finger slack: 28 screen px, converted to canvas units.
    final unitsPerPx =
        _zoomCanvasLogical.width / (_zoomFit.width * _canvasZoom);
    final pad = 28.0 * unitsPerPx;

    final sc = item.scale.isFinite && item.scale.abs() > 0
        ? item.scale.clamp(0.01, 10.0).toDouble()
        : 1.0;
    final body = EditableItemWidget.isTextType(item.type)
        ? EditableItemWidget.measureTextBox(item, provider)
        : Size(math.max(1.0, item.width), math.max(1.0, item.height));
    final centre = Offset(body.width / 2, body.height / 2);
    final rel = (point - item.position) / sc - centre;
    final a = -(item.rotation.isFinite ? item.rotation : 0.0);
    final local =
        Offset(
          rel.dx * math.cos(a) - rel.dy * math.sin(a),
          rel.dx * math.sin(a) + rel.dy * math.cos(a),
        ) +
        centre;
    return Rect.fromLTWH(
      0,
      0,
      body.width,
      body.height,
    ).inflate(pad / sc).contains(local);
  }

  // ScaleGestureRecognizer calls onEnd + onStart again whenever a finger is
  // added or lifted, so every start re-decides what the gesture targets.
  void _onCanvasGestureStart(ScaleStartDetails d) {
    if (_gestureSuppressed) return;
    // Canva behaviour (same in normal and zoomed mode):
    //  * two fingers on the SELECTED object      -> resize / rotate only it
    //  * two fingers anywhere else               -> zoom the whole canvas; the
    //    selection never changes and no other object gets selected
    var targetsItem = false;
    if (!_panMode && d.pointerCount >= 2) {
      final provider = context.read<EditorProvider>();
      final zoomed = _canvasZoom > 1.05;
      targetsItem = _isOverSelectedItem(d.localFocalPoint);

      // Never trap the user: when zoomed in and the selected object fills
      // most of the screen, a pinch on it must still zoom the canvas OUT.
      if (targetsItem && zoomed) {
        final sel = _selectedZoomItem(provider);
        if (sel != null) {
          final body = EditableItemWidget.isTextType(sel.type)
              ? EditableItemWidget.measureTextBox(sel, provider)
              : Size(math.max(1.0, sel.width), math.max(1.0, sel.height));
          final sc = sel.scale.isFinite
              ? sel.scale.clamp(0.01, 10.0).toDouble()
              : 1.0;
          final px = _zoomFit.width * _canvasZoom / _zoomCanvasLogical.width;
          if (body.width * sc * px > _zoomViewSize.width * 0.7 ||
              body.height * sc * px > _zoomViewSize.height * 0.7) {
            targetsItem = false;
          }
        }
      }
    }
    _gestureOnItem = d.pointerCount >= 2 && targetsItem && _beginItemPinch();
    _zoomGestureStart = _canvasZoom;
    _zoomGestureFrac = _zoomFracAt(d.localFocalPoint, _canvasZoom);

    // Background selected + two fingers on the page (not on an object, page
    // not zoomed in): resize / pan the background image like Canva.
    _gestureOnBg = false;
    if (!_gestureOnItem &&
        !_panMode &&
        d.pointerCount >= 2 &&
        _canvasZoom <= 1.05) {
      final provider = context.read<EditorProvider>();
      final id = provider.selectedItemId;
      if (id != null) {
        for (final e in provider.items) {
          if (e.id == id && provider.isCanvasBackgroundItem(e)) {
            _gestureOnBg = true;
            _bgId = id;
            _bgStartScale = e.scale.isFinite ? e.scale : 1.0;
            _bgStartPos = e.position;
            break;
          }
        }
      }
    }
  }

  bool _gestureOnBg = false;
  String _bgId = '';
  double _bgStartScale = 1.0;
  Offset _bgStartPos = Offset.zero;

  void _updateBackgroundPinch(ScaleUpdateDetails d) {
    final provider = context.read<EditorProvider>();
    final cw = _zoomCanvasLogical.width, ch = _zoomCanvasLogical.height;
    final ns = (_bgStartScale * d.scale).clamp(1.0, 10.0).toDouble();
    // Image point that was under the fingers at the start stays under them.
    final p0 = Offset(_zoomGestureFrac.dx * cw, _zoomGestureFrac.dy * ch);
    final u = (p0 - _bgStartPos) / _bgStartScale;
    final nowFrac = _zoomFracAt(d.localFocalPoint, _canvasZoom);
    final pNow = Offset(nowFrac.dx * cw, nowFrac.dy * ch);
    final raw = pNow - u * ns;
    provider.updateItemTransform(
      _bgId,
      scale: ns,
      position: Offset(
        raw.dx.clamp(cw * (1 - ns), 0.0).toDouble(),
        raw.dy.clamp(ch * (1 - ns), 0.0).toDouble(),
      ),
      clampToFrame: false,
    );
  }

  void _onCanvasGestureUpdate(ScaleUpdateDetails d) {
    if (_gestureSuppressed) return;
    if (_gestureOnItem) {
      _updateItemPinch(d);
      return;
    }
    if (_gestureOnBg) {
      _updateBackgroundPinch(d);
      return;
    }
    // Pinch = zoom around the fingers; moving the fingers = pan.
    _applyZoom(
      _zoomGestureStart * d.scale,
      _zoomGestureFrac,
      d.localFocalPoint,
    );
  }

  void _onCanvasGestureEnd(ScaleEndDetails d) {
    // A finger was lifted: re-decide on the next start.
    if (_gestureOnBg && d.pointerCount > 0) {
      _gestureOnBg = false;
      context.read<EditorProvider>().commitTransform();
    }
    if (_gestureOnItem) {
      _endItemPinch();
      _gestureOnItem = false;
      if (d.pointerCount > 0) _gestureSuppressed = true;
    }
  }

  /// A brand new touch sequence begins (first finger down): always start clean.
  void _onCanvasGestureFresh() {
    _gestureSuppressed = false;
    _gestureOnItem = false;
  }

  /// All fingers are up. ScaleGestureRecognizer does NOT always send a final
  /// onEnd(pointerCount: 0) (e.g. after one finger was lifted first), so the
  /// reset / clean-up must not depend on it.
  void _onCanvasGestureIdle() {
    if (_gestureOnItem) {
      _endItemPinch();
      _gestureOnItem = false;
    }
    if (_gestureOnBg) {
      _gestureOnBg = false;
      context.read<EditorProvider>().commitTransform();
    }
    _gestureSuppressed = false;
    if (!mounted) return;
    // Pinched back to "fit": leave zoom mode, like Canva.
    if (_zoomModeOn && _canvasZoom < 1.02) {
      setState(() {
        _zoomModeOn = false;
        _panMode = false;
        _canvasZoom = 1.0;
        _zoomOffH = 0.0;
        _zoomOffV = 0.0;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncZoomOffsets());
    }
  }

  // ---- Double-tap to zoom (Canva style) ----
  // Double-tap empty space: fit -> 200% around the finger, zoomed -> fit.
  // Detected with raw pointer events so a normal single tap is never delayed.
  int _dtPointers = 0;
  bool _dtMulti = false;
  Offset? _dtDownPos;
  int _dtDownMs = 0;
  Offset? _dtLastTapPos;
  int _dtLastTapMs = 0;

  void _dtDown(PointerDownEvent e) {
    _dtPointers++;
    if (_dtPointers > 1) {
      _dtMulti = true;
      _dtLastTapPos = null;
    } else {
      _dtMulti = false;
      _dtDownPos = e.localPosition;
      _dtDownMs = DateTime.now().millisecondsSinceEpoch;
    }
  }

  void _dtUp(PointerUpEvent e) {
    _dtPointers = math.max(0, _dtPointers - 1);
    if (_dtPointers > 0) return;
    final down = _dtDownPos;
    _dtDownPos = null;
    if (_dtMulti || down == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final quick =
        now - _dtDownMs < 250 && (e.localPosition - down).distance < 10;
    if (!quick) {
      _dtLastTapPos = null;
      return;
    }
    final last = _dtLastTapPos;
    if (last != null &&
        now - _dtLastTapMs < 320 &&
        (e.localPosition - last).distance < 40) {
      _dtLastTapPos = null;
      _onDoubleTapZoom(e.localPosition);
    } else {
      _dtLastTapPos = e.localPosition;
      _dtLastTapMs = now;
    }
  }

  void _dtCancel(PointerCancelEvent e) {
    _dtPointers = 0;
    _dtDownPos = null;
    _dtLastTapPos = null;
  }

  int _bgDoubleTapMs = 0;

  void _onDoubleTapZoom(Offset viewPoint) {
    if (_zoomFit.isEmpty || _zoomViewSize.isEmpty) return;
    // Double tap on the background selects it; it must not zoom the canvas.
    Future<void>.delayed(const Duration(milliseconds: 60), () {
      if (!mounted) return;
      if (DateTime.now().millisecondsSinceEpoch - _bgDoubleTapMs < 500) return;
      _doubleTapZoomNow(viewPoint);
    });
  }

  void _doubleTapZoomNow(Offset viewPoint) {
    if (_zoomFit.isEmpty || _zoomViewSize.isEmpty) return;
    // Double-tap on the selected item is left alone (e.g. edit text).
    if (_isOverSelectedItem(viewPoint)) return;
    if (_canvasZoom > 1.05) {
      _applyZoom(
        1.0,
        const Offset(0.5, 0.5),
        Offset(_zoomViewSize.width / 2, _zoomViewSize.height / 2),
      );
      setState(() {
        _zoomModeOn = false;
        _panMode = false;
      });
    } else {
      _applyZoom(2.0, _zoomFracAt(viewPoint, _canvasZoom), viewPoint);
    }
  }

  Widget _zoomViewport({
    required double aspectRatio,
    required Size canvasSize,
    required Widget canvas,
    Widget Function(double scaleX, double scaleY, Offset origin)?
    overlayBuilder,
  }) {
    return LayoutBuilder(
      builder: (context, c) {
        final vw = c.maxWidth, vh = c.maxHeight;
        final availW = math.max(1.0, vw - _zoomPad * 2);
        final availH = math.max(1.0, vh - _zoomPad * 2);
        final fitW = math.min(availW, availH * aspectRatio);
        final fitH = fitW / aspectRatio;
        _zoomViewSize = Size(vw, vh);
        _zoomFit = Size(fitW, fitH);
        _zoomCanvasLogical = canvasSize;

        // Never change the layout while saving / exporting: the capture is
        // normalised through pixelRatio instead, so the user's zoom and scroll
        // position stay exactly as they were (no zoom-out / zoom-in flicker).
        final z = _canvasZoom;
        final cw = fitW * z, ch = fitH * z;
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncZoomOffsets());

        final scroller = SizedBox(
          width: vw,
          height: vh,
          child: SingleChildScrollView(
            controller: _zoomV,
            physics: const NeverScrollableScrollPhysics(),
            child: SingleChildScrollView(
              controller: _zoomH,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: vw, minHeight: vh),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(_zoomPad),
                    child: SizedBox(
                      width: cw,
                      height: ch,
                      // Pan mode: objects are untouchable, so a tap can
                      // never select anything. Turn pan mode off to edit.
                      child: IgnorePointer(ignoring: _panMode, child: canvas),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // Selection box + handles are drawn in a viewport-sized layer on top
        // of the (clipped) canvas, so nothing is cut at the page edge and
        // handles outside the page can still be touched.
        Widget? overlay;
        if (overlayBuilder != null) {
          overlay = overlayBuilder(
            cw / canvasSize.width,
            ch / canvasSize.height,
            Offset(
              _zoomOrigin(cw, vw) - _zoomOffH,
              _zoomOrigin(ch, vh) - _zoomOffV,
            ),
          );
        }

        final layered = Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              // Tap on the grey area around the page = unselect.
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (_panMode) return;
                  context.read<EditorProvider>().clearSelection();
                },
                child: scroller,
              ),
            ),
            if (overlay != null)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: _panMode,
                  child: Stack(clipBehavior: Clip.none, children: [overlay]),
                ),
              ),
          ],
        );

        return RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          gestures: <Type, GestureRecognizerFactory>{
            _TwoFingerScaleRecognizer:
                GestureRecognizerFactoryWithHandlers<_TwoFingerScaleRecognizer>(
                  () => _TwoFingerScaleRecognizer(),
                  (r) {
                    r
                      // One finger pans the canvas only while it is zoomed in.
                      ..allowSinglePointer = _canvasZoom > 1.01
                      ..onStart = _onCanvasGestureStart
                      ..onUpdate = _onCanvasGestureUpdate
                      ..onEnd = _onCanvasGestureEnd
                      ..onFreshSequence = _onCanvasGestureFresh
                      ..onIdle = _onCanvasGestureIdle;
                  },
                ),
          },
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              _dtDown(e);
              _swipeDown(e);
            },
            onPointerMove: (e) {
              if (e.pointer != _swipePointer) return;
              _updateSwipe(context.read<EditorProvider>(), e.position);
            },
            onPointerUp: (e) {
              _dtUp(e);
              if (e.pointer != _swipePointer) return;
              _swipePointer = null;
              _endSwipe(context.read<EditorProvider>(), e.position);
            },
            onPointerCancel: (e) {
              _dtCancel(e);
              if (e.pointer != _swipePointer) return;
              _swipePointer = null;
              _cancelSwipe();
            },
            child: SizedBox(
              key: _vpKey,
              width: vw,
              height: vh,
              child: ClipRect(
                clipBehavior: _sheetLift > 0 ? Clip.hardEdge : Clip.none,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: _sheetLift),
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  builder: (_, v, child) =>
                      Transform.translate(offset: Offset(0, -v), child: child),
                  child: layered,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Selection box + handles of the selected (non-background) item.
  Widget _buildSelectionOverlay(
    EditorProvider provider,
    double scaleX,
    double scaleY,
    Offset origin,
    Size canvasSize,
  ) {
    if (provider.multiSelectMode) {
      return _buildMultiSelectHighlights(provider, scaleX, scaleY, origin);
    }
    final groupId = provider.selectedGroupId;
    if (groupId != null) {
      return _GroupSelectionOverlay(
        key: ValueKey('group_overlay_$groupId'),
        groupId: groupId,
        scaleX: scaleX,
        scaleY: scaleY,
        origin: origin,
      );
    }
    final id = provider.selectedItemId;
    if (id == null) return const SizedBox.shrink();
    EditorItem? selected;
    for (final e in provider.items) {
      if (e.id == id) {
        selected = e;
        break;
      }
    }
    if (selected == null) return const SizedBox.shrink();
    if (_isCanvasBackground(selected) ||
        provider.isCanvasBackgroundItem(selected)) {
      // Background selected: Canva-style purple frame exactly around the page.
      return Positioned(
        left: origin.dx,
        top: origin.dy,
        width: canvasSize.width * scaleX,
        height: canvasSize.height * scaleY,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF8B3DFF), width: 2.5),
            ),
          ),
        ),
      );
    }
    return _TransformSelectionOverlay(
      key: ValueKey('selection_overlay_${selected.id}'),
      item: selected,
      scaleX: scaleX,
      scaleY: scaleY,
      origin: origin,
      canvasWidth: canvasSize.width,
      canvasHeight: canvasSize.height,
      onLayer: () {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        _showLayerSheet(context, provider, selected!.id ?? '', isDark);
      },
      onMultiSelect: () => _toggleMultiSelectMode(provider),
    );
  }

  Widget _buildZoomControls(EditorProvider provider, bool isDark) {
    final bg = isDark ? const Color(0xFF2A2A2A) : Colors.white;
    final fg = isDark ? Colors.white : Colors.black87;

    Widget btn(
      IconData icon,
      String tip,
      VoidCallback onTap, {
      bool active = false,
    }) {
      return Semantics(
        label: tip,
        button: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? const Color(0xFFFFC107) : null,
            ),
            child: Icon(icon, size: 22, color: active ? Colors.black : fg),
          ),
        ),
      );
    }

    // Nothing to show: no empty pill on the canvas.
    if (!provider.multiSelectMode && provider.selectedItemId == null) {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: 12,
      bottom: 12,
      child: Material(
        elevation: 4,
        color: bg,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (provider.multiSelectMode)
                btn(
                  Icons.library_add_check_rounded,
                  'Exit multi-select',
                  () => _toggleMultiSelectMode(provider),
                  active: true,
                ),
              if (provider.enteredGroupId != null &&
                  provider.selectedItemId != null)
                btn(
                  Icons.grid_view_rounded,
                  'Back to group',
                  provider.selectEnteredGroup,
                ),
              if (provider.selectedItemId != null)
                btn(
                  Icons.highlight_off_rounded,
                  'Unselect',
                  () => provider.clearSelection(),
                ),
              // Zoom buttons removed: zoom is pinch-only (Canva style).
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EditorProvider>();
    final themeProvider = context.watch<CustomThemeProvider>();
    final isDark = themeProvider.isDarkMode;

    final saveIndicator = _projectSaveStatus.isEmpty
        ? const SizedBox.shrink()
        : AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Container(
              key: ValueKey(_projectSaveStatus),
              margin: const EdgeInsets.only(right: 12, top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF303030) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(blurRadius: 5, color: Color(0x22000000)),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_projectSaveStatus == 'Saving...')
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    )
                  else
                    Icon(
                      _projectSaveStatus == 'Saved'
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      size: 14,
                      color: _projectSaveStatus == 'Saved'
                          ? Colors.green
                          : Colors.red,
                    ),
                  const SizedBox(width: 5),
                  AppText(
                    _projectSaveStatus,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
          );
    final hasTemplateUid = (widget.templateUid?.trim() ?? '').isNotEmpty;

    final projectProvider = context.watch<ProjectProvider>();
    final hasProject = (projectProvider.projectUid?.trim() ?? '').isNotEmpty;
    final rawName =
        (_customProjectName ??
                projectProvider.projectName ??
                widget.projectName ??
                '')
            .trim();
    final projectTitle = rawName.isEmpty ? 'Untitled design' : rawName;

    if (_isOpeningProject && _projectOpenError != null) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
        appBar: AppBar(
          backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          elevation: 0,
          iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black),
        ),
        body: Center(
          child: AppText(
            _projectOpenError!,
            style: TextStyle(
              fontSize: AppFontSize.fontSize14,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
        ),
      );
    }
    if (_isOpeningProject && !_projectOpened) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
        body: const Center(child: CircularProgressIndicator(strokeWidth: 3)),
      );
    }

    if (hasTemplateUid &&
        !provider.isTemplateDetailLoading &&
        provider.templateDetailError != null) {
      return EmptyStateWidget(
        isDark: isDark,
        imagePath: 'assets/images/no_templates.png',
        title: 'No Templates Available',
        message:
            'We’re adding more templates for this category. '
            'Explore other categories to find the right design for your business.',
        primaryButtonText: 'GO BACK',
        secondaryButtonText: 'EXPLORE TEMPLATES',
        onPrimaryPressed: () {
          Navigator.pop(context);
        },
        onSecondaryPressed: () {
          Navigator.pop(context);
        },
      );
    }
    if (hasTemplateUid && provider.isTemplateDetailLoading) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 42,
                height: 42,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(height: 16),
              AppText(
                'Hang tight,magic in progress...',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      );
    }
    // Show the editor only when the design is imported and all its images
    // are downloaded.
    if (!_initDone || !_assetsReady) {
      return _buildEditorLoader(isDark);
    }

    final Size canvasSize = (hasTemplateUid || _isOpeningProject)
        ? Size(
            provider.canvasWidth > 0 ? provider.canvasWidth : 1080.0,
            provider.canvasHeight > 0 ? provider.canvasHeight : 1080.0,
          )
        : _getCanvasSize();

    final double aspectRatio = canvasSize.width / canvasSize.height;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF121212)
          : const Color(0xFFF0F2F5),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: _EditorEntrance(
          offset: const Offset(0, -56),
          delay: 0.2,
          child: AppBar(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 12,
        title: Row(
          children: [
            _editorToolbarButton(
              icon: Icons.arrow_back_rounded,
              backgroundColor: const Color(0xFFFFE3E5),
              iconColor: const Color(0xFFFF2938),
              tooltip: 'Back',
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(width: 8),
            // Meethi idam name ku; neelama irundha "..." aagum.
            Expanded(
              child: hasProject
                  ? _buildProjectNameLabel(projectTitle, isDark)
                  : const SizedBox.shrink(),
            ),
            const SizedBox(width: 8),
            // Dark = something to undo, faded = nothing to undo.
            _editorToolbarButton(
              icon: Icons.undo_rounded,
              backgroundColor: provider.canUndo
                  ? const Color(0xFFE0E0E0)
                  : const Color(0xFFF1F1F1),
              iconColor: provider.canUndo
                  ? Colors.black
                  : const Color(0xFFBDBDBD),
              tooltip: 'Undo',
              onPressed: provider.canUndo ? provider.undo : null,
            ),
            const SizedBox(width: 8),
            // Dark = something to redo, faded = nothing to redo.
            _editorToolbarButton(
              icon: Icons.redo_rounded,
              backgroundColor: provider.canRedo
                  ? const Color(0xFFE0E0E0)
                  : const Color(0xFFF1F1F1),
              iconColor: provider.canRedo
                  ? Colors.black
                  : const Color(0xFFBDBDBD),
              tooltip: 'Redo',
              onPressed: provider.canRedo ? provider.redo : null,
            ),
            const SizedBox(width: 8),
            _editorToolbarButton(
              icon: Icons.play_arrow_rounded,
              backgroundColor: const Color(0xFFE0E0E0),
              iconColor: const Color(0xFF555555),
              tooltip: 'Preview all animations',
              onPressed: () {
                // Play = replay EVERY animated item of the page, each with its
                // own delay (also while the ANIMATE panel is open).
                final animId = _animatePanelItemId;
                if (animId == null) provider.clearSelection();
                if (provider.previewAllAnimations()) return;
                if (animId != null) {
                  _toast('Select an animation first', ToastType.info);
                  return;
                }
                _showEditorPreview(context, provider, aspectRatio);
              },
            ),
            const SizedBox(width: 8),
            // Size & language: only for designs made from a template.
            if (_currentTemplateUid().isNotEmpty) ...[
              _editorToolbarButton(
                icon: Icons.aspect_ratio_rounded,
                backgroundColor: const Color(0xFFE0E0E0),
                iconColor: const Color(0xFF555555),
                tooltip: 'Size & language',
                onPressed: () =>
                    _showSizeLanguageSheet(this.context, provider, isDark),
              ),
              const SizedBox(width: 8),
            ],
            _editorToolbarButton(
              icon: Icons.file_download_outlined,
              backgroundColor: const Color(0xFFE0E0E0),
              iconColor: Colors.black,
              tooltip: 'Download',
              onPressed: () => CommonShareBottomSheet.show(
                context: context,
                isDark: isDark,
                showSocialShare: !_isDownloadLocked(provider), // premium-na hide
                onDownload: () => _showExportSheet(context, provider),
                onInstagram: () => _shareDesign(context, 'instagram'),
                onFacebook: () => _shareDesign(context, 'facebook'),
                onWhatsApp: () => _shareDesign(context, 'whatsapp'),
                onX: () => (),
                onLinkedIn: () => (),
                onPinterest: () => (),
                onBoost: () => (),
                onMessenger: () => (),
                onDrive: () => (),
                onCopyLink: () => (),
                onCaption: () => (),
                onSchedule: () => (),
              ),
            ),
          ],
        ),
      ),
        ),
      ),

      // Canvas zooms + fades in.
      body: _EditorEntrance(
        offset: const Offset(0, 24),
        beginScale: 0.88,
        delay: 0.08,
        child: _SheetAwareBody(
        canvas: Size(
          provider.canvasWidth > 0 ? provider.canvasWidth : 1080.0,
          provider.canvasHeight > 0 ? provider.canvasHeight : 1080.0,
        ),
        child: Stack(
        children: [
          _PageSlideIn(
            pageId: provider.pageIdAt(provider.currentPageIndex),
            direction: _pageSlideDir,
            child: ValueListenableBuilder<({double dx, bool animate})>(
            valueListenable: _swipe,
            builder: (context, swipe, child) => AnimatedContainer(
              duration: swipe.animate
                  ? const Duration(milliseconds: 200)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(swipe.dx, 0, 0),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _buildNeighbourPage(provider, -1),
                  Positioned.fill(child: child!),
                  _buildNeighbourPage(provider, 1),
                ],
              ),
            ),
            child: _zoomViewport(
            aspectRatio: aspectRatio,
            canvasSize: canvasSize,
            overlayBuilder: (sx, sy, origin) => Positioned.fill(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _touching,
                        builder: (context, touching, _) {
                          // Finger lifted / not moving anything: no lines.
                          final show = touching && provider.isTransforming;
                          return CustomPaint(
                            painter: _GuidePainter(
                              x: show ? provider.guideX : null,
                              y: show ? provider.guideY : null,
                              scaleX: sx,
                              scaleY: sy,
                              origin: origin,
                              canvasSize: canvasSize,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  _buildSelectionOverlay(provider, sx, sy, origin, canvasSize),
                ],
              ),
            ),
            canvas: RepaintBoundary(
              key: _canvasKey,
              // Phone font size / display size settings must not change the
              // poster text. Text is measured at scale 1.0, so render at 1.0.
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.noScaling,
                  boldText: false,
                ),
                child: AspectRatio(
                aspectRatio: aspectRatio,
                child: Container(
                  decoration: BoxDecoration(color: provider.backgroundColor),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double scaleX =
                          constraints.maxWidth / canvasSize.width;
                      final double scaleY =
                          constraints.maxHeight / canvasSize.height;

                      final backgroundItems = provider.items
                          .where(_isCanvasBackground)
                          .toList();

                      return Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerCancel: (_) {
                          _canvasPointers = 0;
                          _canvasMultiTouch = false;
                          _tapDownPos = null;
                        },
                        onPointerDown: (e) {
                          _canvasPointers++;
                          if (_canvasPointers > 1) _canvasMultiTouch = true;
                          _tapDownPos = e.localPosition;
                          _tapDownMs = DateTime.now().millisecondsSinceEpoch;
                          _tapSelectedByCanvas = false;
                        },
                        onPointerUp: (e) {
                          final down = _tapDownPos;
                          _tapDownPos = null;
                          final multiTouch = _canvasMultiTouch;
                          if (_canvasPointers > 0) _canvasPointers--;
                          if (_canvasPointers == 0) _canvasMultiTouch = false;
                          if (down == null) return;
                          final idle =
                              !multiTouch &&
                              provider.selectedItemId == null &&
                              !provider.multiSelectMode &&
                              _canvasZoom <= 1.01;
                          // A swipe is not a tap (the editor area listener
                          // turns the page).
                          if (_swiping) return;
                          final quick =
                              DateTime.now().millisecondsSinceEpoch -
                                  _tapDownMs <
                              400;
                          if (!quick ||
                              (e.localPosition - down).distance > 10) {
                            return;
                          }
                          final dbgPt = Offset(
                            e.localPosition.dx / scaleX,
                            e.localPosition.dy / scaleY,
                          );
                          _lastTapCanvasPos = dbgPt;
                          final id = _pickItemAt(provider, dbgPt);
                          if (id == null) {
                            // Blank page tap = show / hide the page pill.
                            if (idle) {
                              setState(() => _pageBarOpen = !_pageBarOpen);
                            }
                            return;
                          }
                          if (_pageBarOpen) {
                            setState(() => _pageBarOpen = false);
                          }
                          _tapSelectedByCanvas = true;
                          // Multi-select: a tap toggles the item in the group.
                          if (provider.multiSelectMode) {
                            provider.toggleMultiSelect(id);
                            if (_grpType != ItemAnimationType.none &&
                                provider.isMultiSelected(id)) {
                              _applyGroupAnimation(provider, preview: false);
                            }
                            return;
                          }
                          if (provider.selectedItemId != id) {
                            final it = provider.items.firstWhere(
                              (x) => x.id == id,
                            );
                            provider.setSelectedItem(it.type, it.id);
                          }
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (_tapSelectedByCanvas) {
                              _tapSelectedByCanvas = false;
                              return;
                            }
                            provider.clearSelection();
                          },
                          child: ClipRect(
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      // A transparent colour would hide the
                                      // gradient too, so send only one of them.
                                      color:
                                          provider.importedBackgroundGradient ==
                                              null
                                          ? provider.backgroundColor
                                          : null,
                                      gradient:
                                          provider.importedBackgroundGradient,
                                    ),
                                  ),
                                ),

                                if (backgroundItems.isNotEmpty)
                                  _InteractiveBackgroundLayer(
                                    key: ValueKey(backgroundItems.first.id),
                                    // Zoomed in: one finger pans the canvas,
                                    // it must not drag the background.
                                    // Canva style: the background only reacts
                                    // once it was selected with a double tap.
                                    gesturesEnabled:
                                        _canvasZoom <= 1.01 &&
                                        !provider.multiSelectMode,
                                    isSelected:
                                        provider.selectedItemId ==
                                        backgroundItems.first.id,
                                    onDoubleTapped: () => _bgDoubleTapMs =
                                        DateTime.now().millisecondsSinceEpoch,
                                    onTapOutside: () {
                                      if (provider.multiSelectMode) return;
                                      // The canvas Listener already selected
                                      // an item under this very tap (e.g. the
                                      // tap went through a transparent pixel
                                      // of that image down to the background).
                                      // Do not undo that selection.
                                      if (_tapSelectedByCanvas) return;
                                      // Single tap on the background does
                                      // nothing except dropping the selection
                                      // of whatever else was selected.
                                      if (provider.selectedItemId != null) {
                                        provider.clearSelection();
                                      }
                                    },
                                    item: backgroundItems.first,
                                    scaleX: scaleX,
                                    scaleY: scaleY,
                                    canvasWidth: canvasSize.width,
                                    canvasHeight: canvasSize.height,
                                    onSelected: () {
                                      if (provider.multiSelectMode) return;
                                      // A tap anywhere inside an item's box
                                      // belongs to that item, never to the
                                      // background lying underneath it.
                                      final tapAt = _lastTapCanvasPos;
                                      if (tapAt != null) {
                                        final hitId = _pickItemAt(
                                          provider,
                                          tapAt,
                                        );
                                        if (hitId != null) {
                                          final hit = provider.items.firstWhere(
                                            (x) => x.id == hitId,
                                          );
                                          provider.setSelectedItem(
                                            hit.type,
                                            hit.id,
                                          );
                                          return;
                                        }
                                      }
                                      final bg = backgroundItems.first;

                                      // Select the background exactly like a normal
                                      // image layer so the image editor toolbar opens.
                                      provider.setSelectedItem(bg.type, bg.id);

                                      if (mounted) {
                                        setState(() {
                                          _bottomNavIndex = 3;
                                        });
                                      }
                                    },
                                  ),

                                // IMPORTANT: selecting an item must NOT change its
                                // layer/z-order. Keep the provider's original order.
                                // A click only selects the item; Bring To Front /
                                // Send To Back are the only actions that should change
                                // the actual layer order.
                                ...(() {
                                  final orderedItems = provider.items
                                      .where(
                                        (item) => !_isCanvasBackground(item),
                                      )
                                      .toList();

                                  return orderedItems.map((item) {
                                    if (provider.isPageGradientRect(item)) {
                                      final raw = provider.templateRawObject(
                                        item.id!,
                                      )!;
                                      return Positioned(
                                        key: ValueKey('layer_${item.id}'),
                                        left: item.position.dx * scaleX,
                                        top: item.position.dy * scaleY,
                                        width: item.width * item.scale * scaleX,
                                        height:
                                            item.height * item.scale * scaleY,
                                        child: IgnorePointer(
                                          child: Opacity(
                                            opacity: item.opacity
                                                .clamp(0.0, 1.0)
                                                .toDouble(),
                                            child: CustomPaint(
                                              painter: _FabricGradientPainter(
                                                fill: raw['fill'] as Map,
                                                rawWidth:
                                                    (raw['width'] as num?)
                                                        ?.toDouble() ??
                                                    item.width,
                                                rawHeight:
                                                    (raw['height'] as num?)
                                                        ?.toDouble() ??
                                                    item.height,
                                                parseColor: provider.parseColor,
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    return Positioned(
                                      // Keeps each widget's state (video,
                                      // image) with its item on reorder.
                                      key: ValueKey('layer_${item.id}'),
                                      left: item.position.dx * scaleX,
                                      top: item.position.dy * scaleY,
                                      child: IgnorePointer(
                                        // Multi-select: items must not drag;
                                        // the canvas Listener handles taps.
                                        ignoring: provider.multiSelectMode,
                                        child: Transform.scale(
                                          scale: scaleX,
                                          alignment: Alignment.topLeft,
                                          child: EditableItemWidget(
                                            item: item,
                                            softBackground: _isBackgroundLike(
                                              item,
                                            ),
                                            onSoftBackgroundTap: () {
                                              // The tap already selected an
                                              // item above this background:
                                              // keep that selection.
                                              if (_tapSelectedByCanvas) return;
                                              if (provider.multiSelectMode) {
                                                return;
                                              }
                                              if (provider.selectedItemId !=
                                                  null) {
                                                provider.clearSelection();
                                              }
                                            },
                                            onItemSelected: (type, id) {
                                              // Canvas-level picking already chose the
                                              // topmost visible item for this tap; a lower
                                              // item's onTap must not override it.
                                              if (_tapSelectedByCanvas) return;
                                              provider.setSelectedItem(
                                                type,
                                                id,
                                              );
                                            },
                                            onItemDoubleTap: (id) =>
                                                _handleItemDoubleTap(
                                                  context,
                                                  provider,
                                                  id,
                                                ),
                                          ),
                                        ),
                                      ),
                                    );
                                  });
                                })(),

                                // PURCHASED BRAND FRAME (selected on the
                                // Business Frames screen): logo / phone /
                                // website drawn over the page.
                                _brandFrameOverlay(canvasSize),

                                // Free templates: "make my brand" watermark over
                                // the whole page. It is inside the RepaintBoundary,
                                // so it is part of the preview / exported image.
                                if (_isFreeTemplate(provider))
                                  _watermarkOverlay(),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              ),
            ),
            ),
          ),
          ),
          // Small non-blocking save indicator. It lives above the canvas, not
          // inside the bottom toolbar.
          Positioned(
            top: 8,
            right: 12,
            child: IgnorePointer(child: saveIndicator),
          ),
          _buildZoomControls(provider, isDark),
          Positioned(
            left: 60,
            right: 60,
            bottom: 2,
            child: _buildPageDots(provider, isDark),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 8,
            child: Center(child: _buildPagePill(provider, isDark)),
          ),
          if (provider.isPageHidden(
            provider.pageIdAt(provider.currentPageIndex),
          ))
            Positioned(
              left: 12,
              top: 12,
              child: ActionChip(
                avatar: const Icon(Icons.visibility_off_outlined, size: 16),
                label: const Text('Hidden · Tap to show'),
                onPressed: () => _togglePageHidden(provider),
              ),
            ),
        ],
      ),
      ),
      ),

      // Docked panels (Animate, Mask, Outline, group) slide open / closed
      // with the same timing as the modal bottom sheets.
      bottomNavigationBar: _EditorEntrance(
        offset: const Offset(0, 80),
        delay: 0.3,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Easing.legacyDecelerate,
          alignment: Alignment.topCenter,
          child: _animatedBottomBar(context, provider, isDark),
        ),
      ),
    );
  }

  /// Watermark is shown when the opened template is FREE (not premium) OR
  /// when it is LOCKED for this user (`is_locked: true`).
  /// Blank designs / templates that are not loaded get no watermark.
  String _wmLastLog = '';

  bool? _wmProjectCache;

  /// Current `is_locked` of the project's source template (null = unknown
  /// yet, then the `metadata.premium` saved in the project is used).
  bool? _projectLockedFresh;

  /// `is_locked` of the template picked from the Templates bottom sheet. It
  /// wins over the lock of the project / template the editor was opened with.
  bool? _pickedTemplateLocked;

  /// Fresh `is_locked` from the template API (checked after a purchase and
  /// right before a download). Wins over every cached value.
  bool? _lockOverride;

  /// Uid of the template picked from the Templates sheet.
  String _pickedTemplateUid = '';

  /// A template picked from the bottom sheet replaced the canvas: update the
  /// watermark flag and the metadata saved inside the project.
  void _onTemplatePicked(EditorProvider provider, String uid) {
    final items = provider.templateDetail?.data.items;
    if (items == null || items.isEmpty) return;
    final dynamic item = items.first;
    bool truthy(dynamic v) =>
        v == true || v == 1 || v?.toString().toLowerCase() == 'true';

    var locked = false;
    var premium = false;
    var family = '';
    try {
      locked = truthy(item.isLocked);
    } catch (_) {}
    try {
      premium = (item.isLocked as bool?) ?? (item.isPremium == true);
    } catch (_) {}
    try {
      family = (item.familyUid as String?)?.trim() ?? '';
    } catch (_) {}

    _pickedTemplateLocked = locked;
    _pickedTemplateUid = uid;
    _lockOverride = null; // new template -> forget the old fresh value
    _projectMeta = {
      ...?_projectMeta,
      'premium': premium,
      'template': {'uid': uid, 'familyUid': family},
    };
    _wmLog('WATERMARK picked template $uid locked=$locked');
    // Save again so reopening the project gets the new template's lock.
    provider.markEdited();
  }

  /// Change the size / language of the template on the canvas.
  Future<void> _showSizeLanguageSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) async {
    final choice = await _showEditorSheet<SizeLanguageChoice>(
      context: context,
      fitContent: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditorSizeLanguageSheet(
        templateUid: _currentTemplateUid(),
        canvasWidth: provider.canvasWidth,
        canvasHeight: provider.canvasHeight,
        isDark: isDark,
      ),
    );
    if (choice == null || !mounted) return;
    if (!await _confirmSwitchTemplate(isDark) || !mounted) return;
    await _switchTemplate(provider, choice);
  }

  /// "Switch template?" alert. true = Switch.
  Future<bool> _confirmSwitchTemplate(bool isDark) async {
    final fg = isDark ? Colors.white : const Color(0xFF1B1B1B);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E2026) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: AppText(
          'Switch template?',
          style: TextStyle(
            fontSize: AppFontSize.fontSize18,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
        content: AppText(
          'Your edits won\u2019t carry over to the new template. '
          'Your current design will be saved in Downloads.',
          style: TextStyle(
            fontSize: 13,
            height: 1.35,
            color: isDark ? Colors.white60 : const Color(0xFF7A7A7A),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: OutlinedButton.styleFrom(
              foregroundColor: fg,
              side: const BorderSide(color: Color(0xFFE2E2E2)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Keep Editing'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.appRed,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Switch'),
          ),
        ],
      ),
    );
    return result == true;
  }

  /// Saves the current project, then opens the chosen version as a NEW
  /// project, so the old design stays untouched in Downloads.
  Future<void> _switchTemplate(
    EditorProvider provider,
    SizeLanguageChoice choice,
  ) async {
    final projectProvider = context.read<ProjectProvider>();
    if ((projectProvider.projectUid?.trim() ?? '').isEmpty) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    // Blocks edits and back while switching.
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: Center(
            child: CircularProgressIndicator(color: AppColors.appRed),
          ),
        ),
      ),
    );

    var switched = false;
    try {
      // 1. Save the current design (wait for a save that is already running).
      _projectSaveTimer?.cancel();
      while (_projectSaveRunning && mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await _saveProjectNow(force: true);
      if (!mounted) return;
      if (_projectSaveStatus == 'Save failed') {
        _toast(
          'Could not save the current design. Try again.',
          ToastType.error,
        );
        return;
      }

      // 2. No autosave until the new project exists, otherwise the new
      // template would overwrite the old project.
      _projectAutoSaveReady = false;
      _projectSaveTimer?.cancel();

      // Kept to put the old design back if anything fails.
      final oldContent = jsonEncode(_projectJson(provider));
      final oldWidth = provider.canvasWidth;
      final oldHeight = provider.canvasHeight;
      final oldMeta = _projectMeta;
      final oldUid = _pickedTemplateUid;
      final oldLocked = _pickedTemplateLocked;

      void restore() {
        provider.loadProjectContent(
          oldContent,
          canvasWidth: oldWidth,
          canvasHeight: oldHeight,
        );
        _projectMeta = oldMeta;
        _pickedTemplateUid = oldUid;
        _pickedTemplateLocked = oldLocked;
      }

      // 3. Load the chosen version.
      final ok = await provider.loadTemplateByUid(
        choice.uid,
        canvasWidth: choice.width,
        canvasHeight: choice.height,
      );
      if (!mounted) return;
      final items = provider.templateDetail?.data.items;
      if (!ok || items == null || items.isEmpty) {
        restore();
        _toast(
          provider.templateDetailError ?? 'Unable to load template',
          ToastType.error,
        );
        return;
      }
      provider.setCanvasSize(choice.width, choice.height);
      _onTemplatePicked(provider, choice.uid);

      // 4. New project for the new design.
      final data = items.first;
      final templateId = int.tryParse(data.id ?? '');
      final templateName = data.name?.toString().trim().isNotEmpty == true
          ? data.name.toString().trim()
          : 'Untitled design';
      final created = await projectProvider.createProject(
        name: _webProjectName(templateName, Size(choice.width, choice.height)),
        content: jsonEncode(_projectJson(provider)),
        id: templateId,
      );
      if (!mounted) return;
      if (!created) {
        restore();
        _toast(
          projectProvider.errorMessage ?? 'Unable to create project',
          ToastType.error,
        );
        return;
      }
      projectProvider.setTemplateId(templateId);
      _customProjectName = null;
      switched = true;
    } catch (e, st) {
      debugPrintStack(stackTrace: st);
      _toast('Unable to switch template', ToastType.error);
    } finally {
      if (mounted) {
        // Also turns autosave back on for the old design after a failure.
        if (!_projectAutoSaveReady) _enableProjectAutoSave();
        navigator.pop(); // loading dialog
        setState(() {});
      }
    }

    if (!switched || !mounted) return;
    // Save once more when the images are in, so Downloads gets a thumbnail.
    await _preloadCanvasAssets();
    if (!mounted) return;
    _lastSavedProjectContent = null;
    await _saveProjectNow(force: true);
  }

  /// Template uid of what is on the canvas right now.
  String _currentTemplateUid() {
    if (_pickedTemplateUid.isNotEmpty) return _pickedTemplateUid;
    final w = widget.templateUid?.trim() ?? '';
    if (w.isNotEmpty) return w;
    final tpl = _projectMeta?['template'];
    return (tpl is Map ? tpl['uid'] : null)?.toString().trim() ?? '';
  }

  Future<void> _openSocialApp(
    BuildContext context, {
    required String name,
    required String appUrl,
    required String webUrl,
  }) async {
    final overlay = Overlay.of(context, rootOverlay: true);

    Future<bool> open(String url) async {
      try {
        return await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        return false;
      }
    }

    if (await open(appUrl)) return; // app opened
    if (await open(webUrl)) return; // not installed -> website

    AppToast.showOn(overlay, 'Unable to open $name', type: ToastType.error);
  }

  /// Asks the template API for the CURRENT `is_locked` (it changes after the
  /// user buys a plan). Updates the watermark and the download lock at once.
  Future<void> _refreshLockNow() async {
    final uid = _currentTemplateUid();
    if (uid.isEmpty) return;
    try {
      final result = await TemplateRepository.instance.getTemplateByUid(
        uid: uid,
      );
      final detail = result.data;
      if (detail == null || detail.data.items.isEmpty) return;

      final dynamic item = detail.data.items.first;
      bool truthy(dynamic v) =>
          v == true || v == 1 || v?.toString().toLowerCase() == 'true';
      var locked = false;
      try {
        locked = truthy(item.isLocked);
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _lockOverride = locked;
        _projectLockedFresh = locked;
        _wmProjectCache = null;
      });
      _wmLog('LOCK refreshed uid=$uid locked=$locked');
    } catch (e) {
      _wmLog('LOCK refresh failed: $e');
    }
  }

  /// Plan screen closed: re-check and close the unlock dialog if unlocked.
  Future<void> _afterPlanScreen(BuildContext dialogContext) async {
    await _refreshLockNow();
    if (!mounted) return;
    final provider = context.read<EditorProvider>();
    var unlocked = !_isDownloadLocked(provider);
    if (unlocked && _isBlankDesign) {
      try {
        unlocked = await PlanProvider().fetchMySubscription();
      } catch (_) {
        unlocked = false;
      }
    }
    if (unlocked && dialogContext.mounted) {
      Navigator.of(dialogContext).pop();
    }
  }

  /// Saved project (Download screen -> Edit): the project API does not say
  /// whether the template is locked. The project content remembers the
  /// template uid (`metadata.template.uid`, written when the project was
  /// created), so call the template API with it and read `is_locked` NOW.
  /// This also fixes the lock after the user buys a plan, because
  /// `metadata.premium` is only a snapshot from creation time.
  Future<void> _refreshProjectLock(String projectContent) async {
    try {
      final decoded = jsonDecode(projectContent);
      if (decoded is! Map || decoded['metadata'] is! Map) {
        _wmLog('WATERMARK[1] project content has NO metadata -> cannot check');
        return;
      }
      final meta = decoded['metadata'] as Map;
      final tpl = meta['template'];
      final uid = (tpl is Map ? tpl['uid'] : null)?.toString().trim() ?? '';
      _wmLog(
        'WATERMARK[1] metadata.premium=${meta['premium']} '
        'template.uid="$uid" projectTemplateId=${widget.projectTemplateId}',
      );
      if (uid.isEmpty) {
        _wmLog('WATERMARK[2] no template uid in project -> cannot check');
        return; // blank design or old project: keep fallback
      }

      final result = await TemplateRepository.instance.getTemplateByUid(
        uid: uid,
      );
      final detail = result.data;
      if (detail == null || detail.data.items.isEmpty) {
        _wmLog('WATERMARK[3] template API returned no item for uid=$uid');
        return;
      }

      final dynamic item = detail.data.items.first;
      bool truthy(dynamic v) =>
          v == true || v == 1 || v?.toString().toLowerCase() == 'true';
      var locked = false;
      try {
        locked = truthy(item.isLocked);
      } catch (_) {}
      _wmLog('WATERMARK[3] template API is_locked raw=${item.isLocked}');

      if (!mounted) return;
      setState(() => _projectLockedFresh = locked);
      _wmLog('WATERMARK project fresh lock=$locked (template $uid)');
    } catch (e) {
      _wmLog('WATERMARK project lock refresh failed: $e');
    }
  }

  /// Saved project made from a template: watermark while the template was
  /// not premium (`metadata.premium`, written when the project was created).
  /// Projects without that flag but with a template id count as free.
  /// Blank designs never get one.
  bool _projectShowsWatermark() {
    // Fresh answer from the template API (see _refreshProjectLock).
    final fresh = _projectLockedFresh;
    if (fresh != null) return fresh;
    final cached = _wmProjectCache;
    if (cached != null) return cached;
    var show = false;
    try {
      // The Download screen does not pass projectTemplateId (null), so the
      // saved metadata alone decides.
      if ((widget.projectUid?.trim() ?? '').isNotEmpty) {
        final raw = widget.projectContent?.trim() ?? '';
        if (raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map && decoded['metadata'] is Map) {
            final p = (decoded['metadata'] as Map)['premium'];
            if (p == true || p == 1 || p?.toString().toLowerCase() == 'true') {
              show = true;
            }
          }
        }
      }
    } catch (e) {
      _wmLog('WATERMARK project check error: $e');
    }
    _wmLog(
      'WATERMARK saved project (metadata.premium) templateId=${widget.projectTemplateId} -> show=$show',
    );
    return _wmProjectCache = show;
  }

  void _wmLog(String line) {
    if (line == _wmLastLog) return;
    _wmLastLog = line;
    debugPrint(line);
  }

  bool _isFreeTemplate(EditorProvider provider) {
    try {
      // Fresh answer from the template API wins over everything cached.
      final fresh = _lockOverride;
      if (fresh != null) return fresh;

      // Template picked inside this editor: its lock is the current one.
      final picked = _pickedTemplateLocked;
      if (picked != null) return picked;

      // A blank design has no watermark, whatever the provider still holds.
      if (!_isOpeningProject && _isBlankDesign) return false;

      // Opened from a saved project: never trust a template detail that an
      // earlier editor session may have left in the provider.
      if (_isOpeningProject) return _projectShowsWatermark();
      final items = provider.templateDetail?.data.items;
      if (items == null || items.isEmpty) {
        // Saved project (Download screen -> Edit): no template detail is
        // loaded, so use what the project itself remembers.
        return _projectShowsWatermark();
      }
      final dynamic item = items.first;

      bool truthy(dynamic v) =>
          v == true ||
          v == 1 ||
          v?.toString().toLowerCase() == 'true' ||
          v?.toString() == '1';

      bool locked = false;
      try {
        locked = truthy(item.isLocked);
      } catch (_) {}

      bool premium = false;
      try {
        premium = truthy(item.isPremium);
      } catch (_) {}

      _wmLog('WATERMARK locked=$locked -> show=$locked');
      return locked;
    } catch (e) {
      _wmLog('WATERMARK check error: $e');
      return false;
    }
  }

  Widget _watermarkOverlay() {
    // watermark.png over the whole page (needs to be listed in pubspec.yaml).
    // It sits inside the RepaintBoundary, so it is part of the exported image.
    return Positioned.fill(
      child: IgnorePointer(
        child: Image.asset(
          'assets/images/watermark.png',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  // Frame json adapted to the canvas size (cached, so it is computed only
  // when the frame or the canvas size changes).
  String? _brandFitSrc;
  String? _brandFitKey;
  String? _brandFitJson;

  Widget _brandFrameOverlay(Size canvasSize) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        ActiveBrandFrame.instance,
        _showBrandFrame,
      ]),
      builder: (context, _) {
        final f = ActiveBrandFrame.instance;
        // Toggle OFF -> hidden on the screen and in the exported image.
        if (!f.isActive || !_showBrandFrame.value) {
          return const SizedBox.shrink();
        }

        final fc = FrameContent.parse(
          _fitFrameToCanvas(f.contentJson!, canvasSize),
        );
        if (fc == null) return const SizedBox.shrink();

        return Positioned.fill(
          child: IgnorePointer(
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.noScaling,
                boldText: false,
              ),
              child: DefaultTextStyle(
                style: const TextStyle(),
                softWrap: false, // oree line
                overflow: TextOverflow.visible,

            child: FrameContentView(
              content: fc,
              showSlots: true,
              slotTexts: f.slotTexts,
              // 1) picked logo  2) profile / business image  3) null -> designer logo
              logoBuilder: (w, h) {
                final file = f.logoFile;
                if (file != null) {
                  return Image.file(
                    file,
                    width: w,
                    height: h,
                    fit: BoxFit.contain,
                  );
                }
                if (f.logoUrl.isNotEmpty) {
                  return SizedBox(
                    width: w,
                    height: h,
                    child: FrameImage(url: f.logoUrl, fit: BoxFit.contain),
                  );
                }
                return null;
              },
            ),
          ),
        )));
      },
    );
  }

  String _fitFrameToCanvas(String raw, Size canvas) {
    final key = '${canvas.width}x${canvas.height}';
    if (_brandFitSrc == raw && _brandFitKey == key && _brandFitJson != null) {
      return _brandFitJson!;
    }
    final out = _computeFrameFit(raw, canvas);
    _brandFitSrc = raw;
    _brandFitKey = key;
    _brandFitJson = out;
    return out;
  }

  /// The frame is designed for one page size (e.g. 1080x1350). On another
  /// canvas (Story 1080x1920, Square 1080x1080 ...) the page height is
  /// changed to the canvas ratio: objects in the top half stay at the top
  /// edge, objects in the bottom half move with the bottom edge.
  String _computeFrameFit(String raw, Size canvas) {
    double n(dynamic v, [double d = 0]) =>
        v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? d);

    try {
      final root = jsonDecode(raw);
      if (root is! Map) return raw;
      final pages = root['pages'];
      if (pages is! List || pages.isEmpty || pages.first is! Map) return raw;

      final page = pages.first as Map;
      final pw = n(page['width']);
      final ph = n(page['height']);
      if (pw <= 0 || ph <= 0 || canvas.width <= 0 || canvas.height <= 0) {
        return raw;
      }

      final newH = pw * canvas.height / canvas.width;
      final shift = newH - ph;
      if (shift.abs() < 0.5) return raw;

      final fabric = page['fabric'];
      final objects = fabric is Map && fabric['objects'] is List
          ? fabric['objects'] as List
          : const [];

      for (final o in objects) {
        if (o is! Map) continue;
        final top = n(o['top']);
        final h = n(o['height']) * n(o['scaleY'], 1);
        final originY = o['originY'];
        final centerY = originY == 'center'
            ? top
            : originY == 'bottom'
            ? top - h / 2
            : top + h / 2;
        if (centerY > ph / 2) o['top'] = top + shift;
      }

      page['height'] = newH;
      return jsonEncode(root);
    } catch (_) {
      return raw;
    }
  }

  /// Play button when NO item has an animation: shows the real design page
  /// (snapshot of the canvas), not only the template thumbnail, so the image
  /// is always visible in the preview.
  Future<void> _showEditorPreview(
    BuildContext context,
    EditorProvider provider,
    double aspectRatio,
  ) async {
    // clearSelection() just ran: wait one frame so the selection frame is
    // gone before the canvas is captured.
    await WidgetsBinding.instance.endOfFrame;
    final ui.Image? snapshot = await _captureCanvasForPicker();
    if (!context.mounted) {
      snapshot?.dispose();
      return;
    }

    final items = provider.templateDetail?.data.items ?? [];

    final thumbnailKey = items.isNotEmpty ? items.first.thumbnailS3Key : null;

    final thumbnailUrl = thumbnailKey != null && thumbnailKey.trim().isNotEmpty
        ? '${ApiEndpoints.cdnImageUrl}/${thumbnailKey.trim()}'
        : null;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Template background
                  Container(color: provider.backgroundColor),

                  // Real design page (canvas snapshot)
                  if (snapshot != null)
                    RawImage(image: snapshot, fit: BoxFit.cover)
                  // Fallback: template thumbnail
                  else if (thumbnailUrl != null)
                    CachedNetworkImage(
                      imageUrl: thumbnailUrl,
                      fit: BoxFit.cover,
                      placeholder: (context, url) {
                        return const Center(child: CircularProgressIndicator());
                      },
                      errorWidget: (_, error, stackTrace) {
                        return const Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            size: 40,
                            color: Colors.grey,
                          ),
                        );
                      },
                    )
                  else
                    const Center(
                      child: Icon(
                        Icons.image_outlined,
                        size: 40,
                        color: Colors.grey,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    snapshot?.dispose();
  }

  /// Back button pakkathula short project name. Click panna edit dialog.
  Widget _buildProjectNameLabel(String name, bool isDark) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _editProjectName(name, isDark),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: AppText(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : Colors.black54,
          ),
        ),
      ),
    );
  }

  Future<void> _editProjectName(String current, bool isDark) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _ProjectNameDialog(initialName: current, isDark: isDark),
    );
    if (!mounted || name == null || name == current) return;

    setState(() => _customProjectName = name);
    // Canvas maaralanaalum pudhu name save aaganum.
    _lastSavedProjectContent = null;
    await _saveProjectNow(force: true);
  }

  Widget _editorToolbarButton({
    required IconData icon,
    required Color backgroundColor,
    required Color iconColor,
    required String tooltip,
    required VoidCallback? onPressed,
    VoidCallback? onLongPress,
    String? image,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: backgroundColor,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          onLongPress: onLongPress,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: image != null
                  ? Image.asset(
                      image,
                      width: 20,
                      height: 20,
                      fit: BoxFit.contain,
                    )
                  : Icon(icon, color: iconColor, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  /// Makes the EFFECTS / ANIMATE / MASK / OUTLINE panels grow from its button and shrink back.
  Widget _animatedBottomBar(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final bar = _buildEditorBottomBar(context, provider, isDark);
    // Which panel is showing ('bar' = the normal toolbar).
    final selected = provider.selectedItemId;
    var panel = 'bar';
    if (selected != null) {
      if (_animatePanelItemId == selected) panel = 'animate';
      if (_maskPickerItemId == selected) panel = 'mask';
      if (_imageOutlineItemId == selected) panel = 'outline';
    }
    final origin = _panelOrigin;
    final screen = MediaQuery.of(context).size;
    // The tapped button, measured from the bottom center of the panel (the
    // panel is docked at the bottom of the screen).
    final target = origin == null
        ? Offset.zero
        : Offset(origin.dx - screen.width / 2, origin.dy - screen.height);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 340),
      // A closing panel stays ON TOP of the toolbar, otherwise the toolbar
      // hides it and it only looks like it slid down.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.bottomCenter,
        children: [
          if (panel == 'bar' && current != null) current,
          ...previous,
          if (panel != 'bar' && current != null) current,
        ],
      ),
      transitionBuilder: (child, animation) {
        if (child.key == const ValueKey('bar')) return child;
        return AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (_, panelChild) {
            final value = animation.value.clamp(0.0, 1.0).toDouble();
            final closing =
                animation.status == AnimationStatus.reverse ||
                animation.status == AnimationStatus.dismissed;
            final curve = closing
                ? Curves.easeInOutCubic
                : const Cubic(0.2, 0.9, 0.3, 1.12); // slight bounce
            final scale = 0.14 + 0.86 * curve.transform(value);
            return Opacity(
              opacity: (value / 0.35).clamp(0.0, 1.0).toDouble(),
              child: Transform(
                alignment: Alignment.bottomCenter,
                origin: target,
                transform: Matrix4.diagonal3Values(scale, scale, 1),
                child: panelChild,
              ),
            );
          },
        );
      },
      child: KeyedSubtree(key: ValueKey(panel), child: bar),
    );
  }

  Widget _buildEditorBottomBar(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    if (provider.multiSelectMode) {
      return _buildGroupAnimationPanel(context, provider, isDark);
    }
    if (provider.selectedGroupId != null) {
      return _buildRealGroupPanel(context, provider, isDark);
    }

    // Selection moved away from the image whose mask list was open.
    if (_maskPickerItemId != null &&
        provider.selectedItemId != _maskPickerItemId) {
      _maskPickerItemId = null;
    }

    // Selection moved away from the image whose outline editor was open.
    if (_imageOutlineItemId != null &&
        provider.selectedItemId != _imageOutlineItemId) {
      _imageOutlineItemId = null;
    }

    final type = (provider.selectedItemType ?? '').toLowerCase();

    final animSelId = provider.selectedItemId;
    if (animSelId != null &&
        _animatePanelItemId == animSelId &&
        _supportsAnimation(provider, animSelId)) {
      return _buildAnimatePanel(context, provider, isDark);
    }

    if (type == 'text' || type == 'textbox') {
      return _buildTextEditorToolbar(context, provider, isDark);
    }

    // Shapes picked from the Shapes panel are flat PNG images. They must open
    // the same bottom toolbar as every other shape (FILL / OUTLINE / ANIMATE /
    // FRONT / BACK / DUPLICATE / DELETE), not the image toolbar.
    if (animSelId != null &&
        type == 'image' &&
        provider.isShapeImage(animSelId)) {
      return _buildShapeEditorToolbar(context, provider, isDark);
    }

    if (type == 'shape' ||
        type == 'rect' ||
        type == 'ellipse' ||
        type == 'circle' ||
        type == 'line' ||
        type == 'path' ||
        type == 'polygon') {
      return _buildShapeEditorToolbar(context, provider, isDark);
    }

    if (type == 'image' ||
        type == 'background' ||
        type == 'video' ||
        type == 'raster_group' ||
        type == 'svg_group' ||
        type == 'svg_element' ||
        type == 'group') {
      return _buildImageEditorToolbar(context, provider, isDark);
    }

    return Container(
      height: 78,
      padding: const EdgeInsets.symmetric(vertical: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A1A) : Colors.black,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            _bottomTool(
              Image.asset("assets/images/templates.png"),
              'TEMPLATES',
              () => _showTemplatesBottomSheet(context, provider, isDark),
            ),
            // Long press copies the current page.
            GestureDetector(
              onLongPress: () => _copyPage(provider),
              child: _bottomTool(
                Icons.auto_stories_outlined,
                'PAGES',
                () => _showPageMenuSheet(provider, isDark),
              ),
            ),
            _bottomTool(
              Image.asset("assets/images/brush.png"),
              'FRAMES',
              () => _showFramesBottomSheet(context, provider, isDark),
            ),

            _bottomTool(
              Image.asset("assets/images/text.png"),
              'TEXT',
              () => _showTextStylesBottomSheet(context, provider, isDark),
            ),
            _bottomTool(
              Image.asset("assets/images/gallery.png"),
              'MEDIA',
              () => _showMediaBottomSheet(context, provider, isDark),
            ),
            _bottomTool(
              Image.asset("assets/images/gallery.png"),
              'BACKGROUND',
              () => _showBackgroundBottomSheet(context, provider, isDark),
            ),
            _bottomTool(
              Image.asset("assets/images/elements.png"),
              'ELEMENTS',
              () => _showMediaBottomSheet(
                context,
                provider,
                isDark,
                elementsOnly: true,
              ),
            ),
            _bottomTool(
              Image.asset("assets/images/magic_star.png"),
              'AI TOOLS',
              () => _showAiToolsBottomSheet(context, provider, isDark),
            ),
            /* _bottomTool(
              Image.asset("assets/images/magic_star.png"),
              'AI TOOLS',
              () => _toast('Coming soon', ToastType.info),
            ),*/
          /*  _bottomTool(
              Image.asset("assets/images/music.png"),
              provider.isEditorMusicPlaying ? 'PLAYING' : 'MUSIC',
              () => _toast('Coming soon', ToastType.info),
            ),*/
           /* _bottomTool(
              Image.asset("assets/images/brand_kit.png"),
              'BRAND KIT',
              () => _toast('Coming soon', ToastType.info),
            ),
            _bottomTool(
              Image.asset("assets/images/heart.png"),
              'FAVORITES',
              () => _toast('Coming soon', ToastType.info),
            ),*/
          ],
        ),
      ),
    );
  }

  /// AI tool page open pannum. Page image (url / local path) return pannina,
  /// adha canvas-la add pannum.
  /// AI tool page open pannum. Result:
  ///  * image (http url / local path) -> canvas-la image-ah add aagum
  ///  * text -> canvas-la text-ah center-la add aagum
  /// Image / text ah nu theriya: AiHubScreen text return pannum, matha
  /// tools image path / url return pannum.
  Future<void> _openAiTool(
    EditorProvider provider,
    String route, {
    bool returnsText = false,
  }) async {
    final result = await Navigator.of(
      context,
    ).pushNamed(route, arguments: {'fromEditor': true});
    if (!mounted || result is! String || result.trim().isEmpty) return;

    if (returnsText) {
      _addTextCentered(provider, result.trim(), fitToCanvas: true);
      _toast('Text added to editor', ToastType.success);
      return;
    }

    final isUrl = result.startsWith('http://') || result.startsWith('https://');
    provider.addImage(result, isLocal: !isUrl);
    setState(() {});
    _toast('Added to editor', ToastType.success);
  }

  void _showAiToolsBottomSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final tools = CustomScreenProvider().sortedAiTools
        .where((t) => t.routeName.trim().isNotEmpty)
        .toList();

    _showEditorSheet<void>(
      context: context,
      heightFactor: _kBigSheetHeightFactor,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        final fg = isDark ? Colors.white : const Color(0xFF1B1B1B);
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF17191E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white38 : Colors.black26,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppText(
                        'AI Tools',
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize18,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                    _sheetCloseButton(modalContext, isDark: isDark),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    physics: const BouncingScrollPhysics(),
                    itemCount: tools.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.9,
                        ),
                    itemBuilder: (_, i) {
                      final tool = tools[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          Navigator.pop(modalContext);
                          _openAiTool(
                            provider,
                            tool.routeName,
                            returnsText: tool.routeName == '/AiHubScreen' ||
                                tool.routeName == '/AiHelpMeWritePage',
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF24262B)
                                : const Color(0xFFF8F8F8),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFE8E8E8),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                height: 48,
                                width: 48,
                                child: tool.imagePath.trim().isNotEmpty
                                    ? Image.asset(
                                        tool.imagePath,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                              Icons.auto_awesome,
                                              color: Color(0xFFE53935),
                                            ),
                                      )
                                    : const Icon(
                                        Icons.auto_awesome,
                                        color: Color(0xFFE53935),
                                      ),
                              ),
                              const SizedBox(height: 8),
                              AppText(
                                tool.title,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppFontSize.fontSize12,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
  /// Current design PNG ah click panna app ku mattum share panrom.
  /// [app] = 'whatsapp', 'facebook' illa 'instagram'.
  Future<void> _shareDesign(BuildContext context, String app) async {
    final provider = context.read<EditorProvider>();
    try {
      // User plan vaangi irundha watermark remove aaganum, so latest lock
      // state-a eduthukkurom. Lock irundha canvas-la watermark irukkum.
      if (_isDownloadLocked(provider)) {
        await _refreshLockNow();
        if (!mounted) return;
      }

      // Canvas PNG-a render panrom. Locked template-na watermark-um
      // sernthu varum (RepaintBoundary-kulla irukku).
      final file = await _renderCurrentPagePng(provider);
      if (file == null) {
        _toast('Canvas is not ready', ToastType.info);
        return;
      }

      final ok = await WhatsAppShare.share(file.path, app: app);
      if (!ok) _toast('Unable to open $app', ToastType.error);
    } catch (e) {
      debugPrint('Share failed: $e');
      _toast('Unable to share image', ToastType.error);
    }
  }
  Future<void> _showTextColorPicker(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) async {
    _colorOrigin = _sheetOrigin;
    await showCanvaColorPicker(
      context,
      initial: provider.textColor(id),
      isDark: isDark,
      title: 'COLOR',
      captureCanvas: _captureCanvasForPicker,
      onChanged: (c) => provider.updateTextColor(id, c), // live
    );
    _colorOrigin = null;
  }

  // ===================== REAL GROUP (Group elements) =====================
  // Independent from the cascade "apply group animation" above.
  void _groupElements(EditorProvider provider) {
    if (provider.multiSelectedIds.length < 2) {
      _toast('Select at least 2 elements to group', ToastType.info);
      return;
    }
    if (provider.groupSelectedItems()) {
      setState(() {
        _animatePanelItemId = null;
        _animatePanelCollapsed = false;
        _grpCollapsed = true;
      });
      _toast('Elements grouped', ToastType.success);
    }
  }

  void _ungroupElements(EditorProvider provider) {
    provider.ungroupSelected();
    _toast('Elements ungrouped', ToastType.success);
  }

  /// Bottom panel while a group is selected: Ungroup, opacity and ONE
  /// animation for the whole group.
  Widget _buildRealGroupPanel(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final gid = provider.selectedGroupId;
    if (gid == null) return const SizedBox.shrink();
    final members = provider.groupItems(gid);
    final firstId = members.isEmpty ? null : members.first.id;
    final anim = firstId == null
        ? ItemAnimation.empty
        : provider.itemAnimation(firstId);
    final hasType = !anim.isNone;
    final opacity = members.isEmpty
        ? 1.0
        : (members.map((e) => e.opacity).reduce((a, b) => a + b) /
                  members.length)
              .clamp(0.0, 1.0)
              .toDouble();

    final bg = isDark ? const Color(0xFF1A1A1A) : Colors.white;
    final fg = isDark ? Colors.white : const Color(0xFF171717);
    final soft = isDark ? const Color(0xFF2B2B2B) : const Color(0xFFF3F3F3);
    const accent = Color(0xFFE53935);

    Widget quick(IconData icon, VoidCallback onTap, {bool danger = false}) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: danger ? const Color(0xFFFFE5E5) : soft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 22, color: danger ? accent : fg),
        ),
      );
    }

    Widget chip(String label, IconData? icon, bool sel, VoidCallback onTap) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? accent.withValues(alpha: .15) : soft,
              borderRadius: BorderRadius.circular(18),
              border: sel ? Border.all(color: accent) : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: sel ? accent : fg),
                  const SizedBox(width: 6),
                ],
                AppText(
                  label,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    fontWeight: FontWeight.w600,
                    color: sel ? accent : fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget chipRow(List<Widget> children) => SizedBox(
      height: 36,
      child: ListView(scrollDirection: Axis.horizontal, children: children),
    );

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: AppText(
        text,
        style: TextStyle(
          fontSize: AppFontSize.fontSize13,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );

    Widget slider(
      String label,
      double value,
      double max,
      String valueText,
      ValueChanged<double> onChanged, {
      ValueChanged<double>? onChangeEnd,
    }) {
      return Row(
        children: [
          SizedBox(
            width: 74,
            child: AppText(
              label,
              style: TextStyle(
                fontSize: AppFontSize.fontSize12,
                color: fg.withValues(alpha: .75),
              ),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(0.0, max).toDouble(),
              min: 0,
              max: max,
              activeColor: accent,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
          ),
          SizedBox(
            width: 44,
            child: AppText(
              valueText,
              style: TextStyle(
                fontSize: AppFontSize.fontSize12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [BoxShadow(blurRadius: 10, color: Color(0x33000000))],
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.5,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppText(
                      'GROUP',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize13,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF3568F5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AppText(
                        '${members.length} elements',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: AppFontSize.fontSize11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    quick(Icons.close_rounded, provider.clearSelection),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _ungroupElements(provider),
                        child: Container(
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: soft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.grid_view_rounded,
                                size: 18,
                                color: fg,
                              ),
                              const SizedBox(width: 8),
                              AppText(
                                'Ungroup elements',
                                style: TextStyle(
                                  fontSize: AppFontSize.fontSize13,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    quick(
                      Icons.replay_rounded,
                      provider.previewSelectedGroupAnimation,
                    ),
                    const SizedBox(width: 8),
                    quick(
                      Icons.delete_outline_rounded,
                      provider.removeSelectedGroup,
                      danger: true,
                    ),
                  ],
                ),
                title('Edit element'),
                chipRow(
                  members
                      .where((e) => e.id != null)
                      .map(
                        (e) => chip(
                          EditableItemWidget.isTextType(e.type)
                              ? ((e.text ?? '').trim().isEmpty
                                    ? 'Text'
                                    : ((e.text ?? '').trim().length > 14
                                          ? '${(e.text ?? '').trim().substring(0, 14)}...'
                                          : (e.text ?? '').trim()))
                              : ((e.type ?? '').toLowerCase() == 'image'
                                    ? 'Image'
                                    : 'Element'),
                          EditableItemWidget.isTextType(e.type)
                              ? Icons.title_rounded
                              : Icons.image_outlined,
                          false,
                          () => provider.selectItemInGroup(e.id!),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 6),
                slider(
                  'Opacity',
                  opacity,
                  1.0,
                  '${(opacity * 100).round()}',
                  (v) => provider.setSelectedGroupOpacity(v),
                ),
                title('Animation'),
                chipRow(
                  ItemAnimationType.values
                      .map(
                        (t) => chip(
                          t.label,
                          t.icon,
                          hasType
                              ? anim.type == t
                              : t == ItemAnimationType.none,
                          () => provider.setSelectedGroupAnimation(type: t),
                        ),
                      )
                      .toList(),
                ),
                if (hasType) ...[
                  title('${anim.type.label} animation Settings'),
                  chipRow(
                    ItemAnimationMode.values
                        .where((m) => m != ItemAnimationMode.both)
                        .map(
                          (m) => chip(
                            m.label,
                            null,
                            anim.mode == m ||
                                (m == ItemAnimationMode.entrance &&
                                    anim.mode == ItemAnimationMode.both),
                            () => provider.setSelectedGroupAnimation(mode: m),
                          ),
                        )
                        .toList(),
                  ),
                  if (anim.type.hasDirection) ...[
                    const SizedBox(height: 8),
                    chipRow(
                      ItemAnimDirection.values
                          .map(
                            (d) => chip(
                              d.label,
                              d.icon,
                              anim.direction == d,
                              () => provider.setSelectedGroupAnimation(
                                direction: d,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (anim.type.hasAxis) ...[
                    const SizedBox(height: 8),
                    chipRow(
                      ItemAnimAxis.values
                          .map(
                            (a) => chip(
                              a.label,
                              a.icon,
                              anim.axis == a,
                              () => provider.setSelectedGroupAnimation(axis: a),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (anim.type.hasRotateOptions) ...[
                    const SizedBox(height: 8),
                    chipRow([
                      chip(
                        'Clockwise',
                        Icons.rotate_right_rounded,
                        anim.clockwise,
                        () =>
                            provider.setSelectedGroupAnimation(clockwise: true),
                      ),
                      chip(
                        'Anticlockwise',
                        Icons.rotate_left_rounded,
                        !anim.clockwise,
                        () => provider.setSelectedGroupAnimation(
                          clockwise: false,
                        ),
                      ),
                    ]),
                  ],
                  const SizedBox(height: 4),
                  slider(
                    'Delay',
                    anim.delay,
                    2.9,
                    '${anim.delay.toStringAsFixed(1)}s',
                    (v) => provider.setSelectedGroupAnimation(
                      delay: v,
                      preview: false,
                    ),
                    onChangeEnd: (_) =>
                        provider.previewSelectedGroupAnimation(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ANIMATE panel (docked at the bottom when an item is selected).
  // ================= MULTI-SELECT + GROUP ANIMATION =================
  void _toggleMultiSelectMode(EditorProvider p) {
    final turnOn = !p.multiSelectMode;
    final current = p.selectedItemId;
    final currentType = p.selectedItemType;
    p.setMultiSelectMode(turnOn);
    if (turnOn) {
      // The item that was selected becomes the first one of the group.
      if (current != null && currentType != null) p.toggleMultiSelect(current);
      _toast('Tap items to add them to the group', ToastType.info);
    }
    setState(() {
      _animatePanelItemId = null;
      _animatePanelCollapsed = false;
      _grpCollapsed = true;
    });
  }

  /// Applies the current group settings to every selected item.
  void _applyGroupAnimation(EditorProvider provider, {bool preview = true}) {
    if (provider.multiSelectedIds.isEmpty) {
      _toast('Select items on the canvas first', ToastType.info);
      return;
    }
    provider.applyGroupAnimation(
      type: _grpType,
      mode: _grpMode,
      direction: _grpDir,
      axis: _grpAxis,
      baseDelay: _grpDelay,
      stagger: _grpStagger,
      preview: preview,
    );
    if (_grpType != ItemAnimationType.none && !_grpCollapsed && preview) {
      setState(() => _grpCollapsed = true);
    }
  }

  /// Blue box + order number on every multi-selected item. Drawn in the
  /// overlay layer (outside the capture boundary), so it never ends up in an
  /// exported image / GIF / video.
  Widget _buildMultiSelectHighlights(
    EditorProvider provider,
    double sx,
    double sy,
    Offset origin,
  ) {
    final out = <Widget>[];
    var order = 0;
    for (final id in provider.multiSelectedIds) {
      order++;
      final matches = provider.items.where((e) => e.id == id);
      if (matches.isEmpty) continue;
      final it = matches.first;
      final body = EditableItemWidget.isTextType(it.type)
          ? EditableItemWidget.measureTextBox(it, provider)
          : Size(math.max(1.0, it.width), math.max(1.0, it.height));
      final sc = it.scale.isFinite
          ? it.scale.clamp(0.01, 10.0).toDouble()
          : 1.0;
      out.add(
        Positioned(
          left: origin.dx + it.position.dx * sx,
          top: origin.dy + it.position.dy * sy,
          width: body.width * sc * sx,
          height: body.height * sc * sy,
          child: IgnorePointer(
            child: Transform.rotate(
              angle: it.rotation.isFinite ? it.rotation : 0.0,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0x1A3568F5),
                        border: Border.all(
                          color: const Color(0xFF3568F5),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: -9,
                    top: -9,
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: Color(0xFF3568F5),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$order',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Stack(clipBehavior: Clip.none, children: out);
  }

  /// Same look as the single-item ANIMATE panel (header tab, quick buttons,
  /// type tiles, mode chips, dropdowns, sliders, preview button). After a
  /// choice it shrinks to a slim bar so the canvas preview is fully visible.
  Widget _buildGroupAnimationPanel(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final count = provider.multiSelectedIds.length;
    final bg = isDark ? const Color(0xFF1A1A1A) : Colors.white;
    final fg = isDark ? Colors.white : const Color(0xFF171717);
    final soft = isDark ? const Color(0xFF2B2B2B) : const Color(0xFFF3F3F3);
    const accent = Color(0xFFE53935);
    final hasType = _grpType != ItemAnimationType.none;

    void apply({bool preview = true}) =>
        _applyGroupAnimation(provider, preview: preview);

    Widget quick(
      IconData icon,
      VoidCallback? onTap, {
      bool active = false,
      bool danger = false,
    }) {
      return Opacity(
        opacity: onTap == null ? .4 : 1,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: danger
                  ? const Color(0xFFFFE5E5)
                  : (active ? accent.withValues(alpha: .15) : soft),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              size: 22,
              color: (danger || active) ? accent : fg,
            ),
          ),
        ),
      );
    }

    Widget closeBtn() => InkWell(
      onTap: () => _toggleMultiSelectMode(provider),
      borderRadius: BorderRadius.circular(30),
      child: Container(
        width: 28,
        height: 28,
        decoration: const BoxDecoration(
          color: Color(0xFFFFE5E5),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.close, color: accent, size: 17),
      ),
    );

    // ---------- slim bar ----------
    if (_grpCollapsed) {
      Widget typeChip(ItemAnimationType t) {
        final sel = _grpType == t;
        return Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              setState(() => _grpType = t);
              if (count == 0) {
                _toast(
                  'Tap items on the canvas to add them to the group',
                  ToastType.info,
                );
                return;
              }
              apply();
            },
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? accent.withValues(alpha: .15) : soft,
                borderRadius: BorderRadius.circular(18),
                border: sel ? Border.all(color: accent) : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(t.icon, size: 16, color: sel ? accent : fg),
                  const SizedBox(width: 6),
                  AppText(
                    t.label,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w600,
                      color: sel ? accent : fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: const [
            BoxShadow(blurRadius: 10, color: Color(0x33000000)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3568F5),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: AppText(
                    '$count',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: ItemAnimationType.values.map(typeChip).toList(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Opacity(
                  opacity: count >= 2 ? 1 : .4,
                  child: InkWell(
                    onTap: count >= 2 ? () => _groupElements(provider) : null,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 76,
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: soft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.grid_view_rounded, size: 20, color: fg),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AppText(
                              'Group',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: AppFontSize.fontSize9,
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                quick(
                  Icons.tune_rounded,
                  () => setState(() => _grpCollapsed = false),
                ),
                const SizedBox(width: 6),
                quick(
                  Icons.close_rounded,
                  () => _toggleMultiSelectMode(provider),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ---------- full panel ----------
    Widget sectionTitle(String text) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: AppText(
        text,
        style: TextStyle(
          fontSize: AppFontSize.fontSize15,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );

    Widget valueBox(String text) => Container(
      width: 58,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF232323) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE6E6E6),
        ),
      ),
      child: AppText(
        text,
        style: TextStyle(
          fontSize: AppFontSize.fontSize14,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );

    Widget slider({
      required double value,
      required double max,
      required int divisions,
      required ValueChanged<double> onChanged,
    }) {
      return SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 2,
          activeTrackColor: fg,
          inactiveTrackColor: fg.withValues(alpha: .15),
          thumbColor: fg,
          overlayColor: fg.withValues(alpha: .1),
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        ),
        child: Slider(
          value: value.clamp(0.0, max).toDouble(),
          min: 0,
          max: max,
          divisions: divisions,
          onChanged: (v) => setState(() => onChanged(v)),
          onChangeEnd: (_) {
            if (hasType && count > 0) apply();
          },
        ),
      );
    }

    Widget labelledSlider(
      String label,
      String hint,
      double value,
      double max,
      int divisions,
      ValueChanged<double> onChanged,
    ) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            label,
            style: TextStyle(
              fontSize: AppFontSize.fontSize13,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: slider(
                  value: value,
                  max: max,
                  divisions: divisions,
                  onChanged: onChanged,
                ),
              ),
              valueBox('${value.toStringAsFixed(1)}s'),
            ],
          ),
          AppText(
            hint,
            style: TextStyle(
              fontSize: AppFontSize.fontSize11,
              color: fg.withValues(alpha: .55),
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
    }

    Widget typeTile(ItemAnimationType t) {
      final selected = _grpType == t;
      final isNone = t == ItemAnimationType.none;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() => _grpType = t);
            if (count == 0) {
              _toast(
                'Tap items on the canvas to add them to the group',
                ToastType.info,
              );
              return;
            }
            apply();
          },
          child: SizedBox(
            width: 62,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isNone
                        ? soft
                        : (selected ? accent.withValues(alpha: .08) : bg),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? accent
                          : (isNone
                                ? Colors.transparent
                                : accent.withValues(alpha: .28)),
                      width: selected ? 2 : 1,
                    ),
                  ),
                  child: Icon(
                    t.icon,
                    size: 28,
                    color: isNone ? Colors.grey.shade600 : accent,
                  ),
                ),
                const SizedBox(height: 4),
                AppText(
                  t.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? accent : fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget modeChip(ItemAnimationMode m) {
      final selected =
          _grpMode == m ||
          (m == ItemAnimationMode.entrance &&
              _grpMode == ItemAnimationMode.both);
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(right: m == ItemAnimationMode.exit ? 0 : 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() => _grpMode = m);
              apply();
            },
            child: Container(
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? Colors.black : soft,
                borderRadius: BorderRadius.circular(12),
                border: isDark && selected
                    ? Border.all(color: Colors.white24)
                    : null,
              ),
              child: AppText(
                m.label,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : fg,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget dropdown<T>({
      required T value,
      required List<T> values,
      required String Function(T) labelOf,
      required IconData Function(T) iconOf,
      required ValueChanged<T> onSelected,
    }) {
      return PopupMenuButton<T>(
        onSelected: onSelected,
        color: bg,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        constraints: BoxConstraints(
          minWidth: MediaQuery.of(context).size.width - 60,
        ),
        itemBuilder: (_) => values.map((v) {
          final sel = v == value;
          return PopupMenuItem<T>(
            value: v,
            height: 44,
            child: Row(
              children: [
                Icon(iconOf(v), size: 18, color: sel ? accent : fg),
                const SizedBox(width: 14),
                AppText(
                  labelOf(v),
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize14,
                    fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                    color: sel ? accent : fg,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
        child: Container(
          height: 48,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: soft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(iconOf(value), size: 18, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: AppText(
                  labelOf(value).toUpperCase(),
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w600,
                    color: fg.withValues(alpha: .8),
                  ),
                ),
              ),
              Icon(Icons.arrow_drop_down_rounded, color: fg, size: 26),
            ],
          ),
        ),
      );
    }

    Widget tab(String label) => Padding(
      padding: const EdgeInsets.only(right: 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            label,
            style: TextStyle(
              fontSize: AppFontSize.fontSize13,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
          const SizedBox(height: 4),
          Container(height: 2, width: 52, color: accent),
        ],
      ),
    );

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.42,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [BoxShadow(blurRadius: 10, color: Color(0x33000000))],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  tab('ANIMATE'),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3568F5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: AppText(
                      '$count selected',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: AppFontSize.fontSize11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  closeBtn(),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  quick(Icons.select_all_rounded, provider.selectAllForMulti),
                  quick(
                    Icons.deselect_rounded,
                    count == 0 ? null : provider.clearMultiSelection,
                  ),
                  quick(
                    Icons.replay_rounded,
                    (count == 0 || !hasType)
                        ? null
                        : () => provider.previewGroupAnimation(),
                  ),
                  quick(
                    Icons.check_rounded,
                    () => _toggleMultiSelectMode(provider),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: count >= 2 ? () => _groupElements(provider) : null,
                child: Opacity(
                  opacity: count >= 2 ? 1 : .4,
                  child: Container(
                    height: 46,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: soft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.grid_view_rounded, size: 18, color: fg),
                        const SizedBox(width: 8),
                        AppText(
                          'Group elements',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize13,
                            fontWeight: FontWeight.w600,
                            color: fg,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (count == 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: AppText(
                    'Tap text, images or shapes on the canvas to add them to the group.',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize12,
                      color: fg.withValues(alpha: .65),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              SizedBox(
                height: 84,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: ItemAnimationType.values.map(typeTile).toList(),
                ),
              ),
              if (hasType) ...[
                sectionTitle('${_grpType.label} animation Settings'),
                Row(
                  children: ItemAnimationMode.values
                      .where((m) => m != ItemAnimationMode.both)
                      .map(modeChip)
                      .toList(),
                ),
                const SizedBox(height: 12),
                if (_grpType.hasDirection) ...[
                  dropdown<ItemAnimDirection>(
                    value: _grpDir,
                    values: ItemAnimDirection.values,
                    labelOf: (d) => d.label,
                    iconOf: (d) => d.icon,
                    onSelected: (d) {
                      setState(() => _grpDir = d);
                      apply();
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                if (_grpType.hasAxis) ...[
                  dropdown<ItemAnimAxis>(
                    value: _grpAxis,
                    values: ItemAnimAxis.values,
                    labelOf: (a) => a.label,
                    iconOf: (a) => a.icon,
                    onSelected: (a) {
                      setState(() => _grpAxis = a);
                      apply();
                    },
                  ),
                  const SizedBox(height: 6),
                ],
                labelledSlider(
                  'Start delay (0-2.9s)',
                  'When the first item starts.',
                  _grpDelay,
                  2.9,
                  29,
                  (v) => _grpDelay = v,
                ),
                labelledSlider(
                  'Gap between items (0-1s)',
                  '0 = all together. More = one after another, in the order 1, 2, 3...',
                  _grpStagger,
                  1.0,
                  10,
                  (v) => _grpStagger = v,
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    if (count == 0) {
                      _toast('Select items first', ToastType.info);
                      return;
                    }
                    provider.previewGroupAnimation();
                    setState(() => _grpCollapsed = true);
                  },
                  child: Container(
                    height: 46,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent, width: 1.4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_arrow_rounded,
                          color: accent,
                          size: 22,
                        ),
                        const SizedBox(width: 6),
                        AppText(
                          'PREVIEW ANIMATION',
                          style: TextStyle(
                            color: accent,
                            fontSize: AppFontSize.fontSize13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  bool _supportsAnimation(EditorProvider provider, String id) {
    final matches = provider.items.where((e) => e.id == id);
    if (matches.isEmpty) return false;
    return !_isCanvasBackground(matches.first);
  }

  void _openAnimatePanel(EditorProvider provider, String id, {int tab = 1}) {
    setState(() {
      _animatePanelItemId = id;
      _panelOrigin = _sheetOrigin;
      _animatePanelTab = tab;
      // Animate opens as a slim bar so the canvas stays big; the tune
      // button expands the full settings.
      _animatePanelCollapsed = tab != 0;
    });
  }

  void _closeAnimatePanel() {
    if (_animatePanelItemId == null) return;
    setState(() {
      _animatePanelItemId = null;
      _animatePanelCollapsed = false;
    });
  }

  /// Shrinks the ANIMATE panel to a slim bar so the canvas (and the animation
  /// preview) gets almost the whole screen.
  void _collapseAnimatePanel() {
    if (_animatePanelCollapsed) return;
    setState(() => _animatePanelCollapsed = true);
  }

  Widget _buildAnimatePanel(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final id = provider.selectedItemId;
    if (id == null) return const SizedBox.shrink();
    final matches = provider.items.where((e) => e.id == id);
    if (matches.isEmpty) return const SizedBox.shrink();

    final item = matches.first;
    final anim = provider.itemAnimation(id);
    final locked = provider.isItemLocked(id);
    final isText = EditableItemWidget.isTextType(item.type);
    // Effects tab only exists for text.
    final showEffects = isText && _animatePanelTab == 0;

    final bg = isDark ? const Color(0xFF1A1A1A) : Colors.white;
    final fg = isDark ? Colors.white : const Color(0xFF171717);
    final soft = isDark ? const Color(0xFF2B2B2B) : const Color(0xFFF3F3F3);
    const accent = Color(0xFFE53935);

    final firstTabLabel = isText
        ? 'EFFECTS'
        : (item.type == 'image'
              ? 'IMAGE'
              : (item.type == 'video' ? 'VIDEO' : 'ELEMENT'));

    Widget tab(String label, bool active, VoidCallback onTap) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(right: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(
                label,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  fontWeight: FontWeight.w600,
                  color: active ? accent : fg.withValues(alpha: .65),
                ),
              ),
              const SizedBox(height: 4),
              Container(height: 2, width: active ? 52 : 0, color: accent),
            ],
          ),
        ),
      );
    }

    Widget quick(
      IconData icon,
      VoidCallback onTap, {
      bool active = false,
      bool danger = false,
      String? image,
    }) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: active ? const Color(0xFFFFE4E5) : const Color(0xFFF3F3F3),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: image != null
              ? Image.asset(image, width: 24, height: 24, fit: BoxFit.contain)
              : Icon(icon, size: 22, color: (danger || active) ? accent : fg),
        ),
      );
    }

    // One selectable tile (used by both the effects and animation rows).
    Widget tile({
      required IconData icon,
      required String label,
      required bool selected,
      required bool isNone,
      required VoidCallback onTap,
    }) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            width: 62,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isNone
                        ? soft
                        : (selected ? accent.withValues(alpha: .08) : bg),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? accent
                          : (isNone
                                ? Colors.transparent
                                : accent.withValues(alpha: .28)),
                      width: selected ? 2 : 1,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 28,
                    color: isNone ? Colors.grey.shade600 : accent,
                  ),
                ),
                const SizedBox(height: 4),
                AppText(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? accent : fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget sectionTitle(String text) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: AppText(
        text,
        style: TextStyle(
          fontSize: AppFontSize.fontSize15,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );

    Widget valueBox(String text) => Container(
      width: 58,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF232323) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE6E6E6),
        ),
      ),
      child: AppText(
        text,
        style: TextStyle(
          fontSize: AppFontSize.fontSize15,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );

    Widget slider({
      required double value,
      required double min,
      required double max,
      required ValueChanged<double> onChanged,
      ValueChanged<double>? onChangeEnd,
      int? divisions,
    }) {
      return SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 2,
          activeTrackColor: fg,
          inactiveTrackColor: fg.withValues(alpha: .15),
          thumbColor: fg,
          overlayColor: fg.withValues(alpha: .1),
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        ),
        child: Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      );
    }

    // "Offset  ----o----  [30]" row used by effect settings.
    Widget labelledSlider({
      required String label,
      required double value,
      required double min,
      required double max,
      required String display,
      required ValueChanged<double> onChanged,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            SizedBox(
              width: 74,
              child: AppText(
                label,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize14,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            Expanded(
              child: slider(
                value: value,
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
            valueBox(display),
          ],
        ),
      );
    }

    // "Delay (0-2.9s)" with the slider underneath.
    Widget delaySlider() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            'Delay (0-2.9s)',
            style: TextStyle(
              fontSize: AppFontSize.fontSize13,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: slider(
                  value: anim.delay,
                  min: 0,
                  max: 2.9,
                  divisions: 29,
                  onChanged: (v) => provider.setItemAnimationDelay(id, v),
                  onChangeEnd: (_) {
                    provider.previewItemAnimation(id);
                    _collapseAnimatePanel();
                  },
                ),
              ),
              valueBox(anim.delay.toStringAsFixed(1)),
            ],
          ),
        ],
      );
    }

    // Grey rounded dropdown button + popup list (red = selected).
    Widget dropdown<T>({
      required T value,
      required List<T> values,
      required String Function(T) labelOf,
      required IconData Function(T) iconOf,
      required ValueChanged<T> onSelected,
    }) {
      return PopupMenuButton<T>(
        onSelected: onSelected,
        color: bg,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        constraints: BoxConstraints(
          minWidth: MediaQuery.of(context).size.width - 60,
        ),
        itemBuilder: (_) => values.map((v) {
          final selected = v == value;
          return PopupMenuItem<T>(
            value: v,
            height: 44,
            child: Row(
              children: [
                Icon(iconOf(v), size: 18, color: selected ? accent : fg),
                const SizedBox(width: 14),
                AppText(
                  labelOf(v),
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? accent : fg,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
        child: Container(
          height: 48,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: soft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(iconOf(value), size: 18, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: AppText(
                  labelOf(value).toUpperCase(),
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w600,
                    color: fg.withValues(alpha: .8),
                  ),
                ),
              ),
              Icon(Icons.arrow_drop_down_rounded, color: fg, size: 26),
            ],
          ),
        ),
      );
    }

    Widget colorChips(Color current, ValueChanged<Color> onPick) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Row(
          children: [
            SizedBox(
              width: 74,
              child: AppText(
                'Color',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize14,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => showCanvaColorPicker(
                context,
                initial: current,
                isDark: Theme.of(context).brightness == Brightness.dark,
                captureCanvas: _captureCanvasForPicker,
                onChanged: onPick, // live
              ),
              child: Container(
                width: 120,
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade400),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: current,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppText(
                        '#${(current.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize12,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // EFFECTS body (text only)
    List<Widget> effectsBody() {
      final fx = provider.textEffect(id);
      return [
        SizedBox(
          height: 84,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: TextEffectType.values.map((t) {
              return tile(
                icon: t.icon,
                label: t.label,
                selected: fx.type == t,
                isNone: t == TextEffectType.none,
                onTap: () => provider.setTextEffectType(id, t),
              );
            }).toList(),
          ),
        ),
        if (!fx.isNone) ...[
          sectionTitle('${fx.type.label} Settings'),
          ...fx.type.sliders.map((spec) {
            final v = fx.valueOf(spec.key);
            return labelledSlider(
              label: spec.label,
              value: v,
              min: spec.min,
              max: spec.max,
              display: '${v.round()}${spec.unit}',
              onChanged: (nv) => provider.updateTextEffect(
                id,
                (e) => e.withValue(spec.key, nv.roundToDouble()),
              ),
            );
          }),
          if (fx.type.hasColor)
            colorChips(
              fx.color,
              (c) => provider.updateTextEffect(id, (e) => e.copyWith(color: c)),
            ),
          if (fx.type.hasGlitchPresets) ...[
            const SizedBox(height: 6),
            Row(
              children: List.generate(kGlitchPresets.length, (i) {
                final selected = fx.glitchPreset == i;
                final colors = kGlitchPresets[i];
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: i == kGlitchPresets.length - 1 ? 0 : 8,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => provider.updateTextEffect(
                        id,
                        (e) => e.copyWith(glitchPreset: i),
                      ),
                      child: Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? accent
                                : (isDark
                                      ? Colors.white12
                                      : const Color(0xFFE6E6E6)),
                            width: selected ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 30,
                              height: 22,
                              child: Stack(
                                children: [
                                  Positioned(
                                    left: 0,
                                    child: CircleAvatar(
                                      radius: 10,
                                      backgroundColor: colors[0],
                                    ),
                                  ),
                                  Positioned(
                                    left: 11,
                                    child: CircleAvatar(
                                      radius: 10,
                                      backgroundColor: colors[1],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: AppText(
                                kGlitchPresetNames[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppFontSize.fontSize12,
                                  fontWeight: FontWeight.w600,
                                  color: fg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ],
      ];
    }

    // ANIMATE body
    Widget modeChip(ItemAnimationMode mode) {
      // BOTH is the same as ENTRANCE now (item always stays visible).
      final selected =
          anim.mode == mode ||
          (mode == ItemAnimationMode.entrance &&
              anim.mode == ItemAnimationMode.both);
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(
            right: mode == ItemAnimationMode.exit ? 0 : 8,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              provider.setItemAnimationMode(id, mode);
              _collapseAnimatePanel();
            },
            child: Container(
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? Colors.black : soft,
                borderRadius: BorderRadius.circular(12),
                border: isDark && selected
                    ? Border.all(color: Colors.white24)
                    : null,
              ),
              child: AppText(
                mode.label,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : fg,
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Rotate: Clockwise / Anticlockwise button (red border = selected).
    Widget rotateDirButton(bool cw) {
      final selected = anim.clockwise == cw;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            provider.setItemAnimationClockwise(id, cw);
            _collapseAnimatePanel();
          },
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? accent.withValues(alpha: .06) : soft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? accent : Colors.transparent,
                width: 1.4,
              ),
            ),
            child: Icon(
              cw ? Icons.rotate_right_rounded : Icons.rotate_left_rounded,
              size: 24,
              color: selected ? accent : fg,
            ),
          ),
        ),
      );
    }

    List<Widget> animateBody() {
      return [
        SizedBox(
          height: 84,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: ItemAnimationType.values.map((t) {
              return tile(
                icon: t.icon,
                label: t.label,
                selected: anim.type == t,
                isNone: t == ItemAnimationType.none,
                onTap: () {
                  provider.setItemAnimationType(id, t);
                  if (t != ItemAnimationType.none) _collapseAnimatePanel();
                },
              );
            }).toList(),
          ),
        ),
        if (!anim.isNone) ...[
          sectionTitle('${anim.type.label} animation Settings'),
          Row(
            children: ItemAnimationMode.values
                .where((m) => m != ItemAnimationMode.both)
                .map(modeChip)
                .toList(),
          ),
          const SizedBox(height: 12),
          if (anim.type.hasDirection) ...[
            dropdown<ItemAnimDirection>(
              value: anim.direction,
              values: ItemAnimDirection.values,
              labelOf: (d) => d.label,
              iconOf: (d) => d.icon,
              onSelected: (d) {
                provider.setItemAnimationDirection(id, d);
                _collapseAnimatePanel();
              },
            ),
            const SizedBox(height: 10),
          ],
          if (anim.type.hasAxis) ...[
            dropdown<ItemAnimAxis>(
              value: anim.axis,
              values: ItemAnimAxis.values,
              labelOf: (a) => a.label,
              iconOf: (a) => a.icon,
              onSelected: (a) {
                provider.setItemAnimationAxis(id, a);
                _collapseAnimatePanel();
              },
            ),
            const SizedBox(height: 6),
          ],
          if (anim.type.hasRotateOptions) ...[
            AppText(
              'Speed',
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: slider(
                    value: anim.speed,
                    min: 0.5,
                    max: 3.0,
                    divisions: 10,
                    onChanged: (v) => provider.setItemAnimationSpeed(id, v),
                    onChangeEnd: (_) {
                      provider.previewItemAnimation(id);
                      _collapseAnimatePanel();
                    },
                  ),
                ),
                valueBox('${anim.speed.toStringAsFixed(1)}x'),
              ],
            ),
            const SizedBox(height: 6),
            AppText(
              'Direction',
              style: TextStyle(
                fontSize: AppFontSize.fontSize13,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                rotateDirButton(true),
                const SizedBox(width: 10),
                rotateDirButton(false),
              ],
            ),
            const SizedBox(height: 10),
          ],
          delaySlider(),
        ],
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (anim.isNone) {
              _toast('Select an animation first', ToastType.info);
              return;
            }
            provider.previewItemAnimation(id);
            _collapseAnimatePanel();
          },
          child: Container(
            height: 46,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent, width: 1.4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.play_arrow_rounded, color: accent, size: 22),
                SizedBox(width: 6),
                AppText(
                  'PREVIEW ANIMATION',
                  style: TextStyle(
                    color: accent,
                    fontSize: AppFontSize.fontSize13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    // Slim bar: the canvas gets the freed space, so the animation preview is
    // big enough to actually see. Type chips + replay stay reachable.
    if (_animatePanelCollapsed && !showEffects) {
      Widget typeChip(ItemAnimationType t) {
        final sel = anim.type == t;
        return Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => provider.setItemAnimationType(id, t),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? accent.withValues(alpha: .15) : soft,
                borderRadius: BorderRadius.circular(18),
                border: sel ? Border.all(color: accent) : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(t.icon, size: 16, color: sel ? accent : fg),
                  const SizedBox(width: 6),
                  AppText(
                    t.label,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize12,
                      fontWeight: FontWeight.w600,
                      color: sel ? accent : fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: const [
            BoxShadow(blurRadius: 10, color: Color(0x33000000)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: ItemAnimationType.values.map(typeChip).toList(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Replay lives on the app bar PREVIEW button; close lives in
                // the full panel (tune -> X).
                quick(
                  Icons.tune_rounded,
                  () => setState(() => _animatePanelCollapsed = false),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.42,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: const [BoxShadow(blurRadius: 10, color: Color(0x33000000))],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  tab(firstTabLabel, showEffects, () {
                    if (isText) {
                      setState(() => _animatePanelTab = 0);
                    } else {
                      _closeAnimatePanel();
                    }
                  }),
                  tab('ANIMATE', !showEffects, () {
                    setState(() => _animatePanelTab = 1);
                  }),
                  const Spacer(),
                  // Close the panel -> back to the normal toolbar.
                  InkWell(
                    onTap: _closeAnimatePanel,
                    borderRadius: BorderRadius.circular(30),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFE5E5),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close, color: accent, size: 17),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  quick(
                    Icons.layers_rounded,
                    () {
                      _showLayerSheet(context, provider, id, isDark);
                    },
                    image: "assets/images/layer.png",
                    danger: true,
                  ),
                  quick(Icons.align_horizontal_left_rounded, () {
                    _showAlignSheet(context, provider, id, isDark);
                  }),
                  quick(
                    locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                    () {
                      provider.toggleItemLock(id);
                      _toast(
                        provider.isItemLocked(id) ? 'Locked' : 'Unlocked',
                        ToastType.success,
                      );
                    },
                    active: locked,
                  ),
                  quick(Icons.layers_rounded, () {
                    provider.duplicateItem(id);
                    if (provider.items.isNotEmpty) {
                      final last = provider.items.last;
                      if (last.id != null && last.id != id) {
                        provider.setSelectedItem(last.type, last.id);
                        setState(() => _animatePanelItemId = last.id);
                      }
                    }
                  }),
                  quick(
                    Icons.delete_rounded,
                    () {
                      provider.removeItem(id);
                      provider.clearSelection();
                      _closeAnimatePanel();
                    },
                    danger: true,
                    image: 'assets/images/delete.png',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...(showEffects ? effectsBody() : animateBody()),
            ],
          ),
        ),
      ),
    );
  }

  /// Single align implementation shared by the FORMAT sheet and the
  /// effects/animate panel "Align to page" sheet, so both behave the same.
  void _alignItemToPage(EditorProvider provider, String id, String where) {
    if (provider.isItemLocked(id)) {
      _toast('Item is locked. Unlock it first.', ToastType.info);
      return;
    }
    final matches = provider.items.where((e) => e.id == id);
    if (matches.isEmpty) return;
    final cur = matches.first;

    final s = cur.scale.clamp(0.01, 10.0).toDouble();
    final box = EditableItemWidget.isTextType(cur.type)
        ? EditableItemWidget.measureTextBox(cur, provider)
        : Size(cur.width, cur.height);
    final w = box.width * s;
    final h = box.height * s;

    // Rotation happens around the item's centre, so align using the
    // rotated bounding box instead of the raw (unrotated) box.
    final rot = cur.rotation.isFinite ? cur.rotation : 0.0;
    final cosA = math.cos(rot).abs();
    final sinA = math.sin(rot).abs();
    final bboxW = w * cosA + h * sinA;
    final bboxH = w * sinA + h * cosA;
    final padX = (bboxW - w) / 2; // how far the bbox sticks out of the box
    final padY = (bboxH - h) / 2;

    // Region to align inside: the smallest shape / image BEHIND this item that
    // contains its centre (e.g. the pill a text sits on). When the item is not
    // on top of anything, the whole page is used.
    var region = Rect.fromLTWH(
      0,
      0,
      provider.canvasWidth,
      provider.canvasHeight,
    );
    final selfIndex = provider.items.indexWhere((e) => e.id == id);
    final itemCentre = Offset(cur.position.dx + w / 2, cur.position.dy + h / 2);
    double bestArea = double.infinity;
    for (var i = 0; i < selfIndex; i++) {
      final o = provider.items[i];
      if (o.id == id) continue;
      final t = (o.type ?? '').toLowerCase();
      if (t == 'text' || t == 'textbox' || t == 'i-text' || t == 'video') {
        continue;
      }
      if (provider.isCanvasBackgroundItem(o)) continue;
      final os = o.scale.clamp(0.01, 10.0).toDouble();
      final ow = o.width * os;
      final oh = o.height * os;
      if (ow < 4 || oh < 4) continue;
      final oc = Offset(o.position.dx + ow / 2, o.position.dy + oh / 2);
      final orot = o.rotation.isFinite ? o.rotation : 0.0;
      final bw = ow * math.cos(orot).abs() + oh * math.sin(orot).abs();
      final bh = ow * math.sin(orot).abs() + oh * math.cos(orot).abs();
      final r = Rect.fromCenter(center: oc, width: bw, height: bh);
      // Must really hold the item, and must not be the full page.
      if (!r.contains(itemCentre)) continue;
      if (r.width >= provider.canvasWidth * 0.98 &&
          r.height >= provider.canvasHeight * 0.98) {
        continue;
      }
      if (r.width < bboxW * 0.9 && r.height < bboxH * 0.9) continue;
      final area = r.width * r.height;
      if (area < bestArea) {
        bestArea = area;
        region = r;
      }
    }

    var x = cur.position.dx;
    var y = cur.position.dy;
    switch (where) {
      case 'left':
        x = region.left + padX;
        break;
      case 'center':
        x = region.left + (region.width - w) / 2;
        break;
      case 'right':
        x = region.right - w - padX;
        break;
      case 'top':
        y = region.top + padY;
        break;
      case 'middle':
        y = region.top + (region.height - h) / 2;
        break;
      case 'bottom':
        y = region.bottom - h - padY;
        break;
    }
    // For text, left/center/right also set the inner text alignment so the
    // lines of multi-line text follow the same direction.
    if (EditableItemWidget.isTextType(cur.type)) {
      if (where == 'left') {
        provider.updateTextAlignment(id, TextAlign.left);
      } else if (where == 'center') {
        provider.updateTextAlignment(id, TextAlign.center);
      } else if (where == 'right') {
        provider.updateTextAlignment(id, TextAlign.right);
      }
    }
    provider.updatePosition(id, Offset(x, y));
  }

  void _showAlignSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    void alignTo(String where) => _alignItemToPage(provider, id, where);

    _showEditorSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      fitContent: true,
      builder: (ctx) {
        // Brand red + gray, same grey rounded-tile look as the other sheets.
        const brandRed = Color(0xFFFF252D);
        final grayText = isDark ? Colors.white70 : const Color(0xFF6B6B6B);
        final tileBg = isDark
            ? const Color(0xFF2A2A2A)
            : const Color(0xFFF6F6F6);

        Widget btn(IconData icon, String label, String where) {
          return Material(
            color: tileBg,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                alignTo(where);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 18, color: brandRed),
                    const SizedBox(width: 6),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: grayText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return SafeArea(
          child: _sheetShell(
            isDark: isDark,
            title: 'Align to page',
            shrink: true,
            child: GridView.count(
              shrinkWrap: true,
              crossAxisCount: 3,
              childAspectRatio: 2.3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                btn(Icons.align_horizontal_left, 'Left', 'left'),
                btn(Icons.align_horizontal_center, 'Center', 'center'),
                btn(Icons.align_horizontal_right, 'Right', 'right'),
                btn(Icons.align_vertical_top, 'Top', 'top'),
                btn(Icons.align_vertical_center, 'Middle', 'middle'),
                btn(Icons.align_vertical_bottom, 'Bottom', 'bottom'),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTextEditorToolbar(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final id = provider.selectedItemId;
    if (id == null) return const SizedBox.shrink();

    Widget tool(IconData icon, String label, VoidCallback onTap) {
      return _CurvedScrollItem(
        child: SizedBox(
        width: 64,
        child: Builder(
          builder: (toolContext) => InkWell(
          onTap: () {
            final box = toolContext.findRenderObject() as RenderBox;
            HapticFeedback.selectionClick();
            _sheetOrigin = box.localToGlobal(box.size.center(Offset.zero));
            onTap();
            _sheetOrigin = null;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 18,
                  height: 18,
                  child: Icon(icon, color: Colors.white, size: 18),
                ),
                const SizedBox(height: 7),
                AppText(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: AppFontSize.fontSize9,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
      );
    }

    return Container(
      height: 78,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            tool(Icons.text_fields_rounded, 'FONT', () {
              _showTextFontPicker(context, provider, id, isDark);
            }),
            tool(Icons.text_format_rounded, 'FORMAT', () {
              _showTextFormatBottomSheet(context, provider, id, isDark);
            }),
            tool(Icons.format_line_spacing_rounded, 'SPACING', () {
              _showTextSpacingBottomSheet(context, provider, id, isDark);
            }),
            tool(Icons.palette_rounded, 'COLOR', () {
              _showTextColorPicker(context, provider, id, isDark);
            }),
            tool(Icons.format_align_center_rounded, 'ALIGN', () {
              // Same "Align to page" sheet as the effects/animate panel.
              _showAlignSheet(context, provider, id, isDark);
            }),
            tool(Icons.layers_rounded, 'ORDER', () {
              _showTextOrderBottomSheet(context, provider, id, isDark);
            }),
            tool(Icons.auto_awesome, 'EFFECTS', () {
              _openAnimatePanel(provider, id, tab: 0);
            }),
            tool(Icons.animation, 'ANIMATE', () {
              _openAnimatePanel(provider, id, tab: 1);
            }),
          ],
        ),
      ),
    );
  }

  /// Radians -> degrees wrapped to -180..180 (for the Rotate slider).
  double _degFromRad(double rad) {
    if (!rad.isFinite) return 0;
    var d = rad * 180 / math.pi;
    d = d % 360;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  void _showTextFormatBottomSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    final item = provider.items.where((e) => e.id == id).firstOrNull;
    if (item == null) return;
    final alignments = <Map<String, dynamic>>[
      {'icon': Icons.format_align_left_rounded, 'value': TextAlign.left},
      {'icon': Icons.format_align_center_rounded, 'value': TextAlign.center},
      {'icon': Icons.format_align_right_rounded, 'value': TextAlign.right},
      {'icon': Icons.format_align_justify_rounded, 'value': TextAlign.justify},
    ];
    final sheetKey = GlobalKey();
    _showEditorSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // Canvas stays visible + touchable-looking above the sheet.
      barrierColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final current = provider.items.where((e) => e.id == id).firstOrNull;
          if (current == null) return const SizedBox.shrink();
          final fg = isDark ? Colors.white : const Color(0xFF222222);
          final bg = isDark ? const Color(0xFF17191E) : Colors.white;
          Widget iconButton(IconData icon, bool selected, VoidCallback onTap) =>
              InkWell(
                onTap: () {
                  onTap();
                  setSheetState(() {});
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFFFFE5E5)
                        : (isDark
                              ? const Color(0xFF292B31)
                              : const Color(0xFFF2F2F2)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: selected ? Colors.red : fg,
                    size: 23,
                  ),
                ),
              );
          Widget weightChip(String label, FontWeight w) {
            final selected = provider.textWeight(id) == w;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () {
                  provider.setTextWeight(id, w);
                  setSheetState(() {});
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 43,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFFFFE5E5)
                        : (isDark
                              ? const Color(0xFF292B31)
                              : const Color(0xFFF2F2F2)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? Colors.red : Colors.transparent,
                      width: 1.2,
                    ),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: selected ? Colors.red : fg,
                      fontSize: 14,
                      fontWeight: w,
                    ),
                  ),
                ),
              ),
            );
          }

          Widget sliderRow(
            String title,
            double value,
            double min,
            double max,
            ValueChanged<double> onChanged,
          ) {
            final safeValue = value.clamp(min, max).toDouble();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppText(
                        title,
                        style: TextStyle(
                          color: fg,
                          fontSize: AppFontSize.fontSize12,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF292B31)
                            : const Color(0xFFF5F5F5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: AppText(
                        safeValue.round().toString(),
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                // Tall touch area (the track itself stays 2px thin) so the
                // slider follows the finger anywhere near the line.
                SizedBox(
                  height: 36,
                  child: SliderTheme(
                    data: SliderTheme.of(sheetContext).copyWith(
                      activeTrackColor: Colors.red,
                      inactiveTrackColor: Colors.black12,
                      thumbColor: Colors.red,
                      overlayColor: Colors.red.withValues(alpha: .12),
                      trackHeight: 2,
                    ),
                    child: Slider(
                      value: safeValue,
                      min: min,
                      max: max,
                      onChanged: (v) {
                        onChanged(v);
                        setSheetState(() {});
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            );
          }

          return Container(
            key: sheetKey,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: AppText(
                            'Format',
                            style: TextStyle(
                              color: fg,
                              fontSize: AppFontSize.fontSize18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(sheetContext),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFE5E5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              color: Colors.red,
                              size: 17,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        iconButton(
                          Icons.format_bold_rounded,
                          provider.textWeight(id).value >= 700,
                          () => provider.toggleTextBold(id),
                        ),
                        // "Tт": toggles UPPERCASE <-> normal case.
                        // (Font picker is still available from the FONT tool.)
                        iconButton(
                          Icons.text_fields_rounded,
                          provider.isTextUpperCase(id),
                          () => provider.toggleTextCase(id),
                        ),
                        iconButton(
                          Icons.format_italic_rounded,
                          provider.textStyle(id) == FontStyle.italic,
                          () => provider.toggleTextItalic(id),
                        ),
                        iconButton(
                          Icons.format_underlined_rounded,
                          provider.textUnderline(id),
                          () => provider.toggleTextUnderline(id),
                        ),
                        iconButton(
                          Icons.strikethrough_s_rounded,
                          provider.textStrike(id),
                          () => provider.toggleTextStrike(id),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Weight: Regular 400 / Bold 700 / Extra Bold 800 / Black 900
                    SizedBox(
                      height: 43,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          weightChip('Thin', FontWeight.w100),
                          weightChip('Extra Light', FontWeight.w200),
                          weightChip('Light', FontWeight.w300),
                          weightChip('Regular', FontWeight.w400),
                          weightChip('Medium', FontWeight.w500),
                          weightChip('Semi Bold', FontWeight.w600),
                          weightChip('Bold', FontWeight.w700),
                          weightChip('Extra Bold', FontWeight.w800),
                          weightChip('Black', FontWeight.w900),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: alignments
                          .map(
                            (a) => Expanded(
                              child: Center(
                                child: iconButton(
                                  a['icon'] as IconData,
                                  provider.textAlignment(id) == a['value'],
                                  () {
                                    // Align ONLY inside the text's own editor box
                                    // (the selection line). The item is not moved
                                    // on the page.
                                    provider.updateTextAlignment(
                                      id,
                                      a['value'] as TextAlign,
                                    );
                                  },
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    sliderRow(
                      'Text Size',
                      current.fontSize,
                      8,
                      300,
                      (v) => provider.updateFontSize(id, v),
                    ),
                    sliderRow(
                      'Rotate',
                      // item.rotation is in RADIANS; the slider works in degrees.
                      _degFromRad(current.rotation),
                      -180,
                      180,
                      (v) => provider.updateRotation(id, v * math.pi / 180),
                    ),
                    sliderRow(
                      'Transparency',
                      current.opacity * 100,
                      0,
                      100,
                      (v) => provider.updateOpacity(id, v / 100),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => _setSheetLift(0));
  }

  void _showTextFontPicker(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    String current = '';
    for (final e in provider.items) {
      if (e.id == id) {
        current = (e.fontFamily ?? '')
            .split(',')
            .first
            .replaceAll(RegExp(r'''^["\s']+|["\s']+$'''), '')
            .trim();
        break;
      }
    }

    _showEditorSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _FontPickerSheet(
        isDark: isDark,
        current: current,
        onSelected: (name) {
          provider.updateFontFamily(id, name);
        },
      ),
    );
  }

  void _showTextSpacingBottomSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    _showEditorSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      fitContent: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final letterSpacing = provider
                .textLetterSpacing(id)
                .clamp(-2.0, 20.0)
                .toDouble();
            final lineSpacing = provider
                .textLineSpacing(id)
                .clamp(0.7, 3.0)
                .toDouble();
            final foreground = isDark ? Colors.white : const Color(0xFF171717);

            Widget spacingControl({
              required String label,
              required double value,
              required double min,
              required double max,
              required ValueChanged<double> onChanged,
            }) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AppText(
                            label,
                            style: TextStyle(
                              color: foreground,
                              fontSize: AppFontSize.fontSize12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Container(
                          constraints: const BoxConstraints(minWidth: 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF292929)
                                : const Color(0xFFF5F5F5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: AppText(
                            value.toStringAsFixed(1),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: foreground,
                              fontSize: AppFontSize.fontSize12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      height: 25,
                      child: SliderTheme(
                        data: SliderTheme.of(sheetContext).copyWith(
                          trackHeight: 3,
                          activeTrackColor: const Color(0xFFFF252D),
                          inactiveTrackColor: isDark
                              ? Colors.white24
                              : const Color(0xFFE0E0E0),
                          thumbColor: const Color(0xFFFF252D),
                          overlayColor: const Color(0x22FF252D),
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                        ),
                        child: Slider(
                          value: value,
                          min: min,
                          max: max,
                          onChanged: (next) {
                            onChanged(next);
                            setSheetState(() {});
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            return Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 60,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white30 : Colors.black26,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: AppText(
                            'Space',
                            style: TextStyle(
                              color: foreground,
                              fontSize: AppFontSize.fontSize18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.pop(sheetContext),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF44292B)
                                  : const Color(0xFFFFE5E6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 14,
                              color: Color(0xFFFF252D),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    spacingControl(
                      label: 'Letter Spacing',
                      value: letterSpacing,
                      min: -2,
                      max: 20,
                      onChanged: (value) =>
                          provider.updateTextLetterSpacing(id, value),
                    ),
                    spacingControl(
                      label: 'Line Spacing',
                      value: lineSpacing,
                      min: 0.7,
                      max: 3,
                      onChanged: (value) =>
                          provider.updateTextLineSpacing(id, value),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showTextOrderBottomSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    _showEditorSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      fitContent: true,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: AppText(
                        'Order',
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _sheetCloseButton(sheetContext, isDark: isDark),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.flip_to_front),
                title: const AppText('Bring to front'),
                onTap: () {
                  provider.bringToFront(id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.flip_to_back),
                title: const AppText('Send to back'),
                onTap: () {
                  provider.sendToBack(id);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMaskPreview(String url) {
    final clean = url.toLowerCase().split('?').first.split('#').first;
    final isSvg = clean.endsWith('.svg') || clean.endsWith('.svgz');

    if (isSvg) {
      return SvgPicture.network(
        url,
        fit: BoxFit.contain,
        placeholderBuilder: (_) => const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.broken_image_outlined, color: Colors.grey),
      );
    }

    return CachedNetworkImage(
      imageUrl: url,
      memCacheWidth: 800,
      fit: BoxFit.contain,
      errorWidget: (_, __, ___) =>
          const Icon(Icons.broken_image_outlined, color: Colors.grey),
      placeholder: (context, url) {
        return const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        );
      },
    );
  }

  /// Opens the mask list as a docked bottom panel (canvas stays visible).
  void _showApiMaskSheet(
    BuildContext context,
    EditorProvider provider,
    String itemId,
  ) {
    _panelOrigin = _sheetOrigin;
    setState(() => _maskPickerItemId = itemId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) provider.fetchElementCategory('masks', page: 1, limit: 30);
    });
  }

  Widget _buildMaskPickerPanel(EditorProvider provider, String itemId) {
    final masks = provider.assetCategoryItems('masks').toList();
    final loading = provider.isElementCategoryLoading('masks');

    void close() => setState(() => _maskPickerItemId = null);

    // Vertical grid like the web: 3 columns, name under each mask, 2 full rows
    // and a peek of the 3rd row so it is clear the list scrolls.
    const cols = 3;
    const gap = 10.0;
    const aspect = 0.8;
    final tile =
        (MediaQuery.of(context).size.width - 32 - gap * (cols - 1)) / cols;
    final tileH = tile / aspect;
    final gridH = tileH * 2.5 + gap * 2 + 18;

    return Container(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: AppText(
                      'Image Masks',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize16,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: close,
                    icon: const Icon(Icons.close_rounded, color: Colors.black),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: gridH,
              child: masks.isEmpty
                  ? Center(
                      child: loading
                          ? const CircularProgressIndicator(strokeWidth: 2)
                          : const AppText('No mask found'),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: gap,
                            mainAxisSpacing: gap,
                            childAspectRatio: aspect,
                          ),
                      itemCount: masks.length,
                      itemBuilder: (_, index) {
                        final mask = masks[index];
                        final realUrl = provider.assetCdnUrl(mask.s3Key);
                        final maskLocked = _isPremiumItem(mask);
                        // Premium masks may come without s3Key; use the
                        // preview image so the tile is not blank.
                        final url = realUrl.isNotEmpty
                            ? realUrl
                            : _maskPreviewUrl(mask);
                        final maskName = (mask.name ?? '').toString();
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: (url.isEmpty && !maskLocked)
                              ? null
                              : () async {
                                  if (maskLocked) {
                                    final visited = await _showPremiumDialog(
                                      context,
                                      kind: 'mask',
                                      name: maskName,
                                    );
                                    if (visited && mounted) {
                                      provider.resetElementCategoryRequest(
                                        'masks',
                                      );
                                      await provider.fetchElementCategory(
                                        'masks',
                                        page: 1,
                                        limit: 30,
                                      );
                                      if (mounted) setState(() {});
                                    }
                                    return;
                                  }
                                  provider.setImageMask(
                                    itemId,
                                    name: mask.name,
                                    url: url,
                                  );
                                  close();
                                },
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    8,
                                    8,
                                    4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: Colors.black12),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    children: [
                                      Expanded(
                                        child: url.isEmpty
                                            ? const Icon(
                                                Icons
                                                    .image_not_supported_outlined,
                                              )
                                            : _buildMaskPreview(url),
                                      ),
                                      const SizedBox(height: 4),
                                      AppText(
                                        maskName,
                                        maxLines: 2,
                                        textAlign: TextAlign.center,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 9,
                                          height: 1.15,
                                          color: Colors.black87,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (maskLocked)
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: _premiumBadge(),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Colours of the docked shape / outline panel (same as the sheets) ----
  bool _panelDark = false;

  Color get _panelBg => _panelDark ? const Color(0xFF17191E) : Colors.white;
  Color get _panelTile => _panelDark ? const Color(0xFF24262B) : Colors.white;
  Color get _panelBorder =>
      _panelDark ? Colors.white24 : const Color(0xFFE2E2E2);
  Color get _panelText => _panelDark ? Colors.white : const Color(0xFF1B1B1B);
  Color get _panelSelected =>
      _panelDark ? const Color(0xFF4A2024) : const Color(0xFFFFE3E3);

  BoxDecoration _panelBox(double radius, {bool selected = false}) {
    return BoxDecoration(
      color: selected ? _panelSelected : _panelTile,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: selected ? AppColors.appRed : _panelBorder),
    );
  }

  BoxDecoration get _panelDecoration => BoxDecoration(
    color: _panelBg,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
    boxShadow: const [BoxShadow(blurRadius: 10, color: Color(0x1F000000))],
  );

  /// Drag handle, title and round red close button, like the bottom sheets.
  Widget _panelHeader(String title, VoidCallback onClose) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: _panelDark ? Colors.white24 : const Color(0xFFD6D6D6),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppText(
                title,
                style: TextStyle(
                  color: _panelText,
                  fontSize: AppFontSize.fontSize16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            InkWell(
              onTap: onClose,
              customBorder: const CircleBorder(),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _panelSelected,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, color: Colors.red, size: 17),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _buildShapeEditorToolbar(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    _panelDark = isDark;
    final id = provider.selectedItemId;
    if (id == null) return const SizedBox.shrink();

    final item = provider.items.firstWhere(
      (e) => e.id == id,
      orElse: () => provider.items.first,
    );

    // Shape-images (Shapes panel) are recoloured through imageFill, real
    // shapes through item.color.
    final fillColor = item.type == 'image'
        ? (provider.imageFill(id) ?? Colors.black)
        : (item.color ?? Colors.white);
    final outlineColor = item.outlineColor;
    final outlineStyle = provider.outlineStyle(id);
    final outlineJoin = provider.outlineJoin(id);
    final hasCorner = provider.supportsCornerRadius(id);

    final tabs = <List<String>>[
      ['style', 'STYLE'],
      ['join', 'JOIN'],
      ['width', 'WIDTH'],
      if (hasCorner) ['corner', 'CORNER'],
      ['rotate', 'ROTATE'],
      ['opacity', 'OPACITY'],
    ];
    final activeTab = tabs.any((t) => t[0] == _shapeTab)
        ? _shapeTab
        : tabs.first[0];

    Widget panel;
    switch (activeTab) {
      case 'join':
        panel = _shapeJoinPanel(
          outlineJoin,
          (join) => provider.updateOutlineJoin(id, join),
        );
        break;
      case 'width':
        panel = _shapeStepSlider(
          valueText: item.outlineWidth.round().toString(),
          value: item.outlineWidth.clamp(0.0, 20.0).toDouble(),
          min: 0,
          max: 20,
          step: 1,
          onChanged: (v) => provider.updateOutline(id, v, outlineColor),
        );
        break;
      case 'corner':
        panel = _shapeStepSlider(
          valueText: provider.shapeCornerRadius(id).round().toString(),
          value: provider.shapeCornerRadius(id),
          min: 0,
          max: provider.shapeMaxCornerRadius(id),
          step: provider.shapeMaxCornerRadius(id) >= 40 ? 2 : 1,
          onChanged: (v) => provider.updateShapeCornerRadius(id, v),
        );
        break;
      case 'rotate':
        panel = _shapeStepSlider(
          valueText:
              '${(item.rotation.clamp(0.0, math.pi * 2) * 180 / math.pi).round()}°',
          value: item.rotation.clamp(0.0, math.pi * 2).toDouble(),
          min: 0,
          max: math.pi * 2,
          step: math.pi / 36,
          onChanged: (v) => provider.updateRotation(id, v),
        );
        break;
      case 'opacity':
        panel = _shapeStepSlider(
          valueText: '${(item.opacity.clamp(0.0, 1.0) * 100).round()}%',
          value: item.opacity.clamp(0.0, 1.0).toDouble(),
          min: 0,
          max: 1,
          step: 0.05,
          onChanged: (v) => provider.updateOpacity(id, v),
        );
        break;
      default:
        panel = _shapeStylePanel(
          outlineStyle,
          (style) => provider.updateOutlineStyle(id, style),
        );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: _panelDecoration,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _panelHeader('Shape', provider.clearSelection),
            if (!_showImageFilters)
              SizedBox(
                height: 60,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _shapeSwatchTile(
                      'FILL',
                      fillColor,
                      () => _showShapeColorPicker(
                        context,
                        provider,
                        id,
                        isOutline: false,
                      ),
                    ),
                    _shapeSwatchTile(
                      'OUTLINE',
                      outlineColor,
                      () => _showShapeColorPicker(
                        context,
                        provider,
                        id,
                        isOutline: true,
                      ),
                    ),
                    _shapeTile(
                      Icons.animation,
                      'ANIMATE',
                      () => _openAnimatePanel(provider, id),
                    ),
                    _shapeTile(
                      Icons.flip_to_front_rounded,
                      'FRONT',
                      () => provider.bringToFront(id),
                    ),
                    _shapeTile(
                      Icons.flip_to_back_rounded,
                      'BACK',
                      () => provider.sendToBack(id),
                    ),
                    _shapeTile(
                      Icons.copy_rounded,
                      'COPY',
                      () => provider.duplicateItem(id),
                    ),
                    _shapeTile(
                      Icons.delete_outline_rounded,
                      'DELETE',
                      () => provider.removeItem(id),
                      danger: true,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final t in tabs)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _shapeTab = t[0]),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: _panelBox(
                            16,
                            selected: activeTab == t[0],
                          ),
                          child: AppText(
                            t[1],
                            style: TextStyle(
                              color: activeTab == t[0]
                                  ? AppColors.appRed
                                  : _panelText,
                              fontSize: AppFontSize.fontSize10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 58,
              width: double.infinity,
              child: panel,
            ),
          ],
        ),
      ),
    );
  }

  /// Uniform square tile (icon + label) for the top row.
  Widget _shapeTile(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    final c = danger ? AppColors.appRed : _panelText;
    return _CurvedScrollItem(
      child: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 64,
          decoration: _panelBox(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 21, color: c),
              const SizedBox(height: 5),
              AppText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c,
                  fontSize: AppFontSize.fontSize8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// Same tile as [_shapeTile] but with a colour swatch instead of an icon.
  Widget _shapeSwatchTile(String label, Color color, VoidCallback onTap) {
    return _CurvedScrollItem(
      child: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Builder(
        builder: (tileContext) => InkWell(
        onTap: () {
          final box = tileContext.findRenderObject() as RenderBox;
          HapticFeedback.selectionClick();
          _sheetOrigin = box.localToGlobal(box.size.center(Offset.zero));
          onTap();
          _sheetOrigin = null;
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 64,
          decoration: _panelBox(14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: Colors.grey.shade400, width: 1.2),
                ),
              ),
              const SizedBox(height: 5),
              AppText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _panelText,
                  fontSize: AppFontSize.fontSize8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
      ),
      ),
    );
  }

  /// - / slider / + with the current value on top. Used by every numeric tab.
  Widget _shapeStepSlider({
    required String valueText,
    required double value,
    required double min,
    required double max,
    required double step,
    required ValueChanged<double> onChanged,
  }) {
    final hi = max <= min ? min + 1 : max;
    final v = value.isFinite ? value.clamp(min, hi).toDouble() : min;

    Widget btn(IconData icon, double delta) {
      return InkWell(
        onTap: () => onChanged((v + delta).clamp(min, hi).toDouble()),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 36,
          height: 36,
          decoration: _panelBox(10),
          child: Icon(icon, size: 20, color: AppColors.appRed),
        ),
      );
    }

    return Row(
      children: [
        btn(Icons.remove_rounded, -step),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: AppColors.appRed,
              inactiveTrackColor: AppColors.appRed.withValues(alpha: .2),
              thumbColor: AppColors.appRed,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(value: v, min: min, max: hi, onChanged: onChanged),
          ),
        ),
        btn(Icons.add_rounded, step),
        Container(
          width: 52,
          alignment: Alignment.centerRight,
          child: AppText(
            valueText,
            style: TextStyle(
              color: _panelText,
              fontSize: AppFontSize.fontSize14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _shapeStylePanel(String selected, ValueChanged<String> onChanged) {
    const styles = <String>['none', 'solid', 'dashed', 'dotted', 'fine_dotted'];
    const labels = <String>['NONE', 'SOLID', 'DASHED', 'DOTTED', 'FINE'];
    return Row(
      children: List.generate(styles.length, (i) {
        final active = selected == styles[i];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == styles.length - 1 ? 0 : 8),
            child: InkWell(
              onTap: () => onChanged(styles[i]),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                decoration: _panelBox(10, selected: active),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(34, 14),
                      painter: _OutlineStylePreviewPainter(
                        styles[i],
                        color: _panelText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppText(
                      labels[i],
                      style: TextStyle(
                        color: active ? AppColors.appRed : _panelText,
                        fontSize: AppFontSize.fontSize8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _shapeJoinPanel(String selected, ValueChanged<String> onChanged) {
    const joins = <String>['miter', 'bevel', 'round'];
    const labels = <String>['MITER', 'BEVEL', 'ROUND'];
    return Row(
      children: List.generate(joins.length, (i) {
        final active = selected == joins[i];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == joins.length - 1 ? 0 : 8),
            child: InkWell(
              onTap: () => onChanged(joins[i]),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                decoration: _panelBox(10, selected: active),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/${joins[i]}.png',
                      width: 20,
                      height: 20,
                      fit: BoxFit.contain,
                      color: active ? AppColors.appRed : _panelText,
                    ),
                    const SizedBox(height: 4),
                    AppText(
                      labels[i],
                      style: TextStyle(
                        color: active ? AppColors.appRed : _panelText,
                        fontSize: AppFontSize.fontSize8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _shapeColorTool(String label, Color color, VoidCallback onTap) {
    return _CurvedScrollItem(
      child: Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 72,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF1F232C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: Colors.white70),
                ),
              ),
              const SizedBox(height: 3),
              AppText(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: AppFontSize.fontSize8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// Picture of the design page for the colour picker's eyedropper.
  Future<ui.Image?> _captureCanvasForPicker() async {
    try {
      final box = _canvasKey.currentContext?.findRenderObject();
      if (box is! RenderRepaintBoundary) return null;
      return await box.toImage(pixelRatio: 2.0);
    } catch (_) {
      return null;
    }
  }

  Future<void> _showShapeColorPicker(
    BuildContext context,
    EditorProvider provider,
    String id, {
    required bool isOutline,
  }) async {
    final item = provider.items.firstWhere(
      (e) => e.id == id,
      orElse: () => provider.items.first,
    );

    final isImageFill = !isOutline && item.type == 'image';
    Color current = isOutline
        ? (item.outlineColor)
        : isImageFill
        ? (provider.imageFill(id) ?? Colors.black)
        : (item.color ?? Colors.white);

    void apply(Color c) {
      if (isOutline) {
        provider.updateOutline(id, item.outlineWidth, c);
      } else if (isImageFill) {
        provider.updateImageFill(id, c.a == 0 ? null : c);
      } else {
        provider.updateShapeFill(id, c);
      }
    }

    _colorOrigin = _sheetOrigin;
    final picked = await showCanvaColorPicker(
      context,
      initial: current,
      isDark: Theme.of(context).brightness == Brightness.dark,
      title: isOutline ? 'OUTLINE COLOR' : 'COLOR',
      allowReset: isImageFill,
      captureCanvas: _captureCanvasForPicker,
      onChanged: apply, // live preview on the page
    );
    _colorOrigin = null;
    // "Remove color" (image fill) comes back as transparent.
    if (picked != null && isImageFill && picked.a == 0) apply(picked);
  }

  Widget _shapeColorSlider(
    String label,
    double value,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 42,
          child: AppText(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
        ),
        Expanded(
          child: Slider(
            min: 0,
            max: max,
            value: value.clamp(0, max),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _buildImageEditorToolbar(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    final id = provider.selectedItemId;
    if (id == null || provider.items.isEmpty) {
      return const SizedBox.shrink();
    }

    final itemIndex = provider.items.indexWhere((e) => e.id == id);

    if (itemIndex == -1) {
      return const SizedBox.shrink();
    }

    final item = provider.items[itemIndex];
    if (_maskPickerItemId == id) {
      return _buildMaskPickerPanel(provider, id);
    }
    if (_imageOutlineItemId == id) {
      return _buildImageOutlineToolbar(context, provider, isDark);
    }
    if (provider.clipEditItemId == id) {
      return _buildClipEditToolbar(context, provider, id);
    }
    // Released mask: its own small toolbar (ADD IMAGE / CHANGE MASK ...).
    if (provider.isMaskPlaceholder(id)) {
      return _buildMaskPlaceholderToolbar(context, provider, isDark, id);
    }
    return Container(
      height: 124,
      color: Colors.white,
      child: Column(
        children: [
          // Delete action sits above the image tools, matching the requested layout.
          Container(
            height: 50,
            width: double.infinity,
            color: Colors.white,
            alignment: Alignment.center,
            child: Material(
              color: const Color(0xFFFFE2E2),
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () {
                  provider.removeItem(id);
                  provider.clearSelection();
                },
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Center(
                    child: Image.asset(
                      "assets/images/delete.png",
                      width: 25,
                      height: 25,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            height: 74,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A1A1A) : Colors.black,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: ListView(
              key: PageStorageKey<String>('image-tools-$id'),
              scrollDirection: Axis.horizontal,
              controller: ScrollController(),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              children: [
                _bottomTool(
                  Icons.close,
                  'CLOSE',
                  () => provider.clearSelection(),
                ),
                // Shapes from the Shapes panel: same first tools as a shape.
                if (provider.isShapeImage(id)) ...[
                  _shapeColorTool(
                    'FILL',
                    provider.imageFill(id) ?? Colors.black,
                    () => _showShapeColorPicker(
                      context,
                      provider,
                      id,
                      isOutline: false,
                    ),
                  ),
                  _bottomTool(
                    Icons.border_style_rounded,
                    'OUTLINE',
                    () => _openImageOutline(provider, id),
                  ),
                ],
                if (!_isCanvasBackground(item))
                  _bottomTool(
                    Icons.animation,
                    'ANIMATE',
                    () => _openAnimatePanel(provider, id),
                  ),
                if (item.type == 'image' || item.type == 'video')
                  _bottomTool(Icons.swap_horiz_rounded, 'REPLACE', () {
                    // Next picked image / video replaces THIS one; animation,
                    // position, size, mask... stay on the layer.
                    provider.beginReplaceImage(id);
                    _showMediaBottomSheet(context, provider, isDark);
                  }),
                if (item.type == 'image' && _isCanvasBackground(item))
                  _bottomTool(Icons.layers_clear_rounded, 'DETACH BG', () {
                    provider.detachBackground(id);
                    if (mounted) setState(() {});
                    _toast(
                      'Background detached. You can move it now.',
                      ToastType.success,
                    );
                  }),
                _bottomTool(
                  Image.asset("assets/images/edit_upload.png"),
                  'UPLOADS',
                  () {
                    provider.cancelReplaceImage();
                    _showMediaBottomSheet(context, provider, isDark);
                  },
                ),
                /*  _bottomTool(
                  Image.asset("assets/images/gallery.png"),
                  'IMAGES',
                      () {
                    provider.cancelReplaceImage();
                    _showMediaBottomSheet(context, provider, isDark);
                  },
                ),*/
                if (!_isBackgroundLike(item))
                  _bottomTool(
                    Image.asset("assets/images/crop.png"),
                    'CROP',
                    () => _cropSelectedImage(context, provider, id),
                  ),
                _bottomTool(
                  Image.asset("assets/images/set_us_bg.png"),
                  'SET US BG',
                  () async {
                    final url = item.contentUrl;
                    if (url != null && url.isNotEmpty) {
                      await _confirmReplaceBackground(
                        context,
                        provider,
                        url,
                        selectedItemId: id,
                      );
                    }
                  },
                ),
                // ONE button: no mask yet -> MASK (pick a mask); a mask is
                // already applied -> EDIT MASK (the mask stays fixed, drag /
                // scale the picture behind it, swap the mask, then DONE /
                // CANCEL / RELEASE).
                if (provider.hasEditableMask(id))
                  _bottomTool(
                    Icons.open_with_rounded,
                    'EDIT MASK',
                    () => provider.beginClipEdit(id),
                  )
                else
                  _bottomTool(
                    Image.asset("assets/images/mask.png"),
                    'MASK',
                    () => _showApiMaskSheet(context, provider, id),
                  ),
                _bottomTool(
                  Image.asset("assets/images/magic_pen.png"),
                  'REMOVE BG',
                  () => _showRemoveBgSheet(context, provider, id, isDark),
                ),

                _bottomTool(
                  Image.asset("assets/images/scan_barcode.png"),
                  'ADJUST',
                  () => _showAdjustSheet(context, provider, id, isDark),
                ),
                if (!provider.isShapeImage(id) &&
                    !_isCanvasBackground(item) &&
                    item.type != 'video')
                  _bottomTool(
                    Icons.border_style_rounded,
                    'OUTLINE',
                    () => _openImageOutline(provider, id),
                  ),
                _bottomTool(
                  Image.asset("assets/images/gallery_edit.png"),
                  'EDIT',
                  () => _showEditSheet(context, provider, id, isDark),
                ),
                _bottomTool(
                  Image.asset("assets/images/layer.png"),
                  'LAYER',
                  () => _showLayerSheet(context, provider, id, isDark),
                ),
                _bottomTool(
                  Image.asset("assets/images/lock.png"),
                  provider.isItemLocked(id) ? 'UNLOCK' : 'LOCK',
                  () {
                    provider.toggleItemLock(id);
                    _toast(
                      provider.isItemLocked(id) ? 'Locked' : 'Unlocked',
                      ToastType.success,
                    );
                  },
                ),
              ],
            ),
          ),
          if (_showFlipOptions && !_showImageFilters)
            Container(
              width: double.infinity,
              color: Colors.black,
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: AppText(
                      'Flip',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: AppFontSize.fontSize14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _flipOption(
                          Icons.flip_rounded,
                          'Flip Horizontal',
                          () => provider.flipImageHorizontal(id),
                        ),
                      ),
                      Expanded(
                        child: _flipOption(
                          Icons.flip_rounded,
                          'Flip Vertical',
                          () => provider.flipImageVertical(id),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---- EDIT MASK (masked picture) ----
  // Same flow as the web editor: the mask window is fixed, the whole picture
  // is shown faded behind it; drag the picture / use the corner handles to
  // place it inside the mask. All masks are listed here, so the shape can be
  // swapped without leaving EDIT MASK.
  //   DONE    keeps the result
  //   CANCEL  restores the previous look
  //   RELEASE removes the mask from the picture and puts it on the canvas as
  //           its own layer (move / rotate / resize it, drop an image on it)
  Widget _buildClipEditToolbar(
    BuildContext context,
    EditorProvider provider,
    String id,
  ) {
    // First call loads the mask list, later calls return immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) provider.fetchElementCategory('masks', page: 1, limit: 30);
    });
    final masks = provider.assetCategoryItems('masks').toList();
    // Same design as the mask picker: 3 columns, name under each mask,
    // premium badge. Shows 1 full row and a peek of the 2nd so it scrolls.
    const maskCols = 3;
    const maskGap = 10.0;
    const maskAspect = 0.8;
    final maskTile =
        (MediaQuery.of(context).size.width - 24 - maskGap * (maskCols - 1)) /
        maskCols;
    final maskGridH = (maskTile / maskAspect) * 1.6 + maskGap;
    final loadingMasks = provider.isElementCategoryLoading('masks');
    final currentMask = provider.imageMaskName(id);

    Widget pill(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool primary = false,
    }) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: primary ? AppColors.appRed : Colors.white12,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: Colors.white, size: 16),
                    const SizedBox(width: 5),
                    AppText(
                      label,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: AppFontSize.fontSize12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                pill(
                  Icons.check_rounded,
                  'Done',
                  () => provider.commitClipEdit(),
                  primary: true,
                ),
                pill(
                  Icons.close_rounded,
                  'Cancel',
                  () => provider.cancelClipEdit(),
                ),
                pill(
                  Icons.layers_clear_rounded,
                  'Release',
                  () => provider.releaseImageClip(id),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AppText(
                'Drag the picture to reposition it, or use its corner '
                'handles to scale it inside the mask. Tap a mask below to '
                'change the shape.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: AppFontSize.fontSize12,
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: maskGridH,
              child: masks.isEmpty
                  ? Center(
                      child: loadingMasks
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : AppText(
                              'No mask found',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: AppFontSize.fontSize12,
                              ),
                            ),
                    )
                  : GridView.builder(
                      padding: EdgeInsets.zero,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: maskCols,
                            crossAxisSpacing: maskGap,
                            mainAxisSpacing: maskGap,
                            childAspectRatio: maskAspect,
                          ),
                      itemCount: masks.length,
                      itemBuilder: (_, index) {
                        final mask = masks[index];
                        final realUrl = provider.assetCdnUrl(mask.s3Key);
                        final maskLocked = _isPremiumItem(mask);
                        final url = realUrl.isNotEmpty
                            ? realUrl
                            : _maskPreviewUrl(mask);
                        final selected =
                            currentMask != null && currentMask == mask.name;
                        final tile = Container(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? AppColors.appRed
                                  : Colors.black12,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Expanded(
                                child: url.isEmpty
                                    ? const Icon(
                                        Icons.image_not_supported_outlined,
                                      )
                                    : _buildMaskPreview(url),
                              ),
                              const SizedBox(height: 4),
                              AppText(
                                (mask.name ?? '').toString(),
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9,
                                  height: 1.15,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        );
                        return GestureDetector(
                          onTap: (url.isEmpty && !maskLocked)
                              ? null
                              : () async {
                                  if (maskLocked) {
                                    final visited = await _showPremiumDialog(
                                      context,
                                      kind: 'mask',
                                      name: (mask.name ?? '').toString(),
                                    );
                                    if (visited && mounted) {
                                      provider.resetElementCategoryRequest(
                                        'masks',
                                      );
                                      await provider.fetchElementCategory(
                                        'masks',
                                        page: 1,
                                        limit: 30,
                                      );
                                      if (mounted) setState(() {});
                                    }
                                    return;
                                  }
                                  provider.swapMaskInEdit(
                                    id,
                                    name: mask.name,
                                    url: url,
                                  );
                                },
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(child: tile),
                              if (maskLocked)
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: _premiumBadge(),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Released mask = stand-alone MASK layer ----
  // Move / rotate / resize it with the normal handles. Drag a picture onto it
  // (or ADD IMAGE) to fill it; a filled mask is a normal masked picture again
  // (EDIT MASK / double tap).
  Widget _buildMaskPlaceholderToolbar(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
    String id,
  ) {
    return Container(
      height: 124,
      color: Colors.white,
      child: Column(
        children: [
          Container(
            height: 50,
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: AppText(
                    'Drag an image or video onto this mask to fill it.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.black54,
                      fontSize: AppFontSize.fontSize12,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Material(
                  color: const Color(0xFFFFE2E2),
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () {
                      provider.removeItem(id);
                      provider.clearSelection();
                    },
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: Center(
                        child: Image.asset(
                          "assets/images/delete.png",
                          width: 25,
                          height: 25,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 74,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A1A1A) : Colors.black,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: ListView(
              key: PageStorageKey<String>('mask-layer-tools-$id'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              children: [
                _bottomTool(
                  Icons.close,
                  'CLOSE',
                  () => provider.clearSelection(),
                ),
                _bottomTool(
                  Icons.add_photo_alternate_outlined,
                  'ADD MEDIA',
                  () {
                    // The next picked image fills THIS mask.
                    provider.beginReplaceImage(id);
                    _showMediaBottomSheet(context, provider, isDark);
                  },
                ),
                _bottomTool(
                  Image.asset("assets/images/mask.png"),
                  'CHANGE MASK',
                  () => _showApiMaskSheet(context, provider, id),
                ),
                _bottomTool(
                  Image.asset("assets/images/layer.png"),
                  'LAYER',
                  () => _showLayerSheet(context, provider, id, isDark),
                ),
                _bottomTool(
                  Image.asset("assets/images/lock.png"),
                  provider.isItemLocked(id) ? 'UNLOCK' : 'LOCK',
                  () {
                    provider.toggleItemLock(id);
                    _toast(
                      provider.isItemLocked(id) ? 'Locked' : 'Unlocked',
                      ToastType.success,
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---- Image OUTLINE: same inline design as the shape toolbar ----

  void _openImageOutline(EditorProvider provider, String id) {
    _panelOrigin = _sheetOrigin;
    setState(() {
      _imageOutlineItemId = id;
      _shapeTab = 'style';
    });
  }

  void _closeImageOutline() {
    if (_imageOutlineItemId == null) return;
    setState(() => _imageOutlineItemId = null);
  }

  /// Picking a colour / style / width switches a hidden outline on and makes
  /// sure it is actually VISIBLE (solid style, real width, opaque colour).
  void _ensureImageOutlineOn(EditorProvider provider, String id) {
    final matches = provider.items.where((e) => e.id == id);
    if (matches.isEmpty) return;
    final it = matches.first;
    if (provider.outlineStyle(id) == 'none') {
      provider.updateOutlineStyle(id, 'solid');
    }
    final cur = provider.items.firstWhere((e) => e.id == id);
    final needWidth = cur.outlineWidth <= 0;
    final needColor = cur.outlineColor.a == 0;
    if (needWidth || needColor) {
      // Scale with the image so a big photo gets a visible border.
      final auto = (math.min(it.width, it.height) * 0.02)
          .clamp(3.0, 12.0)
          .toDouble();
      provider.updateOutline(
        id,
        needWidth ? auto : cur.outlineWidth,
        needColor ? Colors.black : cur.outlineColor,
      );
    }
  }

  Widget _buildImageOutlineToolbar(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    _panelDark = isDark;
    final id = provider.selectedItemId;
    if (id == null) return const SizedBox.shrink();
    final matches = provider.items.where((e) => e.id == id);
    if (matches.isEmpty) return const SizedBox.shrink();
    final item = matches.first;

    final outlineColor = item.outlineColor;
    final outlineStyle = provider.outlineStyle(id);
    final outlineJoin = provider.outlineJoin(id);

    const tabs = <List<String>>[
      ['style', 'STYLE'],
      ['join', 'JOIN'],
      ['width', 'WIDTH'],
    ];
    final activeTab = tabs.any((t) => t[0] == _shapeTab)
        ? _shapeTab
        : tabs.first[0];

    // STYLE tab shows the thickness slider when an outline is selected.
    final showThickness = activeTab == 'style' && outlineStyle != 'none';

    Widget thicknessSlider() => _shapeStepSlider(
      valueText: item.outlineWidth.round().toString(),
      value: item.outlineWidth.clamp(0.0, 30.0).toDouble(),
      min: 1,
      max: 30,
      step: 1,
      onChanged: (v) {
        _ensureImageOutlineOn(provider, id);
        final cur = provider.items.firstWhere((e) => e.id == id);
        provider.updateOutline(id, v, cur.outlineColor);
      },
    );

    Widget panel;
    switch (activeTab) {
      case 'join':
        panel = _shapeJoinPanel(outlineJoin, (join) {
          _ensureImageOutlineOn(provider, id);
          provider.updateOutlineJoin(id, join);
        });
        break;
      case 'width':
        panel = _shapeStepSlider(
          valueText: item.outlineWidth.round().toString(),
          value: item.outlineWidth.clamp(0.0, 30.0).toDouble(),
          min: 0,
          max: 30,
          step: 1,
          onChanged: (v) {
            if (v > 0) _ensureImageOutlineOn(provider, id);
            final cur = provider.items.firstWhere((e) => e.id == id);
            provider.updateOutline(id, v, cur.outlineColor);
          },
        );
        break;
      default:
        panel = _shapeStylePanel(outlineStyle, (style) {
          provider.updateOutlineStyle(id, style);
          if (style != 'none') _ensureImageOutlineOn(provider, id);
        });
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: _panelDecoration,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _panelHeader('Outline', _closeImageOutline),
            SizedBox(
              height: 60,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _shapeTile(
                    Icons.arrow_back_rounded,
                    'BACK',
                    _closeImageOutline,
                  ),
                  _shapeSwatchTile('OUTLINE', outlineColor, () async {
                    _ensureImageOutlineOn(provider, id);
                    await _showShapeColorPicker(
                      context,
                      provider,
                      id,
                      isOutline: true,
                    );
                  }),
                  _shapeTile(Icons.close_rounded, 'CLOSE', () {
                    _closeImageOutline();
                    provider.clearSelection();
                  }),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final t in tabs)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _shapeTab = t[0]),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: _panelBox(
                            16,
                            selected: activeTab == t[0],
                          ),
                          child: AppText(
                            t[1],
                            style: TextStyle(
                              color: activeTab == t[0]
                                  ? AppColors.appRed
                                  : _panelText,
                              fontSize: AppFontSize.fontSize11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 58,
              width: double.infinity,
              child: panel,
            ),
            if (showThickness) ...[
              const SizedBox(height: 8),
              thicknessSlider(),
            ],
          ],
        ),
      ),
    );
  }

  /// Same red round close button for every bottom sheet.
  Widget _sheetCloseButton(
    BuildContext ctx, {
    bool isDark = false,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap ?? () => Navigator.pop(ctx),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2A1A1C) : Colors.red.shade50,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.close, color: Colors.red, size: 18),
      ),
    );
  }

  Widget _sheetShell({
    required bool isDark,
    required String title,
    required Widget child,
    bool shrink = false,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: shrink ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Container(
            width: 58,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppText(
                  title,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize18,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF1B1B1B),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.red),
              ),
            ],
          ),
          if (shrink) child else Expanded(child: child),
        ],
      ),
    );
  }

  /// Outline colour / thickness / style for an image (or any item).
  void _showOutlineSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    const swatches = <Color>[
      Colors.white,
      Colors.black,
      Color(0xFFF44336),
      Color(0xFFFF9800),
      Color(0xFFFFEB3B),
      Color(0xFF66BB6A),
      Color(0xFF03A9F4),
      Color(0xFF4054B2),
      Color(0xFF9C27B0),
      Color(0xFFEC407A),
    ];
    const styles = <String>['none', 'solid', 'dashed', 'dotted', 'fine_dotted'];
    const labels = <String, String>{
      'none': 'None',
      'solid': 'Solid',
      'dashed': 'Dashed',
      'dotted': 'Dotted',
      'fine_dotted': 'Fine',
    };

    _showEditorSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: StatefulBuilder(
            builder: (ctx, setSheetState) {
              final matches = provider.items.where((e) => e.id == id);
              if (matches.isEmpty) return const SizedBox.shrink();
              final item = matches.first;
              final style = provider.outlineStyle(id);
              final active = style != 'none' && item.outlineWidth > 0;
              final fg = isDark ? Colors.white : const Color(0xFF222222);

              // Picking a colour / thickness switches the outline on.
              void ensureOn() {
                if (provider.outlineStyle(id) == 'none') {
                  provider.updateOutlineStyle(id, 'solid');
                }
              }

              return _sheetShell(
                isDark: isDark,
                title: 'Outline',
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        'Color',
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 38,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final c in swatches)
                              GestureDetector(
                                onTap: () {
                                  ensureOn();
                                  final cur = provider.items.firstWhere(
                                    (e) => e.id == id,
                                  );
                                  provider.updateOutline(
                                    id,
                                    cur.outlineWidth > 0
                                        ? cur.outlineWidth
                                        : 3.0,
                                    c,
                                  );
                                  setSheetState(() {});
                                },
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: c,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: active && item.outlineColor == c
                                          ? const Color(0xFF3568F5)
                                          : Colors.grey.shade400,
                                      width: active && item.outlineColor == c
                                          ? 3
                                          : 1,
                                    ),
                                  ),
                                ),
                              ),
                            GestureDetector(
                              onTap: () async {
                                ensureOn();
                                await _showShapeColorPicker(
                                  context,
                                  provider,
                                  id,
                                  isOutline: true,
                                );
                                setSheetState(() {});
                              },
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.grey),
                                ),
                                child: Icon(
                                  Icons.colorize,
                                  size: 18,
                                  color: fg,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          AppText(
                            'Thickness',
                            style: TextStyle(
                              color: fg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          AppText(
                            item.outlineWidth.toStringAsFixed(0),
                            style: TextStyle(color: fg),
                          ),
                        ],
                      ),
                      Slider(
                        value: item.outlineWidth.clamp(0.0, 30.0).toDouble(),
                        min: 0,
                        max: 30,
                        onChanged: (v) {
                          if (v > 0) ensureOn();
                          provider.updateOutline(id, v, item.outlineColor);
                          setSheetState(() {});
                        },
                      ),
                      AppText(
                        'Style',
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final st in styles)
                            ChoiceChip(
                              label: Text(labels[st]!),
                              selected: style == st,
                              onSelected: (_) {
                                provider.updateOutlineStyle(id, st);
                                setSheetState(() {});
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _showAdjustSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    _showEditorSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      fitContent: true,
      builder: (ctx) {
        return SafeArea(
          child: StatefulBuilder(
            builder: (ctx, setSheetState) {
              final item = provider.items.firstWhere((e) => e.id == id);
              return _sheetShell(
                isDark: isDark,
                title: 'Adjust',
                shrink: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _compactAdjustSlider('Opacity', item.opacity, 0, 1, (v) {
                      provider.updateOpacity(id, v);
                      setSheetState(() {});
                    }),
                    _compactAdjustSlider(
                      'Rotate',
                      item.rotation,
                      0,
                      math.pi * 2,
                      (v) {
                        provider.updateRotation(id, v);
                        setSheetState(() {});
                      },
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppText(
                        'Flip',
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => provider.flipImageHorizontal(id),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark
                                  ? Colors.white
                                  : const Color(0xFF222222),
                              side: BorderSide(
                                color: isDark
                                    ? Colors.white24
                                    : const Color(0xFFE2E2E2),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const RotatedBox(
                              quarterTurns: 0,
                              child: Icon(
                                Icons.flip,
                                size: 20,
                                color: AppColors.appRed,
                              ),
                            ),
                            label: const Text('HORIZONTAL'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => provider.flipImageVertical(id),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark
                                  ? Colors.white
                                  : const Color(0xFF222222),
                              side: BorderSide(
                                color: isDark
                                    ? Colors.white24
                                    : const Color(0xFFE2E2E2),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const RotatedBox(
                              quarterTurns: 1,
                              child: Icon(
                                Icons.flip,
                                size: 20,
                                color: AppColors.appRed,
                              ),
                            ),
                            label: const Text('VERTICAL'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _compactAdjustSlider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    final shown = value.clamp(min, max).toDouble();
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: AppText(
            label,
            style: TextStyle(
              fontSize: AppFontSize.fontSize12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.appRed,
              inactiveTrackColor: AppColors.appRed.withValues(alpha: .2),
              thumbColor: AppColors.appRed,
              overlayColor: AppColors.appRed.withValues(alpha: .12),
            ),
            child: Slider(
              min: min,
              max: max,
              value: shown,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 35,
          child: AppText(
            label == 'Rotate'
                ? '${(shown * 180 / math.pi).round()}°'
                : '${(shown * 100).round()}',
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  List<double> _filterPreviewMatrix(String filter) {
    switch (filter.toLowerCase()) {
      case 'festive':
      case 'summer':
        return const [
          // Strong warm/golden treatment so Festive is visibly different
          // from Normal, including on mostly grey product photos.
          1.22,
          0,
          0,
          0,
          24,
          0,
          1.08,
          0,
          0,
          8,
          0,
          0,
          0.58,
          0,
          -6,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'drama':
        return const [
          1.18,
          0,
          0,
          0,
          0,
          0,
          0.86,
          0,
          0,
          0,
          0,
          0,
          1.18,
          0,
          8,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'cali':
        return const [
          0.88,
          0,
          0,
          0,
          12,
          0,
          0.94,
          0,
          0,
          8,
          0,
          0,
          0.82,
          0,
          4,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'epic':
        return const [
          1.12,
          0,
          0,
          0,
          0,
          0,
          1.08,
          0,
          0,
          0,
          0,
          0,
          1.02,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'street':
      case 'retro':
        return const [
          0.92,
          0,
          0,
          0,
          10,
          0,
          0.86,
          0,
          0,
          5,
          0,
          0,
          0.72,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'grayscale':
        return const [
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'rosie':
      case 'whimsical':
        return const [
          1.02,
          0,
          0,
          0,
          8,
          0,
          0.90,
          0,
          0,
          0,
          0,
          0,
          1.08,
          0,
          10,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'edge':
        return const [
          1.25,
          0,
          0,
          0,
          0,
          0,
          1.25,
          0,
          0,
          0,
          0,
          0,
          1.25,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'nordic':
      case 'blues':
        return const [
          0.88,
          0,
          0,
          0,
          0,
          0,
          0.96,
          0,
          0,
          3,
          0,
          0,
          1.18,
          0,
          12,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'selfie':
        return const [
          1.08,
          0,
          0,
          0,
          8,
          0,
          1.02,
          0,
          0,
          4,
          0,
          0,
          0.92,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
      case 'normal':
      default:
        return const [
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ];
    }
  }

  void _showEditSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    const filters = [
      'normal',
      'festive',
      'drama',
      'cali',
      'epic',
      'street',
      'grayscale',
      'rosie',
      'edge',
      'nordic',
      'selfie',
      'blues',
      'whimsical',
      'summer',
      'retro',
    ];
    _showEditorSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            final item = provider.items.firstWhere((e) => e.id == id);
            return _sheetShell(
              isDark: isDark,
              title: 'Filters',
              child: Column(
                children: [
                  LayoutBuilder(
                    builder: (_, box) {
                      // 3 full cards + half of the 4th, so it looks scrollable.
                      const gap = 10.0;
                      final cardWidth = (box.maxWidth - gap * 3) / 3.5;
                      return SizedBox(
                        height: cardWidth + 26,
                        child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.zero,
                      itemCount: filters.length,
                      separatorBuilder: (_, __) => const SizedBox(width: gap),
                      itemBuilder: (context, index) {
                        final filter = filters[index];
                        final selected =
                            item.filterType.toLowerCase() == filter;
                        final source = (item.contentUrl ?? '').trim();
                        return GestureDetector(
                          onTap: () {
                            provider.setImageFilter(id, filter);
                            setSheetState(() {});
                          },
                          child: SizedBox(
                            width: cardWidth,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  height: cardWidth,
                                  width: cardWidth,
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: selected
                                          ? AppColors.appRed
                                          : isDark
                                          ? Colors.white24
                                          : const Color(0xFFE2E2E2),
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox.expand(
                                      child: source.isEmpty
                                      ? Container(
                                          color: Colors.grey.shade300,
                                          child: const Icon(
                                            Icons.image_outlined,
                                            size: 32,
                                          ),
                                        )
                                      : ColorFiltered(
                                          colorFilter: ColorFilter.matrix(
                                            _filterPreviewMatrix(filter),
                                          ),
                                          child:
                                              source.startsWith('http://') ||
                                                  source.startsWith('https://')
                                              ? CachedNetworkImage(
                                                  imageUrl: source,
                                                  fit: BoxFit.cover,
                                                  errorWidget: (_, __, ___) =>
                                                      Container(
                                                        color: Colors
                                                            .grey
                                                            .shade300,
                                                        child: const Icon(
                                                          Icons
                                                              .broken_image_outlined,
                                                        ),
                                                      ),
                                                )
                                              : Image.file(
                                                  File(source),
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      Container(
                                                        color: Colors
                                                            .grey
                                                            .shade300,
                                                        child: const Icon(
                                                          Icons
                                                              .broken_image_outlined,
                                                        ),
                                                      ),
                                                ),
                                        ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                AppText(
                                  filter[0].toUpperCase() + filter.substring(1),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: AppFontSize.fontSize12,
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? AppColors.appRed
                                        : isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? Colors.white24
                              : const Color(0xFFE2E2E2),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        children: [
                        _compactAdjustSlider(
                          'Intensity',
                          provider.imageFilterIntensity(id),
                          0,
                          1,
                          (v) {
                            provider.updateImageFilterIntensity(id, v);
                            setSheetState(() {});
                          },
                        ),
                        _compactAdjustSlider(
                          'Brightness',
                          item.brightness,
                          -1,
                          1,
                          (v) {
                            provider.updateImageColorAdjustments(
                              id,
                              brightness: v,
                            );
                            setSheetState(() {});
                          },
                        ),
                        _compactAdjustSlider('Contrast', item.contrast, .5, 2, (
                          v,
                        ) {
                          provider.updateImageColorAdjustments(id, contrast: v);
                          setSheetState(() {});
                        }),
                        _compactAdjustSlider(
                          'Saturation',
                          item.saturation,
                          0,
                          2,
                          (v) {
                            provider.updateImageColorAdjustments(
                              id,
                              saturation: v,
                            );
                            setSheetState(() {});
                          },
                        ),
                        _compactAdjustSlider(
                          'Tint',
                          provider.imageTint(id),
                          -100,
                          100,
                          (v) {
                            provider.updateImageTint(id, v);
                            setSheetState(() {});
                          },
                        ),
                        _compactAdjustSlider(
                          'Blur',
                          provider.imageBlur(id),
                          0,
                          20,
                          (v) {
                            provider.updateImageBlur(id, v);
                            setSheetState(() {});
                          },
                        ),
                      ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        provider.setImageFilter(id, 'normal');
                        provider.updateImageFilterIntensity(id, 1);
                        provider.updateImageColorAdjustments(
                          id,
                          brightness: 0,
                          contrast: 1,
                          saturation: 1,
                        );
                        provider.updateImageTint(id, 0);
                        provider.updateImageBlur(id, 0);
                        setSheetState(() {});
                      },
                      child: const Text('REVERT TO ORIGINAL'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _showLayerSheet(
    BuildContext context,
    EditorProvider provider,
    String id,
    bool isDark,
  ) {
    // Last tapped button, highlighted like the selected JOIN tile.
    var picked = '';
    _showEditorSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      fitContent: true,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheetState) {
            _panelDark = isDark;
            const actions = <List<String>>[
              ['forward-item', 'FORWARD'],
              ['backward-item', 'BACKWARD'],
              ['to_front', 'TO FRONT'],
              ['to_back', 'TO BACK'],
            ];
            void run(String key) {
              switch (key) {
                case 'forward-item':
                  provider.bringForward(id);
                  break;
                case 'backward-item':
                  provider.sendBackward(id);
                  break;
                case 'to_front':
                  provider.bringToFront(id);
                  break;
                case 'to_back':
                  provider.sendToBack(id);
                  break;
              }
              setSheetState(() => picked = key);
            }

            Widget tile(List<String> action) {
              final selected = picked == action[0];
              return Expanded(
                child: InkWell(
                  onTap: () => run(action[0]),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    height: 52,
                    decoration: _panelBox(10, selected: selected),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          'assets/images/${action[0]}.png',
                          width: 20,
                          height: 20,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: AppText(
                            action[1],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected ? AppColors.appRed : _panelText,
                              fontSize: AppFontSize.fontSize12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return _sheetShell(
              isDark: isDark,
              title: 'Layer',
              shrink: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        tile(actions[0]),
                        const SizedBox(width: 10),
                        tile(actions[1]),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        tile(actions[2]),
                        const SizedBox(width: 10),
                        tile(actions[3]),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _flipOption(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: Colors.white70),
            const SizedBox(width: 7),
            Flexible(
              child: AppText(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomTool(
    dynamic icon,
    String label,
    VoidCallback onTap, {
    bool selected = false,
    bool danger = false,
  }) {
    return _CurvedScrollItem(
      child: Padding(
      padding: const EdgeInsets.only(right: 5),
      child: Builder(
        builder: (toolContext) => InkWell(
        onTap: () {
          final box = toolContext.findRenderObject() as RenderBox;
          HapticFeedback.selectionClick();
          _sheetOrigin = box.localToGlobal(box.size.center(Offset.zero));
          onTap();
          // Not used by this tap (no sheet opened): forget it.
          _sheetOrigin = null;
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 62,
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon is IconData)
                Icon(icon, color: danger ? Colors.red : Colors.white, size: 18)
              else if (icon is Widget)
                SizedBox(width: 18, height: 18, child: icon),
              const SizedBox(height: 4),
              Flexible(
                child: AppText(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: AppFontSize.fontSize9,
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
    );
  }

  Source _musicSource(String path) => path.startsWith('http')
      ? UrlSource(path)
      : path.startsWith('assets/')
      ? AssetSource(path.replaceFirst('assets/', ''))
      : DeviceFileSource(path);










  Future<File?> _renderCurrentPagePng(EditorProvider provider) async {
    final boundary = _canvasKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return null;

    // Hide the selection box / handles so they are not in the exported PNG.
    if (mounted) setState(() => _isCapturingThumbnail = true);
    await WidgetsBinding.instance.endOfFrame;

    final ui.Image image;
    try {
      image = await boundary.toImage(pixelRatio: 3.0 / _canvasZoom);
    } finally {
      if (mounted) setState(() => _isCapturingThumbnail = false);
    }
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;

    final bytes = byteData.buffer.asUint8List();
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/MMB_Page_${provider.currentPageIndex + 1}_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _exportCurrentPageJson(BuildContext context) async {
    if (await _blockIfLocked(context) || !context.mounted) return;
    final provider = context.read<EditorProvider>();
    try {
      final json = provider.exportCurrentPageJson();
      final prettyJson = const JsonEncoder.withIndent('  ').convert(json);
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/MMB_Page_${provider.currentPageIndex + 1}_${DateTime.now().millisecondsSinceEpoch}.json',
      );
      await file.writeAsString(prettyJson, flush: true);

      if (!context.mounted) return;
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/json')],
        subject: 'MMB Editor JSON',
        text: 'Exported MMB editor page JSON.',
      );
      _toast('JSON ready to save/share', ToastType.success);
    } catch (e) {
      _toast('Unable to export JSON', ToastType.error);
    }
  }

  Future<void> _exportCurrentPageZip(BuildContext context) async {
    if (await _blockIfLocked(context) || !context.mounted) return;
    final provider = context.read<EditorProvider>();
    try {
      final pngFile = await _renderCurrentPagePng(provider);
      if (pngFile == null) {
        _toast('Canvas is not ready', ToastType.info);
        return;
      }

      final json = provider.exportCurrentPageJson();
      final jsonBytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(json),
      );

      final archive = Archive();
      archive.addFile(
        ArchiveFile(
          'MMB_Page_${provider.currentPageIndex + 1}.json',
          jsonBytes.length,
          jsonBytes,
        ),
      );

      final pngBytes = await pngFile.readAsBytes();
      archive.addFile(
        ArchiveFile(
          'MMB_Page_${provider.currentPageIndex + 1}.png',
          pngBytes.length,
          pngBytes,
        ),
      );

      // Bundle the selected music file into the project ZIP. PNG itself cannot
      // contain audio, so the audio is preserved as a separate project asset.
      final musicPath = provider.selectedMusicPath;
      if (musicPath != null && musicPath.isNotEmpty) {
        final musicFile = File(musicPath);
        if (await musicFile.exists()) {
          final musicBytes = await musicFile.readAsBytes();
          final musicName =
              provider.selectedMusicTitle?.trim().isNotEmpty == true
              ? provider.selectedMusicTitle!.trim()
              : 'selected_music.mp3';
          archive.addFile(
            ArchiveFile('music/$musicName', musicBytes.length, musicBytes),
          );
        }
      }

      final zipBytes = ZipEncoder().encode(archive);

      final dir = await getTemporaryDirectory();
      final zipFile = File(
        '${dir.path}/MMB_Page_${provider.currentPageIndex + 1}_${DateTime.now().millisecondsSinceEpoch}.zip',
      );
      await zipFile.writeAsBytes(zipBytes, flush: true);

      if (!context.mounted) return;
    } catch (e) {
      _toast('Unable to create ZIP', ToastType.error);
    }
  }

  // ================= DOWNLOAD LOCK + ANIMATION CHECK =================

  /// Same flag that draws the watermark: template `is_locked == true`
  /// (or a saved project made from a premium template).
  bool _isDownloadLocked(EditorProvider provider) => _isFreeTemplate(provider);

  /// MP4 / GIF only make sense when something moves on the current page:
  /// an item animation, a text effect, a video (or video background) or a GIF.
  bool _hasAnimatedContent(EditorProvider provider) {
    for (final item in provider.items) {
      final id = item.id;
      if (id == null) continue;
      if (item.type == 'video') return true;
      if (!provider.itemAnimation(id).isNone) return true;
      if (item.type == 'text' && !provider.textEffect(id).isNone) return true;
      final url = (item.contentUrl ?? '').toLowerCase().split('?').first;
      if (url.endsWith('.gif')) return true;
    }
    return false;
  }

  bool _hasVideoContent(EditorProvider provider) =>
      provider.items.any((e) => e.type == 'video');

  /// A brand frame is selected AND its toggle is ON (it is drawn over the
  /// page, inside the exported canvas).
  bool get _brandFrameShown =>
      ActiveBrandFrame.instance.isActive && _showBrandFrame.value;

  /// Design with a video: the export is exactly as long as the video.
  /// Animation-only design: the length chosen with the slider (5 - 10 s).
  int _exportLengthMs(EditorProvider provider) {
    if (_hasVideoContent(provider) && kExportVideoLengthsMs.isNotEmpty) {
      return kExportVideoLengthsMs.values.reduce(math.max);
    }
    return _exportSeconds * 1000;
  }

  /// Design that is ONLY one video filling the whole canvas (no text, image,
  /// shape, mask...): the original file can be saved as it is, with its own
  /// sound and quality, and no frame rendering. Returns its url / path, or
  /// null when the design has anything else on it.
  String? _directVideoSource(EditorProvider provider) {
    // A brand frame is selected and ON: it must be in the saved video, so the
    // design is rendered frame by frame (frame included) instead of saving
    // the raw video file, which has no frame.
    if (_brandFrameShown) return null;

    final items = provider.items;
    final videos = items.where((e) => e.type == 'video').toList();
    if (videos.length != 1 || items.length != 1) return null;
    final v = videos.first;
    final url = (v.contentUrl ?? '').trim();
    if (url.isEmpty) return null;
    final id = v.id ?? '';
    if ((provider.imageMaskUrl(id) ?? '').trim().isNotEmpty) return null;
    if (!provider.itemAnimation(id).isNone) return null;
    final w = v.width * v.scale;
    final h = v.height * v.scale;
    final fillsCanvas =
        w >= provider.canvasWidth - 2 && h >= provider.canvasHeight - 2;
    final sameRatio =
        ((w / h) - (provider.canvasWidth / provider.canvasHeight)).abs() < 0.01;
    return (fillsCanvas && sameRatio) ? url : null;
  }

  /// Saves the original video file to the gallery (sound included).
  Future<void> _saveOriginalVideo(String source) async {
    final tmp = await getTemporaryDirectory();
    String path = source;
    var downloaded = false;
    if (source.startsWith('http://') || source.startsWith('https://')) {
      path = '${tmp.path}/MMB_${DateTime.now().millisecondsSinceEpoch}.mp4';
      await Dio().download(source, path);
      downloaded = true;
    } else if (source.startsWith('file://')) {
      path = Uri.parse(source).toFilePath();
    }
    await Gal.putVideo(path, album: 'MMB');
    if (downloaded) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  /// Fresh design: no template was used (new blank project, or such a project
  /// reopened later) and none was picked from the Templates sheet.
  bool get _isBlankDesign {
    if (_pickedTemplateLocked != null) return false;
    if ((widget.templateUid?.trim() ?? '').isNotEmpty) return false;
    if (!_isOpeningProject) return true;
    if (widget.projectTemplateId != null) return false;
    final tpl = _projectMeta?['template'];
    final uid = (tpl is Map ? tpl['uid'] : null)?.toString().trim() ?? '';
    return uid.isEmpty && !_projectShowsWatermark();
  }

  /// Returns true (and shows the unlock dialog) when the download must stop:
  /// a locked template, or a blank design without an active subscription.
  Future<bool> _blockIfLocked(BuildContext context) async {
    // A hidden page is never downloaded / exported.
    final editor = context.read<EditorProvider>();
    if (editor.isPageHidden(editor.pageIdAt(editor.currentPageIndex))) {
      _toast('This page is hidden. Show it to download.', ToastType.info);
      return true;
    }
    final provider = editor;

    // Looks locked? Ask the API again first: the user may have just bought
    // a plan, and the cached value is old.
    if (_isDownloadLocked(provider)) {
      await _refreshLockNow();
      if (!mounted || !context.mounted) return true;
    }

    if (!_isDownloadLocked(provider)) {
      if (!_isBlankDesign) return false;

      // Asked every time, so buying a plan unlocks without reopening.
      var active = false;
      try {
        active = await PlanProvider().fetchMySubscription();
      } catch (e) {
        debugPrint('❌ SUBSCRIPTION CHECK FAILED: $e');
      }
      debugPrint('🔒 BLANK DESIGN DOWNLOAD: activePlan=$active');
      if (!mounted || !context.mounted) return true;
      if (active) return false;
    }
    if (!context.mounted) return true;
    _showUnlockDialog(context);
    return true;
  }

  Future<void> _showUnlockDialog(BuildContext context) {
    const red = Color(0xFFED1C24);

    Widget perk(String title, String sub) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_rounded, color: red, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                AppText(
                  sub,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: AppText(
                      'Unlock & Download',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.of(dialogContext).pop(),
                    child: const Icon(Icons.close_rounded, color: red),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const AppText(
                "You've created it. Now make it yours - get Premium and "
                'export your finished design.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.black12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppText(
                      'YOUR PREMIUM INCLUDES',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.black54,
                      ),
                    ),
                    perk(
                      'Premium Templates',
                      '1000 Templates & 1000 AI Credits',
                    ),
                    perk(
                      'AI Creative Tools',
                      'Create images, content, logos and more with AI.',
                    ),
                    perk(
                      'More Design Options',
                      'More assets, elements and creative possibilities.',
                    ),
                    perk(
                      'Download & Publish',
                      'Export your design, watermark-free, ready to share.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    // Dialog stays open: plan screen opens on top of it.
                    final planProvider = PlanProvider();
                    final hasActivePlan = await planProvider
                        .fetchMySubscription();
                    if (!dialogContext.mounted) return;
                    if (hasActivePlan) {
                      await Navigator.pushNamed(
                        dialogContext,
                        '/MySubscriptionScreen',
                      );
                    } else {
                      await Navigator.pushNamed(
                        dialogContext,
                        '/FreePlanScreen',
                        arguments: {'showSkip': true},
                      );
                    }
                    // Back from the plan screen: re-check the lock and close
                    // this dialog when the template is unlocked.
                    await _afterPlanScreen(dialogContext);
                  },
                  child: const AppText(
                    'UNLOCK PREMIUM & DOWNLOAD',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const AppText(
                    'CONTINUE EDITING',
                    style: TextStyle(color: red, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showExportSheet(BuildContext context, EditorProvider provider) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF1E1E1E) : Colors.white;
    final fg = dark ? Colors.white : Colors.black87;

    Widget row(IconData icon, String label, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: fg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(icon, size: 15, color: bg),
            ),
            const SizedBox(width: 14),
            AppText(
              label,
              style: TextStyle(
                color: fg,
                fontSize: AppFontSize.fontSize16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );

    Widget divider() => Divider(height: 1, color: fg.withValues(alpha: 0.12));

    _showEditorSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        void run(VoidCallback fn) {
          Navigator.pop(modalContext);
          fn();
        }

        return Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: fg.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 12, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppText(
                            'Export',
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize18,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ),
                        _sheetCloseButton(
                          modalContext,
                          isDark: bg.computeLuminance() < 0.5,
                        ),
                      ],
                    ),
                  ),
                  row(
                    Icons.north_east_rounded,
                    'PNG 1x',
                    () =>
                        run(() => _downloadProjectExport(context, scale: 1.0)),
                  ),
                  row(
                    Icons.north_east_rounded,
                    'PNG 2x',
                    () =>
                        run(() => _downloadProjectExport(context, scale: 2.0)),
                  ),
                  if (_hasAnimatedContent(provider)) ...[
                    divider(),
                    StatefulBuilder(
                      builder: (_, setSheetState) => Column(
                        children: [
                          if (!_hasVideoContent(provider))
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                              child: Row(
                                children: [
                                  AppText(
                                    'Duration',
                                    style: TextStyle(
                                      color: fg,
                                      fontSize: AppFontSize.fontSize14,
                                    ),
                                  ),
                                  Expanded(
                                    child: Slider(
                                      value: _exportSeconds.toDouble(),
                                      min: _kMinExportSeconds.toDouble(),
                                      max: _kMaxExportSeconds.toDouble(),
                                      divisions:
                                          _kMaxExportSeconds -
                                          _kMinExportSeconds,
                                      label: '${_exportSeconds}s',
                                      activeColor: const Color(0xFFED1C24),
                                      onChanged: (v) => setSheetState(
                                        () => _exportSeconds = v.round(),
                                      ),
                                    ),
                                  ),
                                  AppText(
                                    '${_exportSeconds}s',
                                    style: TextStyle(
                                      color: fg,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          row(
                            Icons.movie_creation_outlined,
                            'MP4 · ${(_exportLengthMs(provider) / 1000).round()}s',
                            () =>
                                run(() => _exportAnimated(context, gif: false)),
                          ),
                          row(
                            Icons.gif_box_outlined,
                            'GIF · ${(_exportLengthMs(provider) / 1000).round()}s',
                            () =>
                                run(() => _exportAnimated(context, gif: true)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  divider(),
                  /* row(
                    Icons.data_object_rounded,
                    'JSON · page data',
                    () => run(() => _exportCurrentPageJson(context)),
                  ),*/
                  /* row(
                    Icons.folder_zip_rounded,
                    provider.selectedMusicPath != null
                        ? 'ZIP · JSON + PNG + Music'
                        : 'ZIP · JSON + PNG',
                    () => run(() => _exportCurrentPageZip(context)),
                  ),*/
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Pixel ratio that gives the real design size (e.g. 1080 px wide) times
  /// [scale], independent of how big the canvas is on this phone.
  double _exportPixelRatio(RenderRepaintBoundary boundary, double scale) {
    final provider = context.read<EditorProvider>();
    final logicalWidth = boundary.size.width;
    final designWidth = provider.canvasWidth > 0
        ? provider.canvasWidth
        : 1080.0;
    if (logicalWidth <= 0) return scale;
    return designWidth / logicalWidth * scale;
  }

  /// MP4 / GIF: renders the 6 s timeline frame by frame (item animations and
  /// text effects included), then encodes the frames.
  Future<void> _exportAnimated(
    BuildContext context, {
    required bool gif,
  }) async {
    if (await _blockIfLocked(context) || !context.mounted) return;
    final provider = context.read<EditorProvider>();
    if (!_hasAnimatedContent(provider)) {
      _toast('Add an animation or video first', ToastType.info);
      return;
    }
    final rootNavigator = Navigator.of(context, rootNavigator: true);

    final progress = ValueNotifier<double>(0);
    final label = ValueNotifier<String>('Preparing…');

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            width: 240,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Material(
              color: Colors.transparent,
              child: ValueListenableBuilder<double>(
                valueListenable: progress,
                builder: (_, value, __) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ValueListenableBuilder<String>(
                      valueListenable: label,
                      builder: (_, text, __) => Text(
                        text,
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    LinearProgressIndicator(
                      value: value == 0 ? null : value,
                      color: const Color(0xFFED1C24),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Directory? workDir;
    try {
      if (!await Gal.hasAccess()) await Gal.requestAccess();
      if (!await Gal.hasAccess()) {
        _toast('Gallery permission is required', ToastType.error);
        return;
      }

      // Video only (no overlay, no music to add): no rendering at all, the
      // original video file is saved with its own sound.
      if (!gif && provider.selectedMusicPath == null) {
        final direct = _directVideoSource(provider);
        if (direct != null) {
          label.value = 'Downloading video…';
          await _saveOriginalVideo(direct);
          _toast('MP4 saved to Gallery', ToastType.success);
          return;
        }
      }

      final object = _canvasKey.currentContext?.findRenderObject();
      if (object is! RenderRepaintBoundary) {
        _toast('Unable to capture design', ToastType.error);
        return;
      }

      // Hide the selection box while frames are captured.
      if (mounted) setState(() => _isCapturingThumbnail = true);
      await WidgetsBinding.instance.endOfFrame;

      // Fewer frames = much faster export. Video designs: 15 fps, GIF: 12,
      // animation-only MP4: 24 (smooth item animations).
      final fps = gif ? 12 : (_hasVideoContent(provider) ? 15 : 24);
      // Timeline length chosen in the export sheet (5 - 10 s). Item
      // animations read kExportDurationMs (animation.dart: must be `int`,
      // not `const`).
      final lengthMs = _exportLengthMs(provider);
      kExportDurationMs = lengthMs;
      final frames = (lengthMs * fps / 1000).round();
      // MP4: full design size. GIF: half size (keeps the file small).
      final pixelRatio = _exportPixelRatio(object, gif ? 0.5 : 1.0);

      final tmp = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      workDir = await Directory('${tmp.path}/mmb_export_$stamp').create();

      final paths = <String>[];
      final pending = <Future<void>>[];
      Future<void> saveFrame(ui.Image image, String path) async {
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) throw Exception('Frame capture failed');
          await File(path).writeAsBytes(data.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      }

      label.value = 'Rendering frames…';
      for (var i = 0; i < frames; i++) {
        final clockMs = i * 1000.0 / fps;
        kExportClockMs.value = clockMs;
        // Videos / video background: jump to the exact frame of this moment,
        // so the clip runs at its own real speed in the MP4 / GIF.
        for (final seek in kExportVideoSeekers.toList()) {
          await seek(clockMs);
        }
        await WidgetsBinding.instance.endOfFrame;

        final boundary =
            _canvasKey.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (boundary == null) throw Exception('Canvas disappeared');

        final image = await boundary.toImage(pixelRatio: pixelRatio);

        final path = '${workDir.path}/f_${i.toString().padLeft(4, '0')}.png';
        // PNG encode + disk write run in the background while the next
        // frame is already being rendered (max 4 in flight).
        pending.add(saveFrame(image, path));
        paths.add(path);
        if (pending.length >= 4) {
          await Future.wait(pending);
          pending.clear();
        }
        progress.value = (i + 1) / frames * 0.8;
      }
      await Future.wait(pending);
      pending.clear();
      kExportClockMs.value = null;

      label.value = gif ? 'Creating GIF…' : 'Creating MP4…';
      progress.value = 0.85;

      if (gif) {
        final bytes = await ExportEncoder.encodeGif(paths, fps);
        if (bytes == null) throw Exception('GIF encoding failed');
        final out = File('${tmp.path}/MMB_$stamp.gif');
        await out.writeAsBytes(bytes, flush: true);
        await Gal.putImage(out.path, album: 'MMB');
        await out.delete();
      } else {
        final out = '${tmp.path}/MMB_$stamp.mp4';
        final ok = await ExportEncoder.encodeMp4(
          framesDir: workDir.path,
          fps: fps,
          outPath: out,
          audioPath: provider.selectedMusicPath,
        );
        if (!ok) throw Exception('MP4 encoding failed');
        await Gal.putVideo(out, album: 'MMB');
        await File(out).delete();
      }

      progress.value = 1;
      _toast(
        gif ? 'GIF saved to Gallery' : 'MP4 saved to Gallery',
        ToastType.success,
      );
    } catch (e, st) {
      _toast('Unable to export: $e', ToastType.error);
    } finally {
      kExportClockMs.value = null;
      if (mounted) setState(() => _isCapturingThumbnail = false);
      if (rootNavigator.canPop()) rootNavigator.pop(); // close dialog
      try {
        await workDir?.delete(recursive: true);
      } catch (_) {}
      progress.dispose();
      label.dispose();
    }
  }

  Future<String?> downloadExportFile({required String fileUrl}) async {
    try {
      if (!fileUrl.startsWith('http://') && !fileUrl.startsWith('https://')) {
        return null;
      }

      final directory = await getApplicationDocumentsDirectory();

      final fileName = 'project_${DateTime.now().millisecondsSinceEpoch}.png';

      final filePath = '${directory.path}/$fileName';

      await Dio().download(fileUrl, filePath);

      return filePath;
    } catch (e, stackTrace) {
      return null;
    }
  }

  Future<void> _downloadProjectExport(
    BuildContext context, {
    double scale = 1.0,
  }) async {
    if (await _blockIfLocked(context) || !context.mounted) return;

    final projectProvider = context.read<ProjectProvider>();

    final projectUid = projectProvider.projectUid?.trim() ?? '';

    if (projectUid.isEmpty) {
      _toast('Project UID not available', ToastType.error);
      return;
    }

    try {
      // API success மட்டும் check பண்ணுகிறோம்.
      await projectProvider.exportProject(projectUid: projectUid);

      if (!context.mounted) return;

      // IMPORTANT:
      // s3_key null இருந்தாலும் API response success என்றால்
      // canvas-ஐ download செய்ய வேண்டும்.

      if (projectProvider.exportError != null &&
          projectProvider.exportError!.isNotEmpty) {
        _toast(projectProvider.exportError!, ToastType.error);

        return;
      }

      // Give Flutter time to finish latest canvas changes.
      await Future.delayed(const Duration(milliseconds: 300));

      if (!context.mounted) return;

      // CAPTURE CANVAS
      final renderObject = _canvasKey.currentContext?.findRenderObject();

      if (renderObject == null || renderObject is! RenderRepaintBoundary) {
        _toast('Unable to capture design', ToastType.error);

        return;
      }

      final boundary = renderObject;

      // Hide the selection box / handles so they are not in the saved image.
      if (mounted) setState(() => _isCapturingThumbnail = true);
      await WidgetsBinding.instance.endOfFrame;

      final ui.Image image;
      try {
        image = await boundary.toImage(
          pixelRatio: _exportPixelRatio(boundary, scale),
        );
      } finally {
        if (mounted) setState(() => _isCapturingThumbnail = false);
      }

      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

      if (byteData == null) {
        _toast('Unable to create image', ToastType.error);

        return;
      }

      final bytes = byteData.buffer.asUint8List();

      // SAVE TO GALLERY
      bool hasAccess = await Gal.hasAccess();

      if (!hasAccess) {
        await Gal.requestAccess();

        hasAccess = await Gal.hasAccess();
      }

      if (!hasAccess) {
        if (!context.mounted) return;

        _toast('Gallery permission is required', ToastType.error);

        return;
      }

      final fileName = 'MMB_${DateTime.now().millisecondsSinceEpoch}';

      await Gal.putImageBytes(bytes, name: fileName);

      if (!context.mounted) return;

      _toast('Image saved to Gallery successfully', ToastType.success);
    } catch (e, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);

      if (!context.mounted) return;

      _toast('Unable to save image: $e', ToastType.error);
    }
  }

  /// "Delete page?" confirmation. Returns true only when the user taps
  /// "Delete page".
  Future<bool> _confirmDeletePage(
    BuildContext ctx,
    String pageName,
    bool isDark,
  ) async {
    final bg = isDark ? const Color(0xFF1E2026) : Colors.white;
    final footerBg = isDark ? const Color(0xFF17191E) : const Color(0xFFF8F8F8);
    final fg = isDark ? Colors.white : Colors.black;
    final sub = isDark ? Colors.white60 : const Color(0xFF7A7A7A);

    final result = await showDialog<bool>(
      context: ctx,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Container(
              color: bg,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText(
                          'Delete page?',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize18,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppText(
                          '\u201C$pageName\u201D and everything on it will be '
                          'removed. This can\u2019t be undone.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: sub,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: BoxDecoration(
                      color: footerBg,
                      border: Border(
                        top: BorderSide(
                          color: isDark ? Colors.white10 : Colors.black12,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: isDark
                                ? Colors.transparent
                                : Colors.white,
                            foregroundColor: fg,
                            side: BorderSide(
                              color: isDark
                                  ? Colors.white24
                                  : const Color(0xFFE0E0E0),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                          ),
                          child: AppText(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFBE0E0),
                            foregroundColor: const Color(0xFFE5000F),
                            elevation: 0,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                          ),
                          child: const AppText(
                            'Delete page',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE5000F),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    return result == true;
  }

  void _showPagesSheet(
    BuildContext context,
    EditorProvider provider,
    bool isDark,
  ) {
    _showEditorSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return SafeArea(
          child: StatefulBuilder(
            builder: (sheetContext, setModalState) {
              final fg = isDark ? Colors.white : Colors.black;

              Widget pageRow(int index) {
                final id = provider.pageIdAt(index);
                final selected = index == provider.currentPageIndex;
                final thumb = _pageThumbs[id];
                return Container(
                  key: ValueKey(id),
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: selected
                        ? (isDark
                              ? const Color(0xFF3A2528)
                              : const Color(0xFFFFE6E4))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      provider.switchPage(index);
                      setModalState(() {});
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          // Hold the handle and drag to reorder pages.
                          ReorderableDragStartListener(
                            index: index,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 10,
                              ),
                              child: Icon(
                                Icons.drag_indicator_rounded,
                                size: 20,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white12
                                    : const Color(0xFFE6E6E6),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: thumb == null
                                ? null
                                : Opacity(
                                    opacity: provider.isPageHidden(id)
                                        ? 0.35
                                        : 1,
                                    child: Image.memory(
                                      thumb,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AppText(
                              provider.pageNameAt(index),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ),
                          // Per-page actions.
                          IconButton(
                            tooltip: provider.isPageHidden(id)
                                ? 'Show page'
                                : 'Hide page',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            iconSize: 20,
                            onPressed: () {
                              provider.togglePageHidden(id);
                              setState(() {});
                              setModalState(() {});
                              _saveProjectNow(force: true);
                            },
                            icon: Icon(
                              provider.isPageHidden(id)
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: Colors.grey,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Duplicate page',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            iconSize: 20,
                            onPressed: () {
                              final srcId = provider.pageIdAt(index);
                              provider.duplicatePageAt(index);
                              // The copy starts with the same preview.
                              final t = _pageThumbs[srcId];
                              if (t != null) {
                                _pageThumbs[provider.pageIdAt(
                                      provider.currentPageIndex,
                                    )] =
                                    t;
                              }
                              _lastPageCount = provider.pageCount;
                              setModalState(() {});
                              _saveProjectNow(force: true);
                            },
                            icon: const Icon(
                              Icons.library_add_rounded,
                              color: Colors.red,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete page',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            iconSize: 20,
                            // The last remaining page cannot be deleted.
                            onPressed: provider.pageCount <= 1
                                ? null
                                : () async {
                                    final removedId = provider.pageIdAt(index);
                                    final ok = await _confirmDeletePage(
                                      sheetContext,
                                      provider.pageNameAt(index),
                                      isDark,
                                    );
                                    if (!ok || !mounted) return;
                                    // Page list can't change under a modal
                                    // dialog, but stay safe.
                                    if (index >= provider.pageCount ||
                                        provider.pageIdAt(index) != removedId) {
                                      return;
                                    }
                                    provider.deletePageAt(index);
                                    _pageThumbs.remove(removedId);
                                    _lastPageCount = provider.pageCount;
                                    setModalState(() {});
                                    _saveProjectNow(force: true);
                                  },
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: provider.pageCount <= 1
                                  ? Colors.grey
                                  : Colors.red,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF17191E) : Colors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  children: [
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade500,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: AppText(
                            'Pages · ${provider.pageCount}',
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize18,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ),
                        _sheetCloseButton(modalContext, isDark: isDark),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        padding: EdgeInsets.zero,
                        itemCount: provider.pageCount,
                        proxyDecorator: (child, index, animation) => Material(
                          color: Colors.transparent,
                          elevation: 6,
                          borderRadius: BorderRadius.circular(12),
                          child: child,
                        ),
                        onReorder: (oldIndex, newIndex) {
                          provider.reorderPage(oldIndex, newIndex);
                          setModalState(() {});
                        },
                        itemBuilder: (_, index) => pageRow(index),
                      ),
                    ),
                    Divider(
                      height: 12,
                      color: isDark ? Colors.white10 : Colors.black12,
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        provider.addPage();
                        setModalState(() {});
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white24
                                    : const Color(0xFF555555),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(
                                Icons.add_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 12),
                            AppText(
                              'Add page',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Horizontal toolbar item: scroll pannumbodhu side-ku pogum item
/// chinnadhaagi mangum, centre-ku varum bodhu full size aagum.
/// Toolbar scroll aagalana (ella item-um screen-la fit) effect illa.
class _CurvedScrollItem extends SingleChildRenderObjectWidget {
  const _CurvedScrollItem({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCurvedItem(
    Scrollable.maybeOf(context, axis: Axis.horizontal)?.position,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderCurvedItem renderObject) {
    renderObject.position = Scrollable.maybeOf(
      context,
      axis: Axis.horizontal,
    )?.position;
  }
}

class _RenderCurvedItem extends RenderProxyBox {
  _RenderCurvedItem(this._position);

  static const double _start = 0.55; // centre-la irundhu inga varai full size
  static const double _shrink = 0.35; // edge-la size korayura alavu
  static const double _fade = 0.65; // edge-la mangura alavu

  ScrollPosition? _position;
  set position(ScrollPosition? value) {
    if (value == _position) return;
    if (attached) _position?.removeListener(markNeedsPaint);
    _position = value;
    if (attached) _position?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  final LayerHandle<OpacityLayer> _opacityLayer = LayerHandle<OpacityLayer>();

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _position?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _opacityLayer.layer = null;
    super.dispose();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  /// -1 (left edge) .. 0 (centre) .. 1 (right edge)
  double get _distance {
    final position = _position;
    if (position == null ||
        !position.hasContentDimensions ||
        position.maxScrollExtent <= 0) {
      return 0;
    }
    final viewport = RenderAbstractViewport.maybeOf(this);
    if (viewport is! RenderBox) return 0;
    final box = viewport as RenderBox;
    final half = box.size.width / 2;
    if (half <= 0) return 0;
    final x = localToGlobal(size.center(Offset.zero), ancestor: box).dx;
    return ((x - half) / half).clamp(-1.0, 1.0);
  }

  /// 0 (middle) .. 1 (edge)
  double get _edge =>
      ((_distance.abs() - _start) / (1 - _start)).clamp(0.0, 1.0);

  Matrix4 get _transform {
    final scale = 1 - _shrink * _edge;
    final center = size.center(Offset.zero);
    return Matrix4.translationValues(center.dx, center.dy, 0)
      ..multiply(Matrix4.diagonal3Values(scale, scale, 1))
      ..multiply(Matrix4.translationValues(-center.dx, -center.dy, 0));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    final alpha = (255 * (1 - _fade * _edge)).round();
    final transform = _transform;
    _opacityLayer.layer = context.pushOpacity(offset, alpha, (context, offset) {
      context.pushTransform(
        needsCompositing,
        offset,
        transform,
        super.paint,
      );
    }, oldLayer: _opacityLayer.layer);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) =>
          super.hitTestChildren(result, position: position),
    );
  }
}

/// Dashed rounded-rectangle border (empty-state box).
class _DashedRRectPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRRectPainter({required this.color, this.radius = 12});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    const dash = 6.0, gap = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(
            distance,
            math.min(distance + dash, metric.length),
          ),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}

class _TransformSelectionOverlay extends StatefulWidget {
  final EditorItem item;
  final double scaleX;
  final double scaleY;
  final bool isBackground;
  final double canvasWidth;
  final double canvasHeight;

  /// Where the canvas' top-left corner sits inside the area this overlay is
  /// laid out in. The overlay lives in a viewport-sized layer (NOT inside the
  /// clipped canvas) so handles at the page edge are never cut off and stay
  /// tappable.
  final Offset origin;

  /// Opens the Layer sheet for this item (toolbar layer button).
  final VoidCallback? onLayer;

  /// Starts multi-select with this item already picked.
  final VoidCallback? onMultiSelect;

  const _TransformSelectionOverlay({
    super.key,
    this.origin = Offset.zero,
    this.onLayer,
    this.onMultiSelect,
    required this.item,
    required this.scaleX,
    required this.scaleY,
    required this.canvasWidth,
    required this.canvasHeight,
    this.isBackground = false,
  });

  @override
  State<_TransformSelectionOverlay> createState() =>
      _TransformSelectionOverlayState();
}

class _TransformSelectionOverlayState
    extends State<_TransformSelectionOverlay> {
  // Transparent padding around the box so the handles (esp. the rotation
  // handle that sits OUTSIDE the box) stay inside the widget's hit-test bounds.
  // Flutter ignores touches that land outside a parent's size.
  static const double _pad = 76.0;
  // Small items (tiny text) still get a finger-sized drag zone.
  static const double _minMoveArea = 64.0;

  final GlobalKey _overlayKey = GlobalKey();

  // Move gesture snapshot.
  Offset _startPosition = Offset.zero;
  Offset _startFocalPoint = Offset.zero;

  // Rotate gesture snapshot.
  double _startRotation = 0.0;
  Offset _rotationCenterGlobal = Offset.zero;
  double _rotationStartAngle = 0.0;

  // Resize gesture snapshot (taken once on pan start, never re-read from the
  // live item, so the maths does not compound while dragging).
  Offset _gStartGlobal = Offset.zero;
  Offset _gStartPos = Offset.zero;
  double _gStartScale = 1.0;
  double _gStartVisW = 1.0; // un-scaled layout width
  double _gStartVisH = 1.0; // un-scaled layout height
  double _gStartRot = 0.0;

  // Masked image: the box hugs the VISIBLE part of the picture.
  bool _gMasked = false;
  Rect _gVisLocal = Rect.zero;
  Offset _rotWorldCentre = Offset.zero;

  // Resize lock: the overlay / handle that owns the running drag.
  static _TransformSelectionOverlayState? _resizeOwner;
  static Alignment? _resizeHandle;

  // Live "w: .. h: .." tooltip shown while a text side handle is dragged.
  String? _dragLabel;

  void _endResize(Alignment alignment) {
    if (!identical(_resizeOwner, this) || _resizeHandle != alignment) return;
    _resizeOwner = null;
    _resizeHandle = null;
    if (_dragLabel != null && mounted) setState(() => _dragLabel = null);
    _provider.commitTransform();
  }

  @override
  void initState() {
    super.initState();
    _MaskBoundsCache.instance.addListener(_onMaskBounds);
  }

  @override
  void dispose() {
    // Never leave the lock stuck if this overlay disappears mid-drag.
    if (identical(_resizeOwner, this)) {
      _resizeOwner = null;
      _resizeHandle = null;
    }
    _MaskBoundsCache.instance.removeListener(_onMaskBounds);
    super.dispose();
  }

  void _onMaskBounds() {
    if (mounted) setState(() {});
  }

  EditorProvider get _provider => context.read<EditorProvider>();

  bool get _isText => EditableItemWidget.isTextType(widget.item.type);

  /// Visible (masked) part of the image in its own un-scaled units, or null
  /// when the whole image is visible.
  Rect? get _vis {
    if (_isText || widget.isBackground) return null;
    final id = widget.item.id ?? '';
    if (id.isEmpty) return null;
    final url = _provider.imageMaskUrl(id);
    final content = (url == null || url.isEmpty)
        ? null
        : _MaskBoundsCache.instance.boundsFor(url);
    final aspect = (url == null || url.isEmpty)
        ? null
        : _MaskBoundsCache.instance.aspectFor(url);
    return _provider.imageVisibleLocalRect(
      id,
      maskContent: content,
      maskAspect: aspect,
    );
  }

  double get _selW => _vis?.width ?? _baseVisualWidth;
  double get _selH => _vis?.height ?? _baseVisualHeight;

  /// Un-rotated top-left of the selection box in canvas units.
  Offset get _selTopLeft {
    final v = _vis;
    if (v == null) return widget.item.position;
    final s = _itemScale;
    final bw = _baseVisualWidth, bh = _baseVisualHeight;
    final itemCentre = widget.item.position + Offset(bw * s / 2, bh * s / 2);
    final worldC =
        itemCentre + _rot((v.center - Offset(bw / 2, bh / 2)) * s, _rotation);
    return worldC - Offset(v.width * s / 2, v.height * s / 2);
  }

  /// Item position that puts the visible rect's centre at [worldC] for the
  /// given scale / rotation.
  Offset _itemPosForSelCentre(
    Offset worldC,
    Rect vis,
    double scale,
    double rot,
  ) {
    final bw = _baseVisualWidth, bh = _baseVisualHeight;
    final itemCentre =
        worldC - _rot((vis.center - Offset(bw / 2, bh / 2)) * scale, rot);
    return itemCentre - Offset(bw * scale / 2, bh * scale / 2);
  }

  // Text uses the very same measurement as the rendered text widget, so the
  // box, the rotation pivot and the drawn glyphs can never disagree.
  Size get _textBox =>
      EditableItemWidget.measureTextBox(widget.item, _provider);

  double get _baseVisualWidth => _isText ? _textBox.width : widget.item.width;

  double get _baseVisualHeight =>
      _isText ? _textBox.height : widget.item.height;

  // Same clamp EditableItemWidget applies when drawing.
  double get _itemScale => widget.item.scale.isFinite
      ? widget.item.scale.clamp(0.01, 10.0).toDouble()
      : 1.0;

  double get _rotation =>
      widget.item.rotation.isFinite ? widget.item.rotation : 0.0;

  double get _unitY => widget.isBackground ? widget.scaleY : widget.scaleX;

  double get _left => _selTopLeft.dx * widget.scaleX + widget.origin.dx;

  double get _top => _selTopLeft.dy * widget.scaleY + widget.origin.dy;

  // On-screen box size in logical pixels.
  double get _boxWidth => _selW * _itemScale * widget.scaleX;

  double get _boxHeight => _selH * _itemScale * _unitY;

  Offset _rot(Offset v, double a) {
    final c = math.cos(a), s = math.sin(a);
    return Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
  }

  /// Returns the new un-rotated top-left position that keeps the point [a0]
  /// of the old box (local coords, canvas units) at the same place on the
  /// canvas after the box becomes [s1] with that point now at [a1].
  /// Items rotate about their CENTER, so a plain "move top-left by delta"
  /// only works at 0 degrees; this works for every angle.
  Offset _placeTopLeft({
    required Offset p0,
    required Size s0,
    required Offset a0,
    required Size s1,
    required Offset a1,
    required double rot,
  }) {
    final c0 = Offset(s0.width / 2, s0.height / 2);
    final c1 = Offset(s1.width / 2, s1.height / 2);
    final anchorWorld = p0 + c0 + _rot(a0 - c0, rot);
    final newCenter = anchorWorld - _rot(a1 - c1, rot);
    return newCenter - c1;
  }

  double _selectionBorderRadius(Size size) {
    if (size.width <= 0 || size.height <= 0) return 0;
    final maxRadius = size.height / 2.0;
    final proportionalRadius = size.height * 0.28;
    return math.min(10.0, math.min(maxRadius, proportionalRadius));
  }

  MouseCursor _cursorFor(Alignment a) {
    if (a.x == 0) return SystemMouseCursors.resizeUpDown;
    if (a.y == 0) return SystemMouseCursors.resizeLeftRight;
    return a.x == a.y
        ? SystemMouseCursors.resizeUpLeftDownRight
        : SystemMouseCursors.resizeUpRightDownLeft;
  }

  @override
  Widget build(BuildContext context) {
    final width = _boxWidth;
    final height = _boxHeight;

    if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
      return const SizedBox.shrink();
    }

    // Canva-style selection: white round knobs on the corners / sides, a
    // floating pill toolbar (edit / duplicate / delete) above the box and a
    // rotate button (plus a move button for text) below it.
    const outer = 26.0;
    const insetX = 22.0;
    const insetY = 22.0;
    final innerX = math.min(8.0, width * 0.2);
    final innerY = math.min(8.0, height * 0.2);
    final cin = math.min(18.0, math.min(width, height) / 2);
    final sideLenV = height - insetY * 2;
    final sideLenH = width - insetX * 2;
    final itemId = widget.item.id ?? '';
    final bs = Size(width, height);

    // Buttons under the box (box coordinates).
    final belowY = height + 34.0;
    final rotateCenter = Offset(width / 2 + (_isText ? -24.0 : 0.0), belowY);
    final moveCenter = Offset(width / 2 + 24.0, belowY);

    // ---- floating toolbar geometry (screen space, always upright) ----
    final cx = _left + width / 2;
    final cy = _top + height / 2;
    final ac = math.cos(_rotation).abs(), as_ = math.sin(_rotation).abs();
    final ex = (width * ac + height * as_) / 2;
    final ey = (width * as_ + height * ac) / 2;
    final barCount =
        (_isText ? 3 : 2) +
        (widget.onLayer != null ? 1 : 0) +
        (widget.onMultiSelect != null ? 1 : 0);
    final barW = barCount * 44.0 + 16.0;
    const barH = 44.0;

    Widget barBtn(
      IconData icon,
      VoidCallback onTap, {
      Color? color,
      String? image,
    }) {
      return InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: image != null
                ? Image.asset(image, width: 22, height: 22, fit: BoxFit.contain)
                : Icon(icon, size: 22, color: color ?? Colors.black87),
          ),
        ),
      );
    }

    final toolbar = Material(
      elevation: 6,
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isText)
              barBtn(
                Icons.edit_rounded,
                () => EditableItemWidget.showTextEditor(
                  context,
                  _provider,
                  itemId,
                  widget.item.text ?? '',
                ),
                image: 'assets/images/edits.png',
              ),
            if (widget.onLayer != null)
              barBtn(
                Icons.layers_rounded,
                widget.onLayer!,
                image: 'assets/images/layer.png',
              ),
            barBtn(
              Icons.copy_rounded,
              () => _provider.duplicateItem(itemId),
              image: "assets/images/copy.png",
            ),
            if (widget.onMultiSelect != null)
              barBtn(Icons.library_add_check_rounded, widget.onMultiSelect!),
            barBtn(
              Icons.delete_outline_rounded,
              () => _provider.removeItem(itemId),
              color: const Color(0xFFE5533D),
              image: 'assets/images/delete.png',
            ),
          ],
        ),
      ),
    );

    final rotatedBox = Positioned(
      left: _left - _pad,
      top: _top - _pad,
      width: width + _pad * 2,
      height: height + _pad * 2,
      child: Transform.rotate(
        angle: _rotation,
        // Padding is symmetric, so the pivot stays the box's exact center.
        alignment: Alignment.center,
        child: Stack(
          key: _overlayKey,
          clipBehavior: Clip.none,
          children: [
            // Drag-move from anywhere inside the box.
            Positioned(
              left: _pad - math.max(0.0, (_minMoveArea - width) / 2),
              top: _pad - math.max(0.0, (_minMoveArea - height) / 2),
              width: math.max(width, _minMoveArea),
              height: math.max(height, _minMoveArea),
              // Eager recognizer: starts after a few px and measures from the
              // touch-down point, so small text stays under the finger.
              child: RawGestureDetector(
                behavior: HitTestBehavior.translucent,
                gestures: <Type, GestureRecognizerFactory>{
                  EagerPanRecognizer:
                      GestureRecognizerFactoryWithHandlers<EagerPanRecognizer>(
                        () => EagerPanRecognizer(),
                        (r) {
                          r
                            ..onStart = (down) {
                              _startPosition = widget.item.position;
                              _startFocalPoint = down;
                            }
                            ..onUpdate = (position) {
                              final mx =
                                  (position.dx - _startFocalPoint.dx) /
                                  widget.scaleX;
                              final my =
                                  (position.dy - _startFocalPoint.dy) /
                                  widget.scaleY;
                              _provider.updateItemTransform(
                                widget.item.id ?? '',
                                position: Offset(
                                  _startPosition.dx + mx,
                                  _startPosition.dy + my,
                                ),
                                clampToFrame: false,
                              );
                            }
                            ..onEnd = () => _provider.commitTransform();
                        },
                      ),
                },
              ),
            ),

            // Selection outline.
            Positioned(
              left: _pad,
              top: _pad,
              width: width,
              height: height,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ImageSelectionPainter(
                    style: _provider.outlineStyle(widget.item.id ?? ''),
                    outlineWidth: widget.item.outlineWidth,
                    outlineColor:
                        widget.item.outlineColor ?? const Color(0xFFD9D9D9),
                    borderRadius: _selectionBorderRadius(Size(width, height)),
                  ),
                ),
              ),
            ),

            // Side knobs.
            if (!_isText && sideLenV >= 14) ...[
              _handle(
                alignment: Alignment.centerLeft,
                box: bs,
                hit: Rect.fromLTRB(-outer, insetY, innerX, height - insetY),
              ),
              _handle(
                alignment: Alignment.centerRight,
                box: bs,
                hit: Rect.fromLTRB(
                  width - innerX,
                  insetY,
                  width + outer,
                  height - insetY,
                ),
              ),
            ],
            if (!_isText && sideLenH >= 14) ...[
              _handle(
                alignment: Alignment.topCenter,
                box: bs,
                hit: Rect.fromLTRB(insetX, -outer, width - insetX, innerY),
              ),
              _handle(
                alignment: Alignment.bottomCenter,
                box: bs,
                hit: Rect.fromLTRB(
                  insetX,
                  height - innerY,
                  width - insetX,
                  height + outer,
                ),
              ),
            ],

            // Corner knobs (uniform resize), drawn last so they win the hit.
            _handle(
              alignment: Alignment.topLeft,
              box: bs,
              hit: Rect.fromLTRB(-outer, -outer, cin, cin),
            ),
            _handle(
              alignment: Alignment.topRight,
              box: bs,
              hit: Rect.fromLTRB(width - cin, -outer, width + outer, cin),
            ),
            _handle(
              alignment: Alignment.bottomLeft,
              box: bs,
              hit: Rect.fromLTRB(-outer, height - cin, cin, height + outer),
            ),
            _handle(
              alignment: Alignment.bottomRight,
              box: bs,
              hit: Rect.fromLTRB(
                width - cin,
                height - cin,
                width + outer,
                height + outer,
              ),
            ),

            // Text side pills (Canva style): drag = the box gets wider /
            // narrower, the text wraps and the height follows. Drawn after
            // the corners so they win the touch on small, one-line text.
            if (_isText) ...[
              _handle(
                alignment: Alignment.centerLeft,
                box: bs,
                hit: Rect.fromLTRB(
                  -outer,
                  sideLenV >= 14 ? insetY : height / 2 - 22.0,
                  innerX,
                  sideLenV >= 14 ? height - insetY : height / 2 + 22.0,
                ),
              ),
              _handle(
                alignment: Alignment.centerRight,
                box: bs,
                hit: Rect.fromLTRB(
                  width - innerX,
                  sideLenV >= 14 ? insetY : height / 2 - 22.0,
                  width + outer,
                  sideLenV >= 14 ? height - insetY : height / 2 + 22.0,
                ),
              ),
            ],

            // Rotate (below the box).
            if (_dragLabel == null)
              _actionButton(
                center: rotateCenter,
                icon: Icons.rotate_right_rounded,
                background: Colors.white,
                foreground: Colors.black87,
                onPanStart: (details) {
                  _startRotation = _rotation;
                  final v0 = _vis;
                  _gMasked = v0 != null;
                  _gVisLocal = v0 ?? Rect.zero;
                  if (v0 != null) {
                    _rotWorldCentre =
                        _selTopLeft + Offset(_selW, _selH) * (_itemScale / 2);
                  }
                  _rotationCenterGlobal = _globalCenter();
                  _rotationStartAngle = math.atan2(
                    details.globalPosition.dy - _rotationCenterGlobal.dy,
                    details.globalPosition.dx - _rotationCenterGlobal.dx,
                  );
                },
                onPanUpdate: (details) {
                  final currentAngle = math.atan2(
                    details.globalPosition.dy - _rotationCenterGlobal.dy,
                    details.globalPosition.dx - _rotationCenterGlobal.dx,
                  );
                  final newRot =
                      _startRotation +
                      _normalizeAngle(currentAngle - _rotationStartAngle);
                  _provider.updateItemTransform(
                    itemId,
                    rotation: newRot,
                    // Masked image: rotate around the visible part's centre.
                    position: _gMasked
                        ? _itemPosForSelCentre(
                            _rotWorldCentre,
                            _gVisLocal,
                            _itemScale,
                            newRot,
                          )
                        : null,
                  );
                },
              ),

            // Move handle (text only): drag it to move the text anywhere.
            if (_isText && _dragLabel == null)
              _actionButton(
                center: moveCenter,
                icon: Icons.open_with_rounded,
                background: Colors.white,
                foreground: Colors.black87,
                onPanStart: (details) {
                  _startPosition = widget.item.position;
                  _startFocalPoint = details.globalPosition;
                },
                onPanUpdate: (details) {
                  final mx =
                      (details.globalPosition.dx - _startFocalPoint.dx) /
                      widget.scaleX;
                  final my =
                      (details.globalPosition.dy - _startFocalPoint.dy) /
                      widget.scaleY;
                  _provider.updateItemTransform(
                    itemId,
                    position: Offset(
                      _startPosition.dx + mx,
                      _startPosition.dy + my,
                    ),
                    clampToFrame: false,
                  );
                },
              ),
          ],
        ),
      ),
    );

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, c) {
          final vw = c.maxWidth, vh = c.maxHeight;
          // Above the box; when there is no room, below the rotate button.
          var top = cy - ey - barH - 14;
          if (top < 6) top = cy + ey + 74;
          top = top.clamp(6.0, math.max(6.0, vh - barH - 6)).toDouble();
          final left = (cx - barW / 2)
              .clamp(6.0, math.max(6.0, vw - barW - 6))
              .toDouble();
          return Stack(
            clipBehavior: Clip.none,
            children: [
              rotatedBox,
              if (_dragLabel == null)
                Positioned(left: left, top: top, child: toolbar),
              if (_dragLabel != null)
                Positioned(
                  left: (cx - 80)
                      .clamp(0.0, math.max(0.0, vw - 160))
                      .toDouble(),
                  width: 160,
                  top: (cy + ey + 18)
                      .clamp(6.0, math.max(6.0, vh - 40))
                      .toDouble(),
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xE61F2226),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _dragLabel!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Round Canva-style button centred on [center] (box coordinates).
  /// Icons are counter-rotated so they stay upright on a rotated item.
  Widget _actionButton({
    required Offset center,
    required IconData icon,
    required Color background,
    required Color foreground,
    bool flipIcon = false,
    VoidCallback? onTap,
    GestureDragStartCallback? onPanStart,
    GestureDragUpdateCallback? onPanUpdate,
  }) {
    const hit = 44.0;
    const size = 32.0;
    Widget glyph = Icon(icon, size: 18, color: foreground);
    if (flipIcon) glyph = Transform.flip(flipX: true, child: glyph);
    return Positioned(
      left: _pad + center.dx - hit / 2,
      top: _pad + center.dy - hit / 2,
      width: hit,
      height: hit,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onPanStart: onPanStart,
        onPanUpdate: onPanUpdate,
        onPanEnd: onPanStart == null
            ? null
            : (_) => _provider.commitTransform(),
        onPanCancel: onPanStart == null
            ? null
            : () => _provider.commitTransform(),
        child: Center(
          child: Transform.rotate(
            angle: -_rotation,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: background,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Center(child: glyph),
            ),
          ),
        ),
      ),
    );
  }

  Offset _globalCenter() {
    final box = _overlayKey.currentContext?.findRenderObject();
    if (box is RenderBox) {
      return box.localToGlobal(
        Offset(_pad + _boxWidth / 2, _pad + _boxHeight / 2),
      );
    }
    return Offset.zero;
  }

  double _normalizeAngle(double angle) {
    while (angle > math.pi) {
      angle -= math.pi * 2;
    }
    while (angle < -math.pi) {
      angle += math.pi * 2;
    }
    return angle;
  }

  /// [hit] is the touch zone in box coordinates (may extend outside the box).
  /// The visible knob is always drawn exactly on the corner / edge middle.
  Widget _handle({
    required Alignment alignment,
    required Size box,
    required Rect hit,
  }) {
    final px = (alignment.x + 1) / 2 * box.width - hit.left;
    final py = (alignment.y + 1) / 2 * box.height - hit.top;
    return Positioned(
      left: _pad + hit.left,
      top: _pad + hit.top,
      width: hit.width,
      height: hit.height,
      // Eager recognizer: the drag is accepted after a few px, so no other
      // recognizer (vertical / pinch) can take the top / bottom handles first.
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: <Type, GestureRecognizerFactory>{
          EagerPanRecognizer:
              GestureRecognizerFactoryWithHandlers<EagerPanRecognizer>(
                () => EagerPanRecognizer(slop: 2),
                (r) {
                  r
                    // Only the handle that STARTED the drag may resize.
                    ..onStart = (down) {
                      if (_resizeOwner != null) return;
                      _resizeOwner = this;
                      _resizeHandle = alignment;
                      _onResizeStart(DragStartDetails(globalPosition: down));
                    }
                    ..onUpdate = (position) {
                      if (!identical(_resizeOwner, this) ||
                          _resizeHandle != alignment) {
                        return;
                      }
                      _onResizeUpdate(
                        alignment,
                        DragUpdateDetails(globalPosition: position),
                      );
                    }
                    ..onEnd = () => _endResize(alignment);
                },
              ),
        },

        child:
            (kIsWeb ||
                Platform.isWindows ||
                Platform.isMacOS ||
                Platform.isLinux)
            ? MouseRegion(
                cursor: _cursorFor(alignment),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: px,
                      top: py,
                      child: FractionalTranslation(
                        translation: const Offset(-0.5, -0.5),
                        child: _ResizeHandleVisual(
                          alignment: alignment,
                          verticalPill:
                              _isText && alignment.y == 0 && alignment.x != 0,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: px,
                    top: py,
                    child: FractionalTranslation(
                      translation: const Offset(-0.5, -0.5),
                      child: _ResizeHandleVisual(
                        alignment: alignment,
                        verticalPill:
                            _isText && alignment.y == 0 && alignment.x != 0,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  void _onResizeStart(DragStartDetails d) {
    final v0 = _vis;
    _gMasked = v0 != null;
    _gVisLocal = v0 ?? Rect.zero;
    _gStartGlobal = d.globalPosition;
    _gStartPos = _selTopLeft;
    _gStartScale = _itemScale;
    _gStartVisW = _selW;
    _gStartVisH = _selH;
    _gStartRot = _rotation;
  }

  void _onResizeUpdate(Alignment al, DragUpdateDetails d) {
    final item = widget.item;
    final id = item.id ?? '';

    // Finger movement in canvas units, then in the item's own (rotated) axes.
    final g = d.globalPosition - _gStartGlobal;
    final canvasDelta = Offset(g.dx / widget.scaleX, g.dy / _unitY);
    final local = _rot(canvasDelta, -_gStartRot);

    // Box size at gesture start, in canvas units.
    final w0 = _gStartVisW * _gStartScale;
    final h0 = _gStartVisH * _gStartScale;
    final s0 = Size(w0, h0);
    final hx = al.x, hy = al.y;

    // Side handles stretch (images/shapes; multi-line text wraps). Everything
    // else - corners, and sides of single-line text - scales uniformly.
    // Curved text keeps the uniform scale (its box is the arc, not a column).
    final curvedText =
        _isText && _provider.textEffect(id).type == TextEffectType.curve;
    // Side handles stretch the width (text wraps, height follows) for every
    // text and image; corners always scale uniformly.
    final stretchX = !_gMasked && hy == 0 && !curvedText;
    final stretchY = !_gMasked && hx == 0 && !_isText;

    if (stretchX) {
      final newItemW = ((w0 + hx * local.dx) / _gStartScale)
          .clamp(_isText ? 24.0 : 12.0, 4000.0)
          .toDouble();
      Size s1;
      if (_isText) {
        final box = EditableItemWidget.measureTextBox(
          item,
          _provider,
          widthOverride: newItemW,
          forceWrap: true,
        );
        s1 = Size(box.width * _gStartScale, box.height * _gStartScale);
        final label =
            'w: ${s1.width.toStringAsFixed(1)} h: ${s1.height.toStringAsFixed(1)}';
        if (_dragLabel != label && mounted) {
          setState(() => _dragLabel = label);
        }
      } else {
        s1 = Size(newItemW * _gStartScale, h0);
      }
      // Opposite edge (top corner of it) stays pinned.
      final a0 = Offset(hx == 1 ? 0.0 : w0, 0);
      final a1 = Offset(hx == 1 ? 0.0 : s1.width, 0);
      _provider.updateItemTransform(
        id,
        width: newItemW,
        position: _placeTopLeft(
          p0: _gStartPos,
          s0: s0,
          a0: a0,
          s1: s1,
          a1: a1,
          rot: _gStartRot,
        ),
        clampToFrame: false,
        wrapText: _isText,
      );
      return;
    }

    if (stretchY) {
      final newItemH = ((h0 + hy * local.dy) / _gStartScale)
          .clamp(12.0, 4000.0)
          .toDouble();
      final s1 = Size(w0, newItemH * _gStartScale);
      final a0 = Offset(0, hy == 1 ? 0.0 : h0);
      final a1 = Offset(0, hy == 1 ? 0.0 : s1.height);
      _provider.updateItemTransform(
        id,
        height: newItemH,
        position: _placeTopLeft(
          p0: _gStartPos,
          s0: s0,
          a0: a0,
          s1: s1,
          a1: a1,
          rot: _gStartRot,
        ),
        clampToFrame: false,
      );
      return;
    }

    // Uniform scale. Corners follow the finger's projection onto the diagonal
    // (smooth, no axis flip-flopping); sides use their own axis.
    double k;
    if (hx != 0 && hy != 0) {
      final dx = hx * w0, dy = hy * h0;
      k = 1 + (local.dx * dx + local.dy * dy) / (dx * dx + dy * dy);
    } else if (hx != 0) {
      k = 1 + hx * local.dx / w0;
    } else {
      k = 1 + hy * local.dy / h0;
    }
    final newScale = (_gStartScale * k).clamp(0.02, 10.0).toDouble();
    k = newScale / _gStartScale;

    // Pin the opposite corner / edge-middle.
    final a0 = Offset(
      hx == 1 ? 0.0 : (hx == -1 ? w0 : w0 / 2),
      hy == 1 ? 0.0 : (hy == -1 ? h0 : h0 / 2),
    );
    final newTopLeft = _placeTopLeft(
      p0: _gStartPos,
      s0: s0,
      a0: a0,
      s1: Size(w0 * k, h0 * k),
      a1: a0 * k,
      rot: _gStartRot,
    );
    _provider.updateItemTransform(
      id,
      scale: newScale,
      // Masked image: newTopLeft is the visible box's corner -> convert to
      // the item's own position.
      position: _gMasked
          ? _itemPosForSelCentre(
              newTopLeft + Offset(w0 * k / 2, h0 * k / 2),
              _gVisLocal,
              newScale,
              _gStartRot,
            )
          : newTopLeft,
      clampToFrame: false,
    );
  }
}

/// Finds the non-transparent area of a picked mask picture (fractions 0..1),
/// so the selection box can hug the visible part. Cached per mask url.
class _MaskBoundsCache extends ChangeNotifier {
  _MaskBoundsCache._();
  static final _MaskBoundsCache instance = _MaskBoundsCache._();

  final Map<String, Rect?> _done = {};
  final Map<String, double> _aspects = {};

  /// width / height of the mask picture (null until it is decoded).
  double? aspectFor(String url) => _aspects[url];
  final Set<String> _loading = {};

  /// null = unknown yet / mask fills its whole picture.
  Rect? boundsFor(String url) {
    if (_done.containsKey(url)) return _done[url];
    if (_loading.add(url)) _load(url);
    return null;
  }

  Future<void> _load(String url) async {
    try {
      // SAME loader as the renderer (ItemMaskCache): it understands SVG masks
      // too. NetworkImage cannot decode SVG, so the box stayed full size.
      final img = await ItemMaskCache.load(url);
      final w = img.width, h = img.height;
      if (w <= 0 || h <= 0) throw Exception('Empty mask');

      // Scan a small copy (fast). [img] is shared, so it is never disposed.
      final k = math.min(1.0, 256 / math.max(w, h));
      final sw = math.max(1, (w * k).round());
      final sh = math.max(1, (h * k).round());
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        img,
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        Rect.fromLTWH(0, 0, sw.toDouble(), sh.toDouble()),
        Paint()..filterQuality = FilterQuality.medium,
      );
      final picture = recorder.endRecording();
      final small = await picture.toImage(sw, sh);
      picture.dispose();
      final bd = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      small.dispose();
      if (bd == null) throw Exception('Mask pixels not readable');

      int minX = sw, minY = sh, maxX = -1, maxY = -1;
      for (int y = 0; y < sh; y++) {
        for (int x = 0; x < sw; x++) {
          if (bd.getUint8((y * sw + x) * 4 + 3) > 20) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
        }
      }
      Rect? result;
      if (maxX >= 0) {
        final r = Rect.fromLTRB(
          minX / sw,
          minY / sh,
          (maxX + 1) / sw,
          (maxY + 1) / sh,
        );
        // Opaque (full) mask picture -> no tighter box.
        result = (r.width > 0.98 && r.height > 0.98) ? null : r;
      }
      _aspects[url] = w / h;
      _done[url] = result;
      _loading.remove(url);
      notifyListeners();
    } catch (e) {
      // Not cached and no notify: it is tried again on the next rebuild.
      debugPrint('Mask bounds failed for $url: $e');
      _loading.remove(url);
    }
  }
}

class _ResizeHandleVisual extends StatelessWidget {
  final Alignment alignment;

  /// Tall thin pill used on the left / right edge of a text box.
  final bool verticalPill;

  const _ResizeHandleVisual({
    required this.alignment,
    this.verticalPill = false,
  });

  @override
  Widget build(BuildContext context) {
    const shadow = [
      BoxShadow(color: Color(0x40000000), blurRadius: 4, offset: Offset(0, 1)),
    ];
    if (verticalPill) {
      return Container(
        width: 8,
        height: 26,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
          boxShadow: shadow,
        ),
      );
    }
    // Top / bottom: white pill. Everything else: white round knob.
    if (alignment.x == 0) {
      return Container(
        width: 24,
        height: 8,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
          boxShadow: shadow,
        ),
      );
    }
    return Container(
      width: 18,
      height: 18,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: shadow,
      ),
    );
  }
}

class _OutlineStylePreviewPainter extends CustomPainter {
  final String style;
  final Color color;

  const _OutlineStylePreviewPainter(this.style, {this.color = Colors.black});

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final left = 7.0;
    final right = size.width - 7.0;

    if (style == 'none') {
      final paint = Paint()
        ..color = const Color(0xFFE53935)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2;
      canvas.drawCircle(Offset(size.width / 2, centerY), 8, paint);
      canvas.drawLine(
        Offset(size.width / 2 - 6, centerY - 6),
        Offset(size.width / 2 + 6, centerY + 6),
        paint,
      );
      return;
    }

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = style == 'dotted' || style == 'fine_dotted'
          ? StrokeCap.round
          : StrokeCap.butt
      ..strokeWidth = style == 'fine_dotted' ? 2.0 : 3.0;

    if (style == 'solid') {
      canvas.drawLine(Offset(left, centerY), Offset(right, centerY), paint);
      return;
    }

    final dash = style == 'dashed'
        ? 9.0
        : style == 'dotted'
        ? 2.5
        : 1.2;
    final gap = style == 'dashed'
        ? 6.0
        : style == 'dotted'
        ? 5.0
        : 3.5;

    double x = left;
    while (x < right) {
      final end = math.min(x + dash, right);
      if (style == 'dotted' || style == 'fine_dotted') {
        canvas.drawCircle(
          Offset(x + (end - x) / 2, centerY),
          paint.strokeWidth / 2,
          paint,
        );
      } else {
        canvas.drawLine(Offset(x, centerY), Offset(end, centerY), paint);
      }
      x = end + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _OutlineStylePreviewPainter oldDelegate) =>
      oldDelegate.style != style || oldDelegate.color != color;
}

class _ImageSelectionPainter extends CustomPainter {
  final String style;
  final double outlineWidth;
  final Color outlineColor;
  final double borderRadius;

  const _ImageSelectionPainter({
    this.style = 'none',
    this.outlineWidth = 1.8,
    this.outlineColor = const Color(0xFFD9D9D9),
    this.borderRadius = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Selection frame is editor UI, not the object's actual outline/stroke.
    // Keep it consistently blue like Canva; line color/thickness controls
    // continue to affect the design object only.
    const selectionColor = Color(0xFF3568F5);
    const strokeWidth = 2.0;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final radius = borderRadius
        .clamp(0.0, math.min(rect.width, rect.height) / 2.0)
        .toDouble();
    final paint = Paint()
      ..color = selectionColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ImageSelectionPainter oldDelegate) {
    return oldDelegate.style != style ||
        oldDelegate.outlineWidth != outlineWidth ||
        oldDelegate.outlineColor != outlineColor ||
        oldDelegate.borderRadius != borderRadius;
  }
}

class _InteractiveBackgroundLayer extends StatefulWidget {
  final EditorItem item;
  final double scaleX;
  final double scaleY;
  final double canvasWidth;
  final double canvasHeight;
  final VoidCallback onSelected;

  /// Background is the selected layer (set by a double tap).
  final bool isSelected;

  /// Single tap while the background is not selected.
  final VoidCallback? onTapOutside;

  /// Reported on every double tap (so the canvas does not also zoom).
  final VoidCallback? onDoubleTapped;

  /// When false only taps are handled (no drag / pinch / rotate).
  final bool gesturesEnabled;

  const _InteractiveBackgroundLayer({
    super.key,
    this.isSelected = false,
    this.onTapOutside,
    this.onDoubleTapped,
    this.gesturesEnabled = true,
    required this.item,
    required this.scaleX,
    required this.scaleY,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.onSelected,
  });

  @override
  State<_InteractiveBackgroundLayer> createState() =>
      _InteractiveBackgroundLayerState();
}

class _InteractiveBackgroundLayerState
    extends State<_InteractiveBackgroundLayer> {
  Offset _startPosition = Offset.zero;
  Offset _startFocalPoint = Offset.zero;

  double _startScale = 1.0;
  double _startRotation = 0.0;

  // Loader shown on top of the background until its picture is downloaded
  // and decoded (so the template never shows a half-drawn canvas).
  bool _bgReady = true;
  String _bgSrc = '';

  @override
  void initState() {
    super.initState();
    _watchBackgroundSource();
  }

  @override
  void didUpdateWidget(covariant _InteractiveBackgroundLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.item.contentUrl ?? '').trim() !=
        (widget.item.contentUrl ?? '').trim()) {
      _watchBackgroundSource();
    }
  }

  void _watchBackgroundSource() {
    final src = (widget.item.contentUrl ?? '').trim();
    final type = (widget.item.type ?? '').trim().toLowerCase();
    _bgSrc = src;
    final clean = src.toLowerCase().split('?').first;
    final isRaster =
        src.startsWith('http') &&
        type != 'video' &&
        !clean.endsWith('.svg') &&
        !clean.endsWith('.svgz');
    if (!isRaster) {
      _bgReady = true;
      return;
    }
    _bgReady = false;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await precacheImage(
          NetworkImage(src),
          context,
          onError: (_, __) {},
        ).timeout(const Duration(seconds: 25), onTimeout: () {});
      } catch (_) {}
      if (mounted && _bgSrc == src && !_bgReady) {
        setState(() => _bgReady = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    // Backgrounds are canvas layers, not normal media layers. Their source
    // image dimensions/aspect ratio must never determine the displayed size.
    // Always use the editor canvas dimensions as the base size; scale/rotation
    // are then applied on top of that by the editor controls.
    final baseWidth = widget.canvasWidth;
    final baseHeight = widget.canvasHeight;

    // A newly applied/replaced background is anchored to the canvas origin.
    // If the user later transforms it, preserve the stored position.
    final isDefaultTransform =
        item.position.dx.abs() < 0.5 && item.position.dy.abs() < 0.5;

    return Positioned(
      left: (isDefaultTransform ? 0.0 : item.position.dx) * widget.scaleX,
      top: (isDefaultTransform ? 0.0 : item.position.dy) * widget.scaleY,
      width: baseWidth * item.scale * widget.scaleX,
      height: baseHeight * item.scale * widget.scaleY,
      child: GestureDetector(
        // Single tap: nothing (no selection, no resize frame).
        // Single tap: never selects the background. If another item is
        // selected its resize frame is dropped; if the background itself is
        // selected (by double tap) it simply stays as it is.
        onTap: widget.isSelected ? () {} : widget.onTapOutside,
        // Double tap: select the background (frame + move / zoom / rotate).
        onDoubleTap: () {
          widget.onDoubleTapped?.call();
          if (!widget.isSelected) widget.onSelected();
        },

        onScaleStart: !widget.gesturesEnabled || !widget.isSelected
            ? null
            : (details) {
                _startPosition = item.position;
                _startFocalPoint = details.focalPoint;

                _startScale = item.scale;
                _startRotation = item.rotation;
              },

        onScaleUpdate: !widget.gesturesEnabled || !widget.isSelected
            ? null
            : (details) {
                final provider = context.read<EditorProvider>();

                // Move
                final dx =
                    (details.focalPoint.dx - _startFocalPoint.dx) /
                    widget.scaleX;

                final dy =
                    (details.focalPoint.dy - _startFocalPoint.dy) /
                    widget.scaleY;

                // Scale (never smaller than the page) and keep the image covering
                // the whole page, so no empty gap can show.
                final newScale = (_startScale * details.scale)
                    .clamp(1.0, 10.0)
                    .toDouble();
                final newPosition = Offset(
                  (_startPosition.dx + dx).clamp(
                    widget.canvasWidth * (1 - newScale),
                    0.0,
                  ),
                  (_startPosition.dy + dy).clamp(
                    widget.canvasHeight * (1 - newScale),
                    0.0,
                  ),
                );

                provider.updateItemTransform(
                  item.id ?? '',
                  position: newPosition,
                  scale: newScale,
                );
              },

        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.rotate(
              angle: item.rotation,
              child: Opacity(
                opacity: item.opacity.clamp(0.0, 1.0),
                child: SizedBox.expand(
                  child: ClipRect(
                    child: SizedBox.expand(
                      child: EditableItemWidget.buildStandaloneMediaContent(
                        context,
                        item,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Loader until the background picture is ready.
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _bgReady ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 220),
                  child: _bgReady
                      ? const SizedBox.shrink()
                      : const ColoredBox(
                          color: Color(0xFFECEFF1),
                          child: Center(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoveBackgroundSlideSheet extends StatefulWidget {
  const _RemoveBackgroundSlideSheet({
    required this.ai,
    required this.isDark,
    required this.onSlideComplete,
  });

  final AiHubProvider ai;
  final bool isDark;
  final VoidCallback onSlideComplete;

  @override
  State<_RemoveBackgroundSlideSheet> createState() =>
      _RemoveBackgroundSlideSheetState();
}

class _RemoveBackgroundSlideSheetState
    extends State<_RemoveBackgroundSlideSheet> {
  double _progress = 0;
  bool _completed = false;

  void _updateDrag(DragUpdateDetails details, double width) {
    if (_completed || width <= 0) return;
    setState(() {
      _progress = (_progress + details.delta.dx / width).clamp(0.0, 1.0);
    });
  }

  void _finishDrag() {
    if (_progress >= 0.92 && !_completed) {
      setState(() {
        _progress = 1;
        _completed = true;
      });
      widget.onSlideComplete();
      Navigator.of(context).pop();
    } else {
      setState(() => _progress = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.isDark;
    final foreground = dark ? Colors.white : const Color(0xFF171717);
    final trackColor = dark ? const Color(0xFF353535) : Colors.white;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 124,
              height: 6,
              decoration: BoxDecoration(
                color: dark ? Colors.white30 : const Color(0xFFCCCCCC),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: AppText(
                    'Remove Background',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize18,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFE5E5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close, color: Colors.red, size: 25),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  onHorizontalDragUpdate: (details) =>
                      _updateDrag(details, width),
                  onHorizontalDragEnd: (_) => _finishDrag(),
                  onTapDown: (details) {
                    if (details.localPosition.dx > width * 0.75) {
                      setState(() => _progress = 1);
                      _finishDrag();
                    }
                  },
                  child: Container(
                    height: 60,
                    decoration: BoxDecoration(
                      color: trackColor,
                      border: Border.all(
                        color: const Color(0xFFFF202A),
                        width: 1.5,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Stack(
                      children: [
                        Align(
                          alignment: Alignment.center,
                          child: AppText(
                            _completed
                                ? 'Removing Background...'
                                : 'Slide to remove Background',
                            style: TextStyle(
                              color: foreground.withValues(alpha: .75),
                              fontSize: AppFontSize.fontSize16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: _progress.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0x22FF202A),
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment(_progress * 2 - 1, 0),
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF202A),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Image.asset(
                                "assets/images/slide.png",
                                width: 15,
                                height: 15,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),
            AnimatedBuilder(
              animation: widget.ai,
              builder: (context, _) {
                final cost = widget.ai.bgCredits ?? widget.ai.creditsPerImage;
                return Row(
                  children: [
                    Image.asset(
                      "assets/images/magicpen.png",
                      height: 15,
                      width: 15,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppText(
                        '${widget.ai.creditsLabel} AI Credits Available',
                        style: TextStyle(
                          color: foreground,
                          fontSize: AppFontSize.fontSize14,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                    AppText(
                      '$cost ${cost == 1 ? 'credit' : 'credits'} will be used',
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: AppFontSize.fontSize14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TwoFingerScaleRecognizer extends ScaleGestureRecognizer {
  _TwoFingerScaleRecognizer({super.debugOwner});

  /// When true a one-finger drag is handled too (used to pan a zoomed canvas).
  /// When false only gestures with two or more fingers are handled.
  bool allowSinglePointer = false;

  /// Called when the first finger of a new touch sequence goes down.
  VoidCallback? onFreshSequence;

  /// Called when the last finger of a touch sequence is gone.
  VoidCallback? onIdle;

  final Set<int> _down = <int>{};

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_down.isEmpty) onFreshSequence?.call();
    super.addAllowedPointer(event);
    _down.add(event.pointer);
    if (_down.length >= 2) resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _down.remove(event.pointer);
    }
    if (!allowSinglePointer && _down.length < 2 && event is PointerMoveEvent) {
      return;
    }
    super.handleEvent(event);
  }

  @override
  void rejectGesture(int pointer) {
    _down.remove(pointer);
    super.rejectGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _down.clear();
    super.didStopTrackingLastPointer(pointer);
    onIdle?.call();
  }
}

/// Font picker sheet. Owns its own controller so it is disposed together
/// with the sheet (not while the close animation is still running).
class _FontPickerSheet extends StatefulWidget {
  const _FontPickerSheet({
    required this.isDark,
    required this.current,
    required this.onSelected,
  });

  final bool isDark;
  final String current;
  final ValueChanged<String> onSelected;

  @override
  State<_FontPickerSheet> createState() => _FontPickerSheetState();
}

class _FontPickerSheetState extends State<_FontPickerSheet> {
  final TextEditingController _search = TextEditingController();
  late final List<String> _all = GoogleFonts.asMap().keys.toList()..sort();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  TextStyle _preview(String family, Color color) {
    try {
      return GoogleFonts.getFont(family, fontSize: 22, color: color);
    } catch (_) {
      return TextStyle(fontSize: 22, color: color);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final fg = isDark ? Colors.white : const Color(0xFF171717);
    final sub = isDark ? Colors.white54 : Colors.black45;
    final query = _search.text.trim().toLowerCase();
    final fonts = query.isEmpty
        ? _all
        : _all.where((f) => f.toLowerCase().contains(query)).toList();
    final mq = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppText(
                      'Font',
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize18,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2A1A1C)
                            : Colors.red.shade50,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Colors.red,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                style: TextStyle(color: fg, fontSize: 15),
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search fonts',
                  hintStyle: TextStyle(color: sub),
                  prefixIcon: Icon(Icons.search_rounded, color: sub),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          icon: Icon(Icons.close_rounded, color: sub),
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                        ),
                  filled: true,
                  fillColor: isDark
                      ? const Color(0xFF2A2A2A)
                      : const Color(0xFFF3F3F3),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: fonts.isEmpty
                    ? Center(
                        child: AppText(
                          'No fonts found',
                          style: TextStyle(color: sub, fontSize: 14),
                        ),
                      )
                    : ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: fonts.length,
                        itemExtent: 58,
                        itemBuilder: (_, index) {
                          final name = fonts[index];
                          final selected = name == widget.current;
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => widget.onSelected(name),
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? const Color(0xFFFFECEE)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                border: selected
                                    ? Border.all(color: Colors.red)
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _preview(
                                        name,
                                        selected ? const Color(0xFFE53935) : fg,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: Colors.red,
                                      size: 20,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FabricGradientPainter extends CustomPainter {
  final Map fill;
  final double rawWidth;
  final double rawHeight;
  final Color? Function(dynamic) parseColor;

  const _FabricGradientPainter({
    required this.fill,
    required this.rawWidth,
    required this.rawHeight,
    required this.parseColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final coords = fill['coords'];
    final stopsRaw = fill['colorStops'];
    if (coords is! Map || stopsRaw is! List) return;
    if (rawWidth <= 0 || rawHeight <= 0) return;

    double n(dynamic v) => v is num ? v.toDouble() : 0.0;
    final percent = fill['gradientUnits'] == 'percentage';
    final kx = percent ? rawWidth : 1.0;
    final ky = percent ? rawHeight : 1.0;

    final list = <MapEntry<double, Color>>[];
    for (final s in stopsRaw) {
      if (s is! Map) continue;
      final c = parseColor(s['color']);
      if (c != null) list.add(MapEntry(n(s['offset']), c));
    }
    if (list.length < 2) return;
    list.sort((a, b) => a.key.compareTo(b.key));

    final colors = list.map((e) => e.value).toList();
    var stops = list.map((e) => e.key).toList();
    final start = Offset(n(coords['x1']) * kx, n(coords['y1']) * ky);
    final end = Offset(n(coords['x2']) * kx, n(coords['y2']) * ky);

    final ui.Gradient shader;
    if (fill['type'] == 'radial') {
      final r1 = n(coords['r1']) * kx;
      final r2 = n(coords['r2']) * kx;
      if (r2 <= 0) return;
      stops = stops.map((s) => (r1 + s * (r2 - r1)) / r2).toList();
      shader = ui.Gradient.radial(end, r2, colors, stops);
    } else {
      shader = ui.Gradient.linear(start, end, colors, stops);
    }

    canvas.save();
    canvas.scale(size.width / rawWidth, size.height / rawHeight);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, rawWidth, rawHeight),
      Paint()..shader = shader,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FabricGradientPainter old) => true;
}

class _GuidePainter extends CustomPainter {
  final double? x, y;
  final double scaleX, scaleY;
  final Offset origin;
  final Size canvasSize;

  const _GuidePainter({
    required this.x,
    required this.y,
    required this.scaleX,
    required this.scaleY,
    required this.origin,
    required this.canvasSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFF2D92)
      ..strokeWidth = 1;
    final w = canvasSize.width * scaleX;
    final h = canvasSize.height * scaleY;

    if (x != null) {
      final px = origin.dx + x! * scaleX;
      canvas.drawLine(Offset(px, origin.dy), Offset(px, origin.dy + h), paint);
    }
    if (y != null) {
      final py = origin.dy + y! * scaleY;
      canvas.drawLine(Offset(origin.dx, py), Offset(origin.dx + w, py), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter old) => true;
}

// ===================== REAL GROUP selection box =====================
/// Box around a whole group: drag inside = move, corners = resize (uniform),
/// top handle = rotate. Every member follows. Axis-aligned: after a rotation
/// the box simply re-fits around the rotated members.
class _GroupSelectionOverlay extends StatefulWidget {
  final String groupId;
  final double scaleX;
  final double scaleY;
  final Offset origin;

  const _GroupSelectionOverlay({
    super.key,
    required this.groupId,
    required this.scaleX,
    required this.scaleY,
    required this.origin,
  });

  @override
  State<_GroupSelectionOverlay> createState() => _GroupSelectionOverlayState();
}

class _GroupSelectionOverlayState extends State<_GroupSelectionOverlay> {
  final GlobalKey _rootKey = GlobalKey();
  Offset _last = Offset.zero; // last pointer, layer-local px
  Offset _pivotPx = Offset.zero;
  Offset _pivotCanvas = Offset.zero;
  double _lastAngle = 0.0;

  EditorProvider get _p => context.read<EditorProvider>();

  Offset _local(Offset global) {
    final box = _rootKey.currentContext?.findRenderObject();
    return (box is RenderBox && box.attached)
        ? box.globalToLocal(global)
        : global;
  }

  Offset _toCanvas(Offset local) => Offset(
    (local.dx - widget.origin.dx) / widget.scaleX,
    (local.dy - widget.origin.dy) / widget.scaleY,
  );

  Offset _toPx(Offset canvas) => Offset(
    widget.origin.dx + canvas.dx * widget.scaleX,
    widget.origin.dy + canvas.dy * widget.scaleY,
  );

  void _begin(Offset global, {bool pivot = false}) {
    _last = _local(global);
    if (pivot) {
      final r = _p.groupBounds(widget.groupId);
      _pivotCanvas = r?.center ?? Offset.zero;
      _pivotPx = _toPx(_pivotCanvas);
    }
  }

  void _end() => _p.commitTransform();

  void _moveUpdate(DragUpdateDetails d) {
    final now = _local(d.globalPosition);
    final delta = _toCanvas(now) - _toCanvas(_last);
    _last = now;
    _p.transformGroup(widget.groupId, delta: delta);
  }

  void _scaleUpdate(DragUpdateDetails d) {
    final now = _local(d.globalPosition);
    final a = (_last - _pivotPx).distance;
    final b = (now - _pivotPx).distance;
    _last = now;
    if (a < 4) return;
    final k = (b / a).clamp(0.5, 2.0).toDouble();
    _p.transformGroup(widget.groupId, pivot: _pivotCanvas, scaleBy: k);
  }

  void _rotateStart(DragStartDetails d) {
    _begin(d.globalPosition, pivot: true);
    _lastAngle = (_last - _pivotPx).direction;
  }

  void _rotateUpdate(DragUpdateDetails d) {
    final now = _local(d.globalPosition);
    final ang = (now - _pivotPx).direction;
    var da = ang - _lastAngle;
    while (da > math.pi) {
      da -= 2 * math.pi;
    }
    while (da < -math.pi) {
      da += 2 * math.pi;
    }
    _lastAngle = ang;
    _p.transformGroup(widget.groupId, pivot: _pivotCanvas, rotateBy: da);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EditorProvider>();
    final r = provider.groupBounds(widget.groupId);
    if (r == null) return const SizedBox.shrink();

    final left = widget.origin.dx + r.left * widget.scaleX;
    final top = widget.origin.dy + r.top * widget.scaleY;
    final w = math.max(8.0, r.width * widget.scaleX);
    final h = math.max(8.0, r.height * widget.scaleY);
    const blue = Color(0xFF3568F5);
    const hit = 44.0;

    Widget handle({
      required double cx,
      required double cy,
      required Widget child,
      required GestureDragStartCallback onStart,
      required GestureDragUpdateCallback onUpdate,
    }) {
      return Positioned(
        left: cx - hit / 2,
        top: cy - hit / 2,
        width: hit,
        height: hit,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: onStart,
          onPanUpdate: onUpdate,
          onPanEnd: (_) => _end(),
          onPanCancel: _end,
          child: Center(child: child),
        ),
      );
    }

    Widget dot() => Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: blue, width: 2),
        boxShadow: const [BoxShadow(blurRadius: 3, color: Color(0x44000000))],
      ),
    );

    Widget corner(double cx, double cy) => handle(
      cx: cx,
      cy: cy,
      child: dot(),
      onStart: (d) => _begin(d.globalPosition, pivot: true),
      onUpdate: _scaleUpdate,
    );

    return Stack(
      key: _rootKey,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: left,
          top: top,
          width: w,
          height: h,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => _begin(d.globalPosition),
            onPanUpdate: _moveUpdate,
            onPanEnd: (_) => _end(),
            onPanCancel: _end,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0x143568F5),
                border: Border.all(color: blue, width: 2),
              ),
            ),
          ),
        ),
        corner(left, top),
        corner(left + w, top),
        corner(left, top + h),
        corner(left + w, top + h),
        handle(
          cx: left + w / 2,
          cy: top - 34,
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: blue, width: 2),
              boxShadow: const [
                BoxShadow(blurRadius: 3, color: Color(0x44000000)),
              ],
            ),
            child: const Icon(
              Icons.rotate_right_rounded,
              size: 16,
              color: blue,
            ),
          ),
          onStart: _rotateStart,
          onUpdate: _rotateUpdate,
        ),
      ],
    );
  }
}

// ===================== BACKGROUND GRADIENTS =====================

class _GradientPreset {
  final List<Color> colors;
  final bool radial;
  const _GradientPreset(this.colors, {this.radial = false});
}

const List<_GradientPreset> _kGradientPresets = [
  _GradientPreset([Color(0xFFFF9966), Color(0xFFFF5E62)]),
  _GradientPreset([Color(0xFFFF5E62), Color(0xFFD31027)]),
  _GradientPreset([Color(0xFFFFF1C1), Color(0xFFFFB88C)]),
  _GradientPreset([Color(0xFFFF6A88), Color(0xFFFFB3C1)]),
  _GradientPreset([Color(0xFFEE0979), Color(0xFFFF6A00)]),
  _GradientPreset([Color(0xFF396AFC), Color(0xFF8E2DE2)]),
  _GradientPreset([Color(0xFF11998E), Color(0xFF38EF7D)]),
  _GradientPreset([Color(0xFF667EEA), Color(0xFF9FD8FF)]),
  _GradientPreset([Color(0xFFD4FC79), Color(0xFF96E6A1)]),
  _GradientPreset([Color(0xFF0BA360), Color(0xFF3CBA92)]),
  _GradientPreset([Color(0xFFF7971E), Color(0xFFFFD200)]),
  _GradientPreset([Color(0xFFFF8008), Color(0xFFFFC837)]),
  _GradientPreset([Color(0xFFC471F5), Color(0xFF89CFF0)]),
  _GradientPreset([Color(0xFFEACDA3), Color(0xFFD6899C)]),
  _GradientPreset([Color(0xFF141414), Color(0xFF434343)]),
  _GradientPreset([Color(0xFF0F2027), Color(0xFF2C5364)]),
  _GradientPreset([
    Color(0xFFFF4E50),
    Color(0xFFF9D423),
    Color(0xFF38EF7D),
    Color(0xFF396AFC),
  ]),
  _GradientPreset([Color(0xFFFF512F), Color(0xFFF9D423)]),
  _GradientPreset([Color(0xFF00F2FE), Color(0xFFA8FF78)]),
  _GradientPreset([Color(0xFF7F00FF), Color(0xFF0F2B8C)]),
  _GradientPreset([Color(0xFFFFF1C1), Color(0xFFFF9966)], radial: true),
  _GradientPreset([Color(0xFFFFFFFF), Color(0xFFCFE4FF)], radial: true),
  _GradientPreset([Color(0xFFFF9A9E), Color(0xFF8E44AD)], radial: true),
  _GradientPreset([Color(0xFF7F53AC), Color(0xFF12061F)], radial: true),
];

class _BackgroundGradientPanel extends StatefulWidget {
  final EditorProvider provider;
  final bool isDark;
  final Future<ui.Image?> Function() captureCanvas;

  const _BackgroundGradientPanel({
    required this.provider,
    required this.isDark,
    required this.captureCanvas,
  });

  @override
  State<_BackgroundGradientPanel> createState() =>
      _BackgroundGradientPanelState();
}

class _BackgroundGradientPanelState extends State<_BackgroundGradientPanel> {
  // Colours are kept opaque here; _opacity is applied on top.
  List<Color> _colors = const [Color(0xFFFF6B6E), Color(0xFFFFD200)];
  List<double>? _stops;
  bool _radial = false;
  double _angle = 135;
  double _opacity = 1;

  @override
  void initState() {
    super.initState();
    _readCurrentGradient();
  }

  /// Show the controls with the values of the gradient already on the page.
  void _readCurrentGradient() {
    final gradient = widget.provider.importedBackgroundGradient;
    if (gradient == null || gradient.colors.length < 2) return;

    final maxAlpha = gradient.colors.map((c) => c.a).reduce(math.max);
    _opacity = maxAlpha <= 0 ? 1 : maxAlpha;
    _colors = gradient.colors
        .map((c) => c.withValues(alpha: (c.a / _opacity).clamp(0.0, 1.0)))
        .toList();
    _stops = gradient.stops;
    _radial = gradient is RadialGradient;
    final angle = widget.provider.importedBackgroundGradientRaw?['angle'];
    // Gradients without an angle are drawn left to right (90).
    _angle = angle is num ? angle.toDouble().clamp(0.0, 360.0) : 90;
  }

  List<Color> get _colorsWithOpacity =>
      _colors.map((c) => c.withValues(alpha: c.a * _opacity)).toList();

  void _apply() {
    widget.provider.setBackgroundGradient(
      colors: _colorsWithOpacity,
      stops: _stops,
      radial: _radial,
      angle: _angle,
    );
    setState(() {});
  }

  /// Controls change the page live once a gradient is on it. Before that only
  /// the preview changes, until SET AS BACKGROUND is tapped.
  void _update(VoidCallback change) {
    setState(change);
    if (widget.provider.importedBackgroundGradient != null) _apply();
  }

  void _selectPreset(_GradientPreset preset) {
    setState(() {
      _colors = List<Color>.of(preset.colors);
      _stops = null;
      _radial = preset.radial;
      _angle = 135;
      _opacity = 1;
    });
    _apply();
  }

  void _removeGradient() {
    widget.provider.setBackgroundColor(Colors.white);
    setState(() {});
  }

  Gradient _gradientFor(List<Color> colors, bool radial, double angle) {
    if (radial) {
      return RadialGradient(colors: colors, radius: 0.75);
    }
    final rad = angle * math.pi / 180;
    final x = math.sin(rad);
    final y = -math.cos(rad);
    final k = 1 / math.max(x.abs(), y.abs());
    final end = Alignment(x * k, y * k);
    return LinearGradient(begin: -end, end: end, colors: colors);
  }

  bool _isSelected(_GradientPreset preset) {
    if (widget.provider.importedBackgroundGradient == null) return false;
    if (preset.radial != _radial || preset.colors.length != _colors.length) {
      return false;
    }
    for (var i = 0; i < _colors.length; i++) {
      if (preset.colors[i].toARGB32() != _colors[i].toARGB32()) return false;
    }
    return true;
  }

  String _hex(Color color) =>
      '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  Future<void> _pickColor(int index) async {
    await showCanvaColorPicker(
      context,
      initial: _colors[index],
      isDark: widget.isDark,
      title: index == 0 ? 'FROM' : 'TO',
      captureCanvas: widget.captureCanvas,
      onChanged: (color) {
        if (!mounted) return;
        _update(() {
          _colors = List<Color>.of(_colors)..[index] = color;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final labelStyle = TextStyle(
      fontSize: AppFontSize.fontSize13,
      fontWeight: FontWeight.w600,
    );
    final hasGradient = widget.provider.importedBackgroundGradient != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: _kGradientPresets.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemBuilder: (context, index) {
              final preset = _kGradientPresets[index];
              final selected = _isSelected(preset);
              return GestureDetector(
                onTap: () => _selectPreset(preset),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: _gradientFor(preset.colors, preset.radial, 135),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? Colors.red : Colors.black12,
                      width: selected ? 2.5 : 1,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          AppText('Custom gradient', style: labelStyle),
          const SizedBox(height: 10),
          Container(
            height: 90,
            decoration: BoxDecoration(
              gradient: _gradientFor(_colorsWithOpacity, _radial, _angle),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.black12),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _typeButton('LINEAR', false)),
              const SizedBox(width: 10),
              Expanded(child: _typeButton('RADIAL', true)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _colorBox('From', 0)),
              const SizedBox(width: 10),
              Expanded(child: _colorBox('To', _colors.length - 1)),
            ],
          ),
          const SizedBox(height: 12),
          if (!_radial)
            _slider(
              label: 'Angle',
              value: _angle,
              max: 360,
              text: '${_angle.round()}°',
              onChanged: (v) => _update(() => _angle = v.roundToDouble()),
            ),
          _slider(
            label: 'Opacity',
            value: _opacity * 100,
            max: 100,
            text: '${(_opacity * 100).round()}',
            onChanged: (v) => _update(() => _opacity = v / 100),
          ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _apply,
            child: const AppText(
              'SET AS BACKGROUND',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
          if (hasGradient) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _removeGradient,
              child: const AppText(
                'REMOVE GRADIENT',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _typeButton(String label, bool radial) {
    final selected = _radial == radial;
    return GestureDetector(
      onTap: () => _update(() => _radial = radial),
      child: Container(
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Colors.red : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? Colors.red : Colors.grey),
        ),
        child: AppText(
          label,
          style: TextStyle(
            fontSize: AppFontSize.fontSize13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : Colors.grey,
          ),
        ),
      ),
    );
  }

  Widget _colorBox(String label, int index) {
    return GestureDetector(
      onTap: () => _pickColor(index),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade400),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: _colors[index],
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.black12),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppText(
                '$label  ${_hex(_colors[index])}',
                style: TextStyle(fontSize: AppFontSize.fontSize13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider({
    required String label,
    required double value,
    required double max,
    required String text,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(width: 60, child: AppText(label)),
        Expanded(
          child: Slider(
            value: value.clamp(0.0, max),
            max: max,
            activeColor: Colors.red,
            onChanged: onChanged,
          ),
        ),
        SizedBox(width: 40, child: AppText(text, textAlign: TextAlign.end)),
      ],
    );
  }
}

/// Project name edit dialog.
class _ProjectNameDialog extends StatefulWidget {
  const _ProjectNameDialog({required this.initialName, required this.isDark});

  final String initialName;
  final bool isDark;

  @override
  State<_ProjectNameDialog> createState() => _ProjectNameDialogState();
}

class _ProjectNameDialogState extends State<_ProjectNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initialName.length,
        );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final textColor = isDark ? Colors.white : Colors.black87;
    const red = Color(0xFFFF2938);

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Project name',
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        cursorColor: red,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        style: TextStyle(color: textColor, fontSize: 15),
        decoration: InputDecoration(
          hintText: 'Enter project name',
          counterText: '',
          filled: true,
          fillColor: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF6F7F9),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: red, width: 1.5),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Cancel',
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
          ),
        ),
        ElevatedButton(
          onPressed: _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: red,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Slides the canvas in when the page changes (the canvas is not rebuilt).
class _PageSlideIn extends StatefulWidget {
  const _PageSlideIn({
    required this.pageId,
    required this.direction,
    required this.child,
  });

  final Object pageId;
  final int direction;
  final Widget child;

  @override
  State<_PageSlideIn> createState() => _PageSlideInState();
}

class _PageSlideInState extends State<_PageSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  @override
  void didUpdateWidget(_PageSlideIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageId != widget.pageId) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => FractionalTranslation(
        translation: Offset(
          widget.direction *
              (1 - Curves.easeOutCubic.transform(_controller.value)),
          0,
        ),
        child: child,
      ),
    );
  }
}
