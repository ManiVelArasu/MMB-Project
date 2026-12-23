import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:mmb_app/Repository/get_me_repository.dart';
import 'package:mmb_app/ui/industry/widgets/category_refresh.dart';
import 'package:mmb_app/ui/industry/widgets/frame_refresh.dart';
import 'package:mmb_app/ui/industry/widgets/zone_frame.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../Api Model/key_words_model.dart';
import '../../Api Model/special_days.dart';
import '../../Api Model/templatecategories.dart';
import '../../Api Model/Template_model.dart';
import '../../Api Model/templates_children.dart';
import '../../Repository/business_profile_repository.dart';
import '../../Repository/home_repository.dart';
import '../../model/my_space_model.dart';
import '../../ui/screens/widget/subscriotion_refresh.dart';
import 'common_provider.dart';

/// One API request: running now, or finished successfully a short time ago.
class _SharedRequest {
  _SharedRequest(this.future);

  final Future<dynamic> future;

  /// null while the request is still running.
  DateTime? expiresAt;
}

class HomeScreenProvider extends ChangeNotifier {
  // ============================================================
  // REQUEST SHARING (stops duplicate calls -> "429 Too Many Requests")
  // ============================================================

  static const Duration _cacheTtl = Duration(minutes: 2);

  /// static: a second HomeScreenProvider reuses the same answers.
  static final Map<String, _SharedRequest> _requests = {};

  Future<T> _shared<T>(
      String key,
      Future<T> Function() call,
      bool Function(T value) isOk,
      ) {
    final hit = _requests[key];
    if (hit != null &&
        (hit.expiresAt == null || DateTime.now().isBefore(hit.expiresAt!))) {
      return hit.future as Future<T>;
    }

    final future = call();
    final entry = _SharedRequest(future);
    _requests[key] = entry;

    void drop() {
      if (identical(_requests[key], entry)) _requests.remove(key);
    }

    future.then<void>(
          (value) {
        if (isOk(value)) {
          entry.expiresAt = DateTime.now().add(_cacheTtl);
        } else {
          drop(); // failed answers are never cached
        }
      },
      onError: (Object _) => drop(),
    );

    return future;
  }

  /// Only one business API call at a time.
  Future<void>? _businessCall;

  Future<void> _loadBusiness() {
    return _businessCall ??= () async {
      await getMeRepository.businessApi();
    }()
        .whenComplete(() => _businessCall = null);
  }

  bool _initialized = false;
  bool _isSilentRefresh = false;

  /// True until every first-load API has finished (full screen shimmer).
  bool _isInitialLoading = true;

  bool get isInitialLoading => _isInitialLoading;

  HomeScreenProvider({bool loadSpecialDaysOnInit = true}) {
    // Plan bought / activated -> reload every API so `is_locked` flips.
    SubscriptionRefresh.instance.addListener(_onSubscriptionChanged);
    // Frame bought / added -> refresh My Zone + My Brand Posts + zone frame.
    FramesRefresh.instance.addListener(_onFramesChanged);
    // Business category changed (Profile -> Edit) -> reload the home data.
    CategoryRefresh.instance.addListener(_onCategoryChanged);
    initialize(loadSpecialDaysOnInit: loadSpecialDaysOnInit);
  }

  bool _isDisposed = false;

  void _onSubscriptionChanged() {
    if (_isDisposed) return;
    debugPrint('🔄 HOME: subscription changed -> refreshing all APIs');
    // Silent refresh: old cards stay visible, then switch to the fresh
    // `is_locked = false` data without a loading flash.
    unawaited(() async {
      // A refresh already running may hold the old locked data: run after it.
      final running = _refreshing;
      if (running != null) await running;
      await refreshHomeScreen();
    }());
  }

  void _onCategoryChanged() {
    if (_isDisposed) return;
    debugPrint('🏷️ HOME: business category changed -> refreshing all APIs');
    unawaited(() async {
      // A refresh already running may hold the old category: run after it.
      final running = _refreshing;
      if (running != null) await running;

      // New category must be in CommonProvider.business before the calls,
      // the home APIs build their industry slug from it.
      try {
        await _loadBusiness();
      } catch (e) {
        debugPrint('⚠️ business reload after category change: $e');
      }
      if (_isDisposed) return;
      await refreshHomeScreen();
    }());
  }

  void _onFramesChanged() {
    if (_isDisposed) return;
    debugPrint('🖼️ HOME: frame purchased -> refreshing My Zone / My Brand');
    unawaited(refreshAfterFramePurchase());
  }

