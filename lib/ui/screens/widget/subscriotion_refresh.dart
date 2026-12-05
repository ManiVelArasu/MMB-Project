import 'package:flutter/foundation.dart';

/// App-wide "plan was bought / activated" signal.
///
/// HomeScreenProvider, EditorProvider and the editor screen listen to it and
/// reload their template APIs, so `is_locked` becomes false and the watermark
/// / "Unlock & Download" dialog disappear without restarting the app.
class SubscriptionRefresh extends ChangeNotifier {
  SubscriptionRefresh._();

  static final SubscriptionRefresh instance = SubscriptionRefresh._();

  int _version = 0;
  int get version => _version;

  /// Call ONCE, after the backend confirms the subscription is active.
  void notifyPurchased() {
    _version++;
    notifyListeners();
  }
}