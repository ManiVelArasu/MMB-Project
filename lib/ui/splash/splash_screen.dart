import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../Repository/get_me_repository.dart';
import '../../core/api/api_handler.dart';
import '../../core/api/api_interceptor.dart';
import '../../core/api/enums/refreh_result.dart';
import '../../network/provider/common_provider.dart';

/// Splash screen that plays assets/video/mmb_video.mp4 full screen.
///
/// pubspec.yaml needs:
///   dependencies:
///     video_player: ^2.9.2
///   flutter:
///     assets:
///       - assets/images/
///       - assets/video/
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const String _videoAsset = 'assets/video/mmb_video.mp4';

  /// The app never waits longer than this for the video.
  static const Duration _maxVideoWait = Duration(seconds: 6);

  bool _isChecking = false;

  VideoPlayerController? _videoController;
  final Completer<void> _videoDone = Completer<void>();

  @override
  void initState() {
    super.initState();

    _initVideo();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUserStatusAndNavigate();
    });
  }

  @override
  void dispose() {
    _videoController?.removeListener(_onVideoTick);
    _videoController?.dispose();
    super.dispose();
  }

  // ============================================================
  // VIDEO
  // ============================================================

  Future<void> _initVideo() async {
    try {
      final c = VideoPlayerController.asset(
        _videoAsset,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _videoController = c;

      await c.initialize();
      await c.setLooping(false);
      await c.setVolume(0); // remove this line if the video has sound
      c.addListener(_onVideoTick);

      if (!mounted) return;
      setState(() {});
      await c.play();
    } catch (e) {
      debugPrint('❌ SPLASH VIDEO ERROR: $e');
      _finishVideo(); // video failed → don't block the app
    }
  }

  void _onVideoTick() {
    final v = _videoController?.value;
    if (v == null) return;

    if (v.hasError) {
      _finishVideo();
      return;
    }

    if (v.isInitialized &&
        v.duration > Duration.zero &&
        v.position >= v.duration - const Duration(milliseconds: 80)) {
      _finishVideo();
    }
  }

  void _finishVideo() {
    if (!_videoDone.isCompleted) _videoDone.complete();
  }

  // ============================================================
  // CHECK USER STATUS
  // ============================================================

  Future<void> _checkUserStatusAndNavigate() async {
    if (_isChecking) return;

    _isChecking = true;

    try {
      // ========================================================
      // SPLASH VIDEO (replaces the old 2 second delay)
      // ========================================================

      await _videoDone.future.timeout(_maxVideoWait, onTimeout: () {});

      if (!mounted) return;

      // ========================================================
      // SHARED PREFERENCES
      // ========================================================

      final prefs = await SharedPreferences.getInstance();

      // ========================================================
      // LOGIN / ONBOARD STATUS
      // ========================================================

      final bool isLoggedIn = prefs.getBool('is_logged_in') ?? false;

      final bool isOnboard = prefs.getBool('is_onboard') ?? false;

      // ========================================================
      // ONBOARDING CHECK
      // ========================================================

      if (!isOnboard) {
        debugPrint(
          "🚀 USER NOT ONBOARDED "
              "→ OnboardingScreen",
        );

        if (!mounted) return;

        Navigator.pushReplacementNamed(context, '/OnboardingScreen');

        return;
      }

      // ========================================================
      // LOGIN CHECK
      // ========================================================

      debugPrint("======================================");

      debugPrint("🔐 SPLASH LOGIN STATUS: $isLoggedIn");

      debugPrint("======================================");

      if (!isLoggedIn) {
        debugPrint(
          "🔐 USER NOT LOGGED IN "
              "→ LoginScreen",
        );

        _goToLogin();

        return;
      }

      // ========================================================
      // ACCESS TOKEN
      // ========================================================

      String? accessToken =
          prefs.getString('access_token') ?? prefs.getString('auth_token');

      // ========================================================
      // REFRESH TOKEN
      // ========================================================

      String? refreshToken = prefs.getString('refresh_token');

      debugPrint(
        "🔑 ACCESS TOKEN EXISTS: "
            "${accessToken != null && accessToken.isNotEmpty}",
      );

      debugPrint(
        "🔄 REFRESH TOKEN EXISTS: "
            "${refreshToken != null && refreshToken.isNotEmpty}",
      );

      // ========================================================
      // TOKEN VALIDATION
      // ========================================================

      if (accessToken == null ||
          accessToken.trim().isEmpty ||
          refreshToken == null ||
          refreshToken.trim().isEmpty) {
        debugPrint(
          "❌ SAVED TOKENS MISSING "
              "→ LoginScreen",
        );

        await _clearSessionAndLogin();

        return;
      }

      // ========================================================
      // RESTORE TOKENS
      // ========================================================

      await ApiHandler.instance.setTokens(
        token: accessToken,
        refreshToken: refreshToken,
      );

      debugPrint("✅ SAVED TOKENS RESTORED");

      // ========================================================
      // REFRESH ACCESS TOKEN
      // ========================================================

      debugPrint("🔍 CHECKING ACCESS TOKEN...");

      final tokenInterceptor = TokenRefreshInterceptor(ApiHandler.instance.dio);

      final RefreshResult refreshResult = await tokenInterceptor
          .refreshAccessTokenOnAppStart();

      // ========================================================
      // REFRESH SUCCESS
      // ========================================================

      if (refreshResult == RefreshResult.success) {
        debugPrint("======================================");

        debugPrint("✅ ACCESS TOKEN REFRESH SUCCESS");

        debugPrint("======================================");
      }
      // ========================================================
      // NETWORK ERROR
      // ========================================================
      else if (refreshResult == RefreshResult.networkError) {
        debugPrint("======================================");

        debugPrint("🌐 REFRESH API NETWORK ERROR");

        debugPrint("⚠️ KEEPING EXISTING SESSION");

        debugPrint("======================================");

        // Don't logout.
        // Don't clear tokens.
      }
      // ========================================================
      // INVALID REFRESH TOKEN
      // ========================================================
      else if (refreshResult == RefreshResult.invalidRefreshToken) {
        debugPrint("======================================");

        debugPrint("❌ REFRESH TOKEN INVALID / EXPIRED");

        debugPrint("🔐 SESSION EXPIRED → LoginScreen");

        debugPrint("======================================");

        await _clearSessionAndLogin();

        return;
      }
      // ========================================================
      // OTHER REFRESH FAILURE
      // ========================================================
      else {
        debugPrint("⚠️ TOKEN REFRESH FAILED");

        // Keep existing session.
      }

      // ========================================================
      // GET LATEST TOKENS
      // ========================================================

      final latestPrefs = await SharedPreferences.getInstance();

      accessToken =
          latestPrefs.getString('access_token') ??
              latestPrefs.getString('auth_token');

      refreshToken = latestPrefs.getString('refresh_token');

      // ========================================================
      // VERIFY LATEST TOKENS
      // ========================================================

      if (accessToken == null ||
          accessToken.trim().isEmpty ||
          refreshToken == null ||
          refreshToken.trim().isEmpty) {
        debugPrint("❌ TOKENS NOT AVAILABLE AFTER REFRESH");

        await _clearSessionAndLogin();

        return;
      }

      // ========================================================
      // RESTORE LATEST TOKENS
      // ========================================================

      await ApiHandler.instance.setTokens(
        token: accessToken,
        refreshToken: refreshToken,
      );

      debugPrint("✅ LATEST TOKENS RESTORED");

      // ========================================================
      // GET ME API
      // ========================================================

      debugPrint("📡 CALLING GET ME API...");

      final result = await GetMeRepository.instance.getMe();

      if (!mounted) return;

      // ========================================================
      // GET ME RESULT
      // ========================================================

      await result.when(
        // ======================================================
        // SUCCESS
        // ======================================================
        success: (meApiData) async {
          debugPrint("✅ GET ME API SUCCESS");

          await _handleGetMeSuccess(latestPrefs, meApiData);
        },

        // ======================================================
        // FAILURE
        // ======================================================
        failure: (error) async {
          debugPrint(
            "❌ GET ME API FAILED: "
                "${error.message}",
          );

          // ====================================================
          // ERROR MESSAGE
          // ====================================================

          final String message = error.message.toString().toLowerCase();

          // ====================================================
          // NETWORK ERROR
          // ====================================================

          final bool isNetworkError =
              message.contains('no internet') ||
                  message.contains('network') ||
                  message.contains('connection') ||
                  message.contains('failed host lookup') ||
                  message.contains('socketexception') ||
                  message.contains('timeout') ||
                  message.contains('timed out');

          if (isNetworkError) {
            debugPrint("======================================");

            debugPrint("🌐 GET ME NETWORK ERROR");

            debugPrint("⚠️ KEEPING SESSION");

            debugPrint("❌ NOT CLEARING TOKENS");

            debugPrint("======================================");

            return;
          }

          final int? statusCode = error.statusCode;

          if (statusCode == 401 || statusCode == 403) {
            debugPrint("======================================");

            debugPrint("🔐 GET ME AUTHENTICATION FAILED");

            debugPrint("🔐 STATUS: $statusCode");

            debugPrint("➡️ CLEARING SESSION");

            debugPrint("======================================");

            await _clearSessionAndLogin();

            return;
          }
        },
      );
    } catch (e, stackTrace) {
      debugPrint("❌ SPLASH ERROR: $e");

      debugPrintStack(stackTrace: stackTrace);

      // Don't automatically clear session.
      debugPrint(
        "⚠️ Unexpected splash error "
            "→ KEEP SESSION",
      );
    } finally {
      _isChecking = false;
    }
  }

  // ============================================================
  // ONBOARDING COMPLETED? (/me)
  // ============================================================

  /// /me says onboarding is finished (`onboarding.completed` or
  /// `onboarding_completed_at`). Read dynamically so it works with whatever
  /// fields your Me model has.
  bool _isOnboardingDone(dynamic meData) {
    try {
      final v = meData.onboardingCompletedAt;
      if (v != null && v.toString().trim().isNotEmpty) return true;
    } catch (_) {}
    try {
      final o = meData.onboarding;
      if (o != null && o.completed == true) return true;
    } catch (_) {}
    return false;
  }

  // ============================================================
  // HANDLE GET ME SUCCESS
  // ============================================================

  Future<void> _handleGetMeSuccess(
      SharedPreferences prefs,
      dynamic meApiData,
      ) async {
    try {
      // ========================================================
      // ACCOUNT TYPE
      // ========================================================

      final dynamic meData = meApiData.data;

      final dynamic onboarding = meData.onboarding;

      // Actual user account_type
      final String? userAccountType = meData.accountType
          ?.toString()
          .trim()
          .toLowerCase();

      // Onboarding account_type
      final String? onboardingAccountType = onboarding?.accountType
          ?.toString()
          .trim()
          .toLowerCase();

      // Prefer actual account_type
      final String? accountType =
      userAccountType != null && userAccountType.isNotEmpty
          ? userAccountType
          : onboardingAccountType;

      debugPrint("======================================");

      debugPrint("🚦 SPLASH ACCOUNT FLOW");

      debugPrint(
        "USER ACCOUNT TYPE      : "
            "$userAccountType",
      );

      debugPrint(
        "ONBOARDING ACCOUNT TYPE: "
            "$onboardingAccountType",
      );

      debugPrint(
        "FINAL ACCOUNT TYPE     : "
            "$accountType",
      );

      if (accountType != null && accountType.isNotEmpty) {
        await prefs.setString('account_type', accountType);
      }

      if (accountType == null || accountType.isEmpty) {
        debugPrint(
          "⚠️ ACCOUNT TYPE NOT FOUND "
              "→ PlansAndPricingScreen",
        );

        if (!mounted) return;

        Navigator.pushNamedAndRemoveUntil(
          context,
          "/AccountTypeScreen",
              (route) => false,
          arguments: {"showSkip": true},
        );

        return;
      }

      // ========================================================
      // ONBOARDING ALREADY COMPLETED (e.g. account created on web)
      //
      // /me -> onboarding.completed == true  /  onboarding_completed_at
      // Go straight to Home, no matter what the business API says.
      // ========================================================

      final bool onboardingDone = _isOnboardingDone(meData);

      debugPrint("ONBOARDING DONE        : $onboardingDone");

      if (onboardingDone) {
        debugPrint("✅ ONBOARDING COMPLETED → CustomBottomNavScreen");

        // Home needs business data for business accounts; don't block the
        // app start on it.
        if (accountType == "business") {
          try {
            await CommonProvider.instance.loadBusiness(forceRefresh: true);
          } catch (e) {
            debugPrint("⚠️ BUSINESS LOAD FAILED (ignored): $e");
          }
        }

        if (!mounted) return;

        Navigator.pushNamedAndRemoveUntil(
          context,
          "/CustomBottomNavScreen",
              (route) => false,
        );

        return;
      }

      // ========================================================
      // PERSONAL ACCOUNT
      // ========================================================

      if (accountType == "personal") {
        debugPrint("======================================");

        debugPrint("👤 PERSONAL ACCOUNT");

        debugPrint("Checking personal profile...");

        debugPrint("======================================");

        // ------------------------------------------------------
        // PERSONAL NAME
        // ------------------------------------------------------

        final String personalName = meData.name?.toString().trim() ?? "";

        // ------------------------------------------------------
        // PERSONAL IMAGE
        // ------------------------------------------------------

        final String personalImage =
            meData.profilePhotoS3Key?.toString().trim() ?? "";

        final bool hasName = personalName.isNotEmpty;

        final bool hasImage = personalImage.isNotEmpty;

        debugPrint("PERSONAL NAME  : $personalName");

        debugPrint("PERSONAL IMAGE : $personalImage");

        debugPrint("HAS NAME       : $hasName");

        debugPrint("HAS IMAGE      : $hasImage");

        // ======================================================
        // PERSONAL COMPLETE
        // ======================================================

        if (hasName) {
          debugPrint(
            "✅ PERSONAL PROFILE COMPLETE "
                "→ CustomBottomNavScreen",
          );

          if (!mounted) return;

          Navigator.pushNamedAndRemoveUntil(
            context,
            "/CustomBottomNavScreen",
                (route) => false,
          );

          return;
        }

        // ======================================================
        // PERSONAL INCOMPLETE
        // ======================================================

        debugPrint(
          "⚠️ PERSONAL PROFILE INCOMPLETE "
              "→ BusinessDetailsScreen",
        );

        if (!mounted) return;

        Navigator.pushNamedAndRemoveUntil(
          context,
          "/BusinessDetailsScreen",
              (route) => false,
        );

        return;
      }

      // ========================================================
      // BUSINESS ACCOUNT
      // ========================================================

      if (accountType == "business") {
        debugPrint("======================================");

        debugPrint("🏢 BUSINESS ACCOUNT");

        debugPrint("Calling Business API...");

        debugPrint("======================================");

        final commonProvider = CommonProvider.instance;

        // ======================================================
        // BUSINESS API
        // ======================================================

        final bool businessSuccess = await commonProvider.loadBusiness(
          forceRefresh: true,
        );

        // ======================================================
        // BUSINESS API FAILED / NO DATA
        // ======================================================

        if (!businessSuccess) {
          debugPrint(
            "⚠️ BUSINESS DATA NOT FOUND "
                "→ BusinessDetailsScreen",
          );

          if (!mounted) return;

          Navigator.pushNamedAndRemoveUntil(
            context,
            "/BusinessDetailsScreen",
                (route) => false,
          );

          return;
        }

        final business = commonProvider.business;

        // Business name
        final String businessName = business?.name?.toString().trim() ?? "";

        // Business logo
        final String businessImage =
            business?.logoS3Key?.toString().trim() ?? "";

        final bool hasName = businessName.isNotEmpty;

        final bool hasImage = businessImage.isNotEmpty;

        debugPrint("======================================");

        debugPrint("🏢 BUSINESS DATA");

        debugPrint("BUSINESS NAME : $businessName");

        debugPrint("BUSINESS LOGO : $businessImage");

        debugPrint("HAS NAME      : $hasName");

        debugPrint("HAS IMAGE     : $hasImage");

        debugPrint("======================================");

        // ======================================================
        // BUSINESS COMPLETE
        // ======================================================

        if (hasName) {
          debugPrint(
            "✅ BUSINESS PROFILE COMPLETE "
                "→ CustomBottomNavScreen",
          );

          if (!mounted) return;

          Navigator.pushNamedAndRemoveUntil(
            context,
            "/CustomBottomNavScreen",
                (route) => false,
          );

          return;
        }

        // ======================================================
        // BUSINESS INCOMPLETE
        // ======================================================

        debugPrint(
          "⚠️ BUSINESS PROFILE INCOMPLETE "
              "→ BusinessDetailsScreen",
        );

        if (!mounted) return;

        Navigator.pushNamedAndRemoveUntil(
          context,
          "/BusinessDetailsScreen",
              (route) => false,
        );

        return;
      }

      // ========================================================
      // UNKNOWN ACCOUNT TYPE
      // ========================================================

      debugPrint("⚠️ UNKNOWN ACCOUNT TYPE: $accountType");
    } catch (e, stackTrace) {
      debugPrint("❌ SPLASH GET ME HANDLING ERROR: $e");

      debugPrintStack(stackTrace: stackTrace);
    }
  }

  // ============================================================
  // CLEAR SESSION AND LOGIN
  // ============================================================

  Future<void> _clearSessionAndLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // ========================================================
      // CLEAR TOKENS
      // ========================================================

      await prefs.remove('access_token');

      await prefs.remove('auth_token');

      await prefs.remove('refresh_token');

      // ========================================================
      // LOGIN STATUS
      // ========================================================

      await prefs.setBool('is_logged_in', false);

      // ========================================================
      // ACCOUNT TYPE
      // ========================================================

      await prefs.remove('account_type');

      // ========================================================
      // CLEAR API TOKENS
      // ========================================================

      await ApiHandler.instance.clearTokens();

      debugPrint("🧹 SESSION CLEARED");
    } catch (e) {
      debugPrint("❌ FAILED TO CLEAR SESSION: $e");
    }

    if (!mounted) return;

    Navigator.pushNamedAndRemoveUntil(
      context,
      '/LoginScreen',
          (route) => false,
    );
  }

  // ============================================================
  // GO LOGIN
  // ============================================================

  void _goToLogin() {
    if (!mounted) return;

    Navigator.pushNamedAndRemoveUntil(
      context,
      '/LoginScreen',
          (route) => false,
    );
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final c = _videoController;
    final ready = c != null && c.value.isInitialized;

    return Scaffold(
      backgroundColor: AppColors.appRedColor, // shown until the video is ready
      body: SizedBox.expand(
        child: ready
            ? ClipRect(
          child: FittedBox(
            fit: BoxFit.cover, // fills the full screen on every phone
            child: SizedBox(
              width: c.value.size.width,
              height: c.value.size.height,
              child: VideoPlayer(c),
            ),
          ),
        )
            : const SizedBox.shrink(),
      ),
    );
  }
}