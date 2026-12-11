import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

/// Reusable app bar: round pink back button + title on the left,
/// optional [trailing] widget (e.g. credits badge) on the right.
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
    this.backgroundColor = Colors.white,
  });

  final String title;

  /// Defaults to `Navigator.maybePop`.
  final VoidCallback? onBack;

  final Widget? trailing;
  final Color backgroundColor;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: backgroundColor,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      toolbarHeight: preferredSize.height,
      centerTitle: false,
      titleSpacing: 16,
      title: Row(
        children: [
          InkWell(
            onTap: onBack ?? () => Navigator.maybePop(context),
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: 42.h,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFFFFECEE),
                  shape: BoxShape.circle,
                ),
                child: Center(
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
                color: AppColors.appBlack,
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