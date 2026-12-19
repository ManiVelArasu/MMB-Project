import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/search_screen.dart';
import 'package:mmb_app/ui/screens/widget/comming_soon.dart';
import 'package:mmb_app/ui/screens/widget/theme_data_card.dart';
import 'package:mmb_app/ui/shimmer/app_loading.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';
import '../../Api Model/theme_screen_model.dart';
import '../../component/custom_searchbar.dart';
import '../../component/home_appbar.dart';
import '../../component/network_image.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/search_provider.dart';
import '../../network/provider/theme_screen_provider.dart';
import '../industry/widgets/scaffold_widget.dart';

class ThemesScreen extends StatefulWidget {
  const ThemesScreen({super.key});

  @override
  State<ThemesScreen> createState() => _ThemesScreenState();
}

class _ThemesScreenState extends State<ThemesScreen> {
  /// true: Brand Series "Coming soon" page kaattum, pazhaya screen hide.
  /// Thirumba kaata false-a maathu.
  static const bool _comingSoon = true;

  @override
  void initState() {
    super.initState();
    if (_comingSoon) return; // API call-um theva illa

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ThemesScreenProvider>().fetchPlans();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_comingSoon) {
      return const ComingSoonView(
        showProfile: true, // back icon-ku badhila profile icon
        title: 'BRAND SERIES',
        heading: 'A post series your customers wait for',
        subtitle:
        'Share tips, offers and stories in a matching set of posts that look like one story.',
        points: [
          'Ready series made for your industry',
          'Every post follows your brand colours and logo',
          'Download the whole set in one go',
        ],
      );
    }

    final size = MediaQuery.of(context).size;
    final themeProvider = context.watch<CustomThemeProvider>();
    final searchProvider = context.watch<SearchProvider>();
    final isDark = themeProvider.isDarkMode;

    return Consumer<ThemesScreenProvider>(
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
                  child: _themesBackground(
                    isDark,
                    Theme.of(context).scaffoldBackgroundColor,
                  ),
                ),
                SafeArea(child: _buildSkeleton(isDark, size)),
              ],
            ),
          );
        }

        if (provider.plansErrorMessage != null && provider.groups.isEmpty) {
          return Scaffold(
            extendBodyBehindAppBar: true,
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

        final groups = provider.groups;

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
                child: _themesBackground(
                  isDark,
                  Theme.of(context).scaffoldBackgroundColor,
                ),
              ),
              SafeArea(
                child: RefreshIndicator(
                  color: const Color(0xFFE53935),
                  onRefresh: () async {
                    await context.read<ThemesScreenProvider>().refresh();
                  },
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: size.width * .04,
                        vertical: 12.h,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AppText(
                            "Brand Series",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white : AppColors.appBlack,

                              fontSize: AppFontSize.fontSize22,
                            ),
                          ),

                          SizedBox(height: 2),

                          // DESCRIPTION
                          AppText(
                            "Create a consistent brand identity with\n"
                                "professionally designed template collections.",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: AppFontSize.fontSize18,
                              color: isDark
                                  ? Colors.white60
                                  : AppColors.lightTextGrey,
                              fontWeight: FontWeight.w400,
                            ),
                          ),

                          SizedBox(height: 4),

                          Column(
                            children: [
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  _brandBadge("2,500+ TEMPLATES", isDark),
                                  _brandBadge("50+ INDUSTRIES", isDark),
                                  _brandBadge("FULLY CUSTOMIZABLE", isDark),
                                  _brandBadge("INDUSTRY-SPECIFIC COLLECTIONS", isDark),
                                ],
                              ),
                            ],
                          ),

                          SizedBox(height: 10),
                          _buildSearchBar(context,searchProvider),

                          SizedBox(height: 20.h),
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: groups.length,
                            itemBuilder: (context, index) {
                              final group = groups[index];
                              return ThemeGroupSection(
                                group: group,
                                isDark: isDark,
                              );
                            },
                          ),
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

  Widget _skeletonSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ShimmerBox(width: 32.w, height: 32.h, radius: 8.r),
            SizedBox(width: 8.w),
            ShimmerBox(width: 140.w, height: 16.h, radius: 6.r),
            const Spacer(),
            ShimmerBox(width: 50.w, height: 12.h, radius: 6.r),
          ],
        ),
        SizedBox(height: 14.h),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: Row(
            children: List.generate(
              3,
                  (_) => Padding(
                padding: EdgeInsets.only(right: 12.w),
                child: SizedBox(
                  width: 150.w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerBox(width: 150.w, height: 150.h, radius: 12.r),
                      SizedBox(height: 8.h),
                      ShimmerBox(width: 100.w, height: 12.h, radius: 6.r),
                      SizedBox(height: 6.h),
                      ShimmerBox(width: 130.w, height: 10.h, radius: 5.r),
                      SizedBox(height: 6.h),
                      ShimmerBox(width: 90.w, height: 10.h, radius: 5.r),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: 24.h),
      ],
    );
  }

  /// Same layout as the loaded screen: title, description, badges, search
  /// bar and the series rows.
  Widget _buildSkeleton(bool isDark, Size size) {
    return AppShimmer(
      isDark: isDark,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: size.width * .04,
            vertical: 12.h,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: ShimmerBox(width: 150.w, height: 22.h, radius: 8.r)),
              SizedBox(height: 8.h),
              Center(child: ShimmerBox(width: 280.w, height: 14.h, radius: 6.r)),
              SizedBox(height: 6.h),
              Center(child: ShimmerBox(width: 240.w, height: 14.h, radius: 6.r)),
              SizedBox(height: 10.h),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: [
                  ShimmerBox(width: 110.w, height: 26.h, radius: 15),
                  ShimmerBox(width: 100.w, height: 26.h, radius: 15),
                  ShimmerBox(width: 130.w, height: 26.h, radius: 15),
                  ShimmerBox(width: 170.w, height: 26.h, radius: 15),
                ],
              ),
              SizedBox(height: 10.h),
              ShimmerBox(width: double.infinity, height: 44.h, radius: 12.r),
              SizedBox(height: 20.h),
              _skeletonSection(),
              _skeletonSection(),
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
              hintText: "Search Brand Series",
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
  Widget _brandBadge(String text, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF3A2022) : const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          color: AppColors.appRed,
          fontSize: AppFontSize.fontSize14,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }
}

