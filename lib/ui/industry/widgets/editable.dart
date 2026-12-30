import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'dart:typed_data';
import 'package:mmb_app/component/app_toast.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/foundation.dart'
    show consolidateHttpClientResponseBytes, mapEquals;
import 'package:google_fonts/google_fonts.dart';
import 'package:mmb_app/ui/industry/widgets/text_effect.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:provider/provider.dart';
import 'package:flutter_svg/flutter_svg.dart' as svg;

import '../../../Api Model/editor_model.dart';
import '../../../component/custom_widget.dart';
import '../../../network/provider/editor_provider.dart';
import 'package:image/image.dart' as img;

import '../../../utils/theme/app.fonts.dart';
import '../../screens/video_widget/editor_video.dart';
import '../../screens/video_widget/video_widget.dart';
import 'animation.dart';

class EditableItemWidget extends StatelessWidget {
  final EditorItem item;
  final Function(String type, String id) onItemSelected;

  /// Double-tap on an image (Canva style): the host opens its crop screen
  /// (Auto / Aspect ratio / Rotate / Expand).
  final void Function(String id)? onImageDoubleTap;

  /// Double-tap on ANY item. When given, the host decides what to open
  /// (text editor for text, crop screen for images) based on the item that is
  /// really under the finger, so overlapping items never open the wrong one.
  final void Function(String id)? onItemDoubleTap;

  /// Canvas-sized picture that behaves like the page background (Canva):
  /// single tap does nothing (it only drops any other selection), drag is
  /// ignored until it was selected with a double tap.
  final bool softBackground;

  /// Single tap that reached a soft background. The host decides whether to
  /// drop the selection (it must NOT when the same tap just selected another
  /// item lying above the background).
  final VoidCallback? onSoftBackgroundTap;

  const EditableItemWidget({
    super.key,
    required this.item,
    required this.onItemSelected,
    this.onImageDoubleTap,
    this.onItemDoubleTap,
    this.softBackground = false,
    this.onSoftBackgroundTap,
  });