  /// After a frame is bought / added: refresh only what depends on frames
  /// (My Zone, My Brand Posts, zone frame overlay). Silent - no shimmer.
  Future<void> refreshAfterFramePurchase() async {
    final wasSilent = _isSilentRefresh;
    _isSilentRefresh = true;
    try {
      // Zone frame re-fetches the user's frames.
      ZoneFrame.instance.markStale();
      _requests.clear(); // need fresh data
      await Future.wait([
        fetchZoneTemplates(),
        fetchTemplatesByPopular(keyword: selectedKeyword),
        fetchVideoTemplates(keyword: selectedVideoKeyword),
      ]);
    } catch (e, stackTrace) {
      debugPrint('Frame refresh error: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isSilentRefresh = wasSilent;
      notifyListeners();
    }
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  String _selectedMySpace = '';

  String get selectedMySpace => _selectedMySpace;
  final CommonProvider provider = CommonProvider.instance;

  void setSelectedMySpace(String title) {
    _selectedMySpace = title;
    notifyListeners();
  }

  // ============================================================
  // INDUSTRY SLUG (parent slug, else the category's own slug)
  // ============================================================

  /// Top-level categories (e.g. "pets") have `parent == null`, so fall back
  /// to the category's own slug. Web does the same.
  String _industrySlugFromProvider() {
    final category = provider.business?.businessCategory;
    final parent = category?.parent?.slug?.trim() ?? '';
    if (parent.isNotEmpty) return parent;
    return category?.slug?.trim() ?? '';
  }

  Future<void> initialize({bool loadSpecialDaysOnInit = true}) async {
    if (_initialized) {
      debugPrint("⚠️ HomeScreenProvider already initialized");
      return;
    }
    _initialized = true;

    debugPrint("========================================");
    debugPrint("🚀 HOME SCREEN INITIAL LOAD");
    debugPrint("========================================");

    try {
      // Load the business first, so the industry slug is ready for the
      // template / keyword calls below.
      try {
        await _loadBusiness();
      } catch (e) {
        debugPrint("⚠️ businessApi error: $e");
      }

      await Future.wait([
        fetchTemplateCategories(),
        loadSavedBusinessData(),
        fetchTemplatesByPopular(),
        fetchVideoTemplates(),
        fetchZoneTemplates(),
        if (loadSpecialDaysOnInit) fetchSpecialDays(range: 'month'),
        _waitAndLoadKeywords(),
      ]).timeout(const Duration(seconds: 30));
    } catch (e, stackTrace) {
      debugPrint("❌ Home initialization error: $e");
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isInitialLoading = false;
      notifyListeners();
    }
  }

  Future<void> _waitAndLoadKeywords() async {
    const maxRetries = 20;

    for (int i = 0; i < maxRetries; i++) {
      final accountType = provider.accountType?.trim().toLowerCase();

      final categorySlug = _industrySlugFromProvider();

      debugPrint(
        "🔑 KEYWORDS CHECK [$i/$maxRetries] "
            "accountType=$accountType "
            "categorySlug=$categorySlug",
      );

      if (accountType == 'personal') {
        debugPrint("👤 PERSONAL ACCOUNT → Keywords API skipped");
        return;
      }

      if (accountType == 'business' && categorySlug.isNotEmpty) {
        debugPrint("✅ Business data ready → Calling Keywords API");

        await loadKeyWords();

        return;
      }
      await Future.delayed(const Duration(milliseconds: 500));
    }

    debugPrint(
      "❌ Keywords API not called. "
          "CommonProvider data was not ready.",
    );
  }

  List<KeyWordsData> _keyWords = [];

  List<KeyWordsData> get keyWords => _keyWords;

  // ============================================================
  // KEYWORD CHIPS -> hide the tags that have NO templates
  // ============================================================

  /// Key = keyword slug, Value = true if "My Brand" returned templates.
  /// Missing key = not checked yet (chip stays visible until checked).
  final Map<String, bool> _keywordHasTemplates = {};

  /// Slug of a keyword (falls back to the name when it has no slug).
  String _kwSlug(dynamic k) {
    for (final read in <dynamic Function()>[() => k.slug, () => k.name]) {
      try {
        final v = read()?.toString().trim() ?? '';
        if (v.isNotEmpty) return v;
      } catch (_) {}
    }
    return '';
  }

  /// Chips to show: hides keywords that have NO templates.
  /// The selected chip always stays, so the user can deselect it.
  List<KeyWordsData> get visibleKeyWords {
    final selected = selectedKeyword?.trim() ?? '';
    return _keyWords.where((k) {
      final slug = _kwSlug(k);
      final name = (k.name?.trim() ?? '');
      if (selected.isNotEmpty && (selected == slug || selected == name)) {
        return true;
      }
      return _keywordHasTemplates[slug] != false;
    }).toList();
  }

  /// Same as [_keywordHasTemplates], but for the VIDEO section
  /// (a tag can have images and no videos, or the other way round).
  final Map<String, bool> _videoKeywordHasTemplates = {};

  /// Video chips: the SAME tags as "My Brand Posts" (same list, same
  /// hiding rule), only the selected tag is separate. The selected video
  /// chip always stays, so the user can deselect it.
  List<KeyWordsData> get visibleVideoKeyWords {
    final selected = selectedVideoKeyword?.trim() ?? '';
    return _keyWords.where((k) {
      final slug = _kwSlug(k);
      final name = (k.name?.trim() ?? '');
      if (selected.isNotEmpty && (selected == slug || selected == name)) {
        return true;
      }
      return _keywordHasTemplates[slug] != false;
    }).toList();
  }

  bool _isCheckingKeywords = false;
  bool _isCheckingVideoKeywords = false;

  /// industry + language of the results in [_keywordHasTemplates].
  String _keywordCheckScope = '';
  String _videoKeywordCheckScope = '';

  /// Checks the keywords ONE BY ONE with a gap, each only once. Stops at the
  /// first failed call so a rate limited server is left alone.
  ///
  /// [video] = false checks the image posts, true checks the video posts
  /// (own result map, own scope, own running flag).
  Future<void> _checkKeywordsHaveTemplates({bool video = false}) async {
    if (_keyWords.isEmpty) return;
    if (video ? _isCheckingVideoKeywords : _isCheckingKeywords) return;
    if (video) {
      _isCheckingVideoKeywords = true;
    } else {
      _isCheckingKeywords = true;
    }
    final has = video ? _videoKeywordHasTemplates : _keywordHasTemplates;
    final type = video ? _videoType : '';
    try {
      // Let the home screen's own calls finish first.
      await Future.delayed(const Duration(seconds: 3));
      if (_isDisposed) return;

      final prefs = await SharedPreferences.getInstance();
      final languages =
          prefs.getStringList('selected_language_codes') ?? ['en'];
      final language = languages.isNotEmpty ? languages.first : 'en';
      final industrySlug = await _resolveIndustrySlug(prefs);
      if (industrySlug.isEmpty) return;

      final scope = '$industrySlug|$language';
      final oldScope = video ? _videoKeywordCheckScope : _keywordCheckScope;
      if (scope != oldScope) {
        if (video) {
          _videoKeywordCheckScope = scope;
        } else {
          _keywordCheckScope = scope;
        }
        has.clear();
      }

      for (final k in List<KeyWordsData>.of(_keyWords)) {
        if (_isDisposed) return;
        final slug = _kwSlug(k);
        if (slug.isEmpty || has.containsKey(slug)) continue;

        final r = await _myBrand(industrySlug, language, slug, type);
        if (!r.isSuccess || r.data?.success != true) break;

        has[slug] = (r.data?.data ?? []).isNotEmpty;
        notifyListeners();
        await Future.delayed(const Duration(milliseconds: 700));
      }
    } catch (e) {
      debugPrint('Keyword check failed (${video ? 'video' : 'image'}): $e');
    } finally {
      if (video) {
        _isCheckingVideoKeywords = false;
      } else {
        _isCheckingKeywords = false;
      }
    }
  }

  bool _isKeyWordsLoading = false;

  bool get isKeyWordsLoading => _isKeyWordsLoading;

  String? _keyWordsError;

  String? get keyWordsError => _keyWordsError;
  String _businessName = "";
  String get businessName => _businessName;
  String selectedDate = "2";
  final GetMeRepository getMeRepository = GetMeRepository.instance;

  final BusinessProfileRepository businessProfileRepository =
      BusinessProfileRepository.instance;
  Future<void> loadSavedBusinessData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      String? name = prefs.getString('saved_business_name');
      if (name == null || name.isEmpty) {
        name = prefs.getString('business_name');
      }

      _businessName = name ?? "";
      notifyListeners();
    } catch (e) {
      debugPrint("Error loading business name: $e");
    }
  }

  String? _selectedDates;

  String? get selectedDates => _selectedDates;

  /// Days (current range) that have a special day to show.
  List<DateTime> _availableDates = [];

  List<DateTime> get availableDates => _availableDates;

