import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/component/appbar_widget.dart';
import 'package:mmb_app/component/custom_searchbar.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/browse_category_grid.dart';
import 'package:mmb_app/ui/screens/search_screen.dart';
import 'package:mmb_app/ui/screens/template_detail_screen.dart';
import 'package:mmb_app/ui/screens/widget/favorite_button.dart';
import 'package:mmb_app/ui/screens/widget/template_popup.dart';
import 'package:mmb_app/ui/screens/widget/template_single_view_sheet.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';

import '../../Api Model/special_days.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/favorite_provider.dart';
import '../../network/provider/industry_provider.dart';
import '../../network/provider/special_days_provider.dart';
import '../../widgets/button_widget.dart';
import '../shimmer/app_loading.dart';

const Color _kRed = Color(0xFFE53935);
const Color _kRedSoft = Color(0xFFFFECEE);

class SpecialDaysScreen extends StatelessWidget {
  const SpecialDaysScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) =>
          SpecialDaysProvider()..loadSpecialDays(showLoader: true),
        ),
        ChangeNotifierProvider(create: (_) => IndustryProvider()),
      ],
      child: const _SpecialDaysScreenView(),
    );
  }
}

class _SpecialDaysScreenView extends StatefulWidget {
  const _SpecialDaysScreenView();

  @override
  State<_SpecialDaysScreenView> createState() => _SpecialDaysScreenViewState();
}

class _SpecialDaysScreenViewState extends State<_SpecialDaysScreenView> {
  /// Start date picked by the user. null = default list.
  DateTime? _from;

  DateTime get _to => DateTime(_from!.year, _from!.month, _from!.day + 6);

  String get _rangeText => '${_prettyDate(_from!)} - ${_prettyDate(_to)}';

  /// true = Browse Categories grid on this same screen.
  bool _showCategories = false;

  void _openCategories() {
    final ip = context.read<IndustryProvider>();
    ip.clearSearch();
    setState(() => _showCategories = true);
    ip.fetchAssetCategories();
  }

  void _closeCategories() {
    context.read<IndustryProvider>().clearSearch();
    setState(() => _showCategories = false);
  }

  Future<void> _load({bool showLoader = true}) {
    final provider = context.read<SpecialDaysProvider>();
    if (_from == null) {
      return provider.loadSpecialDays(showLoader: showLoader);
    }
    return provider.loadSpecialDays(
      fromDate: _formatApiDate(_from!),
      toDate: _formatApiDate(_to),
      showLoader: showLoader,
    );
  }

  Future<void> _pickDate(bool isDark) async {
    final date = await _pickStartDate(
      context,
      isDark: isDark,
      selected: _from,
    );
    if (date == null || !mounted) return;
    setState(() => _from = date);
    await _load();
  }

  void _resetDates() {
    setState(() => _from = null);
    _load();
  }

  void _clearSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    _resetDates();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;