  @override
  Widget build(BuildContext context) {
    // FIX: Using Selector or Consumer instead of full build listen: true
    // prevents unnecessary tree deactivation conflicts during Dialog pop.
    return Selector<EditorProvider, _ItemViewState>(
      selector: (_, provider) {
        final currentItem = provider.items.firstWhere(
              (e) => e.id == item.id,
          orElse: () => item,
        );
        return _ItemViewState(
          currentItem: currentItem,
          width: currentItem.width,
          height: currentItem.height,
          isSelected: provider.selectedItemId == currentItem.id,
          flipX: provider.templateFlipX(currentItem.id ?? ''),
          flipY: provider.templateFlipY(currentItem.id ?? ''),
          filterIntensity: provider.imageFilterIntensity(currentItem.id ?? ''),
          tint: provider.imageTint(currentItem.id ?? ''),
          blur: provider.imageBlur(currentItem.id ?? ''),
          maskUrl: provider.imageMaskUrl(currentItem.id ?? ''),
          maskOffset: provider.imageMaskOffset(currentItem.id ?? ''),
          maskScale: provider.imageMaskScale(currentItem.id ?? ''),
          animation: provider.itemAnimation(currentItem.id ?? ''),
          animationTick: provider.animationPreviewTick(currentItem.id ?? ''),
          textEffect: provider.textEffect(currentItem.id ?? ''),
          text: currentItem.text,
          fontSize: currentItem.fontSize,
          fontFamily: currentItem.fontFamily,
          color: currentItem.color,
          textWeight: provider.textWeight(currentItem.id ?? ''),
          textFontStyle: provider.textStyle(currentItem.id ?? ''),
          textUnderline: provider.textUnderline(currentItem.id ?? ''),
          textStrike: provider.textStrike(currentItem.id ?? ''),
          letterSpacing: provider.textLetterSpacing(currentItem.id ?? ''),
          lineSpacing: provider.textLineSpacing(currentItem.id ?? ''),
          textAlign: provider.textAlignment(currentItem.id ?? ''),
          imageFill: provider.imageFill(currentItem.id ?? ''),
          outlineWidth: currentItem.outlineWidth,
          outlineColor: currentItem.outlineColor,
          outlineStyle: provider.outlineStyle(currentItem.id ?? ''),
          outlineJoin: provider.outlineJoin(currentItem.id ?? ''),
          // Mask window (API clipPath / EDIT MASK window) + edit-mode flag.
          clipEditing: provider.clipEditItemId == currentItem.id,
          clipSig: identityHashCode(
            provider.imageClipPath(currentItem.id ?? ''),
          ),
          // Shape fill / stroke live in the (mutated in place) raw map.
          rawPaintKey: (() {
            final r = provider.templateRawObject(currentItem.id ?? '');
            if (r == null) return '';
            return '${r['fill']}|${r['stroke']}|${r['strokeWidth']}|'
                '${r['strokeDashArray']}|${r['strokeLineJoin']}|'
                '${r['strokeLineCap']}';
          })(),
        );
      },
      builder: (context, state, child) {
        final currentItem = state.currentItem;
        final isSelected = state.isSelected;
        final provider = context.read<EditorProvider>();

        // Same rule the canvas/selection overlay use (provider is the single
        // source of truth), so a full-size overlay image stays selectable.
        final isBackground = provider.isCanvasBackgroundItem(currentItem);
        // Warm the alpha mask so taps are pixel-accurate from the first touch.
        if (!isBackground && currentItem.type == 'image') {
          final u = (currentItem.contentUrl ?? '').trim();
          if (u.isNotEmpty) ItemAlphaCache.maskFor(u);
        }
        final normalizedItemType = (currentItem.type ?? '')
            .trim()
            .toLowerCase();
        final isTextItem =
            normalizedItemType == 'text' ||
                normalizedItemType == 'textbox' ||
                normalizedItemType == 'i-text' ||
                normalizedItemType == 'itext';

        // Text is sized from its real measured layout (same helper the
        // selection overlay uses) so the rotation pivot, the blue box and the
        // handles always agree with what is drawn.
        final Size textBox = isTextItem
            ? measureTextBox(currentItem, provider)
            : Size.zero;
        final bodyWidth = isTextItem
            ? textBox.width
            : math.max(1.0, currentItem.width).toDouble();
        final bodyHeight = isTextItem
            ? textBox.height
            : math.max(1.0, currentItem.height).toDouble();

        // Fabric `clipPath` with absolutePositioned: the clip window is fixed
        // on the canvas while the image can be dragged/resized behind it.
        Map? absoluteClip;
        if ((currentItem.type == 'image' || currentItem.type == 'video') &&
            !isBackground) {
          // imageClipPath = the user's mask window if there is one (EDIT MASK,
          // replaced image), otherwise the template's own clipPath.
          final clip = provider.imageClipPath(currentItem.id ?? '');
          if (clip != null &&
              clip['absolutePositioned'] == true &&
              clip['inverted'] != true) {
            absoluteClip = clip;
          }
        }

        // Hit-test scale: visibleAt receives PRE-scale layout coordinates,
        // while isVisibleAt expects POST-scale ones (it divides by scale).
        final hitScale =
        currentItem.scale.isFinite && currentItem.scale.abs() > 0
            ? currentItem.scale.clamp(0.01, 10.0).toDouble()
            : 1.0;

        // [ghost] = the faded full picture shown behind the mask in EDIT MASK
        // (same widget, but without the picked mask applied).
        Widget buildItemWidget({bool ghost = false}) => KeyedSubtree(
          key: ValueKey(currentItem.id),
          child: _MinTouchTarget(
            visualSize: Size(
              bodyWidth * currentItem.scale.clamp(0.01, 10.0),
              bodyHeight * currentItem.scale.clamp(0.01, 10.0),
            ),
            enabled: !isBackground,
            visibleAt: isBackground
                ? null
                : (p) => EditableItemWidget.isVisibleAt(
              currentItem,
              provider,
              p * hitScale,
            ),
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              // Press-and-drag moves the item directly (selects it first), so
              // small text needs no separate tap-then-drag. Starts after only
              // a few px and keeps the item under the finger.
              gestures: (isBackground || (softBackground && !isSelected))
                  ? const <Type, GestureRecognizerFactory>{}
                  : <Type, GestureRecognizerFactory>{
                EagerPanRecognizer:
                GestureRecognizerFactoryWithHandlers<
                    EagerPanRecognizer
                >(() => EagerPanRecognizer(), (r) {
                  r
                    ..onStart = (down) {
                      if (!isSelected) {
                        onItemSelected(
                          currentItem.type ?? '',
                          currentItem.id!,
                        );
                      }
                      final id = currentItem.id ?? '';
                      final idx = provider.items.indexWhere(
                            (e) => e.id == id,
                      );
                      if (idx < 0) return;
                      r.anchor = provider.items[idx].position;
                      final box = context.findRenderObject();
                      double k = 1.0;
                      if (box is RenderBox && box.attached) {
                        k = box
                            .getTransformTo(null)
                            .getMaxScaleOnAxis();
                      }
                      if (!k.isFinite || k <= 0) k = 1.0;
                      r.scale = k;
                    }
                    ..onUpdate = (position) {
                      final id = currentItem.id ?? '';
                      provider.updateItemTransform(
                        id,
                        position:
                        r.anchor +
                            (position - r.downPosition) / r.scale,
                        clampToFrame: false,
                      );
                    }
                    ..onEnd = () => provider.commitTransform();
                }),
              },
              child: GestureDetector(
                // Whole text box is tappable (not only the glyph pixels).
                behavior: HitTestBehavior.opaque,
                // Single tap selects an element; double tap edits text.
                // Move/resize/rotate are handled by the selection overlay to avoid
                // competing gestures on the same canvas element.
                onTap: () {
                  if (softBackground) {
                    // Single tap on a background-like picture: nothing is
                    // selected; an existing selection frame is hidden.
                    if (!isSelected) onSoftBackgroundTap?.call();
                    return;
                  }
                  debugPrint(
                    'TAP item id=${currentItem.id} type=${currentItem.type} '
                        'bg=$isBackground pos=${currentItem.position} '
                        'size=${currentItem.width}x${currentItem.height}',
                  );
                  if (!isSelected) {
                    onItemSelected(currentItem.type ?? '', currentItem.id!);
                  }
                },
                onDoubleTap: () {
                  if (isBackground) return;
                  if (onItemDoubleTap != null) {
                    onItemDoubleTap!(currentItem.id!);
                    return;
                  }
                  if (isTextItem) {
                    showTextEditor(
                      context,
                      provider,
                      currentItem.id!,
                      currentItem.text ?? '',
                    );
                    return;
                  }
                  if (currentItem.type == 'image') {
                    final id = currentItem.id!;
                    if (provider.isItemLocked(id)) return;
                    if (!isSelected) {
                      onItemSelected(currentItem.type ?? '', id);
                    }
                    // Canva style: double-tap any image -> crop screen
                    // (Auto / Aspect ratio / Rotate / Expand).
                    onImageDoubleTap?.call(id);
                  }
                },
                child: Transform.scale(
                  scale: currentItem.scale.clamp(0.01, 10.0),
                  alignment: Alignment.topLeft,
                  child: Transform.rotate(
                    angle: currentItem.rotation,
                    alignment: Alignment.center,
                    child: Transform.scale(
                      scaleX: state.flipX ? -1 : 1,
                      scaleY: state.flipY ? -1 : 1,
                      alignment: Alignment.center,
                      child: SizedBox(
                        width: bodyWidth,
                        height: bodyHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: bodyWidth,
                              height: bodyHeight,
                              child: Opacity(
                                opacity: currentItem.opacity.clamp(0.0, 1.0),
                                child: _buildItemContent(
                                  currentItem,
                                  context,
                                  isBackground: isBackground,
                                  skipMask: ghost,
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
        final itemWidget = buildItemWidget();

        // Entrance / exit animation preview. Pivot = visual centre of item.
        final itemScale = currentItem.scale.clamp(0.01, 10.0).toDouble();
        Widget animated(Widget child) => AnimatedItemShell(
          animation: state.animation,
          previewTick: state.animationTick,
          pivot: Offset(bodyWidth * itemScale / 2, bodyHeight * itemScale / 2),
          child: child,
        );

        // A video player must keep its place in the tree when EDIT MASK opens /
        // closes, otherwise it is torn down and re-created every time.
        final stableStack = currentItem.type == 'video';
        if (absoluteClip == null) {
          // EDIT MASK on a mask picked from the MASK sheet: faded full
          // picture behind, masked picture on top.
          if (state.clipEditing || stableStack) {
            return animated(
              Stack(
                clipBehavior: Clip.none,
                children: [
                  state.clipEditing
                      ? Opacity(
                    opacity: 0.35,
                    child: IgnorePointer(
                      child: buildItemWidget(ghost: true),
                    ),
                  )
                      : const SizedBox.shrink(),
                  itemWidget,
                ],
              ),
            );
          }
          return animated(itemWidget);
        }
        final clipped = _PaintOnlyClipPath(
          clipper: _FabricAbsoluteClipper(absoluteClip, currentItem.position),
          child: itemWidget,
        );
        // EDIT MASK mode (like the web editor): the whole picture is shown
        // faded behind the fixed mask window, so the user can see what lies
        // outside the mask while dragging / scaling it into place.
        if (state.clipEditing || stableStack) {
          return animated(
            Stack(
              clipBehavior: Clip.none,
              children: [
                state.clipEditing
                    ? Opacity(
                  opacity: 0.35,
                  child: IgnorePointer(
                    child: buildItemWidget(ghost: true),
                  ),
                )
                    : const SizedBox.shrink(),
                clipped,
              ],
            ),
          );
        }
        return animated(clipped);
      },
    );
  }

  /// True when the point (given relative to the item's top-left, in canvas
  /// units, before item scale/rotation) lands on a VISIBLE pixel of the item.
  /// Items that are not plain images, are still loading, are clipped or masked
  /// answer true (bounding-box behaviour), so nothing becomes unselectable.
  static bool isVisibleAt(
      EditorItem item,
      EditorProvider provider,
      Offset relToPosition,
      ) {
    if ((item.type ?? '') != 'image') return true;
    final id = item.id ?? '';
    // Stand-alone mask layer: the whole box is easy to grab.
    if (provider.isMaskPlaceholder(id)) return true;
    final url = (item.contentUrl ?? '').trim();
    if (url.isEmpty) return true;
    if (provider.imageClipPath(id) != null) return true;
    final mask = provider.imageMaskUrl(id);
    if (mask != null && mask.trim().isNotEmpty) return true;

    final alpha = ItemAlphaCache.maskFor(url);
    if (alpha == null) return true; // not decoded yet -> bounding box

    final sc = item.scale.isFinite && item.scale.abs() > 0
        ? item.scale.clamp(0.01, 10.0).toDouble()
        : 1.0;
    final w = math.max(1.0, item.width).toDouble();
    final h = math.max(1.0, item.height).toDouble();
    var local = relToPosition / sc;
    final centre = Offset(w / 2, h / 2);
    final rel = local - centre;
    final a = -(item.rotation.isFinite ? item.rotation : 0.0);
    var x = rel.dx * math.cos(a) - rel.dy * math.sin(a) + centre.dx;
    var y = rel.dx * math.sin(a) + rel.dy * math.cos(a) + centre.dy;
    if (provider.templateFlipX(id)) x = w - x;
    if (provider.templateFlipY(id)) y = h - y;
    if (x < 0 || y < 0 || x > w || y > h) return true; // outside the image
    return alpha.opaqueAt(x / w, y / h);
  }

  static bool isTextType(String? type) {
    final t = (type ?? '').trim().toLowerCase();
    return t == 'text' || t == 'textbox' || t == 'i-text' || t == 'itext';
  }

  /// True when the text must be laid out inside a fixed-width box and wrapped
  /// (and aligned left / centre / right inside that box): either it contains
  /// explicit line breaks, or it came from the API as a Fabric `Textbox`
  /// (which wraps automatically at its `width`, without any '\n').
  static bool isMultilineText(EditorItem item, [EditorProvider? provider]) {
    final v = item.text ?? '';
    if (v.contains('\n') || v.contains('\r')) return true;
    if (provider == null) return false;
    // Stretched with a side handle -> wraps inside its box width.
    if (provider.isTextWrapped(item.id ?? '')) return true;
    final raw = provider.templateRawObject(item.id ?? '');
    final t = (raw?['type'] ?? '').toString().trim().toLowerCase();
    return t == 'textbox' && item.width > 12.0;
  }

  /// Exact TextStyle used to render a text item (also used for measuring).
  static TextStyle buildTextStyle(EditorItem item, EditorProvider provider) {
    final id = item.id ?? '';
    return _buildGoogleFontTextStyle(
      fontFamily: item.fontFamily,
      fontSize: item.fontSize,
      color: item.color ?? Colors.black,
      fontWeight: provider.textWeight(id),
      fontStyle: provider.textStyle(id),
      decoration: _textDecorationOf(
        provider.textUnderline(id),
        provider.textStrike(id),
      ),
      letterSpacing: provider.textLetterSpacing(id),
      height: provider.textLineSpacing(id),
    );
  }

  /// Wrap width that never breaks inside a word. Fabric textbox widths are
  /// tight to the web font's metrics, so with Flutter's font a word can be a
  /// few px wider than the box and would be split mid-word ("0 / 3").
  static double effectiveWrapWidth(
      EditorItem item,
      EditorProvider provider,
      double boxWidth,
      ) {
    final style = buildTextStyle(item, provider);
    double longest = 0;
    for (final w in (item.text ?? '').split(RegExp(r'\s+'))) {
      if (w.isEmpty) continue;
      final p = TextPainter(
        text: TextSpan(text: w, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (p.width > longest) longest = p.width;
    }

    // A line that fitted in ONE line on the web editor must stay one line.
    // Fabric's box width is tight to the web font; Flutter's glyphs can be a
    // few % wider, which pushed the last word onto a 2nd line. If the widest
    // line is only slightly wider than the box (font metric difference, not a
    // real wrap), widen the box to that line instead of wrapping.
    double naturalLine = 0;
    for (final line in (item.text ?? '').split(RegExp(r'\r\n|\n|\r'))) {
      if (line.isEmpty) continue;
      final p = TextPainter(
        text: TextSpan(text: line, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (p.width > naturalLine) naturalLine = p.width;
    }
    // The web editor tells us how many lines it really drew: Fabric's saved
    // height = lines * fontSize * lineHeight * 1.13. One line there means one
    // line here, even if Flutter's font is noticeably wider (up to 25%).
    var webSingleLine = false;
    try {
      final raw = provider.templateRawObject(item.id ?? '');
      final text = item.text ?? '';
      if (raw != null &&
          !provider.isTextWrapped(item.id ?? '') &&
          !text.contains('\n') &&
          !text.contains('\r')) {
        double n(dynamic v, double d) =>
            v is num ? v.toDouble() : double.tryParse('$v') ?? d;
        final rawH = n(raw['height'], 0);
        final rawFs = n(raw['fontSize'], 0);
        final rawLh = n(raw['lineHeight'], 1.16);
        if (rawH > 0 && rawFs > 0 && rawLh > 0) {
          final lines = rawH / (rawFs * rawLh * 1.13);
          webSingleLine = lines < 1.5;
        }
      }
    } catch (_) {}
    final tolerance = webSingleLine ? 1.25 : 1.06;
    if (naturalLine > 0 && naturalLine <= boxWidth * tolerance + 2.0) {
      return math.max(boxWidth, naturalLine + 1.0);
    }
    return math.max(boxWidth, longest + 1.0);
  }

  /// Un-scaled layout size of a text item, in canvas units. Single source of
  /// truth for both the rendered text box and the selection overlay.
  /// [widthOverride] lets a resize gesture ask "how tall would it be at this
  /// wrap width?" before committing it.
  static Size measureTextBox(
      EditorItem item,
      EditorProvider provider, {
        double? widthOverride,
        bool forceWrap = false,
      }) {
    // Curved text: the box must wrap the whole arc, not the flat text.
    final fx = provider.textEffect(item.id ?? '');
    if (fx.type == TextEffectType.curve) {
      final cs = curvedTextSize(
        item.text ?? '',
        buildTextStyle(item, provider),
        fx.curve,
      );
      return Size(math.max(1.0, cs.width), math.max(1.0, cs.height));
    }

    final multiline = forceWrap || isMultilineText(item, provider);
    final rawWidth = widthOverride ?? item.width;
    final boxWidth = multiline && rawWidth > 12.0
        ? effectiveWrapWidth(item, provider, rawWidth)
        : rawWidth;
    final wrapWidth = multiline && boxWidth > 12.0 ? boxWidth : double.infinity;
    final painter = TextPainter(
      text: TextSpan(
        text: item.text ?? '',
        style: buildTextStyle(item, provider),
      ),
      maxLines: multiline ? null : 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: wrapWidth);
    final w = multiline && boxWidth > 12.0
        ? math.max(boxWidth, painter.width)
        : painter.width;
    return Size(math.max(1.0, w), math.max(1.0, painter.height));
  }

  static Widget buildStandaloneMediaContent(
      BuildContext context,
      EditorItem item,
      ) {
    final widget = EditableItemWidget(item: item, onItemSelected: (_, __) {});
    return widget._buildItemContent(item, context, isBackground: true);
  }

  static Future<void> showTextEditor(
      BuildContext context,
      EditorProvider provider,
      String itemId,
      String initialText,
      ) async {
    final matchingItems = provider.items.where((e) => e.id == itemId);

    if (itemId.isEmpty || matchingItems.isEmpty) {
      if (context.mounted) {
        AppToast.show(
          context,
          'Please select a text item first.',
          type: ToastType.info,
        );
      }
      return;
    }

    final selectedItem = matchingItems.first;

    // Controller creation
    final controller = TextEditingController(
      text: selectedItem.text ?? initialText,
    );

    String? savedText;

    // FIX: Remove manual controller.dispose() entirely inside try/finally.
    // Let the Dialog and Flutter widgets clean up naturally without triggering
    // the "used after being disposed" assertion error during exit animations.
    savedText = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E1E2C),
          title: AppText(
            'Edit Text',
            style: TextStyle(
              color: Colors.white,
              fontSize: AppFontSize.fontSize16,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            minLines: 1,
            maxLines: 5,
            textInputAction: TextInputAction.newline,
            style: TextStyle(
              color: Colors.white,
              fontSize: AppFontSize.fontSize16,
            ),
            decoration: InputDecoration(
              hintText: 'Type text here...',
              hintStyle: TextStyle(color: Colors.white54),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.appRed, width: 2),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.appRed, width: 2),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(null);
              },
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.appRed,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(controller.text);
              },
              child: AppText(
                'Save',
                style: TextStyle(
                  color: AppColors.appWhite,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    // Cancel -> nothing to do. Do NOT bail out because `context` is gone:
    // the caller's widget may have been rebuilt while the dialog was open
    // (selection changed, overlay re-keyed...), and the edit must still apply.
    if (savedText == null) return;

    final stillExists = provider.items.any((e) => e.id == itemId);

    if (!stillExists) {
      if (context.mounted) {
        AppToast.show(
          context,
          'This text item no longer exists.',
          type: ToastType.error,
        );
      }
      return;
    }

    provider.updateTextContent(itemId, savedText);
  }

  bool _isCanvasBackground(EditorItem item) {
    return item.position.dx == 0 &&
        item.position.dy == 0 &&
        (item.width ?? 0) >= 1000 &&
        (item.height ?? 0) >= 1000 &&
        (item.type == 'image' || item.type == 'video' || item.type == 'shape');
  }

  /// Web templates use desktop font names that are not Google Fonts families
  /// ("Impact", "Inter 18pt", ...). Map them to the closest Google Font so
  /// Flutter measures/draws text with metrics near the web editor's.
  static const Map<String, String> _fontAliases = {
    'impact': 'Anton',
    'haettenschweiler': 'Anton',
    'arial black': 'Archivo Black',
    'segoe ui': 'Open Sans',
    'system-ui': 'Roboto',
    'sans-serif': 'Roboto',
    'helvetica': 'Roboto',
    'helvetica neue': 'Roboto',
    'arial': 'Roboto',
    'google sans': 'Outfit',
    'product sans': 'Outfit',
  };

  static String resolveFontFamily(String rawFamily) {
    var family = rawFamily
        .split(',')
        .first
        .trim()
        .replaceAll(RegExp(r'''^["']|["']$'''), '')
        .trim();
    if (family.isEmpty) return '';
    // Optical-size variants: "Inter 18pt" -> "Inter"
    family = family.replaceAll(RegExp(r'\s+\d+pt$', caseSensitive: false), '');
    return _fontAliases[family.toLowerCase()] ?? family;
  }

  static TextStyle _buildGoogleFontTextStyle({
    required String? fontFamily,
    required double fontSize,
    required Color color,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required TextDecoration decoration,
    required double letterSpacing,
    required double height,
  }) {
    final base = TextStyle(
      fontSize: fontSize,
      color: color,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      decoration: decoration,
      letterSpacing: letterSpacing,
      height: height,
    );

    final rawFamily = (fontFamily ?? '').trim();
    if (rawFamily.isEmpty) return base;

    final family = resolveFontFamily(rawFamily);
    if (family.isEmpty) return base;

    try {
      return GoogleFonts.getFont(family, textStyle: base);
    } catch (_) {
      return base.copyWith(fontFamily: family);
    }
  }

  List<double> _identityMatrix() => const <double>[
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

  List<double> _mixMatrices(List<double> a, List<double> b, double amount) {
    return List<double>.generate(
      20,
          (i) => a[i] + (b[i] - a[i]) * amount,
      growable: false,
    );
  }

  List<double> _adjustmentMatrix({
    required double brightness,
    required double contrast,
    required double saturation,
  }) {
    final b = brightness.clamp(-1.0, 1.0) * 255.0;
    final c = contrast.clamp(0.0, 3.0);
    final s = saturation.clamp(0.0, 3.0);
    final sr = 0.2126 * (1.0 - s);
    final sg = 0.7152 * (1.0 - s);
    final sb = 0.0722 * (1.0 - s);
    // Saturation/luminance matrix with contrast and brightness applied.
    return <double>[
      (sr + s) * c,
      sg * c,
      sb * c,
      0,
      b + 128 * (1 - c),
      sr * c,
      (sg + s) * c,
      sb * c,
      0,
      b + 128 * (1 - c),
      sr * c,
      sg * c,
      (sb + s) * c,
      0,
      b + 128 * (1 - c),
      0,
      0,
      0,
      1,
      0,
    ];
  }

  List<double>? _matrixForFilter(String filter) {
    switch (filter.toLowerCase()) {
      case 'festive':
      case 'summer':
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
        return const <double>[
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
      case '':
      default:
        return null;
    }
  }

  Widget _buildItemContent(
      EditorItem item,
      BuildContext context, {
        bool isBackground = false,
        bool skipMask = false,
      }) {
    if (item.type == 'video') {
      // EDIT MASK ghost: NEVER start a second video player (two decoders of
      // the same clip exhausted the Java heap -> app closed). A plain faded
      // box shows where the whole video is.
      if (skipMask) {
        return SizedBox(
          width: item.width,
          height: item.height,
          child: const ColoredBox(color: Colors.black54),
        );
      }
      Widget video = SizedBox(
        width: item.width,
        height: item.height,
        child: EditorVideoWidget(
          key: ValueKey('video-${item.contentUrl ?? ''}'),
          videoUrl: item.contentUrl ?? '',
        ),
      );
      // Masks work on a video exactly like on a picture.
      if (!isBackground) {
        final provider = context.read<EditorProvider>();
        final id = item.id ?? '';
        final maskUrl = skipMask ? null : provider.imageMaskUrl(id);
        if (maskUrl != null && maskUrl.trim().isNotEmpty) {
          video = _NetworkAlphaMask(
            maskUrl: maskUrl,
            offset: provider.imageMaskOffset(id),
            scale: provider.imageMaskScale(id),
            child: video,
          );
        }
        // Template clipPath that moves WITH the video (the canvas-fixed ones
        // are applied in build()).
        final rawObject = provider.templateRawObject(id);
        final clip = provider.imageClipPath(id);
        if (rawObject != null &&
            clip != null &&
            clip['inverted'] != true &&
            clip['absolutePositioned'] != true) {
          video = _PaintOnlyClipPath(
            clipper: _FabricClipPathClipper(rawObject, clip),
            child: video,
          );
        }
      }
      return video;
    }

    if (item.type == 'shape') {
      final provider = context.read<EditorProvider>();
      final raw = provider.templateRawObject(item.id ?? '');
      if (raw == null) return const SizedBox.shrink();
      return SizedBox.expand(
        child: CustomPaint(
          painter: _FabricShapePainter(raw, fillColor: item.color),
        ),
      );
    }

    // Released mask: drawn as an empty placeholder in the shape of the mask.
    if (item.type == 'image') {
      final ph = context.read<EditorProvider>().maskPlaceholder(item.id ?? '');
      if (ph != null) return _MaskPlaceholderView(placeholder: ph);
    }

    if (item.type == 'image' || item.type == 'shape') {
      final source = (item.contentUrl ?? '').trim();

      if (source.isEmpty) {
        return const SizedBox.shrink();
      }

      final isHttp =
          source.startsWith('http://') || source.startsWith('https://');

      final cleanSource = source
          .toLowerCase()
          .split('?')
          .first
          .split('#')
          .first;
      final isSvgUrl =
          cleanSource.endsWith('.svg') || cleanSource.endsWith('.svgz');
      final image = isHttp && isSvgUrl
          ? _FallbackNetworkImage(
        url: source,
        fit: isBackground ? BoxFit.cover : BoxFit.fill,
      )
          : isHttp
          ? Image.network(
        source,
        // Per-image loader while this image downloads.
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          final total = progress.expectedTotalBytes;
          return _ItemImageLoader(
            progress: total != null && total > 0
                ? progress.cumulativeBytesLoaded / total
                : null,
          );
        },
        fit: isBackground ? BoxFit.cover : BoxFit.fill,
        width: double.infinity,
        height: double.infinity,
        // Native decoder failed (SVG / AVIF / HEIC / odd encoding):
        // fetch the bytes ourselves and render them another way.
        errorBuilder: (_, error, stackTrace) {
          return _FallbackNetworkImage(
            url: source,
            fit: isBackground ? BoxFit.cover : BoxFit.fill,
          );
        },
      )
          : Image.file(
        File(
          source.startsWith('file://')
              ? source.replaceFirst('file://', '')
              : source,
        ),
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return const _ItemImageLoader();
        },
        fit: isBackground ? BoxFit.cover : BoxFit.fill,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, error, stackTrace) {
          return const SizedBox.shrink();
        },
      );

      final provider = context.read<EditorProvider>();
      final id = item.id ?? '';
      final intensity = provider.imageFilterIntensity(id).clamp(0.0, 1.0);
      final tint = provider.imageTint(id).clamp(-100.0, 100.0);
      final blur = provider.imageBlur(id).clamp(0.0, 20.0);

      Widget rendered = image;

      // Solid recolour (Fill) - keeps the image's alpha, swaps every colour.
      final imageFill = provider.imageFill(id);
      if (imageFill != null) {
        rendered = ColorFiltered(
          colorFilter: ColorFilter.mode(imageFill, BlendMode.srcIn),
          child: rendered,
        );
      }

      final preset = _matrixForFilter(item.filterType);
      if (preset != null && intensity > 0.001) {
        final matrix = _mixMatrices(_identityMatrix(), preset, intensity);
        rendered = ColorFiltered(
          colorFilter: ColorFilter.matrix(matrix),
          child: rendered,
        );
      }

      // Brightness, contrast and saturation are independent adjustments.
      final brightness = item.brightness;
      final contrast = item.contrast;
      final saturation = item.saturation;
      final adjustmentMatrix = _adjustmentMatrix(
        brightness: brightness,
        contrast: contrast,
        saturation: saturation,
      );
      rendered = ColorFiltered(
        colorFilter: ColorFilter.matrix(adjustmentMatrix),
        child: rendered,
      );

      if (tint.abs() > 0.01) {
        final tintColor = tint >= 0
            ? Color.fromARGB(255, 255, 90, 35)
            : Color.fromARGB(255, 35, 110, 255);
        rendered = ColorFiltered(
          colorFilter: ColorFilter.mode(
            tintColor.withValues(alpha: tint.abs() / 100.0 * 0.45),
            BlendMode.color,
          ),
          child: rendered,
        );
      }

      if (blur > 0.01) {
        rendered = ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: rendered,
        );
      }

      final maskUrl = skipMask ? null : provider.imageMaskUrl(id);
      if (maskUrl != null && maskUrl.trim().isNotEmpty) {
        rendered = _NetworkAlphaMask(
          maskUrl: maskUrl,
          offset: provider.imageMaskOffset(id),
          scale: provider.imageMaskScale(id),
          child: rendered,
        );
      }

      // Fabric.js `clipPath` that moves WITH the image (not absolutePositioned).
      // Canvas-fixed clips are applied in build() instead, so dragging the
      // image slides it behind a fixed window like the web editor does.
      if (!isBackground) {
        final rawObject = provider.templateRawObject(id);
        final clip = provider.imageClipPath(id);
        if (rawObject != null &&
            clip != null &&
            clip['inverted'] != true &&
            clip['absolutePositioned'] != true) {
          rendered = _PaintOnlyClipPath(
            clipper: _FabricClipPathClipper(rawObject, clip),
            child: rendered,
          );
        }
      }

      // User outline (colour / thickness / style) drawn on top of the image.
      final outlineStyle = provider.outlineStyle(id);
      if (!isBackground && item.outlineWidth > 0 && outlineStyle != 'none') {
        // A cropped / shaped image (circle, rounded, custom path) gets its
        // outline along that shape instead of the rectangular box.
        final outlineRaw = provider.templateRawObject(id);
        final outlineClip = provider.imageClipPath(id);
        final CustomClipper<Path>? outlineShape =
        (outlineRaw != null &&
            outlineClip != null &&
            outlineClip['inverted'] != true &&
            outlineClip['absolutePositioned'] != true)
            ? _FabricClipPathClipper(outlineRaw, outlineClip)
            : null;
        return SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              rendered,
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _ItemOutlinePainter(
                      color: item.outlineColor ?? const Color(0xFFD9D9D9),
                      width: item.outlineWidth,
                      style: outlineStyle,
                      join: provider.outlineJoin(id),
                      shape: outlineShape,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return SizedBox.expand(child: rendered);
    }

    if (item.type == 'svg_group' || item.type == 'svg_element') {
      final source = (item.contentUrl ?? '').trim();

      if (source.isEmpty) {
        return const SizedBox.shrink();
      }

      final isImageUrl = RegExp(
        r'\.(png|jpe?g|webp|gif)(\?.*)?$',
        caseSensitive: false,
      ).hasMatch(source);

      if (isImageUrl) {
        return Image.network(
          source,
          width: item.width,
          height: item.height,
          fit: BoxFit.contain,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;

            return const Center(
              child: CircularProgressIndicator(strokeWidth: 1.5),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return const Icon(Icons.broken_image);
          },
        );
      }

      return svg.SvgPicture.string(
        source,
        width: item.width,
        height: item.height,
        fit: BoxFit.contain,
        placeholderBuilder: (_) => const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
      );
    }

    final editorProvider = context.read<EditorProvider>();
    final id = item.id ?? '';

    final textValue = item.text ?? "";
    // Same rule as measureTextBox / the selection overlay: explicit line
    // breaks OR an API Fabric Textbox (auto-wrapping at its width).
    final isMultiline = isMultilineText(item, editorProvider);
    final textStyle = _buildGoogleFontTextStyle(
      fontFamily: item.fontFamily,
      fontSize: item.fontSize,
      color: item.color ?? Colors.black,
      fontWeight: editorProvider.textWeight(id),
      fontStyle: editorProvider.textStyle(id),
      decoration: _textDecorationOf(
        editorProvider.textUnderline(id),
        editorProvider.textStrike(id),
      ),
      letterSpacing: editorProvider.textLetterSpacing(id),
      height: editorProvider.textLineSpacing(id),
    );

    // Text effects (outline / text box / shadow / curve / reflection /
    // echo / glitch). With no effect this is the plain Text widget.
    final textWidget = buildTextWithEffect(
      effect: editorProvider.textEffect(id),
      text: textValue,
      style: textStyle,
      multiline: isMultiline,
      textAlign: editorProvider.textAlignment(id),
    );

    // For single-line text, do not force a narrow width that causes wrapping.
    // For multiline text, respect the item width.
    final isCurved = editorProvider.textEffect(id).type == TextEffectType.curve;
    final renderWidth = isMultiline && !isCurved
        ? math.max(12.0, effectiveWrapWidth(item, editorProvider, item.width))
        : double.infinity;

    // Draw with the same settings the box was measured with (TextPainter).
    // Otherwise the phone's font size / bold text setting makes the drawn text
    // wider than the box and the last letter drops to the next line.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.noScaling,
        boldText: false,
      ),
      child: DefaultTextStyle(
        style: const TextStyle(),
        child: SizedBox(
          width: isMultiline && !isCurved ? renderWidth : null,
          child: Align(
            alignment: switch (editorProvider.textAlignment(id)) {
              TextAlign.center => Alignment.topCenter,
              TextAlign.right => Alignment.topRight,
              TextAlign.justify => Alignment.topLeft,
              _ => Alignment.topLeft,
            },
            child: textWidget,
          ),
        ),
      ),
    );
  }
}

/// Keeps the hit area of an item at least ~48 logical px (on screen) so tiny
/// text/stickers are easy to touch. Hits inside the enlarged zone are clamped
/// into the child so its gesture detector still receives them.
/// One-finger drag that starts after only a few pixels of movement.
///
/// The stock pan recognizer waits ~36 px before it accepts the drag, so small
/// items lag behind the finger and slip out from under it. This one accepts
/// after [slop] px and reports positions measured from the touch-down point,
/// so the item stays exactly under the finger (Canva-like).
class EagerPanRecognizer extends OneSequenceGestureRecognizer {
  EagerPanRecognizer({super.debugOwner, this.slop = 4.0});

  final double slop;

  /// Called once the drag is accepted; [down] is the touch-down position.
  void Function(Offset down)? onStart;

  /// Called for every move; [position] is the current global position.
  void Function(Offset position)? onUpdate;
  VoidCallback? onEnd;

  /// Scratch values the owner can store when the drag starts.
  Offset anchor = Offset.zero;
  double scale = 1.0;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _accepted = false;

  Offset get downPosition => _down;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    // Only the first finger drags; a second finger is left to pinch-zoom.
    if (_pointer != null) return;
    startTrackingPointer(event.pointer, event.transform);
    _pointer = event.pointer;
    _down = event.position;
    _accepted = false;
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;

    if (event is PointerMoveEvent) {
      if (!_accepted && (event.position - _down).distance > slop) {
        resolve(GestureDisposition.accepted);
      }
      if (_accepted) onUpdate?.call(event.position);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      final wasAccepted = _accepted;
      if (!wasAccepted) resolve(GestureDisposition.rejected);
      _pointer = null;
      _accepted = false;
      stopTrackingPointer(event.pointer);
      if (wasAccepted) onEnd?.call();
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _pointer) return;
    _accepted = true;
    onStart?.call(_down);
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer == _pointer) {
      _pointer = null;
      _accepted = false;
    }
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'eager pan';
}

/// Clips only what is *drawn*. The whole bounding box stays tappable, so an
/// item with a hole or empty areas (ring, arc, clipped image) can be selected
/// by tapping anywhere on it, not only on the visible pixels.
class _PaintOnlyClipPath extends SingleChildRenderObjectWidget {
  const _PaintOnlyClipPath({required this.clipper, super.child});

  final CustomClipper<Path> clipper;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPaintOnlyClipPath(clipper: clipper);

  @override
  void updateRenderObject(
      BuildContext context,
      covariant _RenderPaintOnlyClipPath renderObject,
      ) {
    renderObject.clipper = clipper;
  }
}

class _RenderPaintOnlyClipPath extends RenderClipPath {
  _RenderPaintOnlyClipPath({super.clipper});

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    if (hitTestChildren(result, position: position) || hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

class _MinTouchTarget extends SingleChildRenderObjectWidget {
  const _MinTouchTarget({
    required this.visualSize,
    required this.enabled,
    this.visibleAt,
    required super.child,
  });

  final Size visualSize;
  final bool enabled;
  final bool Function(Offset)? visibleAt;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMinTouchTarget(visualSize, enabled)..visibleAt = visibleAt;

  @override
  void updateRenderObject(
      BuildContext context,
      covariant _RenderMinTouchTarget renderObject,
      ) {
    renderObject
      ..visualSize = visualSize
      ..enabled = enabled
      ..visibleAt = visibleAt;
  }
}

class _RenderMinTouchTarget extends RenderProxyBox {
  _RenderMinTouchTarget(this.visualSize, this.enabled);

  Size visualSize;
  bool enabled;
  bool Function(Offset)? visibleAt;
  static const double _minScreen = 56.0;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!enabled || child == null) {
      return super.hitTest(result, position: position);
    }
    // Transparent pixel of an image: let the item underneath take the tap.
    final vis = visibleAt;
    if (vis != null && !vis(position)) return false;
    double k = 1.0;
    try {
      k = getTransformTo(null).getMaxScaleOnAxis();
    } catch (_) {}
    if (!k.isFinite || k <= 0) k = 1.0;
    final w = math.max(size.width, visualSize.width);
    final h = math.max(size.height, visualSize.height);
    final extraX = math.max(0.0, (_minScreen / k - w) / 2);
    final extraY = math.max(0.0, (_minScreen / k - h) / 2);
    final zone = Rect.fromLTRB(-extraX, -extraY, w + extraX, h + extraY);
    if (!zone.contains(position)) return false;
    final clamped = Offset(
      position.dx.clamp(0.0, size.width).toDouble(),
      position.dy.clamp(0.0, size.height).toDouble(),
    );
    return child!.hitTest(result, position: clamped);
  }
}

class _ItemViewState {
  final EditorItem currentItem;

  // Compared explicitly: a height-only resize must rebuild the item.
  final double width;
  final double height;
  final bool isSelected;
  final bool flipX;
  final bool flipY;
  final double filterIntensity;
  final double tint;
  final double blur;
  final String? maskUrl;
  final Offset maskOffset;
  final double maskScale;
  final ItemAnimation animation;
  final int animationTick;
  final TextEffect textEffect;

  // Text content / style. Compared explicitly so that editing the text (or
  // its style) always rebuilds the item, even if EditorItem's own == ignores
  // these fields.
  final String? text;
  final double fontSize;
  final String? fontFamily;
  final Color? color;
  final FontWeight textWeight;
  final FontStyle textFontStyle;
  final bool textUnderline;
  final bool textStrike;
  final double letterSpacing;
  final double lineSpacing;
  final TextAlign textAlign;

  final Color? imageFill;

  // Outline (shape stroke / image border).
  final double outlineWidth;
  final Color? outlineColor;
  final String outlineStyle;
  final String outlineJoin;
  final String rawPaintKey;
  final bool clipEditing;
  final int clipSig;

  _ItemViewState({
    required this.currentItem,
    required this.width,
    required this.height,
    required this.isSelected,
    required this.flipX,
    required this.flipY,
    required this.filterIntensity,
    required this.tint,
    required this.blur,
    required this.maskUrl,
    required this.maskOffset,
    required this.maskScale,
    required this.animation,
    required this.animationTick,
    required this.textEffect,
    required this.text,
    required this.fontSize,
    required this.fontFamily,
    required this.color,
    required this.textWeight,
    required this.textFontStyle,
    required this.textUnderline,
    required this.textStrike,
    required this.letterSpacing,
    required this.lineSpacing,
    required this.textAlign,
    required this.imageFill,
    required this.outlineWidth,
    required this.outlineColor,
    required this.outlineStyle,
    required this.outlineJoin,
    required this.rawPaintKey,
    required this.clipEditing,
    required this.clipSig,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          other is _ItemViewState &&
              runtimeType == other.runtimeType &&
              currentItem == other.currentItem &&
              width == other.width &&
              height == other.height &&
              isSelected == other.isSelected &&
              flipX == other.flipX &&
              flipY == other.flipY &&
              filterIntensity == other.filterIntensity &&
              tint == other.tint &&
              blur == other.blur &&
              maskUrl == other.maskUrl &&
              maskOffset == other.maskOffset &&
              maskScale == other.maskScale &&
              animation == other.animation &&
              animationTick == other.animationTick &&
              textEffect == other.textEffect &&
              text == other.text &&
              fontSize == other.fontSize &&
              fontFamily == other.fontFamily &&
              color == other.color &&
              textWeight == other.textWeight &&
              textFontStyle == other.textFontStyle &&
              textUnderline == other.textUnderline &&
              textStrike == other.textStrike &&
              letterSpacing == other.letterSpacing &&
              lineSpacing == other.lineSpacing &&
              textAlign == other.textAlign &&
              imageFill == other.imageFill &&
              outlineWidth == other.outlineWidth &&
              outlineColor == other.outlineColor &&
              outlineStyle == other.outlineStyle &&
              outlineJoin == other.outlineJoin &&
              rawPaintKey == other.rawPaintKey &&
              clipEditing == other.clipEditing &&
              clipSig == other.clipSig;

  @override
  int get hashCode => Object.hash(
    currentItem,
    Object.hash(width, height),
    isSelected,
    flipX,
    flipY,
    filterIntensity,
    tint,
    blur,
    maskUrl,
    maskOffset,
    maskScale,
    animation,
    animationTick,
    textEffect,
    Object.hash(
      text,
      fontSize,
      fontFamily,
      color,
      textWeight,
      textFontStyle,
      textUnderline,
      textStrike,
      letterSpacing,
      lineSpacing,
      textAlign,
      imageFill,
      outlineWidth,
      outlineColor,
      outlineStyle,
      outlineJoin,
      rawPaintKey,
      clipEditing,
      clipSig,
    ),
  );
}

/// Downloads + decodes mask images once and keeps them for the whole app
/// session. A project that is re-opened asks for its masks while the editor is
/// still loading (many images downloading at the same time), so the request is
/// retried and the decoded image is cached instead of failing silently.
class ItemMaskCache {
  static final Map<String, Future<ui.Image>> _cache = {};

  static Future<ui.Image> load(String url) {
    final key = url.trim();
    final existing = _cache[key];
    if (existing != null) return existing;
    final future = _loadWithRetry(key);
    _cache[key] = future;
    // A failed load must not stay cached, otherwise it can never recover.
    future.then<void>(
          (_) {},
      onError: (Object _) {
        if (identical(_cache[key], future)) _cache.remove(key);
      },
    );
    return future;
  }

  static Future<ui.Image> _loadWithRetry(String url) async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await _download(url);
      } catch (e, st) {
        lastError = e;
        debugPrint('Mask load failed (attempt ${attempt + 1}) $url: $e');
        debugPrintStack(stackTrace: st, maxFrames: 3);
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }
    throw lastError ?? Exception('Mask load failed');
  }

  static Future<ui.Image> _download(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasScheme ||
        !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw const FormatException('Mask URL is not a valid HTTP(S) URL');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    Uint8List bytes;
    try {
      final request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'image/png,image/jpeg,image/webp,image/*,*/*;q=0.8',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Mask request failed with HTTP ${response.statusCode}',
          uri: uri,
        );
      }
      bytes = await consolidateHttpClientResponseBytes(response);
    } finally {
      client.close(force: true);
    }

    final trimmedText = utf8.decode(bytes, allowMalformed: true).trimLeft();
    // Also covers files that begin with a comment / XML header.
    final isSvg = trimmedText.startsWith('<') && trimmedText.contains('<svg');

    if (isSvg) {
      final svgText = utf8.decode(bytes, allowMalformed: false);
      final pictureInfo = await svg.vg.loadPicture(
        svg.SvgStringLoader(svgText),
        null,
      );
      try {
        // Small SVGs (e.g. 24 x 24) are drawn bigger, so the mask edge is
        // sharp and its bounds are accurate.
        final size = pictureInfo.size;
        final longest = math.max(size.width, size.height);
        final k = longest > 0 ? 1024 / longest : 1.0;
        final width = (size.width * k).ceil().clamp(1, 1024).toInt();
        final height = (size.height * k).ceil().clamp(1, 1024).toInt();
        final recorder = ui.PictureRecorder();
        Canvas(recorder)
          ..scale(k)
          ..drawPicture(pictureInfo.picture);
        final scaled = recorder.endRecording();
        try {
          return await scaled.toImage(width, height);
        } finally {
          scaled.dispose();
        }
      } finally {
        pictureInfo.picture.dispose();
      }
    }

    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      final preview = utf8
          .decode(bytes.take(180).toList(), allowMalformed: true)
          .replaceAll(RegExp(r'\s+'), ' ');
      throw FormatException(
        'Mask response is not SVG or a supported raster image. '
            'Response begins with: $preview',
      );
    }
    final pngBytes = Uint8List.fromList(img.encodePng(decoded));
    final codec = await ui.instantiateImageCodec(pngBytes);
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }
}

/// Applies a transparent PNG mask to the image content without changing the
/// canvas item geometry or selection overlay.
class _NetworkAlphaMask extends StatefulWidget {
  final String maskUrl;
  final Widget child;

  /// Mask position (fractions of the image box) and size (1 = whole box).
  final Offset offset;
  final double scale;

  const _NetworkAlphaMask({
    required this.maskUrl,
    required this.child,
    this.offset = Offset.zero,
    this.scale = 1.0,
  });

  @override
  State<_NetworkAlphaMask> createState() => _NetworkAlphaMaskState();
}

class _NetworkAlphaMaskState extends State<_NetworkAlphaMask> {
  // The decoded image is shared through ItemMaskCache, so it is never
  // disposed here.
  ui.Image? _maskImage;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _resolveMask();
  }

  @override
  void didUpdateWidget(covariant _NetworkAlphaMask oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.maskUrl != widget.maskUrl) {
      _maskImage = null;
      _failed = false;
      _resolveMask();
    }
  }

  Future<void> _resolveMask() async {
    final url = widget.maskUrl;
    try {
      final image = await ItemMaskCache.load(url);
      EditorProvider.registerMaskAspect(
        url,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      if (!mounted || url != widget.maskUrl) return;
      setState(() {
        _maskImage = image;
        _failed = false;
      });
    } catch (error) {
      if (mounted && url == widget.maskUrl) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mask = _maskImage;
    // On failure keep the original image visible rather than hiding the canvas.
    if (mask == null || _failed) return widget.child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (Rect bounds) {
        // The mask picture keeps its OWN proportions: it is fitted (contain)
        // inside its slot - the image box shrunk / grown around the centre by
        // `scale` and shifted by `offset` (fractions of the box). Every mask
        // therefore cuts at the same size and is never stretched.
        final sc = widget.scale;
        final slotW = bounds.width * sc;
        final slotH = bounds.height * sc;
        final slotL = bounds.width * (0.5 - sc / 2 + widget.offset.dx);
        final slotT = bounds.height * (0.5 - sc / 2 + widget.offset.dy);
        final k = math.min(slotW / mask.width, slotH / mask.height);
        final dw = mask.width * k;
        final dh = mask.height * k;
        final tx = slotL + (slotW - dw) / 2;
        final ty = slotT + (slotH - dh) / 2;
        return ImageShader(
          mask,
          TileMode.decal,
          TileMode.decal,
          Float64List.fromList(<double>[
            k,
            0,
            0,
            0,
            0,
            k,
            0,
            0,
            0,
            0,
            1,
            0,
            tx,
            ty,
            0,
            1,
          ]),
          filterQuality: FilterQuality.medium,
        );
      },
      child: widget.child,
    );
  }
}

/// Dash lengths for an outline style (same values the provider stores).
List<double>? _outlineDashFor(String style) => switch (style) {
  'dashed' => const <double>[12, 8],
  'dotted' => const <double>[1, 6],
  'fine_dotted' => const <double>[1, 3],
  _ => null,
};

/// Splits [source] into dashes. [dash] = on/off lengths, repeated.
Path _dashPath(Path source, List<double> dash) {
  final out = Path();
  if (dash.length < 2 || dash.any((d) => !d.isFinite || d <= 0)) {
    return source;
  }
  for (final metric in source.computeMetrics()) {
    var distance = 0.0;
    var i = 0;
    var draw = true;
    while (distance < metric.length) {
      final len = dash[i % dash.length];
      if (draw) {
        out.addPath(
          metric.extractPath(distance, math.min(distance + len, metric.length)),
          Offset.zero,
        );
      }
      distance += len;
      draw = !draw;
      i++;
    }
  }
  return out;
}

StrokeJoin _strokeJoinFor(String? join) => switch (join) {
  'bevel' => StrokeJoin.bevel,
  'miter' => StrokeJoin.miter,
  _ => StrokeJoin.round,
};

/// Border drawn around an image (inside its box).
class _ItemOutlinePainter extends CustomPainter {
  _ItemOutlinePainter({
    required this.color,
    required this.width,
    required this.style,
    required this.join,
    this.shape,
  });

  final Color color;
  final double width;
  final String style;
  final String join;
  final CustomClipper<Path>? shape;

  @override
  void paint(Canvas canvas, Size size) {
    if (width <= 0 || size.isEmpty) return;
    final rect = (Offset.zero & size).deflate(width / 2);
    if (rect.isEmpty) return;
    Path? shapePath;
    if (shape != null) {
      try {
        shapePath = shape!.getClip(size);
      } catch (_) {
        shapePath = null;
      }
    }
    final dash = _outlineDashFor(style);
    final round = style == 'dotted' || style == 'fine_dotted';
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = _strokeJoinFor(join)
      ..strokeCap = round ? StrokeCap.round : StrokeCap.butt;
    final path = shapePath ?? (Path()..addRect(rect));
    canvas.drawPath(dash == null ? path : _dashPath(path, dash), paint);
  }

  @override
  bool shouldRepaint(covariant _ItemOutlinePainter o) =>
      o.color != color ||
          o.width != width ||
          o.style != style ||
          o.join != join ||
          o.shape != shape;
}

/// Renders Fabric.js Rect, Circle and Path objects imported from a template.
class _FabricShapePainter extends CustomPainter {
  _FabricShapePainter(this.raw, {this.fillColor});
  final Map<String, dynamic> raw;
  final Color? fillColor;

  double _n(dynamic v, [double fallback = 0]) =>
      v is num ? v.toDouble() : double.tryParse('$v') ?? fallback;

  Color? _c(dynamic value) {
    if (value is Color) return value;
    if (value == null ||
        value == '' ||
        value.toString().toLowerCase() == 'transparent' ||
        value.toString().toLowerCase() == 'none')
      return null;
    final s = value.toString().trim();
    final m = RegExp(
      r'rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)',
    ).firstMatch(s);
    if (m != null) {
      final a = (_n(m.group(4), 1).clamp(0.0, 1.0) * 255).round();
      return Color.fromARGB(
        a,
        _n(m.group(1)).round().clamp(0, 255),
        _n(m.group(2)).round().clamp(0, 255),
        _n(m.group(3)).round().clamp(0, 255),
      );
    }
    const named = <String, Color>{
      'white': Colors.white,
      'black': Colors.black,
      'red': Colors.red,
      'green': Colors.green,
      'blue': Colors.blue,
      'yellow': Colors.yellow,
      'orange': Colors.orange,
      'grey': Colors.grey,
      'gray': Colors.grey,
    };
    final namedColor = named[s.toLowerCase()];
    if (namedColor != null) return namedColor;
    var h = s.replaceFirst('#', '');
    if (h.startsWith('0x')) h = h.substring(2);
    if (h.length == 6) h = 'FF$h';
    final valueInt = h.length == 8 ? int.tryParse(h, radix: 16) : null;
    return valueInt == null ? null : Color(valueInt);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = _n(raw['width'], size.width).abs();
    final h = _n(raw['height'], size.height).abs();
    if (w <= 0 || h <= 0 || size.isEmpty) return;
    final sx = size.width / w, sy = size.height / h;
    canvas.save();
    canvas.scale(sx, sy);
    // Prefer the live model colour so picker changes repaint immediately,
    // even when the template's original fill format is not a hex string.
    final fill = fillColor ?? _c(raw['fill']);
    final stroke = _c(raw['stroke']);
    final sw = _n(raw['strokeWidth']) / math.max(0.01, (sx + sy) / 2);
    final fp = Paint()..style = PaintingStyle.fill;
    final avg = math.max(0.01, (sx + sy) / 2);
    final dashRaw = raw['strokeDashArray'];
    final List<double>? dash = dashRaw is List && dashRaw.length >= 2
        ? dashRaw.map((e) => _n(e) / avg).toList()
        : null;
    final capName = raw['strokeLineCap']?.toString();
    final sp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeJoin = _strokeJoinFor(raw['strokeLineJoin']?.toString())
      ..strokeCap = capName == 'round'
          ? StrokeCap.round
          : (capName == 'square' ? StrokeCap.square : StrokeCap.butt);
    void strokePath(Path p, Color c) {
      canvas.drawPath(dash == null ? p : _dashPath(p, dash), sp..color = c);
    }

    final type = (raw['type'] ?? '').toString().toLowerCase();

    if (type == 'circle' || type == 'ellipse') {
      final r = Rect.fromLTWH(0, 0, w, h);
      if (fill != null) canvas.drawOval(r, fp..color = fill);
      if (stroke != null && sw > 0) {
        strokePath(Path()..addOval(r.deflate(sw / 2)), stroke);
      }
    } else if (type == 'rect' || type == 'rectangle') {
      final rx = _n(raw['rx']).clamp(0.0, w / 2);
      final ry = _n(raw['ry'], rx).clamp(0.0, h / 2);
      final path = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, w, h),
            Radius.elliptical(rx, ry),
          ),
        );
      if (fill != null) canvas.drawPath(path, fp..color = fill);
      if (stroke != null && sw > 0) strokePath(path, stroke);
    } else if (type == 'path' && raw['path'] is List) {
      final path = Path();
      Offset? start;
      for (final entry in raw['path'] as List) {
        if (entry is! List || entry.isEmpty) continue;
        final cmd = entry.first.toString().toUpperCase();
        double v(int i) => i < entry.length ? _n(entry[i]) : 0;
        switch (cmd) {
          case 'M':
            path.moveTo(v(1), v(2));
            start = Offset(v(1), v(2));
            break;
          case 'L':
            path.lineTo(v(1), v(2));
            break;
          case 'C':
            path.cubicTo(v(1), v(2), v(3), v(4), v(5), v(6));
            break;
          case 'Q':
            path.quadraticBezierTo(v(1), v(2), v(3), v(4));
            break;
          case 'Z':
            path.close();
            break;
        }
      }
      if (fill != null) canvas.drawPath(path, fp..color = fill);
      if (stroke != null && sw > 0) strokePath(path, stroke);
    }
    canvas.restore();
  }

  @override
  // The provider edits `raw` in place (stroke colour / width / dash), so the
  // old and new delegate hold the SAME map and a comparison can never see the
  // change. Always repaint; shapes are cheap.
  bool shouldRepaint(covariant _FabricShapePainter oldDelegate) => true;
}

/// Applies a Fabric.js `clipPath` (rect / circle / ellipse / path) to an image
/// so the app crops it exactly like the web editor does.
///
/// Fabric positions a clipPath in the object's own un-scaled, centre-origin
/// coordinate space (or in canvas space when `absolutePositioned` is true).
/// We build the clip shape there and map that space onto the widget box.
class _FabricClipPathClipper extends CustomClipper<Path> {
  _FabricClipPathClipper(this.object, this.clip);

  final Map object;
  final Map clip;

  static double _n(dynamic v, [double fallback = 0]) =>
      v is num ? v.toDouble() : double.tryParse('$v') ?? fallback;

  /// 0 = left/top, 0.5 = centre, 1 = right/bottom.
  static double _origin(dynamic v, double fallback) {
    if (v is num) return v.toDouble();
    switch ('$v') {
      case 'center':
        return 0.5;
      case 'right':
      case 'bottom':
        return 1;
      case 'left':
      case 'top':
        return 0;
    }
    return fallback;
  }

  /// Matrix placing a Fabric object (centre-origin local space) into its parent.
  static Matrix4 _placement(Map o, double w, double h) {
    final sx = _n(o['scaleX'], 1);
    final sy = _n(o['scaleY'], 1);
    final angle = _n(o['angle']) * math.pi / 180;
    final ox = _origin(o['originX'], 0);
    final oy = _origin(o['originY'], 0);
    // Offset from the origin point to the object's centre, then rotated.
    final dx = (0.5 - ox) * w * sx;
    final dy = (0.5 - oy) * h * sy;
    final cosA = math.cos(angle), sinA = math.sin(angle);
    final cx = _n(o['left']) + dx * cosA - dy * sinA;
    final cy = _n(o['top']) + dx * sinA + dy * cosA;
    return Matrix4.translationValues(cx, cy, 0)
      ..rotateZ(angle)
      ..scale(sx, sy, 1);
  }

  static Path _buildPath(Map c, void Function(double w, double h) setSize) {
    final type = (c['type'] ?? '').toString().toLowerCase();
    if (type == 'circle') {
      final r = _n(c['radius']);
      setSize(r * 2, r * 2);
      return Path()..addOval(
        Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 2),
      );
    }
    if (type == 'ellipse') {
      final rx = _n(c['rx']), ry = _n(c['ry']);
      setSize(rx * 2, ry * 2);
      return Path()..addOval(
        Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
      );
    }
    if (type == 'path' && c['path'] is List) {
      final p = Path();
      double x = 0, y = 0, sx0 = 0, sy0 = 0;
      for (final e in c['path'] as List) {
        if (e is! List || e.isEmpty) continue;
        final cmd = e.first.toString();
        final rel = cmd == cmd.toLowerCase();
        double v(int i) => i < e.length ? _n(e[i]) : 0;
        switch (cmd.toUpperCase()) {
          case 'M':
            x = rel ? x + v(1) : v(1);
            y = rel ? y + v(2) : v(2);
            sx0 = x;
            sy0 = y;
            p.moveTo(x, y);
            break;
          case 'L':
            x = rel ? x + v(1) : v(1);
            y = rel ? y + v(2) : v(2);
            p.lineTo(x, y);
            break;
          case 'H':
            x = rel ? x + v(1) : v(1);
            p.lineTo(x, y);
            break;
          case 'V':
            y = rel ? y + v(1) : v(1);
            p.lineTo(x, y);
            break;
          case 'C':
            final ax = rel ? x : 0.0, ay = rel ? y : 0.0;
            p.cubicTo(
              ax + v(1),
              ay + v(2),
              ax + v(3),
              ay + v(4),
              ax + v(5),
              ay + v(6),
            );
            x = ax + v(5);
            y = ay + v(6);
            break;
          case 'Q':
            final qx = rel ? x : 0.0, qy = rel ? y : 0.0;
            p.quadraticBezierTo(qx + v(1), qy + v(2), qx + v(3), qy + v(4));
            x = qx + v(3);
            y = qy + v(4);
            break;
          case 'Z':
            p.close();
            x = sx0;
            y = sy0;
            break;
        }
      }
      final bounds = p.getBounds();
      final w = _n(c['width'], bounds.width);
      final h = _n(c['height'], bounds.height);
      setSize(w, h);
      // Fabric draws a path shifted by -pathOffset (its bbox centre).
      final po = c['pathOffset'];
      final pox = po is Map ? _n(po['x'], bounds.center.dx) : bounds.center.dx;
      final poy = po is Map ? _n(po['y'], bounds.center.dy) : bounds.center.dy;
      return p.shift(Offset(-pox, -poy));
    }
    // rect (default)
    final w = _n(c['width']), h = _n(c['height']);
    setSize(w, h);
    final rx = _n(c['rx']).clamp(0.0, w / 2);
    final ry = _n(c['ry'], rx).clamp(0.0, h / 2);
    return Path()..addRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Radius.elliptical(rx, ry),
      ),
    );
  }

