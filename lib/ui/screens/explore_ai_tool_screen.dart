import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/home_appbar.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

import '../../component/custom_widget.dart';
import '../../network/provider/custom_screen_provider.dart';
import '../../network/provider/custom_theme_provider.dart';

class ExploreAiToolScreen extends StatelessWidget {
  const ExploreAiToolScreen({super.key});

  // Greyscale matrix for the disabled (no route) tools.
  static const ColorFilter _greyFilter = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<CustomThemeProvider>();
    final isDark = themeProvider.isDarkMode;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: HomeCustomAppBar(),
      body: Stack(
        children: [
          if (!isDark)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 300.h,
              child: Image.asset(
                "assets/images/plan_gradient.png",
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
              ),
            ),
          SafeArea(
            child: ChangeNotifierProvider(
              create: (_) => CustomScreenProvider(),
              child: Consumer2<CustomScreenProvider, CustomThemeProvider>(
                builder: (context, provider, themeProvider, child) {
                  final isDark = themeProvider.isDarkMode;
                  // routes irukkuravai first, route illaadhavai last
                  final tools = provider.sortedAiTools;

                  return Padding(
                    padding: const EdgeInsets.only(left: 15, right: 15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText(
                          "AI HUB",
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize18,
                            fontWeight: FontWeight.w500,
                            color: AppColors.appBlack,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: SingleChildScrollView(
                            child: GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: tools.length,
                              gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 12.w,
                                mainAxisSpacing: 12.h,
                                childAspectRatio: 0.82,
                              ),
                              itemBuilder: (context, index) {
                                final tool = tools[index];
                                final enabled = tool.routeName
                                    .trim()
                                    .isNotEmpty;

                                final card = Container(
                                  padding: EdgeInsets.all(12.r),
                                  decoration: BoxDecoration(
                                    color: enabled
                                        ? (isDark
                                        ? const Color(0xFF1E1E1E)
                                        : Colors.white)
                                        : (isDark
                                        ? const Color(0xFF181818)
                                        : const Color(0xFFF1F1F1)),
                                    borderRadius: BorderRadius.circular(16.r),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.grey.shade800
                                          : const Color(0xFFE8EEF5),
                                      width: 1.2,
                                    ),
                                    boxShadow: enabled
                                        ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: isDark ? 0.2 : 0.02,
                                        ),
                                        blurRadius: 8.r,
                                        offset: Offset(0, 2.h),
                                      ),
                                    ]
                                        : null,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        height: 80.h,
                                        width: 80.w,
                                        child: tool.imagePath.trim().isNotEmpty
                                            ? Image.asset(
                                          tool.imagePath,
                                          fit: BoxFit.contain,
                                          errorBuilder:
                                              (
                                              context,
                                              error,
                                              stackTrace,
                                              ) => _buildFallbackIcon(),
                                        )
                                            : _buildFallbackIcon(),
                                      ),
                                      SizedBox(height: 10.h),
                                      AppText(
                                        tool.title,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black,
                                          fontSize: AppFontSize.fontSize18,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      SizedBox(height: 4.h),
                                      AppText(
                                        tool.subtitle,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.grey.shade400
                                              : Colors.grey.shade600,
                                          fontSize: AppFontSize.fontSize14,
                                          fontWeight: FontWeight.w400,
                                          height: 1.2,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                );

                                // No route -> grey shade + not clickable
                                if (!enabled) {
                                  return IgnorePointer(
                                    child: Opacity(
                                      opacity: 0.5,
                                      child: ColorFiltered(
                                        colorFilter: _greyFilter,
                                        child: card,
                                      ),
                                    ),
                                  );
                                }

                                return InkWell(
                                  onTap: () {
                                    Navigator.pushNamed(
                                      context,
                                      tool.routeName,
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(16.r),
                                  child: card,
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _buildFallbackIcon() {
  return Container(
    decoration: BoxDecoration(
      color: const Color(0xFFFFECEE),
      borderRadius: BorderRadius.circular(12.r),
    ),
    child: Icon(
      Icons.auto_awesome,
      color: const Color(0xFFE53935),
      size: 26.sp,
    ),
  );
}