import 'package:flutter/material.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/network/provider/custom_theme_provider.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

const Color _red = Color(0xFFEE1F25);
const Color _redFaded = Color(0xFFF9A6A9);

/// Bottom space so scroll content is not hidden behind the floating buttons.
const double kAiFabSpace = 130;

/// One floating button. Faded + not clickable until [enabled].
/// Label and credit text are on ONE line: "REMOVE BACKGROUND  1 Credit".
class AiFab extends StatelessWidget {
  const AiFab({
    super.key,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.loading = false,
    this.loadingText,
    this.creditText,
    this.outlined = false,
    this.neutral = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final bool loading;
  final String? loadingText;
  final String? creditText;
  final bool outlined;

  /// Outlined button in black text / grey border (e.g. NEW PROMPT, CANCEL).
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    final neutralText = isDark ? Colors.white : Colors.black87;
    final active = enabled && !loading;
    final color = (enabled || loading) ? _red : _redFaded;
    final useNeutral = outlined && neutral;
    final borderColor = useNeutral
        ? (isDark ? Colors.white54 : const Color(0xFF8A8A8A))
        : color;
    final fg = outlined ? (useNeutral ? neutralText : color) : Colors.white;

    return Material(
      elevation: outlined ? 0 : 2,
      color: outlined ? (isDark ? const Color(0xFF1E1E1E) : Colors.white) : color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: outlined ? BorderSide(color: borderColor) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: active ? onTap : null,
        child: SizedBox(
          height: 46,
          child: Center(
            child: loading
                ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: outlined ? (useNeutral ? neutralText : _red) : Colors.white,
                  ),
                ),
                if ((loadingText ?? '').isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Flexible(
                    child: AppText(
                      loadingText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: AppFontSize.fontSize12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            )
                : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: AppText(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: AppFontSize.fontSize13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (creditText != null) ...[
                  const SizedBox(width: 8),
                  AppText(
                    creditText!,
                    maxLines: 1,
                    style: TextStyle(
                      color: fg.withValues(alpha: .9),
                      fontSize: AppFontSize.fontSize11,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width bar for `Scaffold.floatingActionButton`.
/// Several buttons -> side by side, [perRow] per row (1 = stacked).
class AiFabBar extends StatelessWidget {
  const AiFabBar({super.key, required this.children, this.perRow = 2});

  final List<Widget> children;
  final int perRow;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width - 32;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += perRow) {
      final chunk = children.skip(i).take(perRow).toList();
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
          child: Row(
            children: [
              for (var j = 0; j < chunk.length; j++) ...[
                if (j > 0) const SizedBox(width: 10),
                Expanded(child: chunk[j]),
              ],
            ],
          ),
        ),
      );
    }
    return SizedBox(
      width: width,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}