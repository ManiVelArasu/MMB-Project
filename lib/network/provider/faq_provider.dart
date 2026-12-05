import 'package:flutter/material.dart';
import 'package:mmb_app/Api%20Model/faq_content.dart';
import 'package:mmb_app/Repository/faq_repository.dart';

class FaqProvider extends ChangeNotifier {
  /// Flat list of the API's `Faq` items (all categories together).
  final List<Faq> _faqList = [];

  /// Keys (uid) of the FAQs that are currently open.
  final Set<String> _expanded = {};

  bool _isLoading = false;
  String? _error;

  List<Faq> get faqList => _faqList;
  bool get isLoading => _isLoading;
  String? get error => _error;

  String _key(Faq f, int index) => f.uid ?? f.id ?? 'faq_$index';

  bool isExpanded(int index) {
    if (index < 0 || index >= _faqList.length) return false;
    return _expanded.contains(_key(_faqList[index], index));
  }

  void toggleExpansion(int index) {
    if (index < 0 || index >= _faqList.length) return;
    final key = _key(_faqList[index], index);
    if (!_expanded.remove(key)) _expanded.add(key);
    notifyListeners();
  }

  /// Loads the FAQs from the API (FaqRepository).
  Future<void> fetchFaqs() async {
    if (_isLoading) return;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await FaqRepository.instance.getFaqs();

      result.when(
        success: (FaqContentModel content) {
          _faqList
            ..clear()
            ..addAll(_flatten(content));
          _expanded.clear();
        },
        failure: (_) {
          _error = 'Unable to load FAQs. Please try again.';
        },
      );
    } catch (_) {
      _error = 'Unable to load FAQs. Please try again.';
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Categories -> one flat list of active FAQs, sorted by `display_order`.
  List<Faq> _flatten(FaqContentModel content) {
    int order(String? v) => int.tryParse(v ?? '') ?? 1 << 30;
    bool active(String? s) => (s ?? 'active').toLowerCase() == 'active';

    final categories = content.data.where((c) => active(c.status)).toList()
      ..sort((a, b) => order(a.displayOrder).compareTo(order(b.displayOrder)));

    final out = <Faq>[];
    for (final category in categories) {
      final faqs =
      category.faqs
          .where(
            (f) =>
        active(f.status) && (f.question ?? '').trim().isNotEmpty,
      )
          .toList()
        ..sort(
              (a, b) => order(a.displayOrder).compareTo(order(b.displayOrder)),
        );
      out.addAll(faqs);
    }
    return out;
  }
}