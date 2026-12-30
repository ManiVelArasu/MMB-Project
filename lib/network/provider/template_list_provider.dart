import 'package:flutter/material.dart';

import '../../Api Model/special_days.dart';
import '../../Repository/home_repository.dart';
import '../../core/api/models/api_result.dart';

class TemplateListProvider extends ChangeNotifier {
  final String? selectedDate;

  TemplateListProvider({this.selectedDate});

  // Template list screen-ku eppavum indha rendu thaan pogum
  static const String defaultType = 'festival';
  static const String defaultRange = 'year';

  bool isLoading = false;

  // True once data has been loaded successfully at least once.
  bool _hasLoadedOnce = false;
  // Whether the current load should show the loader on top of the screen.
  bool _showOverlayLoader = true;
  bool _disposed = false;

  SpecialDays? _specialDays;
  SpecialDays? get specialDays => _specialDays;

  /// First load: nothing to show yet, so the screen shows a full-screen loader.
  bool get isInitialLoading => isLoading && !_hasLoadedOnce;

  /// Refresh / date filter: the screen stays visible and a loader is drawn on
  /// top of it. Pull-to-refresh passes [showOverlayLoader] = false because the
  /// RefreshIndicator already shows its own spinner.
  bool get isRefreshing => isLoading && _hasLoadedOnce && _showOverlayLoader;

  Future<void> loadSpecialDays({
    String? type,
    String? range,
    String? fromDate,
    String? toDate,
    bool showOverlayLoader = true,
  }) async {
    _showOverlayLoader = showOverlayLoader;
    isLoading = true;
    _safeNotify();

    try {
      // caller enna kuduthaalum festival thaan pogum
      final r = (range == null || range.isEmpty) ? defaultRange : range;

      // Picked date range first, otherwise the date of the screen (if any).
      final bool hasRange = fromDate != null && toDate != null;
      final bool hasDay = selectedDate != null && selectedDate!.isNotEmpty;
      final String? from = hasRange ? fromDate : (hasDay ? selectedDate : null);
      final String? to = hasRange ? toDate : (hasDay ? selectedDate : null);

      // type and range are always sent, with or without dates.
      final ApiResult<SpecialDays> response =
      await HomeRepository.instance.specialDaysApi(
        from: from,
        to: to,
        type: defaultType,
        range: r,
      );

      if (response.data != null) {
        _specialDays = response.data;
        _hasLoadedOnce = true;
      }
    } catch (e) {
      debugPrint('Special Days API Error: $e');
    } finally {
      isLoading = false;
      _safeNotify();
    }
  }

  // The user can leave the screen while a request is still running.
  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}