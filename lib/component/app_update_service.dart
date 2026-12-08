import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';

class AppUpdateService {
  static Future<void> check() async {
    if (!Platform.isAndroid) return;
    try {
      final info = await InAppUpdate.checkForUpdate();

      if (info.updateAvailability ==
          UpdateAvailability.developerTriggeredUpdateInProgress) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }

      if (info.updateAvailability != UpdateAvailability.updateAvailable) return;

      if (info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();   // full screen, force update
      } else if (info.flexibleUpdateAllowed) {
        await InAppUpdate.startFlexibleUpdate();      // background download
        await InAppUpdate.completeFlexibleUpdate();   // install + restart
      }
    } catch (e) {
      debugPrint('In-app update error: $e');
    }
  }
}