class ThemeGroupSection extends StatelessWidget {
  final ThemeItem group;
  final bool isDark;

  const ThemeGroupSection({
    super.key,
    required this.group,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    String? iconUrl = group.iconS3Key;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              height: 32.h,
              width: 32.w,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8.r),
                child: NetworkAssetImage(
                  url: "${ApiEndpoints.cdnImageUrl}/${iconUrl ?? ''}",
                  fit: BoxFit.cover,
                  errorWidget: const Icon(
                    Icons.category,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

            SizedBox(width: 8.w),

            Expanded(
              child: AppText(
                group.name ?? "",
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontSize: AppFontSize.fontSize18,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),

            GestureDetector(
              onTap: () {
                Navigator.pushNamed(
                  context,
                  "/ThemeDetailScreen",
                  arguments: group,
                );
              },
              child: AppText(
                "VIEW ALL",
                style: TextStyle(
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),

        SizedBox(height: 14.h),

        group.variants.isEmpty
            ? Padding(
          padding: EdgeInsets.symmetric(vertical: 20.h),
          child: Center(
            child: AppText(
              "Variants for this series are on their way.",
              style: TextStyle(
                color: isDark
                    ? Colors.grey.shade400
                    : Colors.grey.shade600,
                fontSize: AppFontSize.fontSize14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        )
            : SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: group.variants.map((variant) {
              final thumbnailKey = variant.thumbnailS3Key;

              final thumbnail =
              thumbnailKey != null && thumbnailKey.isNotEmpty
                  ? "${ApiEndpoints.cdnImageUrl}/$thumbnailKey"
                  : null;

              return Padding(
                padding: EdgeInsets.only(right: 12.w),
                child: SizedBox(
                  width: 150.w,
                  child: BrandSeriesCard(
                    thumbnail: thumbnail,
                    title: variant.name ?? "Theme",
                    description:
                    "${variant.businessCategories.length} Ready-to-Use Templates.",
                    perfectFor: variant.businessCategories
                        .map(
                          (category) => category.name?.isNotEmpty == true
                          ? category.name!
                          : variant.description ?? '',
                    )
                        .where((slug) => slug.isNotEmpty)
                        .join(", "),
                    isLocked: false,
                    isDark: isDark,
                    onTap: variant.uid != null
                        ? () {
                      Navigator.pushNamed(
                        context,
                        "/ThemeSingleitemViewScreen",
                        arguments: variant.uid,
                      );
                    }
                        : null,
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        SizedBox(height: 24.h),
      ],
    );
  }
}

/// Header background. The light gradient image would cover the dark scaffold,
/// so dark mode uses a dark gradient that fades into the scaffold colour.
Widget _themesBackground(bool isDark, Color scaffoldColor) {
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