  @override
  Path getClip(Size size) {
    final full = Path()..addRect(Offset.zero & size);
    try {
      final ow = _n(object['width'], size.width).abs();
      final oh = _n(object['height'], size.height).abs();
      if (ow <= 0 || oh <= 0 || size.isEmpty) return full;

      double cw = 0, ch = 0;
      final shape = _buildPath(clip, (w, h) {
        cw = w;
        ch = h;
      });

      // clip -> image-local space (clip moves with the image)
      final m = _placement(clip, cw, ch);

      // local (centre-origin, ow x oh) -> widget box
      final toWidget = Matrix4.diagonal3Values(
        size.width / ow,
        size.height / oh,
        1,
      )..translate(ow / 2, oh / 2);

      final result = shape.transform((toWidget * m).storage);
      final b = result.getBounds();
      // Fail open: a degenerate clip must never hide the whole image.
      if (b.isEmpty || !b.overlaps(Offset.zero & size)) return full;
      return result;
    } catch (_) {
      return full;
    }
  }

  @override
  bool shouldReclip(covariant _FabricClipPathClipper oldClipper) =>
      !identical(oldClipper.clip, clip) ||
          !identical(oldClipper.object, object);
}

/// Fabric `clipPath` with `absolutePositioned: true`: the clip window lives in
/// canvas coordinates and stays put while the image is moved, scaled or rotated
/// behind it (exactly like the web editor).
///
/// This clipper is applied around the item, whose local origin is the item's
/// canvas position, so the canvas-space shape is simply shifted by -position.
class _FabricAbsoluteClipper extends CustomClipper<Path> {
  _FabricAbsoluteClipper(this.clip, this.origin);

