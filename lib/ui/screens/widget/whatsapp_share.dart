import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android mattum. Image / mp4 video ah nera antha app ku anuppum.
class WhatsAppShare {
  static const _channel = MethodChannel('mmb/whatsapp_share');

  /// [path] = phone la irukkara file path (URL illa).
  /// [app] = 'whatsapp', 'facebook' illa 'instagram'.
  /// false return aana: app install aagala, illa share fail.
  static Future<bool> share(
      String path, {
        String text = '',
        String app = 'whatsapp',
      }) async {
    try {
      final opened = await _channel.invokeMethod<bool>(
        'share',
        {'path': path, 'text': text, 'app': app},
      );
      return opened ?? false;
    } catch (e) {
      debugPrint('$app share failed: $e');
      return false;
    }
  }
}