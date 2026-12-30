import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/ui/industry/widgets/category_refresh.dart';
import 'package:mmb_app/network/provider/search_provider.dart';
import 'package:mmb_app/ui/industry/widgets/zone_frame.dart';
import 'package:mmb_app/ui/screens/video_widget/video_widget.dart';
import 'package:mmb_app/ui/screens/widget/download.dart';
import 'package:mmb_app/ui/screens/widget/dwonload_widget.dart';
import 'package:mmb_app/ui/screens/widget/landscape_widget.dart';
import 'package:mmb_app/ui/screens/widget/template_popup.dart';
import 'package:mmb_app/ui/screens/widget/template_single_view_sheet.dart';
import 'package:mmb_app/ui/screens/widget/whatsapp_share.dart';
import 'package:mmb_app/widgets/button_widget.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../Api Model/Template_model.dart';
import '../../Api Model/special_days.dart';
import '../../component/custom_searchbar.dart';
import '../../component/custom_widget.dart';
import '../../component/home_appbar.dart';
import '../../core/api/api_endpoints.dart';
import '../../model/my_space_model.dart';
import '../../network/provider/bottom_provider.dart';
import '../../network/provider/common_provider.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/favorite_provider.dart';
import '../../network/provider/home_screen_provider.dart';
import '../../network/provider/plan_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../utils/theme/app.fonts.dart';
import '../industry/widgets/scaffold_widget.dart';
import '../shimmer/app_loading.dart';
import '../shimmer/home_shimmer.dart';

const _kRed = Color(0xFFE53935);

/// Landscape: widest a "single big card" (My Zone, banners, search bar) may be.
/// Portrait is not limited.
const double _kLandscapeZoneWidth = 375;
const double _kLandscapeBannerWidth = 560;
const double _kLandscapeSearchWidth = 560;

/// Same tiled "make my brand" watermark the editor puts on locked templates
/// (listed in pubspec.yaml).
const String _kWatermarkAsset = 'assets/images/watermark.png';

/// Index of the My Zone page that carries the watermark while it is being
/// captured for download (null = nothing on screen).
final ValueNotifier<int?> _zoneWatermarkPage = ValueNotifier<int?>(null);

/// Current page of a PageController, safe when the controller briefly has
/// 0 or 2+ PageViews attached (`controller.page` asserts in that case).
int _safePage(PageController controller, int itemCount) {
  if (itemCount <= 0 || !controller.hasClients) return 0;
  final position = controller.positions.last;
  double page = controller.initialPage.toDouble();
  if (position.hasPixels && position.hasViewportDimension) {
    final extent = position.viewportDimension * controller.viewportFraction;
    if (extent > 0) page = position.pixels / extent;
  }
  return page.round().clamp(0, itemCount - 1);
}

/// Builds a full image URL from an S3 key (http urls are returned as is).
String _cdnUrl(String? key) {
  final k = key?.trim() ?? '';
  if (k.isEmpty) return '';
  if (k.startsWith('http://') || k.startsWith('https://')) return k;
  return '${ApiEndpoints.cdnImageUrl}/$k';
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // HomeScreenProvider is created once by CustomBottomNavScreen.
    // LandscapeScale: in landscape .w / .h / .sp use one scale, so every
    // card keeps its portrait proportions. In portrait it restores the
    // normal scale (needed after a rotation).
    return const LandscapeScale(
      child: _HomeRefreshOnReturn(child: _HomeScreenView()),
    );
  }
}

/// The home data (templates + their `is_locked` flag) is loaded once and then
/// kept for the whole app session, so after the user buys a plan (My Plan,
/// banner, upgrade dialog ...) the crowns / upgrade dialog stayed as before
/// until the app was closed. This wrapper reloads the home data whenever the
/// user comes back to the Home tab or back to the app.
class _HomeRefreshOnReturn extends StatefulWidget {
  final Widget child;

  const _HomeRefreshOnReturn({required this.child});

  @override
  State<_HomeRefreshOnReturn> createState() => _HomeRefreshOnReturnState();
}