  final Map clip;
  final Offset origin;

  @override
  Path getClip(Size size) {
    // Fail open: an unreadable clip must never hide the image.
    final full = Path()
      ..addRect(Rect.fromLTWH(-100000, -100000, 200000, 200000));
    try {
      double cw = 0, ch = 0;
      final shape = _FabricClipPathClipper._buildPath(clip, (w, h) {
        cw = w;
        ch = h;
      });
      final m = _FabricClipPathClipper._placement(clip, cw, ch);
      final result = shape.transform(m.storage).shift(-origin);
      if (result.getBounds().isEmpty) return full;
      return result;
    } catch (_) {
      return full;
    }
  }

  @override
  bool shouldReclip(covariant _FabricAbsoluteClipper oldClipper) =>
      !identical(oldClipper.clip, clip) || oldClipper.origin != origin;
}

/// Down-sampled alpha masks of item images, used for pixel-accurate tapping.
class ItemAlphaCache {
  static final Map<String, _AlphaMask?> _masks = {};
  static const int _maxSide = 192;

  static final Map<String, double> _opaque = {};

  /// Share of visible (non-transparent) pixels, 0..1. Null while the image is
  /// still being decoded or when it could not be decoded. A real page
  /// background is ~fully opaque; a canvas-sized cut-out PNG (person,
  /// sticker) is mostly transparent.
  static double? opaqueFraction(String url) {
    final cached = _opaque[url];
    if (cached != null) return cached;
    final m = maskFor(url);
    if (m == null) return null;
    var n = 0;
    for (final a in m.alpha) {
      if (a > 24) n++;
    }
    final f = m.alpha.isEmpty ? 1.0 : n / m.alpha.length;
    _opaque[url] = f;
    return f;
  }

