import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:mmb_app/ui/screens/browse_category_grid.dart';
import 'package:provider/provider.dart';

import '../../Api Model/special_days.dart';
import '../../component/appbar_widget.dart';
import '../../component/custom_searchbar.dart';
import '../../component/custom_widget.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/industry_provider.dart';
import '../../network/provider/search_provider.dart';
import '../../network/provider/template_list_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../utils/theme/app.fonts.dart';
import '../../widgets/button_widget.dart';
import '../shimmer/app_loading.dart';
import 'festival_template_list_screen.dart';
import 'package:mmb_app/ui/screens/search_screen.dart';


const Color _kRed = Color(0xFFE53935);
const Color _kRedSoft = Color(0xFFFFECEE);

class TemplateListScreen extends StatelessWidget {
  // Eppavum festival + year thaan pogum (caller edhum kudukkalana default)
  final String type;
  final String range;

  const TemplateListScreen({
    super.key,
    this.type = 'festival',
    this.range = 'year',
  });

  @override
  Widget build(BuildContext context) {
    debugPrint("TemplateListScreen type: $type");
    debugPrint("TemplateListScreen range: $range");

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) =>
          TemplateListProvider()..loadSpecialDays(type: type, range: range),
        ),
        ChangeNotifierProvider(create: (_) => IndustryProvider()),
      ],
      child: _TemplateListScreenView(type, range),
    );
  }
}

class _TemplateListScreenView extends StatefulWidget {
  final String type;
  final String range;

  const _TemplateListScreenView(this.type, this.range);

  @override
  State<_TemplateListScreenView> createState() =>
      _TemplateListScreenViewState();
}

class _TemplateListScreenViewState extends State<_TemplateListScreenView> {
  // true aana, same screen-layae Browse Categories grid kaattum
  bool _showCategories = false;

  /// Start date picked by the user. null = default list.
  DateTime? _from;

  /// Festival picked in the filter chips. null = "All" (festival cards).
  String? _selectedName;

  DateTime get _to => DateTime(_from!.year, _from!.month, _from!.day + 6);

  String get _rangeText => '${_prettyDate(_from!)} - ${_prettyDate(_to)}';

  Future<void> _load({bool showLoader = true}) {
    final provider = context.read<TemplateListProvider>();
    if (_from == null) {
      return provider.loadSpecialDays(
        type: widget.type,
        range: widget.range,
        showOverlayLoader: showLoader,
      );
    }
    return provider.loadSpecialDays(
      type: widget.type,
      range: widget.range,
      fromDate: _formatApiDate(_from!),
      toDate: _formatApiDate(_to),
      showOverlayLoader: showLoader,
    );
  }

  Future<void> _pickDate(bool isDark) async {
    final date = await _pickStartDate(
      context,
      isDark: isDark,
      selected: _from,
    );
    if (date == null || !mounted) return;
    setState(() {
      _from = date;
      _selectedName = null;
    });
    await _load();
  }

  void _resetDates() {
    setState(() {
      _from = null;
      _selectedName = null;
    });
    _load();
  }

  void _clearSearch() {
    context.read<SearchProvider>()
      ..clearSuggestions()
      ..controller.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    _resetDates();
  }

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

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<CustomThemeProvider>().isDarkMode;