class _HomeRefreshOnReturnState extends State<_HomeRefreshOnReturn>
    with WidgetsBindingObserver {
  BottomNavProvider? _nav;
  int? _lastTab;
  DateTime _lastRefresh = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CategoryRefresh.instance.addListener(_onCategoryRefresh);
  }

  /// Business category changed: HomeScreenProvider reloads the data, here we
  /// only tell the user about it.
  void _onCategoryRefresh() {
    if (!mounted) return;
    // Root overlay: the toast is seen even when another screen is on top.
    AppToast.showOn(
      Overlay.of(context, rootOverlay: true),
      'Your category update is in progress...',
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nav = context.read<BottomNavProvider>();
    if (!identical(nav, _nav)) {
      _nav?.removeListener(_onTabChanged);
      _nav = nav;
      _lastTab = _tabIndex(nav);
      nav.addListener(_onTabChanged);
    }
  }

  @override
  void dispose() {
    _nav?.removeListener(_onTabChanged);
    CategoryRefresh.instance.removeListener(_onCategoryRefresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Current bottom tab (read defensively: the getter name is not known here).
  /// TODO: expose a real `currentIndex` getter on BottomNavProvider and
  /// replace this with `nav.currentIndex`.
  int? _tabIndex(BottomNavProvider p) {
    final dynamic d = p;
    for (final read in <dynamic Function()>[
          () => d.currentIndex,
          () => d.selectedIndex,
          () => d.index,
    ]) {
      try {
        final v = read();
        if (v is int) return v;
      } catch (_) {}
    }
    return null;
  }

  void _onTabChanged() {
    final nav = _nav;
    if (nav == null) return;
    final tab = _tabIndex(nav);
    // Unknown tab index: do not refresh on every tab change.
    // (Returning from the background is handled by the lifecycle observer.)
    final cameBackToHome = tab == 0 && _lastTab != 0;
    _lastTab = tab;
    if (cameBackToHome) _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    final now = DateTime.now();
    // Several triggers can fire together: reload only once.
    if (now.difference(_lastRefresh) < const Duration(seconds: 2)) return;
    _lastRefresh = now;
    try {
      context.read<HomeScreenProvider>().refreshHomeScreen();
    } catch (e) {
      debugPrint('Home refresh failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Reloads the home data (fresh `is_locked` of every template).
void _reloadHome(BuildContext context) {
  if (!context.mounted) return;
  try {
    context.read<HomeScreenProvider>().refreshHomeScreen();
  } catch (e) {
    debugPrint('Home refresh failed: $e');
  }
}

class _LeadBanner {
  final String title;
  final String description;
  final String button;
  final VoidCallback onTap;
  final List<Color> gradient;
  final Color titleColor;
  final Color descriptionColor;

  const _LeadBanner({
    required this.title,
    required this.description,
    required this.button,
    required this.onTap,
    required this.gradient,
    required this.titleColor,
    required this.descriptionColor,
  });
}

class _HomeScreenView extends StatelessWidget {
  const _HomeScreenView();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bool isLandscape = size.width > size.height;
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;
    final commonProvider = context.watch<CommonProvider>();
    final homeProvider = context.watch<HomeScreenProvider>();
    final searchProvider = context.watch<SearchProvider>();
    final me = commonProvider.me;

    if (homeProvider.isInitialLoading) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
        appBar: const HomeCustomAppBar(),
        body: SafeArea(child: HomeShimmer(isDark: isDark)),
      );
    }

    final bool showBrandSections = me?.data.accountType != 'personal';

    // My Zone: data irundha (illa load aagumbodhu) mattum theriyum.
    final bool hasZoneData = homeProvider.zoneTemplates.isNotEmpty;
    final bool showMyZone =
        homeProvider.isLoadingZoneTemplates || hasZoneData;

    return CommonScaffold(
      isDarkMode: isDark,
      extendBodyBehindAppBar: true,
      appBar: const HomeCustomAppBar(),
      body: Stack(
        children: [
          if (!isDark)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 300.h,
              child: Image.asset(
                'assets/images/plan_gradient.png',
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
              ),
            ),
          SafeArea(
            child: RefreshIndicator(
              color: _kRed,
              onRefresh: () async {
                await context.read<HomeScreenProvider>().refreshHomeScreen();
              },
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: size.width * 0.04,
                    vertical: size.height * 0.015,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSearchBar(context, searchProvider, isLandscape),
                      SizedBox(height: 20.h),

                      _buildSectionHeader(
                        title: 'My Space',
                        iconAsset: 'assets/images/myzone.png',
                        isDark: isDark,
                      ),
                      SizedBox(height: 12.h),
                      _buildMySpaceList(
                        homeProvider,
                        isDark,
                            (item) => _onMySpaceTap(context, homeProvider, item),
                      ),
                      SizedBox(height: 20.h),

                      _buildSpecialDaysHeader(context, isDark),
                      SizedBox(height: 12.h),
                      _buildSpecialDaysCalendar(context, homeProvider),
                      SizedBox(height: 12.h),

                      // ---------- MY ZONE ----------
                      if (showMyZone) ...[
                        _buildMyZoneHeader(isDark),
                        SizedBox(height: 12.h),
                        // Landscape: keep the My Zone card as wide as in
                        // portrait (it is a post image, not a banner).
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: isLandscape
                                  ? _kLandscapeZoneWidth.w
                                  : double.infinity,
                            ),
                            child: Column(
                              children: [
                                _buildMyZoneSlider(homeProvider, isDark),
                                _buildMyZoneDots(homeProvider, isDark),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: 24.h),

                        // Frame bar + edit / share buttons
                        if (hasZoneData) ...[
                          _buildMyFrameHeader(isDark, context),
                          SizedBox(height: 16.h),
                        ],
                      ] else
                        SizedBox(height: 12.h),
                      // ---------- MY ZONE END ----------

                      _buildLeadBannerSlider(
                        homeProvider,
                        context,
                        isLandscape,
                      ),
                      SizedBox(height: 20.h),

                      if (showBrandSections) ...[
                        // Hidden when the My Brand API returned no templates.
                        if (homeProvider.showMyBrandPosts)
                          ..._buildBrandPosts(context, homeProvider, isDark),
                        // Hidden when the video API returned no videos.
                        if (homeProvider.showMyBrandVideoPosts)
                          ..._buildBrandVideoPosts(
                            context,
                            homeProvider,
                            isDark,
                          ),
                      ],

                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: homeProvider.templateCategories.length,
                        itemBuilder: (context, index) => _buildCategorySection(
                          context,
                          homeProvider,
                          index,
                          isDark,
                        ),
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
  }

  // =====================================================================
  // SEARCH + MY SPACE
  // =====================================================================

  Widget _buildSearchBar(
      BuildContext context,
      SearchProvider searchProvider,
      bool isLandscape,
      ) {
    // Hero removed: search screen-la duplicate FAB hero tag error vandhu
    // home search bar hidden-a nikkuthu.
    final bar = Material(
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
    );

    // Landscape: a search bar across the whole wide screen looks stretched.
    // Same tree in both orientations (no state is lost on rotation).
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isLandscape ? _kLandscapeSearchWidth : double.infinity,
        ),
        child: bar,
      ),
    );
  }

  void _onMySpaceTap(
      BuildContext context,
      HomeScreenProvider provider,
      MySpaceModel item,
      ) {
    switch (item.title) {
      case 'CREATE NEW':
        context.read<BottomNavProvider>().updateIndex(0);
        break;
      case 'FOR YOU':
        provider.setSelectedMySpace('FOR YOU');
        break;
      case 'FESTIVAL':
        Navigator.pushNamed(
          context,
          '/TemplateListScreen',
          arguments: {'type': 'holiday', 'range': 'year'},
        );
        break;
      case 'MY BRAND':
        context.read<BottomNavProvider>().updateIndex(4);
        break;
      case 'BRAND SERIES':
        context.read<BottomNavProvider>().updateIndex(1);
        break;
      case 'BRAND FRAMES':
        Navigator.pushNamed(context, '/BusinessFrameScreen');
        break;
      case 'AI HUB':
        Navigator.pushNamed(context, '/ExploreAiToolScreen');
        break;
    }
  }

  Widget _buildMySpaceList(
      HomeScreenProvider provider,
      bool isDark,
      void Function(MySpaceModel item) onTap,
      ) {
    return SizedBox(
      height: 100.h,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: provider.mySpaceList.length,
        physics: const BouncingScrollPhysics(),
        itemBuilder: (context, index) {
          final item = provider.mySpaceList[index];
          final isSelected = provider.selectedMySpace == item.title;

          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            width: isSelected ? 104.w : 100.w,
            height: isSelected ? 96.h : 90.h,
            margin: EdgeInsets.only(
              right: 12.w,
              top: isSelected ? 0 : 5.h,
              bottom: isSelected ? 0 : 5.h,
            ),
            child: InkWell(
              onTap: () => onTap(item),
              borderRadius: BorderRadius.circular(20.r),
              child: Container(
                padding: EdgeInsets.all(isSelected ? 8.r : 10.r),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      item.gradientColors.last.withValues(alpha: 0.1),
                      item.gradientColors.last.withValues(alpha: 0.25),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20.r),
                  border: isSelected
                      ? Border.all(color: Colors.black, width: 2)
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      item.icon,
                      height: isSelected ? 38.h : 36.h,
                      width: isSelected ? 38.w : 36.w,
                      fit: BoxFit.contain,
                    ),
                    SizedBox(height: 6.h),
                    AppText(
                      item.title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: AppFontSize.fontSize10,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // =====================================================================
  // SECTION HEADERS
  // =====================================================================

  Widget _buildSectionHeader({
    required String title,
    required String iconAsset,
    bool hasViewAll = false,
    required bool isDark,
    VoidCallback? onViewAll,
  }) {
    final icon = iconAsset.trim();
    final isNetwork = icon.startsWith('http://') || icon.startsWith('https://');
    final isSvg = icon.toLowerCase().endsWith('.svg');

    Widget iconWidget;
    if (icon.isEmpty) {
      iconWidget = _buildDefaultCategoryIcon(isDark);
    } else if (isNetwork && isSvg) {
      iconWidget = SvgPicture.network(
        icon,
        width: 32.w,
        height: 32.w,
        fit: BoxFit.cover,
        placeholderBuilder: (_) => _buildDefaultCategoryIcon(isDark),
      );
    } else if (isNetwork) {
      iconWidget = CachedNetworkImage(
        imageUrl: icon,
        width: 32.w,
        height: 32.w,
        fit: BoxFit.cover,
        placeholder: (_, __) => _buildDefaultCategoryIcon(isDark),
        errorWidget: (_, __, ___) => _buildDefaultCategoryIcon(isDark),
      );
    } else if (isSvg) {
      iconWidget = SvgPicture.asset(
        icon,
        width: 32.w,
        height: 32.w,
        fit: BoxFit.cover,
      );
    } else {
      iconWidget = Image.asset(
        icon,
        width: 32.w,
        height: 32.w,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildDefaultCategoryIcon(isDark),
      );
    }

    return Row(
      children: [
        SizedBox(
          width: 32.w,
          height: 32.w,
          child: ClipOval(child: iconWidget),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: AppText(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isDark ? Colors.white : AppColors.darkBlack,
              fontSize: AppFontSize.fontSize18,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        if (hasViewAll) _buildViewAll(isDark, onViewAll),
      ],
    );
  }

  Widget _buildViewAll(bool isDark, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 4.w),
        child: AppText(
          'VIEW ALL',
          style: TextStyle(
            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
            fontSize: AppFontSize.fontSize12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildDefaultCategoryIcon(bool isDark) {
    return Container(
      width: 32.w,
      height: 32.w,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2A1A1C) : const Color(0xFFFFECEE),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.flash_on, color: _kRed, size: 18.sp),
    );
  }

  Widget _buildSpecialDaysHeader(BuildContext context, bool isDark) {
    return Row(
      children: [
        Image.asset('assets/images/calendar.png', height: 32.h, width: 32.w),
        SizedBox(width: 8.w),
        AppText(
          'Special Days',
          style: TextStyle(
            color: isDark ? Colors.white : AppColors.darkBlack,
            fontSize: AppFontSize.fontSize18,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Spacer(),
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18.r),
            onTap: () => Navigator.pushNamed(context, '/SpecialDaysScreen'),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 5.h),
              child: AppText(
                'VIEW ALL',
                style: TextStyle(
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMyZoneHeader(bool isDark) {
    return Row(
      children: [
        Image.asset('assets/images/myzone.png', height: 32.h, width: 32.w),
        SizedBox(width: 8.w),
        AppText(
          'My Zone',
          style: TextStyle(
            color: isDark ? Colors.white : AppColors.darkBlack,
            fontSize: AppFontSize.fontSize18,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // =====================================================================
  // SPECIAL DAYS
  // =====================================================================

  Widget _buildSpecialDaysCalendar(
      BuildContext context,
      HomeScreenProvider provider,
      ) {
    final dates = provider.availableDates;
    final selected = provider.selectedSpecialDate;
    final month =
        (selected ?? provider.specialDaysRange?.from ?? DateTime.now()).month;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDateContainer(provider, dates, selected, month),
        SizedBox(height: 12.h),
        if (provider.isLoadingSpecialDays)
          _buildRowShimmer(
            isDark: context.read<CustomThemeProvider>().isDarkMode,
            height: 180.h,
            itemWidth: 145.w,
          )
        else
          _buildSpecialDaysApiList(context, provider),
      ],
    );
  }

  /// Horizontal shimmer cards for a section that is waiting for its API.
  Widget _buildRowShimmer({
    required bool isDark,
    required double height,
    required double itemWidth,
  }) {
    return AppShimmer(
      isDark: isDark,
      child: SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 3,
          separatorBuilder: (_, __) => SizedBox(width: 12.w),
          itemBuilder: (_, __) => ShimmerBox(width: itemWidth, radius: 16.r),
        ),
      ),
    );
  }

  Widget _miniLoader() {
    return const Center(
      child: SizedBox(
        height: 22,
        width: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }

  Widget _buildDateContainer(
      HomeScreenProvider provider,
      List<DateTime> dates,
      DateTime? selected,
      int month,
      ) {
    return Container(
      height: 40.h,
      decoration: BoxDecoration(
        color: const Color(0xFFFFE5E5),
        borderRadius: BorderRadius.circular(15.r),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Container(
            width: 62.w,
            height: double.infinity,
            color: const Color(0xFFF51B23),
            alignment: Alignment.center,
            child: AppText(
              _monthName(month),
              style: TextStyle(
                color: Colors.white,
                fontSize: AppFontSize.fontSize16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          Expanded(
            child: dates.isEmpty
                ? Center(
              child: AppText(
                'No special days this month',
                style: TextStyle(
                  fontSize: AppFontSize.fontSize12,
                  fontWeight: FontWeight.w600,
                  color: Colors.black54,
                ),
              ),
            )
                : _SpecialDateStrip(
              dates: dates,
              selected: selected,
              onSelected: provider.setSelectedDate,
            ),
          ),
        ],
      ),
    );
  }

  String _monthName(int month) {
    const months = [
      'Jan',
      'Feb',
      'March',
      'April',
      'May',
      'June',
      'July',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    if (month < 1 || month > 12) return '';
    return months[month - 1];
  }

  Widget _buildSpecialDaysApiList(
      BuildContext context,
      HomeScreenProvider provider,
      ) {
    final List<Widget> cards = [];
    final Set<String> addedKeys = {};

    for (final event in provider.specialDays) {
      // No templates -> don't show this event at all.
      if (event.templates.isEmpty) continue;

      for (final template in event.templates) {
        final uid = template.uid?.trim() ?? '';
        final uniqueKey = uid.isNotEmpty
            ? uid
            : '${template.id ?? ''}_${template.name ?? ''}';

        if (addedKeys.add(uniqueKey)) {
          cards.add(_buildSpecialDayTemplateCard(context, template));
        }
      }
    }

    if (cards.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(left: 4.w, top: 2.h),
        child: Center(
          child: AppText(
            'No special days for this date',
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 180.h,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.only(left: 2.w, right: 12.w),
        itemCount: cards.length,
        separatorBuilder: (_, __) => SizedBox(width: 12.w),
        itemBuilder: (context, index) => cards[index],
      ),
    );
  }

  /// Event without templates: thumbnail only.
  Widget _buildSpecialDayEventCard(
      BuildContext context,
      SpecialDaysList event,
      ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => AppToast.show(context, 'Templates coming soon'),
      child: Container(
        width: 145.w,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: Colors.grey.shade200, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: CachedNetworkImage(
          imageUrl: _cdnUrl(event.thumbnailS3Key),
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          placeholder: (_, __) => _imageShimmer(),
          errorWidget: (_, __, ___) => _specialDayPlaceholder(),
        ),
      ),
    );
  }

  Widget _buildSpecialDayTemplateCard(BuildContext context, Template template) {
    final imageUrl = _cdnUrl(template.thumbnailS3Key);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _customizeTemplate(context, template),
      child: Container(
        width: 145.w,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: Colors.grey.shade200, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: imageUrl.isEmpty
                  ? _specialDayPlaceholder()
                  : CachedNetworkImage(
                imageUrl: imageUrl,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(
                  color: Colors.grey.shade100,
                  child: _miniLoader(),
                ),
                errorWidget: (_, __, ___) => _specialDayPlaceholder(),
              ),
            ),
            _buildCardTopBar(context, template),
          ],
        ),
      ),
    );
  }

  Widget _specialDayPlaceholder() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: const Color(0xFFFFE5E5),
      child: const Center(
        child: Icon(Icons.image_outlined, color: _kRed, size: 35),
      ),
    );
  }

  // =====================================================================
  // CARD TOP BAR  (crown + favorite / customize popup, shared by cards)
  // =====================================================================

  Widget _buildCardTopBar(BuildContext context, dynamic template) {
    final locked = (template.isLocked as bool?) ?? false;
    final familyUid = (template.familyUid as String?)?.trim() ?? '';

    return Positioned(
      top: 5.h,
      left: 5.w,
      right: 5.w,
      child: SizedBox(
        height: 38.h,
        child: Row(
          mainAxisSize: MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (locked)
              SizedBox(
                width: 24.w,
                height: 28.h,
                child: Image.asset(
                  'assets/images/crown.png',
                  fit: BoxFit.contain,
                ),
              )
            else
              SizedBox(width: 24.w, height: 28.h),

            Flexible(
              child: Align(
                alignment: Alignment.topRight,
                child: SizedBox(
                  width: 38.w,
                  height: 25.h,
                  child: TemplateActionPopup(
                    // TODO: pass the real favorite state of this template
                    // (e.g. from FavoriteProvider) instead of a constant.
                    isFavorite: true,
                    showDownload: false,
                    showDelete: false,
                    onCustomize: () => _customizeTemplate(context, template),
                    onDownload: () => _downloadTemplate(template),
                    onFavorite: () => _toggleFavorite(context, familyUid),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleFavorite(BuildContext context, String familyUid) async {
    if (familyUid.isEmpty) return;

    final ok = await context.read<FavoriteProvider>().toggle(
      familyUid,
      context,
    );

    if (!ok && context.mounted) {
      AppToast.show(
        context,
        'Something went wrong. Try again.',
        type: ToastType.error,
      );
    }
  }

  Future<void> _downloadTemplate(dynamic template) async {
    final url = _cdnUrl(template.thumbnailS3Key as String?);
    if (url.isEmpty) return;
    await downloadThumbnail(url);
  }

  /// Opens the quick view sheet (premium templates show the upgrade dialog).
  /// The editor is opened from this sheet.
  void _customizeTemplate(BuildContext context, dynamic template) {
    final uid = (template.uid as String?)?.trim() ?? '';
    if (uid.isEmpty) {
      _showUidMissing(context);
      return;
    }

    int? categoryId;
    try {
      final dynamic raw = template.categoryId;
      categoryId = raw is int ? raw : int.tryParse('$raw');
    } catch (_) {
      categoryId = null;
    }

    TemplateQuickViewSheet.show(
      context,
      templateUid: uid,
      categoryId: categoryId,
    );
  }

  void _showUidMissing(BuildContext context) {
    AppToast.show(context, 'Template UID not available', type: ToastType.error);
  }

  // =====================================================================
  // MY BRAND POSTS / VIDEO POSTS
  // =====================================================================

  List<Widget> _buildBrandPosts(
      BuildContext context,
      HomeScreenProvider provider,
      bool isDark,
      ) {
    return [
      _buildSectionHeader(
        title: 'My Brand Posts',
        iconAsset: 'assets/images/my_brand_posts.png',
        hasViewAll: true,
        isDark: isDark,
        onViewAll: () => _openBrowse(context, provider, video: false),
      ),
      SizedBox(height: 12.h),
      _buildKeywordChips(provider, isDark),
      SizedBox(height: 16.h),
      SizedBox(
        height: 190.h,
        child: _buildPopularTemplates(context, provider, isDark),
      ),
      SizedBox(height: 12.h),
    ];
  }

  /// VIEW ALL of "My Brand Posts" / "My Brand Video Posts": opens Browse with
  /// the selected tag of that section (video -> VIDEO tab).
  void _openBrowse(
      BuildContext context,
      HomeScreenProvider provider, {
        required bool video,
      }) {
    final tag =
        (video ? provider.selectedVideoKeyword : provider.selectedKeyword)
            ?.trim() ??
            '';

    // Name of the selected chip (the chip is selected by slug).
    var label = '';
    for (final k in provider.keyWords) {
      final name = (k.name?.trim() ?? '');
      if (tag.isNotEmpty && (_keywordSlug(k) == tag || name == tag)) {
        label = name;
        break;
      }
    }

    // Business (industry) category: lets Browse load all of its
    // templates when no tag is selected.
    var categorySlug = '';
    try {
      final dynamic common = provider.provider;
      final cat = common.business?.businessCategory;
      categorySlug = ((cat?.parent?.slug ?? cat?.slug ?? ''))
          .toString()
          .trim();
    } catch (_) {}

    Navigator.pushNamed(
      context,
      '/BrowseTemplatesScreen',
      arguments: {
        if (tag.isNotEmpty) 'tag': tag,
        if (tag.isNotEmpty && label.isNotEmpty) 'tagLabel': label,
        if (categorySlug.isNotEmpty) 'slug': categorySlug,
        if (video) 'type': 'video',
      },
    );
  }

  List<Widget> _buildBrandVideoPosts(
      BuildContext context,
      HomeScreenProvider provider,
      bool isDark,
      ) {
    return [
      _buildSectionHeader(
        title: 'My Brand Video Posts',
        iconAsset: 'assets/images/my_brand_posts.png',
        hasViewAll: true,
        isDark: isDark,
        onViewAll: () => _openBrowse(context, provider, video: true),
      ),
      SizedBox(height: 12.h),
      _buildKeywordChips(provider, isDark, video: true),
      SizedBox(height: 16.h),
      _buildVideoRow(provider, isDark),
      SizedBox(height: 12.h),
    ];
  }

  Widget _buildVideoRow(HomeScreenProvider provider, bool isDark) {
    if (provider.isLoadingVideoTemplates) {
      return _buildRowShimmer(isDark: isDark, height: 190.h, itemWidth: 145.w);
    }

    // Only 4 videos on Home.
    final videos = provider.videoTemplates.take(4).toList();
    if (videos.isEmpty) {
      return SizedBox(
        height: 110.h,
        child: Center(
          child: AppText(
            'No videos available',
            style: TextStyle(
              color: isDark ? Colors.white54 : Colors.black45,
              fontSize: 13.sp,
            ),
          ),
        ),
      );
    }

    // Horizontal scroll (same size as the My Brand Posts cards).
    return SizedBox(
      height: 190.h,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 4.w),
        itemCount: videos.length,
        separatorBuilder: (_, __) => SizedBox(width: 0.5.w),
        itemBuilder: (context, index) {
          final video = videos[index];
          // Same card as every other template (thumbnail, crown, popup,
          // tap -> quick view sheet -> editor) + a Video badge.
          return SizedBox(
            width: 145.w,
            child: Stack(
              children: [
                Positioned.fill(
                  child: _buildApiTemplateCard(context, video, isDark),
                ),
                // "Video" badge, bottom left.
                Positioned(
                  left: 8.w,
                  bottom: 8.h,
                  child: IgnorePointer(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10.w,
                        vertical: 5.h,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(20.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 14.sp,
                          ),
                          SizedBox(width: 4.w),
                          AppText(
                            'Video',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: AppFontSize.fontSize12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Industry slug of the user's business (parent of the business category).
  String _businessIndustrySlug(BuildContext context) {
    try {
      final dynamic common = context.read<CommonProvider>();
      final cat = common.business?.businessCategory;
      return ((cat?.parent?.slug ?? cat?.slug ?? '')).toString().trim();
    } catch (_) {
      return '';
    }
  }

  /// Slug of a keyword chip (falls back to the name when it has no slug).
  /// Read defensively: the keyword model may name the field differently.
  String _keywordSlug(dynamic keyword) {
    for (final read in <dynamic Function()>[
          () => keyword.slug,
          () => keyword.name,
    ]) {
      try {
        final v = read()?.toString().trim() ?? '';
        if (v.isNotEmpty) return v;
      } catch (_) {}
    }
    return '';
  }

  /// [video] = true: chips of the "My Brand Video Posts" section (own
  /// selected tag, own list of tags that have videos).
  Widget _buildKeywordChips(
      HomeScreenProvider provider,
      bool isDark, {
        bool video = false,
      }) {
    final current =
        (video ? provider.selectedVideoKeyword : provider.selectedKeyword)
            ?.trim() ??
            '';
    // Only the tags that have templates (the selected chip always stays).
    final keywords =
    video ? provider.visibleVideoKeyWords : provider.visibleKeyWords;

    // Every tag is empty -> no chips row, no empty gap.
    if (keywords.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 38.h,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.only(right: 8.w),
        itemCount: keywords.length,
        itemBuilder: (context, index) {
          final item = keywords[index];
          final label = item.name?.trim() ?? '';
          final slug = _keywordSlug(item);
          if (label.isEmpty || slug.isEmpty) return const SizedBox.shrink();

          // The API gets the slug. A chip that was selected by name (default
          // selection) is still recognised as selected.
          final selected =
              current.isNotEmpty && (current == slug || current == label);

          return Padding(
            padding: EdgeInsets.only(right: 8.w),
            child: InkWell(
              borderRadius: BorderRadius.circular(20.r),
              // Tap a chip -> templates of that slug.
              // Tap the selected chip again -> deselect (no keyword).
              onTap: () {
                final next = selected ? '' : slug;
                if (video) {
                  provider.fetchVideoTemplates(keyword: next);
                } else {
                  provider.fetchTemplatesByPopular(keyword: next);
                }
              },
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFFFFECEE)
                      : isDark
                      ? const Color(0xFF1E1E1E)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(20.r),
                  border: Border.all(
                    color: selected
                        ? Colors.red
                        : isDark
                        ? Colors.grey.shade800
                        : Colors.grey.shade300,
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(
                      label,
                      style: TextStyle(
                        color: selected
                            ? Colors.red
                            : isDark
                            ? Colors.white70
                            : Colors.black87,
                        fontSize: AppFontSize.fontSize14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    // close icon = tap to deselect
                    if (selected) ...[
                      SizedBox(width: 6.w),
                      Icon(Icons.close_rounded, size: 16.sp, color: Colors.red),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
  Widget _buildPopularTemplates(
      BuildContext context,
      HomeScreenProvider provider,
      bool isDark,
      ) {
    if (provider.isLoadingPopularTemplates) {
      return _buildRowShimmer(isDark: isDark, height: 190.h, itemWidth: 145.w);
    }

    if (provider.popularTemplates.isEmpty) {
      return Center(
        child: AppText(
          'No templates available',
          style: TextStyle(
            color: isDark ? Colors.white54 : Colors.black45,
            fontSize: 13.sp,
          ),
        ),
      );
    }

    // Only 4 templates on Home; VIEW ALL shows the rest.
    final templates = provider.popularTemplates.take(4).toList();

    return ListView.builder(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 4.w),
      itemCount: templates.length,
      itemBuilder: (context, index) {
        final item = templates[index];
        final imageUrl = _cdnUrl(item.thumbnailS3Key);

        return Padding(
          padding: EdgeInsets.only(right: 12.w),
          child: InkWell(
            onTap: () => _customizeTemplate(context, item),
            borderRadius: BorderRadius.circular(20.r),
            child: Container(
              width: 145.w,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20.r),
                color: isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade100,
                border: Border.all(
                  color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                ),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20.r),
                      child: imageUrl.isEmpty
                          ? const Center(
                        child: Icon(Icons.image_outlined, color: Colors.grey),
                      )
                          : buildProfileImage(imageUrl),
                    ),
                  ),
                  // Locked (premium) template -> crown icon
                  if ((item.isLocked as bool?) ?? false)
                    Positioned(
                      top: 5.h,
                      left: 5.w,
                      child: SizedBox(
                        width: 24.w,
                        height: 28.h,
                        child: Image.asset(
                          'assets/images/crown.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // =====================================================================
  // CATEGORY SECTIONS
  // =====================================================================

  Widget _buildCategorySection(
      BuildContext context,
      HomeScreenProvider provider,
      int index,
      bool isDark,
      ) {
    final category = provider.templateCategories[index];
    final name = category.name?.trim() ?? '';
    final lower = name.toLowerCase();
    final slug = category.slug?.trim() ?? '';

    final bool isSpecial =
        lower == 'celebrate moments' ||
            lower == 'devotional/daily posts' ||
            lower == 'devotional / daily posts';

    if (isSpecial) {
      if (category.children.isEmpty) return const SizedBox.shrink();
      return _buildSpecialCategory(
        context,
        name: name,
        isCelebrate: lower == 'celebrate moments',
        children: category.children,
        isDark: isDark,
      );
    }

    if (slug.isEmpty) return const SizedBox.shrink();

    final templates = provider.templatesForCategory(slug);
    final isLoading = provider.isTemplateLoading(slug);
    final bool isYoutube =
        slug.toLowerCase() == 'youtube-thumbnails' ||
            lower == 'youtube thumbnails';

    // YouTube Thumbnails: nothing to show -> hide the whole section
    // (header and empty message too).
    if (isYoutube && !isLoading && templates.isEmpty) {
      return const SizedBox.shrink();
    }

    Widget content;
    if (isLoading) {
      content = AppShimmer(
        isDark: isDark,
        child: SizedBox(
          height: isYoutube ? 175.h : 165.h,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 3,
            separatorBuilder: (_, __) => SizedBox(width: 12.w),
            itemBuilder: (_, __) =>
                ShimmerBox(width: isYoutube ? 220.w : 145.w, radius: 16.r),
          ),
        ),
      );
    } else if (templates.isEmpty) {
      content = SizedBox(
        height: isYoutube ? 250.h : 110.h,
        child: Center(
          child: AppText(
            'No templates available',
            style: TextStyle(
              color: isDark ? Colors.white54 : Colors.black45,
              fontSize: 13.sp,
            ),
          ),
        ),
      );
    } else if (isYoutube) {
      content = _buildYoutubeGrid(context, templates, isDark);
    } else {
      content = SizedBox(
        height: 165.h,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: templates.length,
          separatorBuilder: (_, __) => SizedBox(width: 0.5.w),
          itemBuilder: (context, i) => SizedBox(
            width: 145.w,
            child: _buildApiTemplateCard(context, templates[i], isDark),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(top: 24.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            title: name,
            iconAsset: _cdnUrl(category.iconS3Key),
            hasViewAll: true,
            isDark: isDark,
            onViewAll: () => Navigator.pushNamed(
              context,
              '/TemplateDetailScreen',
              arguments: {'category': slug},
            ),
          ),
          SizedBox(height: 12.h),
          content,
        ],
      ),
    );
  }

  /// "Celebrate Moments" / "Devotional" -> horizontal list of sub categories.
  Widget _buildSpecialCategory(
      BuildContext context, {
        required String name,
        required bool isCelebrate,
        required List<dynamic> children,
        required bool isDark,
      }) {
    final categoryIcon = isCelebrate
        ? 'assets/images/flash.png'
        : 'assets/images/devotional.png';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(5.w, 14.h, 12.w, 16.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Image.asset(categoryIcon, width: 32.w, height: 32.w),
              SizedBox(width: 8.w),
              AppText(
                name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize18,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          SizedBox(
            // image (88.w) + label (30.h) + a little spare room, so the row
            // never overflows whatever the screen scale is.
            height: 88.w + 30.h + 6.h,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: children.length,
              separatorBuilder: (_, __) => SizedBox(width: 7.w),
              itemBuilder: (context, i) {
                final child = children[i];
                final childName = child.name?.trim() ?? '';
                final childSlug = child.slug?.trim() ?? '';
                final imageUrl = _cdnUrl(child.iconS3Key);

                return SizedBox(
                  width: 90.w,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12.r),
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/TemplateDetailScreen',
                      arguments: {
                        'category': childSlug,
                        'categoryUid': child.uid,
                        'categoryName': child.name,
                        // Celebrate Moments / Devotional need the industry.
                        'industry': _businessIndustrySlug(context),
                      },
                    ),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10.r),
                          child: Container(
                            width: 84.w,
                            height: 88.w,
                            color: isDark
                                ? const Color(0xFF252525)
                                : Colors.grey.shade100,
                            child: imageUrl.isEmpty
                                ? Image.asset("assets/images/default.png")
                                : CachedNetworkImage(
                              imageUrl: imageUrl,
                              width: 84.w,
                              height: 88.w,
                              fit: BoxFit.cover,
                              placeholder: (_, __) => _defaultLogo(),
                              errorWidget: (_, __, ___) =>
                                  _defaultLogo(),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 30.h,
                          child: AppText(
                            childName,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: TextStyle(
                              // AppFontSize constants are used as they are
                              // (no extra .sp, like everywhere else).
                              fontSize: AppFontSize.fontSize12,
                              fontWeight: FontWeight.w400,
                              color: isDark ? Colors.white : Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// YouTube thumbnails: 2 x 2 grid per horizontal page.
  Widget _buildYoutubeGrid(
      BuildContext context,
      List<TemplateModel> templates,
      bool isDark,
      ) {
    final double totalHeight = 175.h;
    final double horizontalGap = 3.w;
    final double verticalGap = 13.w;
    final double cardHeight = (totalHeight - (verticalGap * 3)) / 2;
    final int pageCount = (templates.length / 4).ceil();

    Widget cell(int i) => Expanded(
      child: i < templates.length
          ? _buildApiTemplateCard(context, templates[i], isDark)
          : const SizedBox(),
    );

    Widget row(int first) => SizedBox(
      height: cardHeight,
      child: Row(
        children: [
          cell(first),
          SizedBox(width: horizontalGap),
          cell(first + 1),
        ],
      ),
    );

    return SizedBox(
      height: totalHeight,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Landscape: a page must not become as wide as the whole screen
          // (the thumbnails would turn into flat strips).
          final double pageWidth = min(constraints.maxWidth * 0.92, 345.w);

          return ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: pageCount,
            itemBuilder: (context, pageIndex) {
              final int start = pageIndex * 4;

              return SizedBox(
                width: pageWidth,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalGap,
                    vertical: verticalGap,
                  ),
                  child: Column(
                    children: [
                      row(start),
                      SizedBox(height: verticalGap),
                      row(start + 2),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildApiTemplateCard(
      BuildContext context,
      TemplateModel template,
      bool isDark,
      ) {
    final imageUrl = _cdnUrl(template.thumbnailS3Key);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _customizeTemplate(context, template),
      child: Container(
        margin: EdgeInsets.only(right: 12.w),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
            width: 1.2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16.r),
          child: Stack(
            fit: StackFit.expand,
            children: [
              imageUrl.isEmpty
                  ? _templateImagePlaceholder(isDark)
                  : CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                const Center(child: CircularProgressIndicator()),
                errorWidget: (_, __, ___) =>
                    _templateImagePlaceholder(isDark),
              ),
              _buildCardTopBar(context, template),
            ],
          ),
        ),
      ),
    );
  }

  Widget _templateImagePlaceholder(bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF2C2C2C) : Colors.grey.shade200,
      child: Icon(
        Icons.image_outlined,
        size: 36.sp,
        color: Colors.grey.shade400,
      ),
    );
  }

  // =====================================================================
  // MY ZONE
  // =====================================================================

  /// Opens the installed Instagram / Facebook app. When the app is not
  /// installed (or cannot be opened) the website opens instead.
  Future<void> _openSocialApp(
      BuildContext context, {
        required String name,
        required String appUrl,
        required String webUrl,
      }) async {
    final overlay = Overlay.of(context, rootOverlay: true);

    Future<bool> open(String url) async {
      try {
        return await launchUrl(
          Uri.parse(url),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        return false;
      }
    }

    if (await open(appUrl)) return; // app opened
    if (await open(webUrl)) return; // not installed -> website

    AppToast.showOn(overlay, 'Unable to open $name', type: ToastType.error);
  }

  Future<void> _onDownloadMyZone(BuildContext context) async {
    final overlay = Overlay.of(context, rootOverlay: true);
    final provider = context.read<HomeScreenProvider>();

    // LOCKED template (is_locked == true for this user) -> the downloaded
    // image carries the watermark. Free / unlocked ones are saved clean.
    final template = _currentZoneTemplate(provider);
    final locked = template != null && ((template.isLocked as bool?) ?? false);
    final page = _safePage(
      provider.zonePageController,
      provider.zoneTemplates.take(4).length,
    );

    if (locked) {
      // Decode the watermark first, then wait until the frame that contains
      // it is really painted. The capture reads that frame.
      try {
        await precacheImage(const AssetImage(_kWatermarkAsset), context);
      } catch (_) {}
      _zoneWatermarkPage.value = page;
      await WidgetsBinding.instance.endOfFrame;
    }

    try {
      final message = await provider.downloadMyZone();
      AppToast.showOn(overlay, message);
    } finally {
      if (locked) _zoneWatermarkPage.value = null;
    }
  }

  /// Shares the My Zone image directly to one app.
  /// [app] = 'whatsapp', 'facebook' or 'instagram'.
  Future<void> _shareMyZoneImage(BuildContext context, String app) async {
    final overlay = Overlay.of(context, rootOverlay: true);
    final provider = context.read<HomeScreenProvider>();

    final count = provider.zoneTemplates.take(4).length;
    if (count == 0) {
      AppToast.showOn(overlay, 'No image available', type: ToastType.error);
      return;
    }

    // 2. locked template -> watermark (same as download)
    final template = _currentZoneTemplate(provider);
    final locked = template != null && ((template.isLocked as bool?) ?? false);
    final page = _safePage(provider.zonePageController, count);

    if (locked) {
      try {
        await precacheImage(const AssetImage(_kWatermarkAsset), context);
      } catch (_) {}
      _zoneWatermarkPage.value = page;
      await WidgetsBinding.instance.endOfFrame;
    }

    try {
      final key = provider.zoneKey(page);
      await WidgetsBinding.instance.endOfFrame;

      final renderObject = key.currentContext?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        AppToast.showOn(
          overlay,
          'Unable to capture image',
          type: ToastType.error,
        );
        return;
      }

      final image = await renderObject.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );

      // 3. open only the clicked app with the image
      final file = File('${Directory.systemTemp.path}/mmb_share.png');
      await file.writeAsBytes(bytes, flush: true);
      final ok = await WhatsAppShare.share(file.path, app: app);
      if (!ok) {
        AppToast.showOn(overlay, 'Unable to open $app', type: ToastType.error);
      }
    } catch (e) {
      debugPrint('My Zone share error: $e');
      AppToast.showOn(overlay, 'Unable to share image', type: ToastType.error);
    } finally {
      if (locked) _zoneWatermarkPage.value = null;
    }
  }

  /// One dot per My Zone post; the dot of the post on screen is the red pill.
  /// Hidden while loading or when there is only one post.
  Widget _buildMyZoneDots(HomeScreenProvider provider, bool isDark) {
    final count = provider.zoneTemplates.take(4).length;
    if (provider.isLoadingZoneTemplates || count < 2) {
      return const SizedBox.shrink();
    }

    final controller = provider.zonePageController;

    return Padding(
      padding: EdgeInsets.only(top: 10.h),
      // The controller notifies on every scroll, so the dots follow the swipe.
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final current = _safePage(controller, count);

          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(count, (i) {
              final active = i == current;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                margin: EdgeInsets.symmetric(horizontal: 3.w),
                width: active ? 22.w : 8.w,
                height: 8.w,
                decoration: BoxDecoration(
                  color: active
                      ? _kRed
                      : (isDark ? Colors.white24 : Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(20.r),
                ),
              );
            }),
          );
        },
      ),
    );
  }

  Widget _buildMyZoneSlider(HomeScreenProvider provider, bool isDark) {
    final zoneTemplates = provider.zoneTemplates.take(4).toList();
    final cardColor = isDark ? const Color(0xFF1E1E1E) : Colors.grey.shade100;

    if (provider.isLoadingZoneTemplates) {
      return _buildRowShimmer(isDark: isDark, height: 320.h, itemWidth: 290.w);
    }

    return SizedBox(
      height: 320.h,
      child: zoneTemplates.isEmpty
          ? Container(
        margin: EdgeInsets.symmetric(horizontal: 25.w),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16.r),
          color: cardColor,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16.r),
          child: _noImage(),
        ),
      )
          : _ZoneCarousel(
        controller: provider.zonePageController,
        itemCount: zoneTemplates.length,
        itemBuilder: (context, index) {
          final item = zoneTemplates[index];
          final imageUrl = _cdnUrl(item.thumbnailS3Key);

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Centre image tap -> quick view sheet.
            // Side image tap -> adha centre-ku kondu varum.
            onTap: () {
              final controller = provider.zonePageController;
              if (index == _safePage(controller, zoneTemplates.length)) {
                _customizeTemplate(context, item);
              } else {
                controller.animateToPage(
                  index,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutCubic,
                );
              }
            },
            child: Container(
              margin: EdgeInsets.symmetric(horizontal: 6.w),
              // Card takes the image's own shape, so nothing is cropped.
              // Everything inside the RepaintBoundary is what gets downloaded.
              child: _FitToImage(
                url: imageUrl,
                child: RepaintBoundary(
                  key: provider.zoneKey(index),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16.r),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        buildProfileImage(imageUrl),

                        // Only the user's own frame; nothing when there is none.
                        ListenableBuilder(
                          listenable: ZoneFrame.instance,
                          builder: (context, _) => ZoneFrame.instance.isVisible
                              ? const ZoneFrameOverlay()
                              : const SizedBox.shrink(),
                        ),

                        // Watermark: only while a LOCKED post is being
                        // captured for download (see _onDownloadMyZone).
                        ValueListenableBuilder<int?>(
                          valueListenable: _zoneWatermarkPage,
                          builder: (context, page, _) => page == index
                              ? IgnorePointer(
                            child: Image.asset(
                              _kWatermarkAsset,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                              const SizedBox.shrink(),
                            ),
                          )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // =====================================================================
  // MY FRAME HEADER
  // =====================================================================

  Widget _circleAction({
    required bool isDark,
    required VoidCallback onTap,
    required String asset,
  }) {
    return Container(
      width: 38.w,
      height: 38.w,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF3A2929) : const Color(0xFFFFE5E5),
        shape: BoxShape.circle,
      ),
      child: InkWell(onTap: onTap, child: Image.asset(asset)),
    );
  }

  /// The My Zone image that is on screen right now (same list as the slider).
  dynamic _currentZoneTemplate(HomeScreenProvider provider) {
    final zoneTemplates = provider.zoneTemplates.take(4).toList();
    if (zoneTemplates.isEmpty) return null;

    final index = _safePage(provider.zonePageController, zoneTemplates.length);
    return zoneTemplates[index];
  }

  Widget _buildMyFrameHeader(bool isDark, BuildContext context) {
    return Row(
      children: [
        ListenableBuilder(
          listenable: ZoneFrame.instance,
          builder: (context, _) {
            final hasFrame = ZoneFrame.instance.isVisible;
            final bar = ZoneFrameBar(isDark: isDark);
            if (hasFrame) return bar;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pushNamed(context, '/BusinessFrameScreen'),
              child: AbsorbPointer(child: bar),
            );
          },
        ),

        const Spacer(),
        _circleAction(
          isDark: isDark,
          asset: 'assets/images/frame_edit.png',
          onTap: () {
            final provider = context.read<HomeScreenProvider>();
            final template = _currentZoneTemplate(provider);

            if (template == null) {
              AppToast.show(
                context,
                'No template available',
                type: ToastType.error,
              );
              return;
            }

            // Opens TemplateQuickViewSheet for the image shown in My Zone;
            // the editor is opened from that sheet.
            _customizeTemplate(context, template);
          },
        ),
        SizedBox(width: 8.w),
        _circleAction(
          isDark: isDark,
          asset: 'assets/images/content.png',
          onTap: () {
            CommonShareBottomSheet.show(
              context: context,
              isDark: isDark,
              onDownload: () => _onDownloadMyZone(context),
              onInstagram: () => _shareMyZoneImage(context, 'instagram'),
              onFacebook: () => _shareMyZoneImage(context, 'facebook'),
              onX: () {},
              onLinkedIn: () {},
              onPinterest: () {},
              onBoost: () {},
              onWhatsApp: () => _shareMyZoneImage(context, 'whatsapp'),
              onMessenger: () {},
              onDrive: () {},
              onCopyLink: () {},
              onCaption: () {},
              onSchedule: () {},
            );
          },
        ),
      ],
    );
  }

  // =====================================================================
  // LEAD BANNERS
  // =====================================================================

  /// Uses the shared PlanProvider when it is registered, otherwise falls
  /// back to a fresh instance (as before).
  PlanProvider _planProvider(BuildContext context) {
    try {
      return context.read<PlanProvider>();
    } catch (_) {
      return PlanProvider();
    }
  }

  /// Double tap guard: plan screen rendu thadavai open aaga koodadhu.
  static bool _isOpeningPlan = false;

  Future<void> _openPlanScreen(BuildContext context) async {
    if (_isOpeningPlan) return;
    _isOpeningPlan = true;

    final plans = _planProvider(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Loader (home screen kaanum, mela small card mattum)
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const CircularProgressIndicator(color: Color(0xFFED1C24)),
          ),
        ),
      ),
    );

    bool hasActivePlan = false;
    try {
      hasActivePlan = await plans.fetchMySubscription();
    } catch (e) {
      debugPrint('❌ fetchMySubscription error: $e');
    } finally {
      // Loader close (navigate pannura munnaadi)
      if (navigator.mounted) navigator.pop();
    }

    if (!context.mounted) {
      _isOpeningPlan = false;
      return;
    }

    try {
      if (hasActivePlan) {
        await Navigator.pushNamed(context, '/MySubscriptionScreen');
      } else {
        await Navigator.pushNamed(
          context,
          '/FreePlanScreen',
          arguments: {'showSkip': true},
        );
      }
    } finally {
      _isOpeningPlan = false;
    }

    // Back from the plan screen: a plan may have been bought.
    if (!context.mounted) return;
    _reloadHome(context);
  }

  Widget _buildLeadBannerSlider(
      HomeScreenProvider provider,
      BuildContext context,
      bool isLandscape,
      ) {
    final controller = provider.leadPageController;

    final banners = <_LeadBanner>[
      _LeadBanner(
        title: 'Grow Your Business',
        description:
        'List your business on MMB and get discovered by potential customers.',
        button: 'GO PREMIUM',
        onTap: () => _openPlanScreen(context),
        gradient: const [Color(0xFFFFEEEE), Color(0xFFFFF9EA)],
        titleColor: const Color(0xFFD4A017),
        descriptionColor: const Color(0xFF333333),
      ),
      _LeadBanner(
        title: '2000+ Business Templates',
        description: 'Find ready-made templates designed for your industry',
        button: 'BROWSE TEMPLATES',
        onTap: () => Navigator.pushNamed(context, '/SpecialDaysScreen'),
        gradient: const [Color(0xFFEEF4FF), Color(0xFFEEEAFF)],
        titleColor: const Color(0xFF8D77FB),
        descriptionColor: const Color(0xFF343434),
      ),
      _LeadBanner(
        title: 'Powerful AI Tools',
        description:
        'Generate logos, remove backgrounds, create images, and write caption instantly',
        button: 'EXPLORE AI',
        onTap: () => Navigator.pushNamed(context, '/ExploreAiToolScreen'),
        gradient: const [Color(0xFFFFFBEE), Color(0xFFEAFEFF)],
        titleColor: const Color(0xFF26A3D9),
        descriptionColor: const Color(0xFF303030),
      ),
    ];

    final slider = SizedBox(
      height: 165.h,
      child: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: controller,
              itemCount: banners.length,
              physics: const BouncingScrollPhysics(),
              itemBuilder: (context, index) {
                final banner = banners[index];

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: banner.onTap, // full container click
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: 4.w),
                    padding: EdgeInsets.symmetric(
                      horizontal: 16.w,
                      vertical: 12.h,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: banner.gradient,
                      ),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppText(
                          banner.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: banner.titleColor,
                            fontSize: AppFontSize.fontSize24,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 3.h),
                        AppText(
                          banner.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: banner.descriptionColor,
                            fontSize: AppFontSize.fontSize16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 7.h),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            height: 28.h,
                            child: IntrinsicWidth(
                              child: ButtonWidget(
                                buttonPress:
                                banner.onTap, // button click (as before)
                                title: banner.button,
                                buttonColor: banner.titleColor,
                                textStyle: TextStyle(
                                  color: Colors.white,
                                  fontSize: AppFontSize.fontSize14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: 7.h),
          _buildBannerDots(controller, banners.length),
        ],
      ),
    );

    // Landscape: banners across the whole wide screen look stretched.
    // IMPORTANT: the widget tree must be the SAME in portrait and landscape.
    // If the PageView moved to a different parent on rotation, Flutter would
    // mount the new PageView before disposing the old one, and for one frame
    // the controller would have 2 clients (-> 'positions.length == 1').
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isLandscape ? _kLandscapeBannerWidth : double.infinity,
        ),
        child: slider,
      ),
    );
  }

  Widget _buildBannerDots(PageController controller, int itemCount) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final currentIndex = _safePage(controller, itemCount);

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(itemCount, (index) {
            final isActive = currentIndex == index;

            return AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: EdgeInsets.symmetric(horizontal: 3.w),
              width: isActive ? 24.w : 7.w,
              height: 7.h,
              decoration: BoxDecoration(
                color: isActive
                    ? const Color(0xFF17295C)
                    : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10.r),
              ),
            );
          }),
        );
      },
    );
  }

  Widget buildProfileImage(String imageUrl) {
    if (imageUrl.isEmpty) return _noImage();

    final path = Uri.tryParse(imageUrl)?.path.toLowerCase() ?? '';

    if (path.endsWith('.svg')) {
      return SvgPicture.network(
        imageUrl,
        width: 50.w,
        height: 50.w,
        fit: BoxFit.cover,
        placeholderBuilder: (_) => _imageShimmer(),
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      cacheKey: imageUrl,
      width: 50.w,
      height: 50.w,
      fit: BoxFit.cover,
      placeholder: (_, __) => _imageShimmer(),
      errorWidget: (_, url, error) {
        debugPrint('Image load failed: $url | $error');
        return _noImage();
      },
    );
  }

  /// Shown while a template image is loading.
  Widget _imageShimmer() {
    return Builder(
      builder: (context) => AppShimmer(
        isDark: context.watch<CustomThemeProvider>().isDarkMode,
        child: SizedBox.expand(
          child: ShimmerBox(width: double.infinity, radius: 16.r),
        ),
      ),
    );
  }

  /// No image / load failed.
  Widget _noImage() {
    return Builder(
      builder: (context) {
        final isDark = context.watch<CustomThemeProvider>().isDarkMode;
        return ColoredBox(
          color: isDark ? const Color(0xFF2C2C2C) : Colors.grey.shade200,
          child: Center(
            child: Icon(
              Icons.image_outlined,
              size: 36.sp,
              color: Colors.grey.shade400,
            ),
          ),
        );
      },
    );
  }

  Widget _defaultLogo() {
    return Image.asset(
      'assets/images/default.png',
      width: 50.w,
      height: 50.w,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        width: 50.w,
        height: 50.w,
        color: const Color(0xFFE91E63),
        child: const Icon(Icons.business, color: Colors.white),
      ),
    );
  }
}

/// My Zone carousel (package illa): centre card perusa, rendu side card
/// chinnadha konjam theriyum. Side cards theriya controller-ku
/// `viewportFraction: 0.8` irukkanum.
class _ZoneCarousel extends StatefulWidget {
  final PageController controller;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  const _ZoneCarousel({
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
  });

  @override
  State<_ZoneCarousel> createState() => _ZoneCarouselState();
}

class _ZoneCarouselState extends State<_ZoneCarousel> {
  static const double _shrink = 0.14; // side card evlo chinnadhu
  static const double _fade = 0.35; // side card evlo mangum

  @override
  void initState() {
    super.initState();
    // Controller restore panna page-ku scale sariya varanum.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// Current page with fraction (swipe pannumbodhu 1.3, 1.6 ...).
  double get _page {
    final controller = widget.controller;
    if (controller.hasClients) {
      final position = controller.positions.last;
      if (position.hasPixels && position.hasViewportDimension) {
        final extent =
            position.viewportDimension * controller.viewportFraction;
        if (extent > 0) return position.pixels / extent;
      }
    }
    return controller.initialPage.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return PageView.builder(
      controller: widget.controller,
      itemCount: widget.itemCount,
      physics: const BouncingScrollPhysics(),
      // Pakkathu card munnadiye load aagum.
      allowImplicitScrolling: true,
      itemBuilder: (context, index) => AnimatedBuilder(
        animation: widget.controller,
        child: widget.itemBuilder(context, index),
        builder: (context, child) {
          final delta = (index - _page).clamp(-1.0, 1.0);
          final distance = delta.abs();
          return Opacity(
            opacity: 1 - _fade * distance,
            child: Transform.scale(
              scale: 1 - _shrink * distance,
              // Side card centre card pakkame ottikittu irukkum.
              alignment: delta > 0
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Horizontal date chips. Keeps the selected date in view.
class _SpecialDateStrip extends StatefulWidget {
  final List<DateTime> dates;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelected;

  const _SpecialDateStrip({
    required this.dates,
    required this.selected,
    required this.onSelected,
  });

  @override
  State<_SpecialDateStrip> createState() => _SpecialDateStripState();
}

class _SpecialDateStripState extends State<_SpecialDateStrip> {
  final ScrollController _controller = ScrollController();
  final GlobalKey _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showSelected(animate: false);
  }

  @override
  void didUpdateWidget(covariant _SpecialDateStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _showSelected();
  }

  void _showSelected({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selectedKey.currentContext?.findRenderObject();
      if (!mounted || chip == null || !_controller.hasClients) return;

      // Scrolls only this strip, not the whole home page.
      _controller.position.ensureVisible(
        chip,
        alignment: 0.5,
        duration: animate ? const Duration(milliseconds: 250) : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 8.h),
      child: Row(
        children: [
          for (final date in widget.dates)
            Padding(
              key: date == widget.selected ? _selectedKey : null,
              padding: EdgeInsets.symmetric(horizontal: 4.w),
              child: _buildChip(date, date == widget.selected),
            ),
        ],
      ),
    );
  }

  Widget _buildChip(DateTime date, bool isSelected) {
    return GestureDetector(
      onTap: () => widget.onSelected(date),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : const Color(0xFFFFF7F7),
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(
            color: isSelected ? const Color(0xFFF51B23) : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: AppText(
          '${date.day}',
          style: TextStyle(
            fontSize: AppFontSize.fontSize12,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
    );
  }
}

/// Sizes [child] to the image's own aspect ratio, so nothing is cropped.
class _FitToImage extends StatefulWidget {
  final String url;
  final Widget child;

  const _FitToImage({required this.url, required this.child});

  @override
  State<_FitToImage> createState() => _FitToImageState();
}

class _FitToImageState extends State<_FitToImage> {
  double _aspect = 1; // until the image size is known
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
        (info, _) {
      final aspect = info.image.width / info.image.height;
      info.dispose();
      if (mounted && aspect != _aspect) setState(() => _aspect = aspect);
    },
    onError: (_, __) {},
  );

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _FitToImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _resolve();
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    _stream = null;
    if (widget.url.isEmpty) return;
    _stream = CachedNetworkImageProvider(widget.url)
        .resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(aspectRatio: _aspect, child: widget.child),
  );
}

/// Smooth rising curve on the left side of the bottom strip.
class ZoneCurveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;

    return Path()
      ..moveTo(0, h)
      ..cubicTo(h * 0.31, h * 0.19, h * 0.72, h * 0.05, h * 1.43, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}