  /// Returns the mask when ready; otherwise starts decoding and returns null.
  static _AlphaMask? maskFor(String url) {
    if (_masks.containsKey(url)) return _masks[url];
    _inflight.putIfAbsent(url, () => _load(url));
    return null;
  }

  static final Map<String, Future<void>> _inflight = {};

  /// Completes when the picture is downloaded, decoded and its alpha mask is
  /// ready (also when decoding failed). The editor awaits this before it is
  /// shown, so the first tap / background detection are right from the start.
  static Future<void> ensureLoaded(String url) {
    if (_masks.containsKey(url)) return Future<void>.value();
    return _inflight.putIfAbsent(url, () => _load(url));
  }

  static Future<void> _load(String url) async {
    try {
      final ImageProvider provider =
      (url.startsWith('http://') || url.startsWith('https://'))
          ? NetworkImage(url)
          : FileImage(
        File(
          url.startsWith('file://')
              ? url.replaceFirst('file://', '')
              : url,
        ),
      );
      final done = Completer<ui.Image>();
      final stream = provider.resolve(ImageConfiguration.empty);
      late ImageStreamListener l;
      l = ImageStreamListener(
            (info, _) {
          if (!done.isCompleted) done.complete(info.image.clone());
          stream.removeListener(l);
        },
        onError: (e, st) {
          if (!done.isCompleted) done.completeError(e, st);
          stream.removeListener(l);
        },
      );
      stream.addListener(l);
      final src = await done.future;

      final k = math.min(1.0, _maxSide / math.max(src.width, src.height));
      final mw = math.max(1, (src.width * k).round());
      final mh = math.max(1, (src.height * k).round());
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawImageRect(
        src,
        Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
        Rect.fromLTWH(0, 0, mw.toDouble(), mh.toDouble()),
        Paint()..filterQuality = FilterQuality.medium,
      );
      final small = await rec.endRecording().toImage(mw, mh);
      final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      src.dispose();
      small.dispose();
      if (data == null) {
        _masks[url] = null;
        return;
      }
      final a = Uint8List(mw * mh);
      for (var i = 0; i < a.length; i++) {
        a[i] = data.getUint8(i * 4 + 3);
      }
      _masks[url] = _AlphaMask(mw, mh, a);
    } catch (_) {
      _masks[url] = null; // decode failed -> bounding-box behaviour
    }
  }
}

