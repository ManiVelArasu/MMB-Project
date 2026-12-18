import 'package:mmb_app/component/app_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/ui/screens/search_screen.dart';
import 'package:mmb_app/ui/screens/template_edit.dart';
import 'package:provider/provider.dart';
import '../../component/custom_searchbar.dart';
import '../../component/custom_widget.dart';
import '../../component/home_appbar.dart';
import '../../model/custom_screen_model.dart';
import '../../network/provider/custom_screen_provider.dart';
import '../../network/provider/search_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../utils/theme/app.fonts.dart';

import '../../network/provider/custom_theme_provider.dart';
import '../industry/widgets/scaffold_widget.dart';

class CustomCreateScreen extends StatelessWidget {
  const CustomCreateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _CustomCreateBody();
  }
}

class _CustomCreateBody extends StatelessWidget {
  const _CustomCreateBody();

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.of(context).size;
    final themeProvider = context.watch<CustomThemeProvider>();
    final searchProvider = context.watch<SearchProvider>();
    final isDark = themeProvider.isDarkMode;

    return Consumer<CustomScreenProvider>(
      builder: (context, provider, child) {
        if (provider.isLoadingPlans) {
          // Same scaffold / app bar / background, shimmer in place of content.
          return CommonScaffold(
            isDarkMode: isDark,
            extendBodyBehindAppBar: true,
            appBar: PreferredSize(
              preferredSize: Size.fromHeight(70.h),
              child: const HomeCustomAppBar(),
            ),
            body: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 300.h,
                  child: _createBackground(
                    isDark,
                    Theme.of(context).scaffoldBackgroundColor,
                  ),
                ),
                SafeArea(child: _buildSkeleton(isDark, size)),
              ],
            ),
          );
        }
        if (provider.plansErrorMessage != null && provider.plansData == null) {
          return Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            body: Center(
              child: AppText(
                provider.plansErrorMessage!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          );
        }
        final templateSizes = provider.plansData?.data ?? [];

        // Tools with a route come first, the rest go to the end.
        final aiTools = [
          ...provider.aiToolsList.where((t) => t.routeName.trim().isNotEmpty),
          ...provider.aiToolsList.where((t) => t.routeName.trim().isEmpty),
        ];

        // Tallest image in the size row (the Custom Size card uses 90.h).
        // The row height follows it, so no card can overflow.
        final double maxImgH = templateSizes.fold<double>(90.h, (maxH, e) {
          final w = int.tryParse(e.width ?? "0") ?? 0;
          final h = int.tryParse(e.height ?? "0") ?? 0;
          final v = getImageHeight(w, h);
          return v > maxH ? v : maxH;
        });

        return CommonScaffold(
          isDarkMode: isDark,
          extendBodyBehindAppBar: true,
          appBar: PreferredSize(
            preferredSize: Size.fromHeight(70.h),
            child: const HomeCustomAppBar(),
          ),
          body: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 300.h,
                child: _createBackground(
                  isDark,
                  Theme.of(context).scaffoldBackgroundColor,
                ),
              ),
              SafeArea(
                child: RefreshIndicator(
                  onRefresh: () async {
                    await provider.refresh();
                  },
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: size.width * 0.04,
                        vertical: 6.h,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildSearchBar(context, searchProvider),

                          SizedBox(height: 12.h),

                          _buildHeader(
                            title: "Create from Scratch",
                            subtitle: "Choose a canvas size to start designing",
                            iconAsset: "assets/images/myzone.png",
                            isDark: isDark,
                          ),

                          SizedBox(
                            // image + title (2 lines) + subtitle + paddings
                            height: maxImgH + 95.h,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount:
                              templateSizes.length +
                                  1, // +1 for the custom card
                              itemBuilder: (context, index) {
                                // ---------- Custom Size card ----------
                                if (index == templateSizes.length) {
                                  return _buildSizeCard(
                                    isDark: isDark,
                                    imgW: 70.w,
                                    imgH: 90.h,
                                    title: "Custom Size",
                                    image: Image.asset(
                                      "assets/images/custom.png",
                                      fit: BoxFit.contain,
                                    ),
                                    onTap: () {
                                      showModalBottomSheet(
                                        context: context,
                                        isScrollControlled: true,
                                        backgroundColor: Colors.transparent,
                                        builder: (context) =>
                                        const _CustomSizeBottomSheet(),
                                      );
                                    },
                                  );
                                }

                                // ---------- Template size cards (API) ----------
                                final item = templateSizes[index];
                                final width =
                                    int.tryParse(item.width ?? "0") ?? 0;
                                final height =
                                    int.tryParse(item.height ?? "0") ?? 0;

                                final double imgH = getImageHeight(
                                  width,
                                  height,
                                );
                                final double ratio = (width > 0 && height > 0)
                                    ? width / height
                                    : 1.0;
                                final double imgW = imgH * ratio;

                                return _buildSizeCard(
                                  isDark: isDark,
                                  imgW: imgW,
                                  imgH: imgH,
                                  title: item.name ?? "",
                                  subtitle: "${item.width} × ${item.height}",
                                  image: Image.asset(
                                    buildTemplateImage(width, height),
                                    fit: BoxFit.contain,
                                  ),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => TemplateEditScreen(
                                          canvasWidth: width > 0
                                              ? width.toDouble()
                                              : null,
                                          canvasHeight: height > 0
                                              ? height.toDouble()
                                              : null,
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                          SizedBox(height: 12.h),

                          _buildHeader(
                            title: "AI HUB",
                            subtitle: "",
                            iconAsset: "assets/images/special_days.png",
                            isDark: isDark,
                          ),

                          SizedBox(height: 16.h),

                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: aiTools.length,
                            gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 12.w,
                              mainAxisSpacing: 12.h,
                              childAspectRatio: 0.82,
                            ),
                            itemBuilder: (context, index) => _buildAiToolCard(
                              context,
                              aiTools[index],
                              isDark,
                            ),
                          ),

                          SizedBox(height: 20.h),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ───────────────────────── shimmer skeleton ─────────────────────────

  Widget _skeletonBox(double w, double h, double r) => Container(
    width: w,
    height: h,
    decoration: BoxDecoration(
      color: Colors.white, // replaced by the shimmer gradient
      borderRadius: BorderRadius.circular(r),
    ),
  );

  Widget _skeletonHeader() {
    return Row(
      children: [
        _skeletonBox(30.w, 30.w, 15.w),
        SizedBox(width: 8.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _skeletonBox(130.w, 14.h, 6.r),
              SizedBox(height: 6.h),
              _skeletonBox(190.w, 10.h, 5.r),
            ],
          ),
        ),
      ],
    );
  }

  /// Same layout as the loaded screen: search bar, size row, AI HUB grid.
  Widget _buildSkeleton(bool isDark, Size size) {
    return _Shimmer(
      base: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE6E6E6),
      highlight: isDark ? const Color(0xFF3F3F3F) : const Color(0xFFF7F7F7),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: size.width * 0.04,
            vertical: 6.h,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _skeletonBox(double.infinity, 44.h, 12.r),
              SizedBox(height: 12.h),
              _skeletonHeader(),
              SizedBox(height: 10.h),
              SizedBox(
                height: 150.h,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 5,
                  itemBuilder: (_, i) => Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.only(right: 12.w),
                      child: _skeletonBox(
                        88.w,
                        (i.isEven ? 140 : 120).h,
                        12.r,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 12.h),
              _skeletonHeader(),
              SizedBox(height: 16.h),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 6,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12.w,
                  mainAxisSpacing: 12.h,
                  childAspectRatio: 0.82,
                ),
                itemBuilder: (_, __) => _skeletonBox(double.infinity, 0, 16.r),
              ),
              SizedBox(height: 20.h),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context, SearchProvider searchProvider) {
    return Hero(
      tag: 'search_bar_hero',
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pushNamed(context, '/SearchScreen'),
          child: AbsorbPointer(
            child: CustomSearchBar(
              hintText: "Search templates, Brand Series...",
              prefixAsset: "assets/images/search.png",
              suffixAsset: "assets/images/mic.png",
              borderColor: AppColors.searchBorderColor,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
  }

  /// AI HUB card. A tool without a route is greyed out and not clickable.
  Widget _buildAiToolCard(
      BuildContext context,
      AIToolModel tool,
      bool isDark,
      ) {
    final bool isEnabled = tool.routeName.trim().isNotEmpty;

    final Color cardColor = isEnabled
        ? (isDark ? const Color(0xFF1E1E1E) : Colors.white)
        : (isDark ? const Color(0xFF181818) : const Color(0xFFF1F2F4));

    final Color titleColor = isEnabled
        ? (isDark ? AppColors.appWhite : AppColors.headingBlack)
        : (isDark ? Colors.grey.shade600 : Colors.grey.shade500);

    final Color subtitleColor = isEnabled
        ? (isDark ? Colors.grey.shade400 : Colors.grey.shade600)
        : (isDark ? Colors.grey.shade700 : Colors.grey.shade400);

    Widget icon = tool.imagePath.trim().isNotEmpty
        ? Image.asset(
      tool.imagePath,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => _buildFallbackIcon(),
    )
        : _buildFallbackIcon();

    // Disabled: grayscale and faded image.
    if (!isEnabled) {
      icon = Opacity(
        opacity: 0.45,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.2126, 0.7152, 0.0722, 0, 0,
            0.2126, 0.7152, 0.0722, 0, 0,
            0.2126, 0.7152, 0.0722, 0, 0,
            0, 0, 0, 1, 0,
          ]),
          child: icon,
        ),
      );
    }

    return InkWell(
      // null disables both the tap and the ripple.
      onTap: isEnabled
          ? () => Navigator.pushNamed(context, tool.routeName)
          : null,
      borderRadius: BorderRadius.circular(16.r),
      child: Container(
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: isDark ? Colors.grey.shade800 : const Color(0xFFE8EEF5),
            width: 1.2,
          ),
          boxShadow: isEnabled
              ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
              blurRadius: 8.r,
              offset: Offset(0, 2.h),
            ),
          ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(height: 80.h, width: 80.w, child: icon),
            SizedBox(height: 10.h),
            AppText(
              tool.title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: titleColor,
                fontSize: AppFontSize.fontSize18,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 4.h),
            AppText(
              tool.subtitle,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: subtitleColor,
                fontSize: AppFontSize.fontSize14,
                fontWeight: FontWeight.w400,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSizeCard({
    required bool isDark,
    required double imgW,
    required double imgH,
    required Widget image,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    final double pad = 8.w;
    // Minimum content width so the text does not get cramped.
    final double contentW = imgW < 70.w ? 70.w : imgW;

    // The ListView item gets a tight height, so Align keeps the card at the
    // bottom of the row.
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(right: 12.w),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12.r),
          child: Container(
            padding: EdgeInsets.all(pad),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.white,
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(
                color: isDark ? Colors.grey[700]! : Colors.grey[100]!,
                width: 1.5,
              ),
            ),
            child: SizedBox(
              width: contentW,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(width: imgW, height: imgH, child: image),
                  SizedBox(height: 8.h),
                  AppText(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize11,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  if (subtitle != null) ...[
                    SizedBox(height: 2.h),
                    AppText(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 9.sp, color: Colors.grey),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Image heights are scaled (.h) like the rest of the screen.
  double getImageHeight(int width, int height) {
    if (width == 1080 && height == 1080) return 70.h;
    if (width == 1080 && height == 1440) return 95.h;
    if (width == 1080 && height == 1920) return 120.h;
    if (width == 1080 && height == 566) return 45.h;
    return 80.h;
  }

  String buildTemplateImage(int width, int height) {
    if (width == 1080 && height == 1080) {
      return "assets/images/insta_post.png";
    } else if (width == 1080 && height == 1350) {
      return "assets/images/potrait.png";
    } else if (width == 1080 && height == 1920) {
      return "assets/images/post_1920.png";
    } else if (width == 1440 && height == 1080) {
      return "assets/images/post_1440.png";
    } else if (width == 1920 && height == 1080) {
      return "assets/images/youtube_thumbnail.png";
    }
    return "assets/images/post_1440.png";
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

  // Section Header Helper
  Widget _buildHeader({
    required String title,
    String? subtitle,
    required String iconAsset,
    required bool isDark,
  }) {
    return Row(
      children: [
        Image.asset(
          iconAsset,
          height: 30.h,
          width: 30.w,
          errorBuilder: (_, __, ___) => Container(
            height: 30.h,
            width: 30.w,
            decoration: const BoxDecoration(
              color: Color(0xFFFFECEE),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.auto_awesome,
              color: const Color(0xFFE53935),
              size: 16.sp,
            ),
          ),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppText(
                title,
                style: TextStyle(
                  color: isDark ? Colors.white : AppColors.darkBlack,
                  fontSize: AppFontSize.fontSize18,
                  fontWeight: FontWeight.w500,
                ),
              ),

              if (subtitle != null && subtitle.trim().isNotEmpty)
                AppText(
                  subtitle,
                  style: TextStyle(
                    color: isDark ? Colors.white60 : AppColors.appBlack,
                    fontSize: 11.sp,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CustomSizeBottomSheet extends StatefulWidget {
  const _CustomSizeBottomSheet();

  @override
  State<_CustomSizeBottomSheet> createState() => _CustomSizeBottomSheetState();
}

class _CustomSizeBottomSheetState extends State<_CustomSizeBottomSheet> {
  final TextEditingController widthController = TextEditingController(
    text: "1080",
  );

  final TextEditingController heightController = TextEditingController(
    text: "1080",
  );

  String? selectedPopularSize;

  final List<Map<String, dynamic>> popularSizes = [
    {
      "title": "Youtube Cover",
      "subtitle": "2560 × 1440 PX",
      "width": 2560,
      "height": 1440,
    },
    {
      "title": "Facebook Cover",
      "subtitle": "820 × 315 PX",
      "width": 820,
      "height": 315,
    },
    {
      "title": "Pinterest",
      "subtitle": "1000 × 1500 PX",
      "width": 1000,
      "height": 1500,
    },
    {
      "title": "Linked In Banner",
      "subtitle": "1584 × 396 PX",
      "width": 1584,
      "height": 396,
    },
  ];

  @override
  void dispose() {
    widthController.dispose();
    heightController.dispose();
    super.dispose();
  }

  void _selectPopularSize(Map<String, dynamic> item) {
    setState(() {
      selectedPopularSize = item["title"];
      widthController.text = item["width"].toString();
      heightController.text = item["height"].toString();
    });
  }

  void _createDesign() {
    final double? width = double.tryParse(widthController.text.trim());

    final double? height = double.tryParse(heightController.text.trim());

    if (width == null ||
        height == null ||
        width <= 0 ||
        height <= 0 ||
        width > 4000 ||
        height > 4000) {
      AppToast.show(
        context,
        "Please enter valid width and height (Max 4000).",
        type: ToastType.info,
      );
      return;
    }

    final navigator = Navigator.of(context);

    navigator.pop();

    navigator.push(
      MaterialPageRoute(
        builder: (_) =>
            TemplateEditScreen(canvasWidth: width, canvasHeight: height),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag Handle
                Center(
                  child: Container(
                    width: 45.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.grey.shade700
                          : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                  ),
                ),

                SizedBox(height: 16.h),

                // Title
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AppText(
                      "Custom Size",
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize16,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : const Color(0xFF171A2B),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 28.w,
                        height: 28.w,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF3A2022)
                              : const Color(0xFFFFE5E7),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.red,
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 12.h),

                AppText(
                  "Enter exact dimensions for a billboard, packaging label, or any size we don't have ready-made.",
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize14,
                    fontWeight: FontWeight.w400,
                    color: isDark ? Colors.white60 : const Color(0xFF666666),
                    height: 1.4,
                  ),
                ),

                SizedBox(height: 20.h),

                // Width and Height
                Row(
                  children: [
                    Expanded(
                      child: _buildSizeInput(
                        title: "Width (px)",
                        controller: widthController,
                        isDark: isDark,
                      ),
                    ),

                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 15.h,
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Colors.red,
                        size: 18,
                      ),
                    ),

                    Expanded(
                      child: _buildSizeInput(
                        title: "Height (px)",
                        controller: heightController,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 20.h),

                // Popular title
                Row(
                  children: [
                    AppText(
                      "POPULAR",
                      style: TextStyle(
                        color: Colors.red,
                        fontSize: AppFontSize.fontSize14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    AppText(
                      "Select a size",
                      style: TextStyle(fontSize: 11.sp, color: Colors.grey),
                    ),
                  ],
                ),

                SizedBox(height: 12.h),

                // Popular selectable chips - Horizontal Row
                SizedBox(
                  height: 58.h,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: popularSizes.length,
                    separatorBuilder: (_, __) => SizedBox(width: 8.w),
                    itemBuilder: (context, index) {
                      final item = popularSizes[index];

                      final bool isSelected =
                          selectedPopularSize == item["title"];

                      return GestureDetector(
                        onTap: () {
                          _selectPopularSize(item);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: EdgeInsets.symmetric(
                            horizontal: 12.w,
                            vertical: 8.h,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? (isDark
                                ? const Color(0xFF3A2022)
                                : const Color(0xFFFFECEE))
                                : (isDark
                                ? const Color(0xFF2A2A2A)
                                : Colors.white),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.red
                                  : (isDark
                                  ? Colors.grey.shade700
                                  : Colors.grey.shade300),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppText(
                                    item["title"],
                                    style: TextStyle(
                                      fontSize: AppFontSize.fontSize12,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? Colors.red
                                          : (isDark
                                          ? Colors.white
                                          : const Color(0xFF171A2B)),
                                    ),
                                  ),
                                  SizedBox(height: 3.h),
                                  AppText(
                                    item["subtitle"],
                                    style: TextStyle(
                                      fontSize: AppFontSize.fontSize10,
                                      color: isDark
                                          ? Colors.grey.shade400
                                          : Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                              if (isSelected) ...[
                                SizedBox(width: 6.w),
                                Icon(
                                  Icons.check_circle,
                                  color: Colors.red,
                                  size: 16.sp,
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                SizedBox(height: 24.h),

                // Create Design
                SizedBox(
                  width: double.infinity,
                  height: 48.h,
                  child: ElevatedButton(
                    onPressed: _createDesign,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.r),
                      ),
                    ),
                    child: AppText(
                      "CREATE DESIGN",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                SizedBox(height: 14.h),

                // Footer
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        "Want inspiration? ",
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: isDark
                              ? Colors.grey.shade400
                              : Colors.grey.shade700,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          // Browse templates action
                        },
                        child: AppText(
                          "BROWSE TEMPLATES",
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: Colors.red,
                            fontWeight: FontWeight.w600,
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
      ),
    );
  }

  // Width / Height input
  Widget _buildSizeInput({
    required String title,
    required TextEditingController controller,
    required bool isDark,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(
          title,
          style: TextStyle(
            fontSize: AppFontSize.fontSize16,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : AppColors.appBlack,
          ),
        ),

        AppText(
          "Max 4000",
          style: TextStyle(
            fontSize: AppFontSize.fontSize14,
            fontWeight: FontWeight.w300,
            color: isDark ? Colors.white70 : AppColors.appBlack,
          ),
        ),

        SizedBox(height: 6.h),

        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          style: TextStyle(color: isDark ? Colors.white : Colors.black),
          cursorColor: Colors.red,
          decoration: InputDecoration(
            contentPadding: EdgeInsets.symmetric(
              horizontal: 14.w,
              vertical: 12.h,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12.r),
              borderSide: const BorderSide(color: Color(0xFFFFD5D8)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12.r),
              borderSide: const BorderSide(color: Color(0xFFFFD5D8)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12.r),
              borderSide: const BorderSide(color: Colors.red, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

/// Header background. The light gradient image would cover the dark scaffold,
/// so dark mode uses a dark gradient that fades into the scaffold colour.
Widget _createBackground(bool isDark, Color scaffoldColor) {
  if (isDark) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFF2A1A1C), scaffoldColor],
        ),
      ),
    );
  }
  return Image.asset(
    "assets/images/plan_gradient.png",
    fit: BoxFit.cover,
    alignment: Alignment.topCenter,
  );
}
// ───────────────────────── shimmer (no package) ─────────────────────────

/// Sweeps a light band over every shape inside [child].
class _Shimmer extends StatefulWidget {
  const _Shimmer({
    required this.child,
    required this.base,
    required this.highlight,
  });

  final Widget child;
  final Color base;
  final Color highlight;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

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
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [widget.base, widget.highlight, widget.base],
            stops: const [0.35, 0.5, 0.65],
            transform: _SlideGradient(_controller.value * 2 - 1),
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.percent);

  final double percent;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * percent, 0.0, 0.0);
}