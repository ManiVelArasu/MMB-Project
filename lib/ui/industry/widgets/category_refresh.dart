import 'package:flutter/foundation.dart';

/// Fired when the user's business category was changed (Profile -> Edit ->
/// category). HomeScreenProvider listens and reloads the home screen data.
class CategoryRefresh extends ChangeNotifier {
  CategoryRefresh._();

  static final CategoryRefresh instance = CategoryRefresh._();

  void notifyChanged() => notifyListeners();
}