    return PopScope(
      canPop: !_showCategories,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showCategories) _closeCategories();
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: CustomAppBar(
          showTitle: true,
          title: 'Special Days',
          showRightIcon: false,
        ),
        body: Stack(
          children: [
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
              child: Consumer<SpecialDaysProvider>(
                builder: (context, provider, _) {
                  // First open (no data yet) -> shimmer.
                  // Date filter (data already there) -> loader on top.
                  final bool isFirstLoad =
                      provider.isLoading && provider.specialDays == null;
                  final bool isFilterLoading =
                      provider.isLoading && provider.specialDays != null;

                  final specialDays = provider.specialDays?.data ?? [];

                  final List<SpecialDayTemplateItem> templates = [];
                  for (final specialDay in specialDays) {
                    for (final template in specialDay.templates) {
                      templates.add(
                        SpecialDayTemplateItem(
                          template: template,
                          specialDayName: template.name ?? '',
                        ),
                      );
                    }
                  }

                  // Browse Categories grid (same widget as search screen)
                  if (_showCategories) {
                    return BrowseCategoriesGrid(
                      fg: isDark ? Colors.white : Colors.black,
                    );
                  }

                  // Header (title + search + calendar) is ALWAYS visible, so the
                  // user can change the date even when the result is empty.
                  final Widget content = Padding(
                    padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 0),
                    child: Column(
                      children: [
                        AppText(
                          'Find the Right Festival Templates',
                          style: TextStyle(
                            color: AppColors.appBlack,
                            fontWeight: FontWeight.w600,
                            fontSize: AppFontSize.fontSize18,
                          ),
                        ),
                        AppText(
                          'Choose the festival to discover ready-to-edit designs for promotions, offers, announcements, and everyday marketing.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.lightedGrey,
                            fontWeight: FontWeight.w400,
                            fontSize: AppFontSize.fontSize14,
                          ),
                        ),
                        SizedBox(height: 10.h),
                        Row(
                          children: [
                            Expanded(
                              child: CustomSearchBar(
                                hintText: 'Search your festival',
                                prefixAsset: 'assets/images/search.png',
                                suffixAsset: 'assets/images/mic.png',
                                borderColor: const Color(0xFFFFCDD2),
                                showSuffixIcon: false,
                                onChanged: (query) {},
                                onSubmitted: (query) {
                                  final q = query.trim();
                                  if (q.length < 2) return;

                                  FocusManager.instance.primaryFocus?.unfocus();

                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          SearchScreen(initialQuery: q),
                                    ),
                                  );
                                },
                              ),
                            ),
                            SizedBox(width: 10.w),
                            _CalendarButton(
                              isDark: isDark,
                              onTap: () => _pickDate(isDark),
                            ),
                          ],
                        ),
                        if (_from != null)
                          Padding(
                            padding: EdgeInsets.only(top: 10.h),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: InputChip(
                                avatar: const Icon(
                                  Icons.event_rounded,
                                  color: _kRed,
                                  size: 18,
                                ),
                                label: Text(_rangeText),
                                labelStyle: const TextStyle(
                                  color: _kRed,
                                  fontWeight: FontWeight.w600,
                                ),
                                backgroundColor: isDark
                                    ? const Color(0xFF3A2929)
                                    : _kRedSoft,
                                side: BorderSide.none,
                                shape: const StadiumBorder(),
                                deleteIconColor: _kRed,
                                onDeleted: _resetDates,
                              ),
                            ),
                          ),
                        SizedBox(height: 15.h),
                        Expanded(
                          child: templates.isEmpty
                              ? _buildEmptyState(
                            context,
                            _openCategories,
                            _clearSearch,
                          )
                              : RefreshIndicator(
                            color: _kRed,
                            // No full screen loader on pull-to-refresh
                            onRefresh: () => _load(showLoader: false),
                            child: GridView.builder(
                              padding: EdgeInsets.only(bottom: 40.h),
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 10.w,
                                mainAxisSpacing: 10.h,
                                childAspectRatio: 0.78,
                              ),
                              itemCount: templates.length,
                              itemBuilder: (context, index) {
                                final item = templates[index];

                                return _TemplateCard(
                                  template: item.template,
                                  specialDayName: item.specialDayName,
                                  isDark: isDark,
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

                  // First open: shimmer. Date filter: screen stays and a normal
                  // loader shows on top. Pull-to-refresh uses its own spinner.
                  return AppLoadingView(
                    isInitialLoading: isFirstLoad,
                    isRefreshing: isFilterLoading,
                    isDark: isDark,
                    skeleton: AppShimmerGrid(
                      isDark: isDark,
                      padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 30.h),
                      crossAxisSpacing: 10.w,
                      mainAxisSpacing: 10.h,
                    ),
                    child: content,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// CALENDAR BUTTON + DATE FILTER
// ============================================================

class _CalendarButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback onTap;

  const _CalendarButton({required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isDark ? const Color(0xFF3A2929) : _kRedSoft,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(8.w),
          child: Image.asset(
            'assets/images/calender.png',
            width: 28.w,
            height: 28.w,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

String _prettyDate(DateTime d) {
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${d.day} ${m[d.month - 1]}';
}

String _formatApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';

/// Calendar bottom sheet. One tap on a date returns it (no OK button).
Future<DateTime?> _pickStartDate(
    BuildContext context, {
      required bool isDark,
      DateTime? selected,
    }) {
  final today = DateUtils.dateOnly(DateTime.now());
  final monthEnd = DateTime(today.year, today.month + 1, 0);

  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      final bg = isDark ? const Color(0xFF1E1E1E) : Colors.white;
      final fg = isDark ? Colors.white : Colors.black87;
      final sub = isDark ? Colors.white54 : Colors.black45;

      return Container(
        padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 12.h),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Select date',
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize20,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.pop(sheetContext),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF2A1A1C) : _kRedSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close, color: _kRed, size: 20),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 4.h),
                Text(
                  'Shows special days for 7 days from the date you tap',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    color: sub,
                  ),
                ),
                _themedPicker(
                  sheetContext,
                  CalendarDatePicker(
                    initialDate: selected != null && !selected.isBefore(today)
                        ? selected
                        : today,
                    firstDate: today,
                    lastDate: monthEnd,
                    onDateChanged: (date) => Navigator.pop(sheetContext, date),
                  ),
                  isDark,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Widget _themedPicker(BuildContext context, Widget? child, bool isDark) {
  final base = Theme.of(context);
  final surface = isDark ? const Color(0xFF1E1E1E) : Colors.white;
  final onSurface = isDark ? Colors.white : Colors.black87;

  return Theme(
    data: base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: _kRed,
        onPrimary: Colors.white,
        surface: surface,
        onSurface: onSurface,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: _kRed),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: _kRed,
        headerForegroundColor: Colors.white,
        rangeSelectionBackgroundColor: _kRed.withValues(alpha: 0.15),
        rangeSelectionOverlayColor: WidgetStatePropertyAll(
          _kRed.withValues(alpha: 0.10),
        ),
        todayBorder: const BorderSide(color: _kRed, width: 1.2),
        todayForegroundColor: WidgetStateProperty.resolveWith(
              (states) =>
          states.contains(WidgetState.selected) ? Colors.white : _kRed,
        ),
        dayShape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    ),
    child: child!,
  );
}

// ============================================================
// TEMPLATE CARD
// ============================================================

class _TemplateCard extends StatelessWidget {
  final Template template;
  final String specialDayName;
  final bool isDark;

  const _TemplateCard({
    required this.template,
    required this.specialDayName,
    required this.isDark,
  });
  void _customizeTemplate(BuildContext context, dynamic template) {
    final uid = (template.uid as String?)?.trim() ?? '';
    if (uid.isEmpty) {
      AppToast.show(
        context,
        'Template UID not available',
        type: ToastType.error,
      );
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

  /// Card tap / popup "Customize" -> Template Detail screen
  void _openDetail(BuildContext context) {
    final uid = template.uid?.toString().trim() ?? '';

    if (uid.isEmpty) {
      AppToast.show(
        context,
        'Template UID not available',
        type: ToastType.error,
      );
      return;
    }

    int? categoryId;
    try {
      final dynamic raw = template.categoryId;
      categoryId = raw is int ? raw : int.tryParse('$raw');
    } catch (_) {
      categoryId = null;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TemplateDetailScreen(templateUid: uid, categoryId: categoryId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = ApiEndpoints.thumbnailUrl(template.thumbnailS3Key);

    // Same key as every other screen, so the heart stays in sync.
    final familyUid = template.familyUid?.trim() ?? '';

    return GestureDetector(
      onTap: () => _customizeTemplate(context, template),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1F1F1F) : Colors.white,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isDark ? Colors.white10 : const Color(0xFFEAEAEA),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .05),
              blurRadius: 7,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // IMAGE
            Expanded(
              child: Stack(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: imageUrl.isEmpty
                        ? Container(
                      color: const Color(0xFFFFE5E5),
                      child: Icon(
                        Icons.image_outlined,
                        color: _kRed,
                        size: 38.sp,
                      ),
                    )
                        : CachedNetworkImage(
                      imageUrl: imageUrl,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        color: isDark
                            ? const Color(0xFF292929)
                            : const Color(0xFFF3F3F3),
                        child: const Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _kRed,
                          ),
                        ),
                      ),
                      errorWidget: (_, __, ___) => Container(
                        color: const Color(0xFFFFE5E5),
                        child: Icon(
                          Icons.image_not_supported_rounded,
                          color: _kRed,
                          size: 32.sp,
                        ),
                      ),
                    ),
                  ),

                  // crown (left, locked only) + popup (always right)
                  Positioned(
                    top: 5.h,
                    left: 5.w,
                    right: 5.w,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (template.isLocked)
                          Image.asset(
                            'assets/images/crown.png',
                            width: 20.w,
                            height: 20.w,
                          )
                        else
                          const SizedBox.shrink(),
                        Selector<FavoriteProvider, bool>(
                          selector: (_, p) => p.isFavorite(familyUid),
                          builder: (_, isFav, __) => TemplateActionPopup(
                            isFavorite: true,
                            showDownload: false,
                            showDelete: false,
                            onCustomize: () =>
                                _customizeTemplate(context, template),
                            onDownload: () async {},
                            onFavorite: () =>
                                toggleFavorite(context, familyUid),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // SPECIAL DAY NAME
            Padding(
              padding: EdgeInsets.fromLTRB(6.w, 7.h, 6.w, 8.h),
              child: Center(
                child: AppText(
                  specialDayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize11,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> toggleFavorite(BuildContext context, String familyUid) async {
  if (familyUid.isEmpty) return;

  final ok = await context.read<FavoriteProvider>().toggle(familyUid,context);

  if (!ok && context.mounted) {
    AppToast.show(
      context,
      'Something went wrong. Try again.',
      type: ToastType.error,
    );
  }
}
// ============================================================
// EMPTY STATE
// ============================================================

Widget _buildEmptyState(
    BuildContext context,
    VoidCallback onBrowseCategories,
    VoidCallback onClearSearch,
    ) {
  return LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const ClampingScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  'assets/images/no_downloads.png',
                  width: 140,
                  height: 140,
                ),

                const SizedBox(height: 8),

                AppText(
                  'No Templates Found',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize18,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 8),

                AppText(
                  'We couldn’t find any templates matching your search. Try a different keyword or explore our categories.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: AppFontSize.fontSize13),
                ),

                const SizedBox(height: 20),

                Row(
                  children: [
                    Flexible(
                      child: ButtonWidget(
                        // Pazhaya Navigator.pushNamed remove pannitom
                        buttonPress: onBrowseCategories,
                        title: 'Browse Categories',
                        textStyle: TextStyle(
                          fontSize: AppFontSize.fontSize14,
                          color: AppColors.appRed,
                          fontWeight: FontWeight.w600,
                        ),
                        textColor: AppColors.appRed,
                        buttonColor: AppColors.appWhite,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.appRed),
                          borderRadius: const BorderRadius.all(
                            Radius.circular(15),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    Flexible(
                      child: ButtonWidget(
                        buttonPress: onClearSearch,
                        title: 'Clear Search',
                        textStyle: TextStyle(
                          fontSize: AppFontSize.fontSize14,
                          color: AppColors.appWhite,
                          fontWeight: FontWeight.w600,
                        ),
                        textColor: AppColors.appWhite,
                        buttonColor: AppColors.appRed,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class SpecialDayTemplateItem {
  final Template template;
  final String specialDayName;

  SpecialDayTemplateItem({
    required this.template,
    required this.specialDayName,
  });
}