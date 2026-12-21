import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../Api Model/Template_model.dart';
import '../../Api Model/key_words_model.dart';
import '../../Repository/business_profile_repository.dart';
import '../../Repository/template_detail_repository.dart';
import '../../Repository/template_edit_repository.dart';
import '../../ui/screens/widget/filter_option.dart';
import 'common_provider.dart';
import 'search_provider.dart' show SearchFilterOption;

class TemplateDetailProvider extends ChangeNotifier {
  TemplateDetailProvider() {
    loadSavedImage();
    _loadFilterOptions();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  // ---------------- BOTTOM TAB ----------------
  // 0 = image, 1 = video, 2 = all (default: show everything)
  int _selectedIndex = 2;
  int get selectedIndex => _selectedIndex;
  void setSelectedIndex(int index) {
    _selectedIndex = index;
    notifyListeners();
  }

  // ---------------- FILTERS (same bar as the search screen) ----------------
  // IMAGE / VIDEO = selectedIndex (0 / 1, 2 = all). LANGUAGE, POST SIZE and
  // CATEGORIES are filters applied on the templates already loaded.
  List<SearchFilterOption> _languageOptions = [];
  List<SearchFilterOption> get languageOptions => _languageOptions;

  List<SearchFilterOption> _sizeOptions = [];
  List<SearchFilterOption> get sizeOptions => _sizeOptions;

  String? _tag;
  String? _language;
  String? _size;
  String? get tag => _tag;
  String? get language => _language;
  String? get size => _size;

  bool get hasActiveFilters => _tag != null || _language != null || _size != null;

  /// Category keywords as filter options (value = slug).
  List<SearchFilterOption> get tagOptions => _keyWords
      .map(
        (k) => SearchFilterOption(
      label: (k.name ?? '').trim(),
      value: (k.slug ?? '').trim(),
    ),
  )
      .where((o) => o.label.isNotEmpty && (o.value ?? '').isNotEmpty)
      .toList();

  Future<void> _loadFilterOptions() async {
    final results = await Future.wait([
      FilterOptionsLoader.languages(),
      FilterOptionsLoader.sizes(),
    ]);
    if (_disposed) return;
    _languageOptions = results[0];
    _sizeOptions = results[1];
    notifyListeners();
  }

  void setLanguage(String? value) {
    if (_language == value) return;
    _language = value;
    notifyListeners();
  }

  void setSize(String? value) {
    if (_size == value) return;
    _size = value;
    notifyListeners();
  }

  void setTag(String? value) {
    if (_tag == value) return;
    _tag = value;
    notifyListeners();
  }

  void clearFilters() {
    if (!hasActiveFilters) return;
    _tag = null;
    _language = null;
    _size = null;
    notifyListeners();
  }

  SearchFilterOption? _optionFor(List<SearchFilterOption> list, String? value) {
    for (final o in list) {
      if (o.value == value) return o;
    }
    return null;
  }

  bool _matchesLanguage(TemplateModel t) {
    if (_language == null) return true;
    final opt = _optionFor(_languageOptions, _language);
    final want = <String>{
      (opt?.label ?? '').toLowerCase().trim(),
      (opt?.trailing ?? '').toLowerCase().trim(),
      _language!.toLowerCase().trim(),
    }..remove('');

    final have = <String>{};
    for (final l in t.availableLanguages) {
      have.add((l.name ?? '').toLowerCase().trim());
      have.add((l.nativeName ?? '').toLowerCase().trim());
    }
    have.add((t.language?.name ?? '').toLowerCase().trim());
    have.remove('');

    return have.any(want.contains);
  }

  bool _matchesSize(TemplateModel t) {
    if (_size == null) return true;
    final opt = _optionFor(_sizeOptions, _size);
    final parts = (opt?.trailing ?? '').split('×');
    if (parts.length != 2) return true; // unknown dimensions -> do not hide
    final w = int.tryParse(parts[0].trim());
    final h = int.tryParse(parts[1].trim());
    if (w == null || h == null) return true;

    bool same(num? tw, num? th) => (tw ?? 0).toInt() == w && (th ?? 0).toInt() == h;

    if (same(t.templateSize?.width, t.templateSize?.height)) return true;
    for (final z in t.availableSizes) {
      if (same(z.width, z.height)) return true;
    }
    return false;
  }

  bool _matchesTag(TemplateModel t) {
    if (_tag == null) return true;
    final opt = _optionFor(tagOptions, _tag);
    final name = (opt?.label ?? '').toLowerCase().trim();
    final slug = _tag!.toLowerCase().trim();

    // Use the template's own tags when the model has them ...
    try {
      final raw = (t as dynamic).tags;
      if (raw is List && raw.isNotEmpty) {
        for (final e in raw) {
          final text = e is String
              ? e
              : '${(e as dynamic).slug ?? (e as dynamic).name ?? ''}';
          final v = text.toLowerCase().trim();
          if (v == slug || v == name) return true;
        }
        return false;
      }
    } catch (_) {}

    // ... otherwise fall back to the template name.
    final tn = (t.name ?? '').toString().toLowerCase();
    return name.isNotEmpty && tn.contains(name);
  }

  List<TemplateModel> _applyFilters(List<TemplateModel> list) {
    if (!hasActiveFilters) return list;
    return list
        .where((t) => _matchesLanguage(t) && _matchesSize(t) && _matchesTag(t))
        .toList();
  }

  // ---------------- RESIZE ----------------
  String _selectedResizeSize = "Post Square (1:1)";
  String get selectedResizeSize => _selectedResizeSize;

  void setResizeSize(String size) {
    _selectedResizeSize = size;
    notifyListeners();
  }

  // ---------------- REPOSITORY ----------------
  final TemplateRepository repository = TemplateRepository.instance;
  final CommonProvider commonProvider = CommonProvider.instance;

  final BusinessProfileRepository businessProfileRepository =
      BusinessProfileRepository.instance;

  // ---------------- SAVED IMAGE ----------------
  String? _savedImagePath;
  String? get savedImagePath => _savedImagePath;

  List<KeyWordsData> _keyWords = [];

  List<KeyWordsData> get keyWords => _keyWords;

  bool _isKeyWordsLoading = false;

  bool get isKeyWordsLoading => _isKeyWordsLoading;

  String? _keyWordsError;

  String? get keyWordsError => _keyWordsError;

  Future<bool> loadKeyWords({bool forceRefresh = false}) async {
    // =======================================================
    // PERSONAL → DO NOT CALL API
    // =======================================================

    if ((_keyWords.isNotEmpty || _isKeyWordsLoading) && !forceRefresh) {
      return true;
    }

    _isKeyWordsLoading = true;
    _keyWordsError = null;

    notifyListeners();

    try {
      var categorySlug =
          commonProvider.business?.businessCategory?.parent?.slug ?? '';

      // business category illana, current screen slug use pannum
      if (categorySlug.isEmpty) categorySlug = _categorySlug ?? '';

      // Category slug இல்லையென்றால் API call வேண்டாம்
      if (categorySlug.isEmpty) {
        _keyWordsError = "Business category slug not found";

        debugPrint("⚠️ Category slug empty → Keywords API SKIPPED");

        return false;
      }

      debugPrint("🏢 BUSINESS → Calling Keywords API");

      debugPrint("Category Slug: $categorySlug");

      final result = await businessProfileRepository.industryKeyWords(
        categorySlug,
      );

      final KeyWordsModel? data = result.data;

      if (data == null) {
        _keyWordsError = "Keywords data not found";

        return false;
      }

      _keyWords = data.data;

      debugPrint("================================");

      debugPrint("✅ KEYWORDS API SUCCESS");

      debugPrint(
        "Total Keywords : "
            "${_keyWords.length}",
      );

      for (final keyword in _keyWords) {
        debugPrint(
          "Keyword : ${keyword.name} | "
              "Slug : ${keyword.slug}",
        );
      }

      debugPrint("================================");

      return true;
    } catch (e, stackTrace) {
      _keyWordsError = e.toString();

      debugPrint("❌ Keywords API failed: $e");

      debugPrint("$stackTrace");

      return false;
    } finally {
      _isKeyWordsLoading = false;

      notifyListeners();
    }
  }

  Future<void> loadSavedImage() async {
    final prefs = await SharedPreferences.getInstance();
    _savedImagePath = prefs.getString('saved_business_image_path');
    notifyListeners();
  }

  // ---------------- TEMPLATES ----------------
  // Starts TRUE: before the first API call finishes the screen must show the
  // loader, never the "No templates found" empty state.
  bool _isLoading = true;
  bool get isLoading => _isLoading;

  // Becomes true after the first load attempt has finished (success or not).
  bool _hasLoaded = false;
  bool get hasLoaded => _hasLoaded;

  List<TemplateModel> _templates = [];
  List<TemplateModel> get templates => _templates;

  String? _categorySlug;
  String? get categorySlug => _categorySlug;

  // ---------------------------------------------------------------
  // OPEN FROM A TEMPLATE (home screen → tap)
  //   1. GET templates/{uid}                          → banner template
  //   2. GET templates?category={id}&limit=9&offset=0 → grid templates
  // ---------------------------------------------------------------
  Future<void> loadByTemplate({required String uid, int? categoryId}) async {
    final templateUid = uid.trim();

    // Reset all previous data before requesting a new template.
    _isLoading = true;
    _hasLoaded = false;
    _categorySlug = null;
    _selectedUid = templateUid.isEmpty ? null : templateUid;
    _templates = [];
    notifyListeners();

    if (templateUid.isEmpty) {
      _isLoading = false;
      _hasLoaded = true;
      notifyListeners();
      return;
    }

    final detailRepo = TemplateDetailRepository.instance;

    try {
      // 1) Always validate the tapped template first.
      // If this API returns 404 / failure / null, stop here.
      // Do NOT call the category templates API in that case.
      final singleResult = await detailRepo.templateByUid(templateUid);

      if (!singleResult.isSuccess || singleResult.data == null) {
        debugPrint(
          '❌ Template detail not found: '
              '${singleResult.error?.message ?? "No data found"}',
        );

        _templates = [];
        _selectedUid = null;
        return;
      }

      final TemplateModel single = singleResult.data!;

      // 2) Detail API succeeded. Now load the related category templates.
      final effectiveCategoryId = categoryId ?? single.categoryId;
      var list = <TemplateModel>[];

      if (effectiveCategoryId != null) {
        final listResult =
        await detailRepo.templatesByCategoryId(effectiveCategoryId);

        if (listResult.isSuccess && listResult.data != null) {
          list = List<TemplateModel>.from(listResult.data!.data);
        } else {
          debugPrint(
            '❌ Category templates error: '
                '${listResult.error?.message}',
          );
        }
      }

      // Keep the validated detail template as the banner item.
      // If the category API returns no items, the valid detail still appears.
      list.removeWhere((template) => template.uid == single.uid);
      list.insert(0, single);

      _templates = list;

      _selectedResizeSize = resizeTitleFor(
        single.templateSize?.width,
        single.templateSize?.height,
      );

      debugPrint('✅ Templates loaded: ${_templates.length}');
    } catch (e, st) {
      _templates = [];
      _selectedUid = null;
      debugPrint('❌ loadByTemplate exception: $e\n$st');
    } finally {
      _isLoading = false;
      _hasLoaded = true;
      notifyListeners();
    }
  }

  /// API size (width x height) → RESIZE option title
  String resizeTitleFor(int? w, int? h) {
    if (w == null || h == null || w <= 0 || h <= 0) {
      return 'Post Square (1:1)';
    }
    if (w == h) return 'Post Square (1:1)';
    if (w > h) return 'Post Horizontal';
    return (w / h) < 0.6 ? 'Story / Reel (9:16)' : 'Post Portrait (4:5)';
  }

  Future<void> getTemplatesByCategory(String slug, {String industry = ''}) async {
    final category = slug.trim();
    if (category.isEmpty) {
      debugPrint("❌ Category slug empty");
      _isLoading = false;
      _hasLoaded = true;
      notifyListeners();
      return;
    }

    _categorySlug = category;
    _isLoading = true;
    _selectedUid = null;
    _templates = [];
    notifyListeners();

    try {
      final result = await repository.templateApi(
        category: category,
        industry: industry,
      );

      result.when(
        success: (TemplatesResponseModel response) {
          _templates = response.data;
          debugPrint("✅ Templates loaded: ${_templates.length}");
        },
        failure: (error) {
          _templates = [];
          debugPrint("❌ Template API error: ${error.message}");
        },
      );
    } catch (e, st) {
      _templates = [];
      debugPrint("❌ Template exception: $e\n$st");
    } finally {
      _isLoading = false;
      _hasLoaded = true;
      notifyListeners();
    }
  }

  // ---------------- FILTERS ----------------
  bool _isType(TemplateModel t, List<String> types) {
    final type = t.templateType?.toLowerCase().trim() ?? '';
    return types.contains(type);
  }

  List<TemplateModel> get imageTemplates =>
      _templates.where((t) => _isType(t, ['image', 'images'])).toList();

  List<TemplateModel> get videoTemplates =>
      _templates.where((t) => _isType(t, ['video', 'videos'])).toList();

  List<TemplateModel> get allTemplates => _templates;

  // ---------------- SELECTED (TOP BANNER) TEMPLATE ----------------
  String? _selectedUid;

  /// Template shown in the top banner.
  /// Default → first image template (else first template).
  TemplateModel? get selectedTemplate {
    if (_templates.isEmpty) return null;

    if (_selectedUid != null) {
      for (final t in _templates) {
        if (t.uid == _selectedUid) return t;
      }
    }

    final images = imageTemplates;
    return images.isNotEmpty ? images.first : _templates.first;
  }

  void selectTemplate(String uid) {
    if (uid.isEmpty || uid == selectedTemplate?.uid) return;
    _selectedUid = uid;
    notifyListeners();
  }

  List<TemplateModel> _withoutSelected(List<TemplateModel> list) {
    final uid = selectedTemplate?.uid;
    return list.where((t) => t.uid != uid).toList();
  }

  // Grid lists → banner-la irukkura template thavira mathathu
  List<TemplateModel> get gridImageTemplates =>
      _applyFilters(_withoutSelected(imageTemplates));
  List<TemplateModel> get gridVideoTemplates =>
      _applyFilters(_withoutSelected(videoTemplates));
  List<TemplateModel> get gridAllTemplates =>
      _applyFilters(_withoutSelected(allTemplates));

  void clearTemplates() {
    _templates = [];
    _categorySlug = null;
    _selectedUid = null;
    notifyListeners();
  }
}