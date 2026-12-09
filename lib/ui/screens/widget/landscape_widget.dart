import 'package:flutter/widgets.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Fixes `.w` / `.h` / `.sp` / `.r` in landscape.
///
/// Problem: in landscape the screen is wide and short, so `.w` becomes huge
/// (based on the long side) and `.h` becomes tiny (based on the short side).
/// Cards turn into wide flat strips and text / buttons look squeezed.
///
/// Fix: in landscape the SHORT side is treated like the portrait width, so
/// `.w`, `.h`, `.sp` and `.r` all use the same scale and every widget keeps
/// the same proportions as in portrait (the extra width just shows more items).
///
/// ScreenUtil is a global singleton, so portrait is explicitly restored with
/// the original design size. Otherwise the landscape scale would stay active
/// after rotating back.
///
/// Use it ONCE for the whole app (best), e.g. in main.dart:
///
///   MaterialApp(
///     builder: (context, child) => LandscapeScale(child: child!),
///     ...
///   )
///
/// or only around one screen:
///
///   return const LandscapeScale(child: MyScreen());
class LandscapeScale extends StatelessWidget {
  const LandscapeScale({
    super.key,
    required this.child,
    this.designShortSide = 375,
    this.designLongSide = 812,
  });

  final Widget child;

  /// Portrait design width (Figma frame). Same as ScreenUtilInit.designSize.width.
  final double designShortSide;

  /// Portrait design height. Same as ScreenUtilInit.designSize.height.
  final double designLongSide;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;

    if (isLandscape) {
      final k = size.height / designShortSide; // one scale for both axes
      ScreenUtil.init(
        context,
        designSize: Size(size.width / k, size.height / k),
        minTextAdapt: true,
      );
    } else {
      // Restore the normal portrait scale after a rotation.
      ScreenUtil.init(
        context,
        designSize: Size(designShortSide, designLongSide),
        minTextAdapt: true,
      );
    }
    return child;
  }
}