class _AlphaMask {
  _AlphaMask(this.w, this.h, this.alpha);
  final int w;
  final int h;
  final Uint8List alpha;

  /// [u],[v] in 0..1. Looks at a small neighbourhood so thin strokes and
  /// finger-size imprecision still count as a hit.
  bool opaqueAt(double u, double v) {
    final cx = (u * w).floor().clamp(0, w - 1);
    final cy = (v * h).floor().clamp(0, h - 1);
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        final x = (cx + dx).clamp(0, w - 1);
        final y = (cy + dy).clamp(0, h - 1);
        if (alpha[y * w + x] > 24) return true;
      }
    }
    return false;
  }
}

/// Placeholder shown inside an image item while its picture is loading.
/// Sized relative to the item so it looks right at any canvas scale.
class _ItemImageLoader extends StatelessWidget {
  const _ItemImageLoader({this.progress});

  final double? progress;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth.isFinite ? box.maxWidth : 100.0;
        final h = box.maxHeight.isFinite ? box.maxHeight : 100.0;
        final d = (math.min(w, h) * 0.22).clamp(8.0, 140.0).toDouble();
        return ColoredBox(
          color: const Color(0x1A808080),
          child: Center(
            child: SizedBox(
              width: d,
              height: d,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: (d * 0.1).clamp(1.0, 10.0).toDouble(),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FallbackData {
  const _FallbackData({this.svgText, this.png});
  final String? svgText;
  final Uint8List? png;
}

/// Downloads + converts an image the native decoder can not read (SVG, ...)
/// ahead of time; the layer then shows it instantly. Never throws.
Future<void> preloadFallbackImage(String url) async {
  try {
    await _FallbackNetworkImage.load(url);
  } catch (_) {}
}

/// Used when Android's native decoder rejects a network image. Downloads the
/// bytes, then renders SVG via flutter_svg, or re-encodes any format the
/// `image` package understands as PNG. Results are cached per URL.
class _FallbackNetworkImage extends StatefulWidget {
  const _FallbackNetworkImage({required this.url, required this.fit});

  final String url;
  final BoxFit fit;

  static final Map<String, Future<_FallbackData?>> _cache = {};

  static Future<_FallbackData?> load(String url) =>
      _cache.putIfAbsent(url, () => _fetch(url));

  static Future<_FallbackData?> _fetch(String url) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse(url);
      final request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'image/png,image/jpeg,image/webp,image/svg+xml,image/*,*/*;q=0.8',
      );
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      if (bytes.isEmpty) return null;

      final first = bytes.indexWhere((b) => b > 32);
      if (first >= 0 && bytes[first] == 0x3C) {
        // starts with '<' -> SVG (or an HTML/XML error page)
        final text = utf8.decode(bytes, allowMalformed: true);
        final t = text.trimLeft();
        final isSvg =
            t.startsWith('<svg') ||
                ((t.startsWith('<?xml') || t.startsWith('<!')) &&
                    t.contains('<svg'));
        if (isSvg) return _FallbackData(svgText: text);
      }

      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        debugPrint('Image format not supported, skipped: $url');
        return null;
      }
      return _FallbackData(png: Uint8List.fromList(img.encodePng(decoded)));
    } catch (e) {
      debugPrint('Fallback image load failed for $url: $e');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  State<_FallbackNetworkImage> createState() => _FallbackNetworkImageState();
}

class _FallbackNetworkImageState extends State<_FallbackNetworkImage> {
  late Future<_FallbackData?> _future = _FallbackNetworkImage.load(widget.url);

  @override
  void didUpdateWidget(covariant _FallbackNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _future = _FallbackNetworkImage.load(widget.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_FallbackData?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const _ItemImageLoader();
        }
        final data = snap.data;
        if (data == null) return const SizedBox.shrink();
        if (data.svgText != null) {
          return svg.SvgPicture.string(
            data.svgText!,
            fit: widget.fit,
            width: double.infinity,
            height: double.infinity,
          );
        }
        return Image.memory(
          data.png!,
          fit: widget.fit,
          width: double.infinity,
          height: double.infinity,
        );
      },
    );
  }
}

