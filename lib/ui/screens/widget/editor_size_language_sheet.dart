import 'package:flutter/material.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:provider/provider.dart';

import '../../../Api Model/Template_model.dart';
import '../../../network/provider/template_detail_provider.dart';
import '../../../utils/theme/app.colors.dart';
import '../../../utils/theme/app.fonts.dart';

/// What the user picked. The editor loads this template at this size.
typedef SizeLanguageChoice = ({String uid, double width, double height});

/// Size / language picker of the editor. Same rules as TemplateQuickViewSheet.
/// Pops a [SizeLanguageChoice] on APPLY, null on close.
class EditorSizeLanguageSheet extends StatelessWidget {
  const EditorSizeLanguageSheet({
    super.key,
    required this.templateUid,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.isDark,
  });

  final String templateUid;
  final double canvasWidth;
  final double canvasHeight;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) =>
          TemplateDetailProvider()..loadByTemplate(uid: templateUid),
      child: _Body(this),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body(this.sheet);

  final EditorSizeLanguageSheet sheet;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  String? _lang;
  String? _size; // "1080x1350"
  String? _startLang;
  String? _startSize;

  String get _canvasKey =>
      '${widget.sheet.canvasWidth.round()}x${widget.sheet.canvasHeight.round()}';

  List<String> _languagesOf(TemplateModel t) {
    final names = <String>[];
    for (final l in t.availableLanguages) {
      final n = (l.name ?? l.nativeName ?? '').trim();
      if (n.isNotEmpty && !names.contains(n)) names.add(n);
    }
    if (names.isEmpty) {
      final n = (t.language?.name ?? '').trim();
      if (n.isNotEmpty) names.add(n);
    }
    return names;
  }

  /// Size key -> chip label.
  Map<String, String> _sizesOf(TemplateModel t) {
    final sizes = <String, String>{};
    void add(int? w, int? h) {
      if (w == null || h == null || w <= 0 || h <= 0) return;
      sizes.putIfAbsent('${w}x$h', () => _ratioLabel(w, h));
    }

    add(t.templateSize?.width?.toInt(), t.templateSize?.height?.toInt());
    for (final z in t.availableSizes) {
      add(z.width?.toInt(), z.height?.toInt());
    }
    return sizes;
  }

  String _ratioLabel(int w, int h) {
    final r = w / h;
    bool near(double v) => (r - v).abs() < 0.02;
    if (near(1.0)) return 'Square (1:1)';
    if (near(4 / 5)) return 'Portrait (4:5)';
    if (near(9 / 16)) return 'Story (9:16)';
    if (near(1.91)) return 'Landscape (1.91:1)';
    if (near(16 / 9)) return 'Landscape (16:9)';
    final g = w.gcd(h);
    return '${w > h ? 'Landscape' : 'Portrait'} (${w ~/ g}:${h ~/ g})';
  }

  /// Start the chips on what is on the canvas now.
  void _initSelection(TemplateModel t) {
    if (_size != null) return;
    var lang = (t.language?.name ?? '').trim();
    for (final v in t.versions) {
      if (v.uid == widget.sheet.templateUid) {
        lang = (v.languageName ?? lang).trim();
        break;
      }
    }
    _lang = _startLang = lang.isEmpty ? null : lang;
    _size = _startSize = _canvasKey;
  }

  /// Template uid of the chosen language + size.
  String _uidFor(TemplateModel t) {
    final all = t.versions;
    if (all.isEmpty) return (t.uid ?? '').trim();
    final byLang = all.where((v) => v.languageName == _lang).toList();
    final pool = byLang.isNotEmpty ? byLang : all;
    var picked = pool.first;
    for (final v in pool) {
      if ('${v.width}x${v.height}' == _size) {
        picked = v;
        break;
      }
    }
    return (picked.uid ?? t.uid ?? '').trim();
  }

  void _apply(TemplateModel t) {
    final uid = _uidFor(t);
    final parts = (_size ?? '').split('x');
    final w = double.tryParse(parts.first);
    final h = double.tryParse(parts.last);
    if (uid.isEmpty || w == null || h == null) return;
    Navigator.pop<SizeLanguageChoice>(context, (
      uid: uid,
      width: w,
      height: h,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TemplateDetailProvider>();
    final t = p.selectedTemplate;
    final isDark = widget.sheet.isDark;
    final fg = isDark ? Colors.white : const Color(0xFF1B1B1B);
    final loading = !p.hasLoaded || (p.isLoading && t == null);
    if (t != null) _initSelection(t);
    final changed = _lang != _startLang || _size != _startSize;

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AppText(
                      'Size & Language',
                      style: TextStyle(
                        color: fg,
                        fontSize: AppFontSize.fontSize18,
                        fontWeight: FontWeight.w600,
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
              if (loading)
                const SizedBox(
                  height: 120,
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.appRed),
                  ),
                )
              else if (t == null)
                SizedBox(
                  height: 120,
                  child: Center(
                    child: AppText(
                      'Sizes and languages are not available',
                      style: TextStyle(color: fg),
                    ),
                  ),
                )
              else ...[
                ..._group('Available Sizes', _sizesOf(t), _size, (key) {
                  setState(() => _size = key);
                }),
                ..._group(
                  'Available Language',
                  {for (final l in _languagesOf(t)) l: l},
                  _lang,
                  (key) => setState(() => _lang = key),
                ),
                const SizedBox(height: 16),
                AppText(
                  'Apply replaces the current design. Your edits will be lost.',
                  style: TextStyle(
                    color: AppColors.appGrey,
                    fontSize: AppFontSize.fontSize12,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: changed ? () => _apply(t) : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.appRed,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'APPLY',
                      style: TextStyle(fontWeight: FontWeight.w700),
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

  List<Widget> _group(
    String title,
    Map<String, String> options,
    String? selected,
    ValueChanged<String> onTap,
  ) {
    if (options.isEmpty) return const [];
    final isDark = widget.sheet.isDark;
    return [
      const SizedBox(height: 10),
      AppText(
        title,
        style: TextStyle(
          color: AppColors.appGrey,
          fontSize: AppFontSize.fontSize14,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in options.entries)
            GestureDetector(
              onTap: () => onTap(o.key),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selected == o.key
                      ? const Color(0xFFFFECEE)
                      : (isDark
                            ? const Color(0xFF2C2C2C)
                            : Colors.grey.shade100),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selected == o.key
                        ? Colors.red
                        : (isDark
                              ? Colors.grey.shade800
                              : Colors.grey.shade300),
                  ),
                ),
                child: AppText(
                  o.value,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    fontWeight: FontWeight.w500,
                    color: selected == o.key
                        ? Colors.red
                        : (isDark ? Colors.white70 : AppColors.appGrey),
                  ),
                ),
              ),
            ),
        ],
      ),
    ];
  }
}