    return PopScope(
      canPop: !_showCategories && _selectedName == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_showCategories) {
          _closeCategories();
        } else if (_selectedName != null) {
          // Back from a filtered festival -> "All".
          setState(() => _selectedName = null);
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: const CustomAppBar(
          title: 'Festival',
          showTitle: true,
          showRightIcon: false,
        ),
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
              child: Consumer<TemplateListProvider>(
                builder: (context, provider, _) {
                  // API response data
                  final specialDays = provider.specialDays?.data ?? [];

                  final festivals = specialDays
                      .where((e) => e.templates.isNotEmpty)
                      .toList();
                  final searchProvider = context.watch<SearchProvider>();

                  debugPrint('Special Days Count: ${specialDays.length}');

                  for (final item in specialDays) {
                    debugPrint('Festival: ${item.name}');
                    debugPrint('Templates Count: ${item.templates.length}');
                  }

                  // Filter picked -> only that festival's card, even with 0
                  // templates. "All" -> the cards as before.
                  final selected = specialDays
                      .where((e) => (e.name ?? '') == _selectedName)
                      .toList();
                  final cards = selected.isNotEmpty ? selected : festivals;

                  // Browse Categories grid (search screen-la irukkura adhe widget)
                  if (_showCategories) {
                    return BrowseCategoriesGrid(
                      fg: isDark ? Colors.white : Colors.black,
                    );
                  }

                  // IMPORTANT: Check actual API list.
                  // Do not use an empty local templates list here.
                  // Header (search + calendar) is ALWAYS visible, so the date
                  // can be changed even when the result is empty.
                  final Widget content = Padding(
                    padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 0),
                    child: Column(
                      children: [
                        AppText(
                          "Find the Right Festival Templates",
                          style: TextStyle(
                            color: AppColors.appBlack,
                            fontWeight: FontWeight.w600,
                            fontSize: AppFontSize.fontSize18,
                          ),
                        ),

                        AppText(
                          "Choose the festival to discover ready-to-edit designs for promotions, offers, announcements, and everyday marketing.",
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
                                controller: searchProvider.controller,
                                hintText: "Search your festival",
                                prefixAsset: "assets/images/search.png",
                                suffixAsset: "assets/images/mic.png",
                                borderColor: AppColors.searchBorderColor,

                                onChanged: searchProvider.onTextChanged,

                                suggestions: searchProvider.suggestions
                                    .map((e) => e.label)
                                    .toList(),

                                showSuggestions: true,

                                onSuggestionTap: (value) {
                                  final q = value.trim();

                                  if (q.length < 2) return;

                                  searchProvider.clearSuggestions();
                                  searchProvider.controller.clear();

                                  FocusManager.instance.primaryFocus
                                      ?.unfocus();

                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          SearchScreen(initialQuery: q),
                                    ),
                                  );
                                },

                                onSubmitted: (query) {
                                  final q = query.trim();

                                  if (q.length < 2) return;

                                  searchProvider.clearSuggestions();
                                  searchProvider.controller.clear();

                                  FocusManager.instance.primaryFocus
                                      ?.unfocus();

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

                            GestureDetector(
                              onTap: () => _pickDate(isDark),
                              child: Image.asset(
                                'assets/images/calender.png',
                                width: 44.w,
                                height: 44.h,
                                fit: BoxFit.contain,
                              ),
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
                        SizedBox(height: 12.h),

                        if (specialDays.isNotEmpty) ...[
                          _FestivalFilter(
                            names: specialDays
                                .map((e) => e.name ?? '')
                                .where((n) => n.isNotEmpty)
                                .toSet()
                                .toList(),
                            selected: selected.isEmpty ? null : _selectedName,
                            isDark: isDark,
                            onSelected: (name) {
                              FocusManager.instance.primaryFocus?.unfocus();
                              setState(() => _selectedName = name);
                            },
                          ),
                          SizedBox(height: 12.h),
                        ],

                        Expanded(
                          child: cards.isEmpty
                              ? _buildEmptyState(
                            context,
                            _openCategories,
                            _clearSearch,
                          )
                              : RefreshIndicator(
                            // Keeps the picked dates.
                            onRefresh: () => _load(showLoader: false),
                            child: GridView.builder(
                              padding: EdgeInsets.only(bottom: 40.h),
                              physics:
                              const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 10.w,
                                mainAxisSpacing: 10.h,
                                childAspectRatio: 0.78,
                              ),
                              itemCount: cards.length,
                              itemBuilder: (context, index) {
                                final item = cards[index];

                                return _TemplateCard(
                                  specialDay: item,
                                  specialDayName: item.name ?? '',
                                  isDark: isDark,
                                  templateCount: item.templates.length,
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

                  return AppLoadingView(
                    isInitialLoading: provider.isInitialLoading,
                    isRefreshing: provider.isRefreshing,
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
// DATE FILTER (same as Special Days screen)
// ============================================================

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
                  'Shows festivals for 7 days from the date you tap',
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
  final SpecialDaysList specialDay;
  final String specialDayName;
  final bool isDark;
  final int templateCount;

  const _TemplateCard({
    required this.specialDay,
    required this.specialDayName,
    required this.isDark,
    required this.templateCount,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = ApiEndpoints.thumbnailUrl(specialDay.thumbnailS3Key);

    return GestureDetector(
      onTap: () {
        if (specialDay.templates.isEmpty) {
          AppToast.show(
            context,
            'No templates available',
            type: ToastType.error,
          );

          return;
        }

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SpecialDayTemplatesScreen(
              specialDayName: specialDayName,
              templates: specialDay.templates,
            ),
          ),
        );
      },
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1F1F1F) : Colors.white,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: imageUrl.isEmpty
                      ? const Center(child: Icon(Icons.image_outlined))
                      : CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    errorWidget: (_, __, ___) => const Center(
                      child: Icon(Icons.image_not_supported_rounded),
                    ),
                  ),
                ),

                Positioned(
                  top: 8.h,
                  right: 8.w,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 9.w,
                      vertical: 5.h,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE53935),
                      borderRadius: BorderRadius.circular(20.r),
                    ),
                    child: AppText(
                      '$templateCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: EdgeInsets.only(top: 6.h),
            child: AppText(
              specialDayName,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontSize.fontSize12,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// FESTIVAL FILTER CHIPS
// ============================================================

class _FestivalFilter extends StatelessWidget {
  final List<String> names;
  final String? selected;
  final bool isDark;
  final ValueChanged<String?> onSelected;

  const _FestivalFilter({
    required this.names,
    required this.selected,
    required this.isDark,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36.h,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: names.length + 1,
        separatorBuilder: (_, __) => SizedBox(width: 8.w),
        itemBuilder: (context, index) {
          final String? name = index == 0 ? null : names[index - 1];
          final active = name == selected;

          return GestureDetector(
            onTap: () => onSelected(name),
            child: Container(
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              // The selected festival has a close icon (back to "All").
              decoration: BoxDecoration(
                color: active
                    ? _kRed
                    : (isDark ? const Color(0xFF3A2929) : _kRedSoft),
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    name ?? 'All',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize13,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : _kRed,
                    ),
                  ),
                  if (active && name != null) ...[
                    SizedBox(width: 6.w),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(null),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16.sp,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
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