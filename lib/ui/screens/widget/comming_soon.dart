import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/ai_app_bar.dart' show BackAppBar;
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/component/home_appbar.dart' show getS3ImageUrl;
import 'package:mmb_app/network/provider/ai_hub_provider.dart';
import 'package:mmb_app/network/provider/common_provider.dart';
import 'package:mmb_app/network/provider/custom_theme_provider.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

/// Reusable "COMING SOON" page (app bar + credits badge, heading, points,
/// Caption Generator button).
///
/// [showProfile] true: back button-ku badhila user / business profile icon
/// kaattum (eg. Brand Series tab).
class ComingSoonView extends StatelessWidget {
  const ComingSoonView({
    super.key,
    required this.title,
    required this.heading,
    required this.subtitle,
    required this.points,
    this.showProfile = false,
  });

  final String title;
  final String heading;
  final String subtitle;
  final List<String> points;
  final bool showProfile;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AiHubProvider(), // credits badge-ku
      child: _Body(
        title: title,
        heading: heading,
        subtitle: subtitle,
        points: points,
        showProfile: showProfile,
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.title,
    required this.heading,
    required this.subtitle,
    required this.points,
    required this.showProfile,
  });

  final String title;
  final String heading;
  final String subtitle;
  final List<String> points;
  final bool showProfile;

  static const _red = Color(0xFFEE1F25);
  static const _pink = Color(0xFFFFE0E0);
  static const _ink = Color(0xFF1A1A1A);

  @override
  Widget build(BuildContext context) {
    final credits = context.watch<AiHubProvider>().creditsLabel;
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    final ink = isDark ? Colors.white : _ink;

    final PreferredSizeWidget bar = showProfile
        ? _profileBar(credits, isDark)
        : BackAppBar(
      title: title,
      onBack: () => Navigator.maybePop(context),
      trailing: _creditsBadge(credits, isDark),
    );

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      appBar: bar,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 24.h),
                      Center(
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16.w,
                            vertical: 8.h,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF3A2224) : _pink,
                            borderRadius: BorderRadius.circular(30.r),
                          ),
                          child: AppText(
                            'COMING SOON',
                            style: TextStyle(
                              fontSize: 20.sp,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 28.h),
                      AppText(
                        heading,
                        style: TextStyle(
                          fontSize: 40.sp,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: ink,
                        ),
                      ),
                      SizedBox(height: 10.h),
                      AppText(
                        subtitle,
                        style: TextStyle(
                          fontSize: 16.sp,
                          height: 1.35,
                          color: ink,
                        ),
                      ),
                      SizedBox(height: 22.h),
                      for (final p in points) _Point(p, isDark),
                      SizedBox(height: 16.h),
                    ],
                  ),
                ),
              ),
              Center(
                child: AppText(
                  'One message, no spam.',
                  style: TextStyle(fontSize: 16.sp, color: ink),
                ),
              ),
              SizedBox(height: 12.h),
              SizedBox(
                width: double.infinity,
                height: 50.h,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: isDark
                        ? const Color(0xFF1E1E1E)
                        : const Color(0xFFF3F3F5),
                    side: const BorderSide(color: _red),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                  ),
                  // TODO: Caption Generator screen route irundha adhukku maathu.
                  onPressed: () =>
                      Navigator.pushNamed(context, '/ExploreAiToolScreen'),
                  child: AppText(
                    'Meanwhile, try the Caption Generator',
                    style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w600,
                      color: _red,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 16.h),
            ],
          ),
        ),
      ),
    );
  }

  Widget _creditsBadge(String credits, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(20),
        border: isDark ? Border.all(color: Colors.white24) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/images/crown.png', width: 25, height: 25),
          const SizedBox(width: 4),
          AppText(
            '$credits Credits',
            style: TextStyle(
              fontSize: AppFontSize.fontSize16,
              fontWeight: FontWeight.w500,
              color: AppColors.appRed,
            ),
          ),
        ],
      ),
    );
  }

  /// Same look as the back app bar, but the leading icon is the profile.
  PreferredSizeWidget _profileBar(String credits, bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      toolbarHeight: 64,
      leadingWidth: 62,
      leading: const Padding(
        padding: EdgeInsets.only(left: 16),
        child: Center(child: _ProfileAvatar()),
      ),
      titleSpacing: 6,
      title: AppText(
        title,
        style: TextStyle(
          color: isDark ? Colors.white : _ink,
          fontSize: AppFontSize.fontSize18,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Center(child: _creditsBadge(credits, isDark)),
        ),
      ],
    );
  }
}

/// Business logo (or personal photo / first letter) in a circle.
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar();

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    return ListenableBuilder(
      listenable: CommonProvider.instance,
      builder: (context, _) {
        final common = CommonProvider.instance;
        final isPersonal = common.accountType?.toLowerCase() == 'personal';

        final String? key = isPersonal
            ? common.me?.data.profilePhotoS3Key
            : common.business?.logoS3Key;
        final String name =
        (isPersonal
            ? (common.me?.data.name ?? '')
            : (common.business?.name ?? ''))
            .trim();
        final letter = name.isNotEmpty ? name[0].toUpperCase() : 'U';

        Widget fallback() => Container(
          color: const Color(0xFFE91E63),
          alignment: Alignment.center,
          child: Text(
            letter,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        );

        return Container(
          width: 42,
          height: 42,
          padding: const EdgeInsets.all(1.2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            border: Border.all(
              color: isDark ? Colors.white24 : const Color(0xFFE0E0E0),
              width: 1.2,
            ),
          ),
          child: ClipOval(
            child: key != null && key.isNotEmpty
                ? CachedNetworkImage(
              imageUrl: getS3ImageUrl(key),
              cacheKey: key,
              fit: BoxFit.contain,
              placeholder: (_, __) => fallback(),
              errorWidget: (_, __, ___) => fallback(),
            )
                : fallback(),
          ),
        );
      },
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.text, this.isDark);

  final String text;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 6.h),
            child: Container(
              width: 12.w,
              height: 12.w,
              decoration: const BoxDecoration(
                color: Color(0xFFEE1F25),
                shape: BoxShape.circle,
              ),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: AppText(
              text,
              style: TextStyle(
                fontSize: 16.sp,
                height: 1.3,
                color: isDark ? Colors.white : const Color(0xFF1A1A1A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}