  /// The tapped date, else today, else the next day with templates.
  DateTime? get selectedSpecialDate {
    if (_availableDates.isEmpty) return null;

    final tapped = DateTime.tryParse(_selectedDates ?? '');
    if (tapped != null && _availableDates.contains(tapped)) return tapped;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _availableDates.firstWhere(
          (date) => !date.isBefore(today),
      orElse: () => _availableDates.last,
    );
  }

  /// A day is shown only if its event has at least one template.
  void _updateAvailableDates() {
    final dates = <DateTime>{};

    for (final event in _specialDays) {
      final day = event.occursOn;
      if (day == null || event.templates.isEmpty) continue;

      dates.add(DateTime(day.year, day.month, day.day));
    }

    _availableDates = dates.toList()..sort();
  }

  Future<void> setSelectedDate(DateTime date) async {
    final selected = _formatApiDate(date);
    _selectedDates = selected;
    notifyListeners();

    await fetchSpecialDays(
      from: selected,
      to: selected,
      preserveCalendarRange: true,
    );
  }

  Future<bool> loadKeyWords({bool forceRefresh = false}) async {
    try {
      final accountType = provider.accountType?.trim().toLowerCase();

      debugPrint("🔑 LOAD KEYWORDS");
      debugPrint("Account Type: $accountType");

      if (accountType == 'personal') {
        debugPrint("👤 PERSONAL → Keywords API skipped");
        return false;
      }

      if (accountType != 'business') {
        debugPrint("⚠️ Account type is not business");
        return false;
      }

      if (_keyWords.isNotEmpty && !forceRefresh) {
        return true;
      }

      final categorySlug = _industrySlugFromProvider();

      debugPrint("🏢 Business Category Slug: $categorySlug");

      if (categorySlug.isEmpty) {
        _keyWordsError = "Business category slug not found";

        debugPrint("⚠️ Category slug empty");

        return false;
      }

      if (!_isSilentRefresh) {
        _isKeyWordsLoading = true;
        notifyListeners();
      }
      _keyWordsError = null;

      debugPrint("🚀 Calling Keywords API...");

      final result = await businessProfileRepository.industryKeyWords(
        categorySlug,
      );

      if (result.isSuccess && result.data != null) {
        _keyWords = result.data!.data;

        debugPrint("✅ KEYWORDS API SUCCESS");

        debugPrint("Total Keywords: ${_keyWords.length}");

        for (final keyword in _keyWords) {
          debugPrint(
            "Keyword: ${keyword.name} | "
                "Slug: ${keyword.slug}",
          );
        }

        // Find out which keywords have templates (hides the empty chips).
        unawaited(_checkKeywordsHaveTemplates());

        return true;
      }

      _keyWords = [];

      debugPrint("❌ Keywords API failed: ${result.error?.message}");

      return false;
    } catch (e, stackTrace) {
      _keyWords = [];

      debugPrint("❌ Keywords API error: $e");

      debugPrintStack(stackTrace: stackTrace);

      return false;
    } finally {
      _isKeyWordsLoading = false;
      notifyListeners();
    }
  }

  void updateSelectedDate(String date) {
    selectedDate = date;
    notifyListeners();
  }
  // ============================================================
  // TEMPLATE CATEGORIES
  // ============================================================

  List<TemplateCategories> _templateCategories = [];
  bool _isLoadingCategories = false;
  String? _categoryErrorMessage;

  List<TemplateCategories> get templateCategories => _templateCategories;
  bool get isLoadingCategories => _isLoadingCategories;
  String? get categoryErrorMessage => _categoryErrorMessage;

  List<SpecialDaysList> _specialDays = [];

  bool _isLoadingSpecialDays = false;
  String? _specialDaysError;

  String _selectedSpecialDaysRange = "month";

  List<SpecialDaysList> get specialDays => _specialDays;

  bool get isLoadingSpecialDays => _isLoadingSpecialDays;

  String? get specialDaysError => _specialDaysError;

  String get selectedSpecialDaysRange => _selectedSpecialDaysRange;

  Range? _specialDaysRange;

  Range? get specialDaysRange => _specialDaysRange;
  List<TemplateModel> _popularTemplates = [];

  List<TemplateModel> get popularTemplates => _popularTemplates;

  bool _isLoadingPopularTemplates = false;

  String? _popularTemplatesError;

  bool get isLoadingPopularTemplates => _isLoadingPopularTemplates;

  String? get popularTemplatesError => _popularTemplatesError;

  /// "My Brand Posts" is shown only when it has templates (or is loading).
  /// While a keyword chip is selected it stays visible even if that keyword
  /// has no templates, so the user can deselect the chip.
  bool get showMyBrandPosts =>
      _isLoadingPopularTemplates ||
          _popularTemplates.isNotEmpty ||
          (selectedKeyword?.trim().isNotEmpty ?? false);

  List<TemplatedChildrenList> _celebrateChildren = [];
  List<TemplatedChildrenList> _devotionalChildren = [];

  List<TemplatedChildrenList> get celebrateChildren => _celebrateChildren;

  List<TemplatedChildrenList> get devotionalChildren => _devotionalChildren;
  // ============================================================
  // CATEGORY -> TEMPLATES
  // ============================================================

  /// Key = category slug
  /// Value = templates returned by:
  /// GET /templates?category=<slug>
  final Map<String, List<TemplateModel>> _templatesByCategory = {};

  /// Key = category slug
  final Map<String, bool> _templateLoadingByCategory = {};

  final Map<String, String?> _templateErrorByCategory = {};

  Map<String, List<TemplateModel>> get templatesByCategory =>
      Map.unmodifiable(_templatesByCategory);

  List<TemplateModel> templatesForCategory(String slug) {
    return _templatesByCategory[slug] ?? const <TemplateModel>[];
  }

  bool isTemplateLoading(String slug) {
    return _templateLoadingByCategory[slug] ?? false;
  }

  String? templateError(String slug) {
    return _templateErrorByCategory[slug];
  }

  // ============================================================
  // NETWORK HELPERS (retry + batching)
  // ============================================================

  /// Last successful `template-categories?tree=1` result. Used when a later
  /// call fails, so "Celebrate Moments" / "Devotional" do not disappear.
  List<dynamic> _lastTreeCategories = [];

