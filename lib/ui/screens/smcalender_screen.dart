import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/ai_app_bar.dart' show BackAppBar;
import 'package:mmb_app/component/appbar_widget.dart';
import 'package:mmb_app/network/provider/ai_hub_provider.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';

import 'package:provider/provider.dart';
import '../../component/custom_widget.dart';
import '../../network/provider/smcalender_provider.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../industry/widgets/scaffold_widget.dart';

class SmCalendarScreen extends StatelessWidget {
  const SmCalendarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => SmCalendarProvider(),
      // Calendar feature "Coming soon" aagura varaikkum idhu kaattum.
      // Pazhaya calendar screen (SmCalendarView) kela appadiye irukku;
      // thirumba kaata, keezhe irukkura line-a `const SmCalendarView()` nu maathu.
      child: const _SmCalendarComingSoon(),
    );
  }
}

class _SmCalendarComingSoon extends StatelessWidget {
  const _SmCalendarComingSoon();

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AiHubProvider(), // credits badge-ku
      child: const _ComingSoonBody(),
    );
  }
}

class _ComingSoonBody extends StatelessWidget {
  const _ComingSoonBody();

  static const _red = Color(0xFFEE1F25);
  static const _pink = Color(0xFFFFE0E0);

  @override
  Widget build(BuildContext context) {
    final credits = context.watch<AiHubProvider>().creditsLabel;
    const ink = Color(0xFF1A1A1A);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: BackAppBar(
        title: 'SM CALENDAR',
        onBack: () => Navigator.pop(context),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(20),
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
        ),
      ),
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
                            color: _pink,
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
                        'Your whole month of posts, planned for you',
                        style: TextStyle(
                          fontSize: 40.sp,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: ink,
                        ),
                      ),
                      SizedBox(height: 10.h),
                      AppText(
                        'Tell us about your business once. We plan every day '
                            'with ideas, captions and designs.',
                        style: TextStyle(
                          fontSize: 16.sp,
                          height: 1.35,
                          color: ink,
                        ),
                      ),
                      SizedBox(height: 22.h),
                      const _Point('Post ideas that match your business and the season'),
                      const _Point('A caption and a ready design for every day'),
                      const _Point('Change anything, then post or schedule'),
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
                    backgroundColor: const Color(0xFFF3F3F5),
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
}

class _Point extends StatelessWidget {
  const _Point(this.text);

  final String text;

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
                color: const Color(0xFF1A1A1A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SmCalendarView extends StatelessWidget {
  const SmCalendarView({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<CustomThemeProvider>();
    final isDark = themeProvider.isDarkMode;

    return Consumer<SmCalendarProvider>(
      builder: (context, provider, child) {
        return CommonScaffold(
          isDarkMode: isDark,
          extendBodyBehindAppBar: true,
          appBar: CustomAppBar(
            title: "My Monthly SM Calendars",
            showRightIcon: false,
          ),
          body: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 150.h,
                child: Container(
                  color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          "assets/images/sm_mask.png",
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          color: isDark
                              ? Colors.black.withValues(alpha: .35)
                              : null,
                          colorBlendMode: isDark ? BlendMode.darken : null,
                        ),
                      ),
                      Positioned(
                        left: 16.w,
                        right: 16.w,
                        bottom: 12.h,
                        child: AppText(
                          "Plan your content with AI and get ready-to-use posts tailored to your business.",
                          style: TextStyle(
                            color: isDark ? Colors.white : AppColors.appGrey,
                            fontSize: AppFontSize.fontSize14,
                            height: 1.4,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.symmetric(
                          horizontal: 20.w,
                          vertical: 16.h,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [SizedBox(height: 10.h)],
                        ),
                      ),

                      SizedBox(height: 24.h),

                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20.w),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText(
                              "My AI Social Media Calendar",
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white
                                    : Theme.of(context).colorScheme.onSurface,
                                fontSize: AppFontSize.fontSize18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),

                            SizedBox(height: 16.h),

                            // CALENDARS LIST
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: provider.calendars.length,
                              itemBuilder: (context, index) {
                                final item = provider.calendars[index];

                                final isMonthly = item.title
                                    .toLowerCase()
                                    .contains('month');
                                final monthName = item.title
                                    .replaceAll('month Calendar', '')
                                    .replaceAll('month calendar', '')
                                    .trim();

                                return Container(
                                  width: double.infinity,
                                  margin: EdgeInsets.only(bottom: 14.h),
                                  padding: EdgeInsets.all(16.r),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1E1E1E)
                                        : (index == 0
                                        ? const Color(0xFFFFE5E5)
                                        : const Color(0xFFF7F7F7)),
                                    borderRadius: BorderRadius.circular(20.r),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      // Monthly / Weekly badge
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 8.w,
                                          vertical: 4.h,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.red,
                                          borderRadius: BorderRadius.circular(
                                            6.r,
                                          ),
                                        ),
                                        child: AppText(
                                          isMonthly ? 'MONTHLY' : 'WEEKLY',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: AppFontSize.fontSize10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),

                                      SizedBox(height: 5.h),

                                      // Month name
                                      AppText(
                                        monthName,
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black87,
                                          fontSize: AppFontSize.fontSize18,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),

                                      SizedBox(height: 2.h),

                                      // Platforms
                                      AppText(
                                        item.platformAndPosts
                                            .toLowerCase()
                                            .contains('facebook')
                                            ? 'Instagram + Facebook'
                                            : 'Instagram',
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black87,
                                          fontSize: AppFontSize.fontSize12,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),

                                      SizedBox(height: 12.h),

                                      // Stats row
                                      Row(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                              children: [
                                                AppText(
                                                  'Total posts',
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.grey.shade400
                                                        : Colors.black87,
                                                    fontSize: AppFontSize.fontSize11,
                                                  ),
                                                ),
                                                SizedBox(height: 2.h),
                                                AppText(
                                                  '12 Posts',
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.white
                                                        : Colors.black,
                                                    fontSize: AppFontSize.fontSize16,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                              children: [
                                                AppText(
                                                  'Posting cadence',
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.grey.shade400
                                                        : Colors.black87,
                                                    fontSize: AppFontSize.fontSize11,
                                                  ),
                                                ),
                                                SizedBox(height: 2.h),
                                                AppText(
                                                  '3 / week',
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.white
                                                        : Colors.black,
                                                    fontSize: AppFontSize.fontSize16,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                              children: [
                                                AppText(
                                                  'Used credits',
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.grey.shade400
                                                        : Colors.black87,
                                                    fontSize: AppFontSize.fontSize11,
                                                  ),
                                                ),
                                                SizedBox(height: 2.h),
                                                AppText(
                                                  isMonthly ? '24' : '8',
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.white
                                                        : Colors.black,
                                                    fontSize: AppFontSize.fontSize16,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      SizedBox(height: 20.h),

                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20.w),
                        child: SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              Navigator.pushNamed(
                                context,
                                "/SocialCalendarFormScreen",
                              );
                            },
                            child: AppText(
                              "GENERATE",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: AppFontSize.fontSize16,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}