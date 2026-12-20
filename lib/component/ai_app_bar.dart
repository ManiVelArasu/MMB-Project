import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/network/provider/custom_theme_provider.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

/// Reusable app bar: round pink back button + title on the left,
/// optional [trailing] widget (e.g. credits badge) on the right.
/// Follows the app's dark / light mode.
///
/// Use it directly in `Scaffold(appBar: ...)`:
/// ```dart
/// appBar: BackAppBar(
///   title: 'REMOVE BG',
///   onBack: _onBack,
///   trailing: _creditsBadge(provider),
/// ),
/// ```
class BackAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BackAppBar({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.backgroundColor,
  });

  final String title;

  /// Defaults to `Navigator.maybePop`.
  final VoidCallback? onBack;

  final Widget? trailing;

  /// null = white in light mode, dark grey in dark mode.
  final Color? backgroundColor;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    final bg = backgroundColor ?? (isDark ? const Color(0xFF121212) : Colors.white);

    return AppBar(
      backgroundColor: bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: false,
      toolbarHeight: preferredSize.height,
      centerTitle: false,
      titleSpacing: 16,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
      title: Row(
        children: [
          InkWell(
            onTap: onBack ?? () => Navigator.maybePop(context),
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: 42.h,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF3A2224)
                      : const Color(0xFFFFECEE),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.arrow_back,
                    color: Color(0xFFE53935),
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: AppText(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSize.fontSize22,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : AppColors.appBlack,
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (trailing != null)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(child: trailing),
          ),
      ],
    );
  }
}