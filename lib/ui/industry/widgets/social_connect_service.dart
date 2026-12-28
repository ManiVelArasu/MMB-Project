import 'package:flutter/foundation.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';

enum SocialPlatform { facebook, instagram }

/// Facebook / Instagram account connect.
/// Instagram kum Facebook login dhaan use aagudhu: Instagram account
/// Business / Creator ah irundhu, oru Facebook Page oda link aagi irukkanum.
class SocialConnectService {
  static final facebookConnected = ValueNotifier<bool>(false);
  static final instagramConnected = ValueNotifier<bool>(false);

  static ValueNotifier<bool> notifierFor(SocialPlatform platform) =>
      platform == SocialPlatform.facebook
          ? facebookConnected
          : instagramConnected;

  /// Already login aagi irukka nu check pannum.
  static Future<void> refresh() async {
    try {
      final token = await FacebookAuth.instance.accessToken;
      facebookConnected.value = token != null;
      instagramConnected.value = token != null && await _hasInstagram();
    } catch (e) {
      debugPrint('Social status check failed: $e');
    }
  }

  /// Success na null return aagum, illana error message.
  /// User cancel pannaalum null dhaan.
  static Future<String?> connect(SocialPlatform platform) async {
    try {
      final result = await FacebookAuth.instance.login(
        permissions: [
          'public_profile',
          if (platform == SocialPlatform.instagram ||
              instagramConnected.value) ...[
            'pages_show_list',
            'instagram_basic',
          ],
        ],
      );

      if (result.status == LoginStatus.cancelled) return null;
      if (result.status != LoginStatus.success) {
        return result.message ?? 'Connect failed. Please try again.';
      }

      await refresh();

      if (platform == SocialPlatform.instagram && !instagramConnected.value) {
        return 'Instagram Business/Creator account kidaikkala. '
            'Adha unga Facebook Page oda link pannunga.';
      }
      return null;
    } catch (e) {
      return 'Connect failed: $e';
    }
  }

  /// Rendume ore Facebook login, so rendume disconnect aagum.
  static Future<void> disconnect() async {
    await FacebookAuth.instance.logOut();
    facebookConnected.value = false;
    instagramConnected.value = false;
  }

  static Future<bool> _hasInstagram() async {
    try {
      final data = await FacebookAuth.instance.getUserData(
        fields: 'accounts{instagram_business_account{id,username}}',
      );
      final pages = data['accounts']?['data'] as List? ?? const [];
      return pages.any((page) => page['instagram_business_account'] != null);
    } catch (e) {
      debugPrint('Instagram check failed: $e');
      return false;
    }
  }
}
