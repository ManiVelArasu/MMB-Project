class ApiEndpoints {
  ApiEndpoints._(); // no instances

  /// Build-time environment. Default = live, so a normal release build can
  /// never accidentally point to staging.
  ///   staging : flutter run   --dart-define=ENV=staging
  ///   live    : flutter build apk --release   (ENV not given = live)
  static const String env = String.fromEnvironment('ENV', defaultValue: 'live');
  static const bool isStaging = env == 'staging';

  // ── LIVE ──────────────────────────────────────────────────
  static const String _liveBaseUrl = 'https://api.makemybrand.live/api/v1';
  static const String _liveCdnUrl =
      'https://mmb-app.s3.ap-south-1.amazonaws.com';

  // ── STAGING ───────────────────────────────────────────────
  static const String _stagingBaseUrl =
      'https://lightslategray-llama-976293.hostingersite.com/api/v1';
  static const String _stagingCdnUrl =
      'https://temp-m2b-assets.s3.ap-south-1.amazonaws.com';

  // ── Active ────────────────────────────────────────────────
  static const String baseUrl = isStaging ? _stagingBaseUrl : _liveBaseUrl;
  static const String cdnImageUrl = isStaging ? _stagingCdnUrl : _liveCdnUrl;

  // ── Razorpay ──────────────────────────────────────────────
  /// Only the Key ID belongs in the app. NEVER put the Key Secret here.
  static const String _liveRazorpayKey = 'rzp_live_SouX7wD6xNT824'; // TODO: live Key ID
  static const String _stagingRazorpayKey = 'rzp_test_TWag5Xvk4KWWgY';
  static const String razorpayKey =
  isStaging ? _stagingRazorpayKey : _liveRazorpayKey;

  // ── Thumbnails ────────────────────────────────────────────
  /// New value on every app launch, so an updated thumbnail (same file name
  /// on the server) is not served from the old image cache.
  static final int _session = DateTime.now().millisecondsSinceEpoch;

  static String thumbnailUrl(String? key) {
    final k = key?.trim() ?? '';
    if (k.isEmpty) return '';
    if (k.startsWith('http')) return k;
    return '$cdnImageUrl/$k?v=$_session';
  }

  // ── Asset Categories ──────────────────────────────────────
  static const String assetCategories = '/asset-categories';

  static const String industries = '/industries';

  static const String plan = '/plans';

  static const String templateSize = '/template-sizes';
  static const String themes = '/brand-series?preview_variants=4';
  static String themesDetail(String varientId) => '/variants/$varientId';

  static const String templateCategory = '/template-categories';
  static const String templates = '/templates';


  // ── Auth ──────────────────────────────────────────────────
  static const String login = '/auth/send-otp';

  static const String verifyOtp = '/auth/verify-otp';

  ///refresh token
  static const String refreshToken = '/auth/refresh';

  static const String feedBack = '/feedback';

  static const String fileUpload = '/uploads/presign';
  static const String fileConfirm = '/uploads/confirm';

  static const String logout = '/auth/logout';

  static const String businessUpdate = '/businesses';
  static String businessDetail(String varientId) => '/businesses/$varientId';
  static const String user = '/users/me';

  static const String language = '/languages';

  static const String notification = '/notifications';

  static const String specialDays = '/special-events';

  static const String frames = '/frames';

  static const String accountDeactivate = '/users/me/deactivate';

  static const String Business = '/businesses';

  static const String keyWords = '/tags';

  static const String notificationReadAll = '/notifications/read-all';

  static const String unReadCount = '/notifications/summary';

  static String industryKeyWords(String industrySlug) =>
      '/industries/${industrySlug}/keywords';

  static String notificationReadOne(String notificationUid) =>
      '/notifications/${notificationUid}/read';

  static String invoice(String invoiceId) =>
      '/subscriptions/payments/${invoiceId}/document';

  static const String project = '/projects';
  static const String subscription = '/subscriptions';
  static const String subscriptionPayment = '/subscriptions/payments';
  static const String planUsage = '/quota/usage';
  static const String cancelPlan = '/subscriptions/me/cancel-renewal';
  static const String aiPlan = '/quota/packs';
  static const String verify = '/subscriptions/payment/verify';
  static const String access = '/subscriptions/access-pass';
  static const String asset = '/assets';
  static String quota(String quotaId) => '/quota/packs/${quotaId}/purchase';
  static const String favouriteTemplates = '/users/me/favourites/templates';
  static String favoriteTemplate(String templateId) =>
      '/users/me/favourites/templates/${templateId}';

  static String get productList => '/products';
  static String productListTemplate(String templateId) =>
      '/products/${templateId}';

  static String get upload => '/uploads';

  static String get framesCategories => '/frames/categories';
  static String get framesMine => '/frames/mine';
  static const String businessFramesUpdate = '/businesses/me';

  // ── AI ────────────────────────────────────────────────────
  /// GET  list of AI tools and their credit cost
  static const String aiOperations = '/ai/operations';

  /// POST run one AI tool (needs Idempotency-Key header)
  static String aiOperation(String name) => '/ai/operations/$name';

  /// GET  status / result of an AI job
  static String aiJob(String jobId) => '/ai/jobs/$jobId';

  /// GET  list of AI jobs, eg. /ai/jobs?status=done
  static const String aiJobs = '/ai/jobs';

  /// Operation names used in aiOperation(...)
  static const String aiOpBgRemover = 'ai_bg_remover';
  static const String aiOpImageStandard = 'image.standard';

  /// GET uploads?slot=media_library&limit=20
  static const String mediaLibrarySlot = 'media_library';
  static const String faq = '/faq-categories';
}
/*
flutter build apk --dart-define=ENV=staging*/
/*flutter run --dart-define=ENV=staging*/
/*
flutter build apk --release*/

/*flutter build appbundle --release*/

/*
--dart-define=ENV=staging*/