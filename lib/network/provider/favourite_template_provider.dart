import 'package:flutter/foundation.dart';
import 'package:mmb_app/Repository/favourite_template_repository.dart';


import '../../Api Model/favourite_template_model.dart';

class FavouriteTemplateProvider extends ChangeNotifier {
  final FavouriteTemplateRepository _repository = FavouriteTemplateRepository();

  List<FavouriteTemplate> templates = [];
  bool isLoading = false;
  String? error;
  bool _disposed = false;

  Future<void> load() async {
    if (isLoading) return;
    isLoading = true;
    error = null;
    _notify();

    try {
      templates = await _repository.fetchFavourites();
    } catch (e) {
      debugPrint('Favourites load error: $e');
      error = 'Unable to load favourites';
    }

    isLoading = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