/// Underline and strikethrough can both be on at the same time.
TextDecoration _textDecorationOf(bool underline, bool strike) {
  if (underline && strike) {
    return TextDecoration.combine([
      TextDecoration.underline,
      TextDecoration.lineThrough,
    ]);
  }
  if (underline) return TextDecoration.underline;
  if (strike) return TextDecoration.lineThrough;
  return TextDecoration.none;
}

/// A released mask (stand-alone MASK layer): the mask shape filled with an
/// "empty picture" placeholder. Drop an image on it to fill it.
class _MaskPlaceholderView extends StatelessWidget {
  const _MaskPlaceholderView({required this.placeholder});

  final Map<String, dynamic> placeholder;

  @override
  Widget build(BuildContext context) {
    const art = SizedBox.expand(
      child: CustomPaint(painter: _MaskPlaceholderPainter()),
    );
    final url = (placeholder['url'] ?? '').toString();
    final clip = placeholder['clip'];
    if (url.isNotEmpty) {
      return SizedBox.expand(
        child: _NetworkAlphaMask(maskUrl: url, child: art),
      );
    }
    if (clip is Map) {
      return SizedBox.expand(
        child: ClipPath(clipper: _FabricFitClipper(clip), child: art),
      );
    }
    return art;
  }
}

class _MaskPlaceholderPainter extends CustomPainter {
  const _MaskPlaceholderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFF8E6EA),
    );
    canvas.drawCircle(
      Offset(w * 0.55, h * 0.42),
      math.min(w, h) * 0.2,
      Paint()..color = const Color(0xFFF0A9B8),
    );
    final m1 = Path()
      ..moveTo(0, h)
      ..lineTo(w * 0.3, h * 0.5)
      ..lineTo(w * 0.62, h)
      ..close();
    final m2 = Path()
      ..moveTo(w * 0.35, h)
      ..lineTo(w * 0.72, h * 0.45)
      ..lineTo(w, h * 0.8)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(m1, Paint()..color = const Color(0x99EDB8C4));
    canvas.drawPath(m2, Paint()..color = const Color(0x99E7A3B3));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Fits a Fabric clipPath shape (circle / ellipse / rect / path) into the
/// whole box, whatever the box size is (used by released template masks).
class _FabricFitClipper extends CustomClipper<Path> {
  _FabricFitClipper(this.clip);

  final Map clip;

  @override
  Path getClip(Size size) {
    final full = Path()..addRect(Offset.zero & size);
    try {
      double cw = 0, ch = 0;
      final shape = _FabricClipPathClipper._buildPath(clip, (w, h) {
        cw = w;
        ch = h;
      });
      if (!(cw > 0) || !(ch > 0) || size.isEmpty) return full;
      final m = Matrix4.identity()
        ..translate(size.width / 2, size.height / 2)
        ..scale(size.width / cw, size.height / ch, 1);
      return shape.transform(m.storage);
    } catch (_) {
      return full;
    }
  }

  @override
  bool shouldReclip(covariant _FabricFitClipper oldClipper) =>
      !identical(oldClipper.clip, clip);
}