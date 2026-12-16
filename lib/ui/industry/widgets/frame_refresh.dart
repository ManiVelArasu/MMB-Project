import 'package:flutter/foundation.dart';

/// Call [notifyChanged] after a frame is bought / added.
/// HomeScreenProvider listens and refreshes My Zone + My Brand Posts.
class FramesRefresh extends ChangeNotifier {
  FramesRefresh._();
  static final FramesRefresh instance = FramesRefresh._();

  void notifyChanged() => notifyListeners();
}