  /// Calls the tree API and retries (the server sometimes answers with
  /// "Connection reset by peer").
  Future<dynamic> _fetchCategoryTree() async {
    dynamic result;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) {
        await Future.delayed(Duration(milliseconds: 700 * attempt));
      }
      result = await HomeRepository.instance.templateCategoryTree();
      if (result.isSuccess && result.data?.success == true) return result;
      // Rate limited: retrying now only makes it worse.
      final message = result.error?.message?.toString().toLowerCase() ?? '';
      if (message.contains('429') || message.contains('too many')) break;
      debugPrint(
        '⚠️ Tree API attempt ${attempt + 1}/3 failed: '
            '${result.error?.message}',
      );
    }
    return result;
  }

  /// Runs the requests two at a time with a small gap, so the server is not
  /// flooded with ~20 calls at once.
  Future<void> _runInBatches(
      List<Future<void> Function()> tasks, {
        int size = 2,
      }) async {
    for (var i = 0; i < tasks.length; i += size) {
      if (i > 0) await Future.delayed(const Duration(milliseconds: 300));
      await Future.wait(tasks.skip(i).take(size).map((task) => task()));
    }
  }

  // ============================================================
  // LOAD CATEGORIES
  // ============================================================

  Future<void> fetchTemplateCategories() async {
    if (!_isSilentRefresh) {
      _isLoadingCategories = true;
      notifyListeners();
    }
    _categoryErrorMessage = null;

    try {
      final result = await HomeRepository.instance.templateCategory();

      if (result.isSuccess && result.data != null) {
        final response = result.data!;

        if (response.success == true) {
          final homepageCategories = response.data ?? [];

          // Tree (children of the categories) - retried, and the last good
          // tree is kept if this call fails.
          final treeResult = await _fetchCategoryTree();

          if (treeResult.isSuccess && treeResult.data?.success == true) {
            _lastTreeCategories = treeResult.data?.data ?? [];
          } else {
            debugPrint(
              "⚠️ Tree category API failed: "
                  "${treeResult.error?.message ?? 'Unknown error'}",
            );
          }

          final treeCategories = _lastTreeCategories;

          if (treeCategories.isNotEmpty) {
            final treeBySlug = <String, dynamic>{};
            final treeByName = <String, dynamic>{};

            for (final treeCategory in treeCategories) {
              final slug = treeCategory.slug?.trim().toLowerCase() ?? '';
              final name = treeCategory.name?.trim().toLowerCase() ?? '';

              if (slug.isNotEmpty) {
                treeBySlug[slug] = treeCategory;
              }
              if (name.isNotEmpty) {
                treeByName[name] = treeCategory;
              }
            }

            _templateCategories = homepageCategories.map((category) {
              final slug = category.slug?.trim().toLowerCase() ?? '';
              final name = category.name?.trim().toLowerCase() ?? '';

              final treeCategory =
                  (slug.isNotEmpty ? treeBySlug[slug] : null) ??
                      (name.isNotEmpty ? treeByName[name] : null);

              if (treeCategory != null && treeCategory.children.isNotEmpty) {
                return category.copyWith(children: treeCategory.children);
              }

              return category;
            }).toList();
          } else {
            // Keep homepage categories even if the optional tree request fails.
            _templateCategories = homepageCategories;
          }

          debugPrint("✅ Homepage Categories: ${_templateCategories.length}");

          final templateRequests = <Future<void> Function()>[];

          for (final category in _templateCategories) {
            final categoryName = category.name?.trim().toLowerCase() ?? '';

            final categorySlug = category.slug?.trim() ?? '';

            // =====================================================
            // CELEBRATE MOMENTS / DEVOTIONAL DAILY POSTS
            // FETCH THEIR CHILDREN
            // =====================================================

            final bool isSpecialParent =
                categoryName == 'celebrate moments' ||
                    categoryName == 'devotional/daily posts' ||
                    categoryName == 'devotional / daily posts';

            if (isSpecialParent) {
              debugPrint("⭐ SPECIAL CATEGORY: ${category.name}");

              debugPrint("⭐ CHILD COUNT: ${category.children.length}");

              for (final child in category.children) {
                final childSlug = child.slug?.trim() ?? '';

                if (childSlug.isEmpty) continue;

                debugPrint(
                  "   └── CHILD: ${child.name} "
                      "[$childSlug]",
                );

                templateRequests.add(() => fetchTemplatesByCategory(childSlug));
              }

              continue;
            }

            // =====================================================
            // NORMAL CATEGORY
            // =====================================================

            if (categorySlug.isNotEmpty) {
              templateRequests.add(
                    () => fetchTemplatesByCategory(categorySlug),
              );
            }
          }

          // A few requests at a time (not ~20 together).
          await _runInBatches(templateRequests);

          _categoryErrorMessage = null;
        } else {
          _categoryErrorMessage = _categoryFailedMessage();
        }
      } else {
        debugPrint("Category API failed: ${result.error?.message}");
        _categoryErrorMessage = _categoryFailedMessage();
      }
    } catch (e, stackTrace) {
      debugPrint("❌ Category API error: $e");

      debugPrintStack(stackTrace: stackTrace);

      _categoryErrorMessage = _categoryFailedMessage();
    } finally {
      _isLoadingCategories = false;
      notifyListeners();
    }
  }

  /// Nothing to say when old categories are still on screen.
  String? _categoryFailedMessage() =>
      _templateCategories.isEmpty ? "Pull down to refresh" : null;

  int _specialDaysRequest = 0;

  Future<void> fetchSpecialDays({
    String? range,
    String? from,
    String? to,
    bool preserveCalendarRange = false,
  }) async {
    if (!_isSilentRefresh) {
      _isLoadingSpecialDays = true;
      notifyListeners();
    }
    _specialDaysError = null;
    // Only the latest request may update the UI (fast arrow taps).
    final request = ++_specialDaysRequest;

    if (range != null && range.isNotEmpty) {
      _selectedSpecialDaysRange = range;
    }
    if (!_isSilentRefresh) notifyListeners();

    try {
      debugPrint('📅 SpecialDays request | range=$range from=$from to=$to');

      var result = await HomeRepository.instance.specialDaysApi(
        range: range,
        from: from,
        to: to,
      );

      // One retry (rate limit 429 / connection reset on the first load).
      if (!(result.isSuccess && result.data != null) &&
          request == _specialDaysRequest) {
        debugPrint(
          '⚠️ SpecialDays failed, retrying: ${result.error?.message}',
        );
        await Future.delayed(const Duration(milliseconds: 1500));
        if (request != _specialDaysRequest) return;
        result = await HomeRepository.instance.specialDaysApi(
          range: range,
          from: from,
          to: to,
        );
      }
      if (request != _specialDaysRequest) return;

      debugPrint(
        '📅 SpecialDays result | ok=${result.isSuccess} '
            'apiSuccess=${result.data?.success} '
            'events=${result.data?.data.length} '
            'error=${result.error?.message}',
      );

      if (result.isSuccess && result.data != null) {
        final response = result.data!;
        if (response.success == true) {
          _specialDays = response.data;
          if (!preserveCalendarRange) {
            _specialDaysRange = response.meta?.range;
            _selectedDates = null;
            _updateAvailableDates();
          }
          debugPrint(
            '📅 SpecialDays parsed | events=${_specialDays.length} '
                'withTemplates=${_specialDays.where((e) => e.templates.isNotEmpty).length} '
                'availableDates=${_availableDates.length}',
          );
        } else {
          _specialDays = [];
          if (!preserveCalendarRange) {
            _specialDaysRange = null;
            _availableDates = [];
          }
        }
      } else {
        _specialDays = [];
        _specialDaysError = "No data found";
      }
    } catch (e) {
      if (request != _specialDaysRequest) return;
      debugPrint("❌ Special Days API Error: $e");
      _specialDays = [];
      _specialDaysError = "No data found";
    } finally {
      if (request == _specialDaysRequest) {
        _isLoadingSpecialDays = false;
        notifyListeners();
      }
    }
  }

  /// Applies the range selected from the Special Days filter.
  /// The first home-screen request intentionally remains `range=week`
  /// without from/to; these values are only sent after the user applies
  /// a filter/date range.
  Future<void> applySpecialDaysFilter({
    required String range,
    required DateTime from,
    required DateTime to,
  }) async {
    final safeFrom = DateTime(from.year, from.month, from.day);
    final safeTo = DateTime(to.year, to.month, to.day);

    await fetchSpecialDays(
      from: _formatApiDate(safeFrom),
      to: _formatApiDate(safeTo),
    );
  }

  Future<void> loadNextSpecialDaysRange() async {
    final current = _specialDaysRange;
    if (current == null) return;

    final fromDate = current.from;
    final toDate = current.to;

    if (fromDate == null || toDate == null) return;

    final currentTo = DateTime(toDate.year, toDate.month, toDate.day);

    late DateTime from;
    late DateTime to;

    if (_selectedSpecialDaysRange == 'month') {
      final nextMonth = DateTime(currentTo.year, currentTo.month + 1, 1);

      from = nextMonth;
      to = DateTime(nextMonth.year, nextMonth.month + 1, 0);
    } else {
      from = currentTo.add(const Duration(days: 1));
      to = from.add(const Duration(days: 6));
    }

    _selectedDates = null;

    await fetchSpecialDays(from: _formatApiDate(from), to: _formatApiDate(to));
  }

  String _formatApiDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';

  bool _isYoutubeCategory(String slug) {
    final s = slug.trim().toLowerCase();
    return s == 'youtube-thumbnails' || s.contains('youtube');
  }

  Future<void> fetchTemplatesByCategory(String slug) async {
    final categorySlug = slug.trim();

    if (categorySlug.isEmpty) return;

    if (!_isSilentRefresh) {
      _templateLoadingByCategory[categorySlug] = true;
      notifyListeners();
    }
    _templateErrorByCategory[categorySlug] = null;

    try {
      // Only "YouTube Thumbnails" is loaded with the industry.
      var industry = '';
      if (_isYoutubeCategory(categorySlug)) {
        final prefs = await SharedPreferences.getInstance();
        industry = await _resolveIndustrySlug(prefs);
      }

      final result = await _shared(
        'category:$categorySlug:$industry',
            () => HomeRepository.instance.templatesByCategory(
          categorySlug,
          industry,
        ),
            (r) => r.isSuccess && r.data?.success == true,
      );

      if (result.isSuccess && result.data != null) {
        final response = result.data!;

        if (response.success == true) {
          _templatesByCategory[categorySlug] = response.data;
        } else {
          _templatesByCategory.putIfAbsent(categorySlug, () => []);
        }
      } else {
        // Not shown to the user. Old templates (if any) stay on screen.
        debugPrint(
          "Template API failed [$categorySlug]: ${result.error?.message}",
        );
        _templatesByCategory.putIfAbsent(categorySlug, () => []);
      }
    } catch (e, stackTrace) {
      debugPrint("Template API error [$categorySlug]: $e");
      debugPrintStack(stackTrace: stackTrace);

      _templatesByCategory.putIfAbsent(categorySlug, () => []);
    } finally {
      _templateLoadingByCategory[categorySlug] = false;
      notifyListeners();
    }
  }

  /// Industry slug for the home "My Brand" call.
  /// Right after deactivate -> login -> choose industry, CommonProvider.business
  /// is not loaded yet, so the slug used to be empty ("industry must be
  /// selected"). Wait for it (business accounts only); the industry the user
  /// just picked (saved_category_slug) is the fallback.
  Future<String> _resolveIndustrySlug(SharedPreferences prefs) async {
    String current() => _industrySlugFromProvider();

    void dump(String tag) => debugPrint(
      '🧪 SLUG[$tag] business=${provider.business == null ? "NULL" : "ok"} '
          'cat=${provider.business?.businessCategory?.slug} '
          'parent=${provider.business?.businessCategory?.parent?.slug} '
          'accountType=${provider.accountType} '
          'saved=${prefs.getString("saved_category_slug")}',
    );

    dump('start');
    var slug = current();
    if (slug.isNotEmpty) return slug;

    // Personal accounts have no industry.
    if (provider.accountType?.trim().toLowerCase() == 'personal') return '';

    // Wait a little for the business to arrive.
    for (var i = 0; i < 6 && slug.isEmpty; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      slug = current();
      if (provider.accountType?.trim().toLowerCase() == 'personal') return '';
    }
    if (slug.isNotEmpty) return slug;

    // Still nothing: ask the server for the business again (once).
    try {
      await _loadBusiness();
    } catch (e) {
      debugPrint('⚠️ businessApi retry error: $e');
    }
    slug = current();
    if (slug.isNotEmpty) return slug;

    // Last wait, then the industry the user picked at sign-up.
    for (var i = 0; i < 10 && slug.isEmpty; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      slug = current();
    }
    dump('after-wait');
    if (slug.isNotEmpty) return slug;

    return prefs.getString('saved_category_slug')?.trim() ?? '';
  }

  // ============================================================
  // PERSONAL ACCOUNT -> FREE WHATSAPP STATUS / DEVOTIONAL TEMPLATES
  // ============================================================

  /// Waits (max 10 s) until the account type is known.
  Future<String> _resolveAccountType() async {
    for (var i = 0; i < 20; i++) {
      var type = provider.accountType?.trim().toLowerCase() ?? '';
      // Same source the Home screen uses to hide the brand sections.
      if (type.isEmpty) {
        try {
          final dynamic me = provider.me;
          type = me?.data.accountType?.toString().trim().toLowerCase() ?? '';
        } catch (_) {}
      }
      if (type.isNotEmpty) return type;
      await Future.delayed(const Duration(milliseconds: 500));
    }
    return '';
  }

  bool _isFreeTemplate(TemplateModel template) {
    bool truthy(dynamic v) =>
        v == true || v == 1 || v?.toString().toLowerCase() == 'true';
    final dynamic t = template;
    try {
      if (truthy(t.isPremium)) return false;
    } catch (_) {}
    try {
      if (truthy(t.isLocked)) return false;
    } catch (_) {}
    return true;
  }

  /// Category slugs of "WhatsApp Status" and "Devotional". Each can be a top
  /// level category (take all its children) or a child of another category.
  List<String> _personalCategorySlugs() {
    bool wanted(String? name) {
      final n = name?.toLowerCase().replaceAll(' ', '') ?? '';
      return n.contains('whatsapp') || n.contains('devotional');
    }

    final slugs = <String>{};
    for (final category in _templateCategories) {
      final parentWanted = wanted(category.name);
      if (parentWanted && category.children.isEmpty) {
        slugs.add(category.slug?.trim() ?? '');
      }
      for (final child in category.children) {
        if (parentWanted || wanted(child.name)) {
          slugs.add(child.slug?.trim() ?? '');
        }
      }
    }
    slugs.remove('');
    return slugs.toList();
  }

  Future<List<TemplateModel>> _loadPersonalFreeTemplates() async {
    // The categories API runs in parallel: wait for it (max 15 s).
    for (var i = 0; i < 30 && _templateCategories.isEmpty; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
    }

    final slugs = _personalCategorySlugs();
    debugPrint(
      '👤 All categories: ${_templateCategories.map((c) => c.name).toList()}',
    );
    debugPrint('👤 Personal categories: $slugs');

    await Future.wait(
      slugs
          .where((slug) => templatesForCategory(slug).isEmpty)
          .map(fetchTemplatesByCategory),
    );

    final seen = <Object>{};
    final result = <TemplateModel>[];
    for (final slug in slugs) {
      final all = templatesForCategory(slug);
      debugPrint(
        '👤 $slug: total=${all.length} '
            'free=${all.where(_isFreeTemplate).length} '
            'error=${templateError(slug)}',
      );
      for (final template in all) {
        Object key = template;
        try {
          key = (template as dynamic).uid ?? template;
        } catch (_) {}
        if (_isFreeTemplate(template) && seen.add(key)) result.add(template);
      }
    }

    // No free template at all: show the first WhatsApp template.
    if (result.isEmpty) {
      for (final slug in slugs.where((s) => s.contains('whatsapp'))) {
        final all = templatesForCategory(slug);
        if (all.isNotEmpty) {
          debugPrint('👤 No free template, using first of $slug');
          return [all.first];
        }
      }
      debugPrint('👤 WhatsApp category has no templates');
    }
    return result;
  }

  /// "My Brand Posts", My Zone and the keyword check all use this, so the same
  /// request is sent only once.
  ///
  /// [type] is '' for image posts and [_videoType] for video posts. It is part
  /// of the cache key, so image and video answers never mix.
  late final _myBrand = (
      String industrySlug,
      String language,
      String keyword, [
        String type = '',
      ]) =>
      _shared(
        'brand:$type:$industrySlug:$language:$keyword',
            () => HomeRepository.instance.myBrandCategory(
          industrySlug: industrySlug,
          language: language,
          keyword: keyword,
          type: type,
        ),
            (r) => r.isSuccess && r.data?.success == true,
      );

  /// `type` value sent to the My Brand API for video posts.
  static const String _videoType = 'video';

  String? selectedKeyword;
  Future<void> fetchTemplatesByPopular({String? keyword}) async {
    debugPrint('🔥 fetchTemplatesByPopular started');

    selectedKeyword = keyword;
    if (!_isSilentRefresh) {
      _isLoadingPopularTemplates = true;
      notifyListeners();
    }
    _popularTemplatesError = null;

    try {
      // Personal account: never call the business "My Brand" API.
      if (await _resolveAccountType() == 'personal') {
        _popularTemplates = await _loadPersonalFreeTemplates();
        debugPrint('👤 Free templates: ${_popularTemplates.length}');
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final savedLanguages =
          prefs.getStringList('selected_language_codes') ?? ['en'];
      final industrySlug = await _resolveIndustrySlug(prefs);
      final language = savedLanguages.isNotEmpty ? savedLanguages.first : 'en';

      // Business account but no industry yet (or the account turned out to
      // be personal): do not call the API with an empty industry.
      if (industrySlug.isEmpty) {
        debugPrint('⛔ Popular skipped: industry slug empty');
        _popularTemplates = [];
        _popularTemplatesError = null;
        return;
      }

      debugPrint('🏷️ Keyword: $keyword');
      debugPrint('🏭 Industry: $industrySlug');
      debugPrint('🌐 Language: $language');

      final result = await _myBrand(industrySlug, language, keyword ?? '');

      debugPrint('📡 API success: ${result.isSuccess}');
      debugPrint('📦 API response: ${result.data}');

      if (result.isSuccess && result.data != null) {
        final response = result.data!;

        if (response.success == true) {
          _popularTemplates = response.data ?? [];
          _popularTemplatesError = null;
        } else {
          _popularTemplates = [];
          _popularTemplatesError = null;
        }
      } else {
        _popularTemplates = [];
        _popularTemplatesError = null;
        debugPrint('Popular API failed: ${result.error?.message}');
      }
    } catch (e, stackTrace) {
      _popularTemplatesError = null;
      debugPrint('❌ API Error: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isLoadingPopularTemplates = false;
      notifyListeners();
      debugPrint('🏁 API function ended');
    }
  }

  // ============================================================
  // MY BRAND VIDEO POSTS (same API as My Brand Posts, type=video,
  // own selected tag, own "tag has videos" check)
  // ============================================================

  List<TemplateModel> _videoTemplates = [];
  List<TemplateModel> get videoTemplates => _videoTemplates;

  bool _isLoadingVideoTemplates = false;
  bool get isLoadingVideoTemplates => _isLoadingVideoTemplates;

  /// Selected tag of the VIDEO section (independent of [selectedKeyword]).
  String? selectedVideoKeyword;

  int _videoRequest = 0;

  /// "My Brand Video Posts" is shown only when it has videos (or is loading).
  /// While a tag is selected it stays visible, so the user can deselect it.
  bool get showMyBrandVideoPosts =>
      _isLoadingVideoTemplates ||
          _videoTemplates.isNotEmpty ||
          (selectedVideoKeyword?.trim().isNotEmpty ?? false);

  Future<void> fetchVideoTemplates({String? keyword}) async {
    final request = ++_videoRequest;
    selectedVideoKeyword = keyword;
    if (!_isSilentRefresh) {
      _isLoadingVideoTemplates = true;
      notifyListeners();
    }

    try {
      // Personal account: no My Brand API.
      if (await _resolveAccountType() == 'personal') {
        if (request == _videoRequest) _videoTemplates = [];
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final languages =
          prefs.getStringList('selected_language_codes') ?? ['en'];
      final language = languages.isNotEmpty ? languages.first : 'en';
      final industrySlug = await _resolveIndustrySlug(prefs);

      if (industrySlug.isEmpty) {
        debugPrint('⛔ Video posts skipped: industry slug empty');
        if (request == _videoRequest) _videoTemplates = [];
        return;
      }

      debugPrint('🎬 Video keyword: $keyword | industry: $industrySlug');

      final result = await _myBrand(
        industrySlug,
        language,
        keyword ?? '',
        _videoType,
      );
      if (request != _videoRequest) return; // a newer tap won

      if (result.isSuccess && result.data?.success == true) {
        _videoTemplates = result.data?.data ?? [];
      } else {
        // API failed: keep what is on screen.
        debugPrint('Video API failed: ${result.error?.message}');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Video API error: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (request == _videoRequest) {
        _isLoadingVideoTemplates = false;
        notifyListeners();
      }
    }
  }

  // ============================================================
  // MY ZONE (own API call, not affected by the keyword chips)
  // ============================================================

  // MY ZONE (own API call, not affected by the keyword chips)
  // ============================================================

  List<TemplateModel> _zoneTemplates = [];
  List<TemplateModel> get zoneTemplates => _zoneTemplates;

  bool _isLoadingZoneTemplates = false;
  bool get isLoadingZoneTemplates => _isLoadingZoneTemplates;

  int _zoneRequest = 0;

  /// My Brand -> WhatsApp Status -> Celebrate Moments -> Devotional
  Future<void> fetchZoneTemplates() async {
    final request = ++_zoneRequest;
    if (!_isSilentRefresh) {
      _isLoadingZoneTemplates = true;
      notifyListeners();
    }

    try {
      List<TemplateModel> list = [];

      if (await _resolveAccountType() == 'personal') {
        list = await _loadPersonalFreeTemplates();
      } else {
        final prefs = await SharedPreferences.getInstance();
        final languages =
            prefs.getStringList('selected_language_codes') ?? ['en'];
        final industrySlug = await _resolveIndustrySlug(prefs);

        if (industrySlug.isNotEmpty) {
          final result = await _myBrand(
            industrySlug,
            languages.isNotEmpty ? languages.first : 'en',
            '',
          );

          if (result.isSuccess && result.data?.success == true) {
            list = result.data?.data ?? [];
          } else {
            debugPrint('My Zone API failed: ${result.error?.message}');
            // Screen-la already data irundha adhaye vechukkalaam
            if (_zoneTemplates.isNotEmpty) return;
          }
        }

        if (list.isEmpty) list = await _loadWhatsAppTemplates();
      }

      if (list.isEmpty) list = await _loadCelebrateDevotionalTemplates();

      if (request == _zoneRequest) _zoneTemplates = list;
    } catch (e, stackTrace) {
      debugPrint('My Zone error: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (request == _zoneRequest) {
        _isLoadingZoneTemplates = false;
        notifyListeners();
      }
    }
  }

  /// WhatsApp Status templates: free ones, or all when none is free.
  Future<List<TemplateModel>> _loadWhatsAppTemplates() async {
    // The categories API runs in parallel: wait for it (max 15 s).
    for (var i = 0; i < 30 && _templateCategories.isEmpty; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
    }

    bool isWhatsApp(String? name) =>
        name?.toLowerCase().replaceAll(' ', '').contains('whatsapp') ?? false;

    final slugs = <String>{};
    for (final category in _templateCategories) {
      final parent = isWhatsApp(category.name);
      if (parent && category.children.isEmpty) {
        slugs.add(category.slug?.trim() ?? '');
      }
      for (final child in category.children) {
        if (parent || isWhatsApp(child.name)) {
          slugs.add(child.slug?.trim() ?? '');
        }
      }
    }
    slugs.remove('');

    await Future.wait(
      slugs
          .where((slug) => templatesForCategory(slug).isEmpty)
          .map(fetchTemplatesByCategory),
    );

    final all = [for (final slug in slugs) ...templatesForCategory(slug)];
    final free = all.where(_isFreeTemplate).toList();
    return free.isNotEmpty ? free : all;
  }

  /// Celebrate Moments first; adhula data illana Devotional.
  Future<List<TemplateModel>> _loadCelebrateDevotionalTemplates() async {
    for (var i = 0; i < 30 && _templateCategories.isEmpty; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
    }

    for (final wanted in const ['celebrate', 'devotional']) {
      final all = <TemplateModel>[];

      for (final category in _templateCategories) {
        final name = category.name?.toLowerCase() ?? '';
        if (!name.contains(wanted)) continue;

        for (final child in category.children) {
          final slug = child.slug?.trim() ?? '';
          if (slug.isEmpty) continue;

          if (templatesForCategory(slug).isEmpty) {
            await fetchTemplatesByCategory(slug);
          }
          all.addAll(templatesForCategory(slug));

          // Slider-ku 4 podhum, extra API call vendaam
          if (all.where(_isFreeTemplate).length >= 4) break;
        }
        if (all.where(_isFreeTemplate).length >= 4) break;
      }

      if (all.isNotEmpty) {
        final free = all.where(_isFreeTemplate).toList();
        return free.isNotEmpty ? free : all;
      }
    }

    return [];
  }

  Future<void> refreshTemplateCategory(String slug) async {
    final categorySlug = slug.trim();

    if (categorySlug.isEmpty) return;

    _templatesByCategory.remove(categorySlug);
    _requests.removeWhere((key, _) => key.startsWith('category:$categorySlug:'));

    await fetchTemplatesByCategory(categorySlug);
  }

  int selectedCategoryIndex = 0;

  void onCategorySelected(int index) {
    if (index < 0 || index >= _templateCategories.length) {
      return;
    }

    selectedCategoryIndex = index;

    final slug = _templateCategories[index].slug?.trim();

    notifyListeners();

    if (slug != null && slug.isNotEmpty) {
      fetchTemplatesByCategory(slug);
    }
  }

  // Existing Lists & Controllers
  final List<MySpaceModel> _mySpaceList = [
    MySpaceModel(
      title: "CREATE NEW",
      icon: "assets/images/for_you.png",
      gradientColors: [
        const Color(0xFFF2BA4E).withValues(alpha: 0.3),
        const Color(0xFFF2BA4E),
      ],
    ),
    MySpaceModel(
      title: "FOR YOU",
      icon: "assets/images/user_tag.png",
      gradientColors: [
        const Color(0xFF4ED8F2).withValues(alpha: 0.3),
        const Color(0xFF4ED8F2),
      ],
    ),

    MySpaceModel(
      title: "FESTIVAL",
      icon: "assets/images/festival_calender.png",
      gradientColors: [
        const Color(0xFFF24E86).withValues(alpha: 0.3),
        const Color(0xFFF24E86),
      ],
    ),

    MySpaceModel(
      title: "MY BRAND",
      icon: "assets/images/briefcase.png",
      gradientColors: [
        const Color(0xFF69F24E).withValues(alpha: 0.3),
        const Color(0xFF69F24E),
      ],
    ),

    MySpaceModel(
      title: "BRAND SERIES",
      icon: "assets/images/brand_series.png",
      gradientColors: [
        const Color(0xFFF2BA4E).withValues(alpha: 0.3),
        const Color(0xFFF2BA4E),
      ],
    ),

    MySpaceModel(
      title: "BRAND FRAMES",
      icon: "assets/images/b_brush.png",
      gradientColors: [
        const Color(0xFF4ED8F2).withValues(alpha: 0.3),
        const Color(0xFF4ED8F2),
      ],
    ),

    MySpaceModel(
      title: "AI HUB",
      icon: "assets/images/ai_tool.png",
      gradientColors: [
        const Color(0xFFF24E86).withValues(alpha: 0.3),
        const Color(0xFFF24E86),
      ],
    ),
  ];

  final PageController zonePageController = PageController();
  int currentZoneIndex = 0;

  final PageController leadPageController = PageController();
  int currentLeadBannerIndex = 0;

  List<MySpaceModel> get mySpaceList => _mySpaceList;

  void updateZoneIndex(int index) {
    currentZoneIndex = index;
    notifyListeners();
  }

  void updateLeadBannerIndex(int index) {
    currentLeadBannerIndex = index;
    notifyListeners();
  }

  int selectedVideoCategoryIndex = 0;

  final List<String> videoCategories = [
    "Bakery and Cake",
    "Reviews",
    "Offers",
    "New Arrivals",
  ];

  final List<Map<String, String>> brandVideoPostsList = [
    {
      "thumbnail": "assets/images/bakedcaks.png",
      "videoUrl":
      "https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4",
    },
    {
      "thumbnail": "assets/images/bakedcaks.png",
      "videoUrl":
      "https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4",
    },
    {
      "thumbnail": "assets/images/bakedcaks.png",
      "videoUrl":
      "https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4",
    },
    {
      "thumbnail": "assets/images/bakedcaks.png",
      "videoUrl":
      "https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4",
    },
  ];

  Future<void>? _refreshing;

  /// Repeated pull-to-refresh while one is running does not call again.
  Future<void> refreshHomeScreen() {
    return _refreshing ??=
        _refreshAll().whenComplete(() => _refreshing = null);
  }

  Future<void> _refreshAll() async {
    _requests.clear(); // need fresh data
    // Keep the current UI visible; suppress section-level loading indicators.
    _isSilentRefresh = true;
    try {
      await Future.wait([
        fetchTemplateCategories(),
        fetchSpecialDays(range: 'month'),
        loadSavedBusinessData(),
      ]);
      // After the categories: personal accounts build their list from them.
      ZoneFrame.instance.markStale();
      await Future.wait([
        fetchTemplatesByPopular(keyword: selectedKeyword),
        fetchVideoTemplates(keyword: selectedVideoKeyword),
        fetchZoneTemplates(),
      ]);

      if (provider.isBusiness) {
        await loadKeyWords(forceRefresh: true);
      }
    } catch (e, stackTrace) {
      debugPrint('Home refresh error: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isSilentRefresh = false;
      // One final notification updates the screen with the refreshed data.
      notifyListeners();
    }
  }

  final Map<int, GlobalKey> _zoneKeys = {};

  GlobalKey zoneKey(int index) =>
      _zoneKeys.putIfAbsent(index, () => GlobalKey());

  bool _isDownloadingZone = false;
  bool get isDownloadingZone => _isDownloadingZone;

  /// Saves the currently visible My Zone card (template image + blue
  /// phone/email wave) to the gallery.
  /// Returns a message for the UI to show in a SnackBar.
  Future<String> downloadMyZone() async {
    if (_isDownloadingZone) return 'Download in progress';
    if (_zoneTemplates.isEmpty) return 'Nothing to download';

    _isDownloadingZone = true;
    notifyListeners();

    try {
      final index = zonePageController.hasClients
          ? (zonePageController.page ?? 0).round()
          : 0;

      final boundary =
      _zoneKeys[index]?.currentContext?.findRenderObject()
      as RenderRepaintBoundary?;

      if (boundary == null) return 'Nothing to download';

      if (!await Gal.hasAccess() && !await Gal.requestAccess()) {
        return 'Storage permission denied';
      }

      // Debug mode: wait a moment if the card has not been painted yet.
      if (boundary.debugNeedsPaint) {
        await Future.delayed(const Duration(milliseconds: 50));
      }

      final image = await boundary.toImage(pixelRatio: 3.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      if (data == null) return 'Download failed';

      await Gal.putImageBytes(
        data.buffer.asUint8List(),
        name: 'myzone_${DateTime.now().millisecondsSinceEpoch}',
      );

      return 'Saved to gallery';
    } catch (e, stackTrace) {
      debugPrint('❌ My Zone download error: $e');
      debugPrintStack(stackTrace: stackTrace);
      return 'Download failed';
    } finally {
      _isDownloadingZone = false;
      notifyListeners();
    }
  }

  void clearUserData() {
    _requests.clear(); // new user -> no old answers
    _keywordCheckScope = '';

    // Allow initialize() to run again for the next login.
    _initialized = false;
    _isInitialLoading = true;

    // User-specific data
    _businessName = "";

    // Popular templates / keywords
    _popularTemplates = [];
    _popularTemplatesError = null;
    _isLoadingPopularTemplates = false;
    selectedKeyword = null;
    _keyWords = [];
    _keywordHasTemplates.clear();
    _videoKeywordHasTemplates.clear();
    _videoKeywordCheckScope = '';
    _videoRequest++;
    _videoTemplates = [];
    _isLoadingVideoTemplates = false;
    selectedVideoKeyword = null;
    _keyWordsError = null;
    _isKeyWordsLoading = false;

    // Date / special days state
    _selectedDates = null;
    selectedDate = "2";
    _specialDays = [];
    _specialDaysRange = null;
    _availableDates = [];
    _selectedSpecialDaysRange = "month";
    _specialDaysError = null;
    _isLoadingSpecialDays = false;

    // Templates
    _templateCategories = [];
    _lastTreeCategories = []; // new user -> do not reuse the old tree
    _templatesByCategory.clear();
    _templateLoadingByCategory.clear();
    _templateErrorByCategory.clear();
    _celebrateChildren = [];
    _devotionalChildren = [];

    _categoryErrorMessage = null;
    _isLoadingCategories = false;

    // My Zone
    _zoneRequest++;
    _zoneTemplates = [];
    _isLoadingZoneTemplates = false;
    ZoneFrame.instance.reset();

    // Selection state
    selectedCategoryIndex = 0;
    selectedVideoCategoryIndex = 0;
    currentZoneIndex = 0;
    currentLeadBannerIndex = 0;

    notifyListeners();
  }

  void updateVideoCategoryIndex(int index) {
    selectedVideoCategoryIndex = index;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    SubscriptionRefresh.instance.removeListener(_onSubscriptionChanged);
    FramesRefresh.instance.removeListener(_onFramesChanged);
    CategoryRefresh.instance.removeListener(_onCategoryChanged);
    zonePageController.dispose();
    leadPageController.dispose();
    super.dispose();
  }
}