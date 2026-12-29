import 'package:flutter/material.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../Repository/auth_repository.dart';
import '../../core/api/api_handler.dart';
import '../../core/app_provider/my_notifier.dart';
import 'business_provider.dart';
import 'common_provider.dart';

class AuthProvider extends ChangeNotifier with MyNotifier {
  // ---------------------------------------------------------------------
  // TEST / DEMO ACCOUNT
  // ---------------------------------------------------------------------
  static const String testMobile = '9000000001';
  static const String testOtp = '305861';

  String _mobileNumber = "";
  String? mobileError;
  bool _isEditingMobile = false;

  final List<TextEditingController> _controllers = List.generate(
    6,
        (index) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(6, (index) => FocusNode());

  /// get
  String get mobileNumber => _mobileNumber;

  bool get isEditingMobile => _isEditingMobile;

  List<TextEditingController> get controllers => _controllers;

  List<FocusNode> get focusNodes => _focusNodes;

  /// Returns true when the current number is the test number
  /// (works with or without +91 prefix).
  bool get isTestNumber {
    final digits = _mobileNumber.replaceAll(RegExp(r'\D'), '');
    final last10 =
    digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
    return last10 == testMobile;
  }

  /// Fills the OTP boxes with the test OTP if the number is the test number.
  void fillTestOtpIfNeeded() {
    if (!isTestNumber) return;
    for (int i = 0; i < 6; i++) {
      _controllers[i].text = testOtp[i];
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // AUTO VERIFY (test number)
  // ---------------------------------------------------------------------
  bool _autoVerifyDone = false;

  /// True when test number + all 6 OTP boxes filled + not already verifying.
  bool get shouldAutoVerify =>
      isTestNumber && isOtpComplete() && !_isVerifyLoading && !_autoVerifyDone;

  void markAutoVerifyDone() => _autoVerifyDone = true;

  /// set method

  bool _isLoading = false;

  bool get isLoading => _isLoading;
  bool _isLoginLoading = false;
  bool get isLoginLoading => _isLoginLoading;

  bool _isReSendLoading = false;
  bool get isReSendLoading => _isReSendLoading;

  bool _isVerifyLoading = false;
  bool get isVerifyLoading => _isVerifyLoading;

  bool _isResendLoading = false;
  bool get isResendLoading => _isResendLoading;

  String newMobileInput = "";

  void setNewMobileInput(String val) {
    newMobileInput = val;
    notifyListeners();
  }

  String _formatIndianMobile(String phone) {
    String number = phone.trim();

    number = number.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (number.startsWith('+91')) {
      return number;
    }
    if (number.startsWith('91') && number.length == 12) {
      return '+$number';
    }
    if (number.length == 10) {
      return '+91$number';
    }

    return number;
  }

  /// OTP send aanadhum kaatura message.
  void _showOtpSentMessage(String phone, {bool resent = false}) {
    final number = phone.startsWith('+91') ? phone.substring(3) : phone;
    try {
      AppToast.global(
        resent
            ? "New OTP sent to +91 $number."
            : "We've sent an OTP to +91 $number.",
        type: ToastType.success,
      );
    } catch (e) {
      // Toast fail aanaalum OTP flow nikka koodadhu.
      debugPrint('OTP toast error: $e');
    }
  }

  /// Verify OTP fail aana server response-a paathu namma message tharum.
  /// Vera error (network, server down) na server message appadiye.
  String _otpErrorMessage(dynamic error) {
    final int? status = error.statusCode;
    if (status == null || status >= 500 || status == 429) return error.message;

    final text = '${error.message} ${error.serverData}'.toLowerCase();
    final wrong = RegExp(r'invalid|incorrect|wrong|mismatch|match');

    if (text.contains('expire') && !wrong.hasMatch(text)) {
      return "This OTP has expired. Please request a new one.";
    }
    if (wrong.hasMatch(text)) {
      return "That OTP doesn't match. Please check and try again.";
    }
    return error.message;
  }

  bool _isUpdateMobileLoading = false;
  bool get isUpdateMobileLoading => _isUpdateMobileLoading;

  /// "Change Mobile Number" -> Save: calls the LOGIN send-OTP API for the new
  /// number. The number is replaced only when the API succeeds, so a failed
  /// call never leaves the screen on a number that did not get an OTP.
  Future<bool> updateAndSaveNewMobile() async {
    if (_isUpdateMobileLoading) return false;

    final input = newMobileInput.trim();
    if (input.length != 10) {
      mobileError = "Please enter a valid 10-digit mobile number.";
      notifyListeners();
      return false;
    }

    _isUpdateMobileLoading = true;
    _errorMessage = null;
    mobileError = null;
    notifyListeners();

    try {
      final formattedPhone = _formatIndianMobile(input);

      // Same API + purpose as the login screen / resend.
      final result = await AuthRepository.instance.sendOtp(
        formattedPhone,
        "login",
      );

      final sent = await result.when(
        success: (data) => true,
        failure: (error) {
          _errorMessage = error.toString();
          return false;
        },
      );

      if (!sent) {
        _isUpdateMobileLoading = false;
        notifyListeners();
        return false;
      }

      // verifyOtpApi uses this exact value, so store the same +91 number
      // that the OTP was sent to.
      _mobileNumber = formattedPhone;
      _showOtpSentMessage(formattedPhone);

      // New number -> old OTP clear, test number na refill
      _autoVerifyDone = false;
      clearOtp();
      fillTestOtpIfNeeded();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_mobile_number', _mobileNumber);

      _isEditingMobile = false;
      _isUpdateMobileLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("Error saving mobile: $e");
      _errorMessage = e.toString();
      _isUpdateMobileLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> clearAuthDataForNewLogin() async {
    _mobileNumber = "";
    newMobileInput = "";
    _autoVerifyDone = false;
    clearOtp();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('saved_mobile_number');
    await prefs.remove('is_logged_in');

    notifyListeners();
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  bool isOtpComplete() {
    return _controllers.every(
          (controller) => controller.text.trim().isNotEmpty,
    );
  }

  String getOtp() {
    return _controllers.map((controller) => controller.text).join();
  }

  void clearOtp() {
    for (var controller in _controllers) {
      controller.clear();
    }
  }

  Future<bool> apiSendOtp(String phone, String purpose) async {
    _isLoginLoading = true;
    _errorMessage = null;

    final formattedPhone = _formatIndianMobile(phone);
    _mobileNumber = formattedPhone;

    notifyListeners();

    try {
      final result = await AuthRepository.instance.sendOtp(
        formattedPhone,
        purpose,
      );
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString('saved_mobile_number', formattedPhone);

      _isLoginLoading = false;
      notifyListeners();

      return await result.when(
        success: (data) {
          _showOtpSentMessage(formattedPhone);
          return true;
        },
        failure: (error) {
          _errorMessage = error.toString();
          notifyListeners();
          return false;
        },
      );
    } catch (e, stackTrace) {
      debugPrint("$stackTrace");

      _isLoginLoading = false;
      _errorMessage = e.toString();

      notifyListeners();

      return false;
    }
  }

  Future<String?> reSendOtp(String phone, String purpose) async {
    _isReSendLoading = true;
    _errorMessage = null;

    final formattedPhone = _formatIndianMobile(phone);

    _mobileNumber = formattedPhone;

    // Save +91 number
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('saved_mobile_number', formattedPhone);

    notifyListeners();

    try {
      // Send +91 number
      final result = await AuthRepository.instance.sendOtp(
        formattedPhone,
        purpose,
      );

      _isReSendLoading = false;
      notifyListeners();

      return await result.when(
        success: (data) {
          _showOtpSentMessage(formattedPhone, resent: true);
          return data.message;
        },
        failure: (error) {
          _errorMessage = error.toString();
          notifyListeners();
          return null;
        },
      );
    } catch (e) {
      _isReSendLoading = false;
      _errorMessage = e.toString();

      notifyListeners();

      return null;
    }
  }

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

  Future<Map<String, dynamic>?> verifyOtpApi(BuildContext context) async {
    final String enteredOtp = getOtp();

    debugPrint(
      "🔥 verifyOtpApi called | mobile: $_mobileNumber | otp: $enteredOtp",
    );

    if (enteredOtp.length < 6) {
      _errorMessage = "Please enter complete 6-digit OTP";
      notifyListeners();
      return null;
    }

    _isVerifyLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Server error toast ("Invalid OTP") vendaam: namma message
      // errorMessage vazhiya screen-la varum.
      final api = ApiHandler.instance;
      final toastBefore = api.showToastOnError;
      api.showToastOnError = false;
      final result = await AuthRepository.instance
          .verifyOtp(_mobileNumber, "login", enteredOtp, "android")
          .whenComplete(() => api.showToastOnError = toastBefore);

      return await result.when(
        success: (data) async {
          try {
            debugPrint("================================");
            debugPrint("✅ OTP API SUCCESS");
            debugPrint("API RESPONSE:");
            debugPrint(data.toString());
            debugPrint("================================");

            // =========================================================
            // TOKENS
            // =========================================================

            final String? accessToken = data['access_token']?.toString();

            final String? refreshToken = data['refresh_token']?.toString();

            if (accessToken == null || accessToken.isEmpty) {
              _errorMessage = "Login token missing";
              _isVerifyLoading = false;
              notifyListeners();
              return null;
            }

            if (refreshToken == null || refreshToken.isEmpty) {
              _errorMessage = "Refresh token missing";
              _isVerifyLoading = false;
              notifyListeners();
              return null;
            }

            // =========================================================
            // PREFS
            // =========================================================

            final prefs = await SharedPreferences.getInstance();

            // =========================================================
            // SAVE LOGIN DATA
            // =========================================================

            await prefs.setString('access_token', accessToken);

            await prefs.setString('refresh_token', refreshToken);

            await prefs.setString('saved_mobile_number', _mobileNumber.trim());

            await prefs.setBool('is_logged_in', true);

            // =========================================================
            // SET API TOKENS
            // =========================================================

            await ApiHandler.instance.setTokens(
              token: accessToken,
              refreshToken: refreshToken,
            );

            // =========================================================
            // COMMON PROVIDER
            // =========================================================

            final commonProvider = CommonProvider.instance;

            // =========================================================
            // ME API
            //
            // This API gives:
            // account_type = personal / business
            // =========================================================

            debugPrint("================================");
            debugPrint("👤 CALLING ME API");
            debugPrint("================================");

            final bool meSuccess = await commonProvider.loadMe(
              forceRefresh: true,
            );

            if (!meSuccess) {
              debugPrint("❌ ME API FAILED");

              _isVerifyLoading = false;

              _errorMessage =
                  commonProvider.meError ?? "Unable to load user details";

              notifyListeners();

              return null;
            }

            final String? accountType = commonProvider.accountType
                ?.trim()
                .toLowerCase();

            debugPrint("================================");
            debugPrint("👤 ME API SUCCESS");
            debugPrint("ACCOUNT TYPE : $accountType");
            debugPrint("================================");

            // =========================================================
            // ACCOUNT TYPE NOT FOUND
            //
            // NO PLAN CONDITION
            // NO PLAN DETAIL CONDITION
            // NO ACTIVE PLAN CONDITION
            //
            // Directly go to AccountTypeScreen
            // =========================================================

            if (accountType == null || accountType.isEmpty) {
              debugPrint("⚠️ ACCOUNT TYPE EMPTY");
              debugPrint("➡️ Going to AccountTypeScreen");

              _isVerifyLoading = false;
              notifyListeners();

              if (!context.mounted) {
                return data;
              }

              Navigator.pushNamedAndRemoveUntil(
                context,
                "/AccountTypeScreen",
                    (route) => false,
                arguments: {"showSkip": true},
              );

              return data;
            }

            // =========================================================
            // ONBOARDING ALREADY COMPLETED (e.g. account created on web)
            //
            // /me -> onboarding.completed == true  /  onboarding_completed_at
            // Go straight to Home, no matter what the business API says.
            // =========================================================

            final bool onboardingDone = _isOnboardingDone(
              commonProvider.me?.data,
            );

            if (onboardingDone) {
              debugPrint("✅ ONBOARDING COMPLETED → CustomBottomNavScreen");

              // Home needs business data for business accounts; don't block
              // the login on it.
              if (accountType == "business") {
                await commonProvider.loadBusiness(forceRefresh: true);
              }

              _isVerifyLoading = false;
              notifyListeners();

              if (!context.mounted) {
                return data;
              }

              Navigator.pushNamedAndRemoveUntil(
                context,
                "/CustomBottomNavScreen",
                    (route) => false,
              );

              return data;
            }

            // =========================================================
            // PERSONAL ACCOUNT
            // =========================================================

            if (accountType == "personal") {
              debugPrint("================================");
              debugPrint("👤 PERSONAL ACCOUNT");
              debugPrint("Checking ME profile data...");
              debugPrint("================================");

              final meData = commonProvider.me?.data;

              final String personalName = meData?.name?.toString().trim() ?? "";

              final String personalImage =
                  meData?.profilePhotoS3Key?.toString().trim() ?? "";

              final bool hasName = personalName.isNotEmpty;

              final bool hasImage = personalImage.isNotEmpty;

              debugPrint("================================");
              debugPrint("PERSONAL NAME  : $personalName");
              debugPrint("PERSONAL IMAGE : $personalImage");
              debugPrint("HAS NAME       : $hasName");
              debugPrint("HAS IMAGE      : $hasImage");
              debugPrint("================================");

              _isVerifyLoading = false;
              notifyListeners();

              if (!context.mounted) {
                return data;
              }

              // =======================================================
              // PERSONAL PROFILE COMPLETE
              // =======================================================

              if (hasName) {
                debugPrint(
                  "✅ PERSONAL PROFILE COMPLETE"
                      " → CustomBottomNavScreen",
                );

                Navigator.pushNamedAndRemoveUntil(
                  context,
                  "/CustomBottomNavScreen",
                      (route) => false,
                );
              }
              // =======================================================
              // PERSONAL PROFILE INCOMPLETE
              // =======================================================
              else {
                debugPrint(
                  "⚠️ PERSONAL PROFILE INCOMPLETE"
                      " → BusinessDetailsScreen",
                );

                Navigator.pushNamedAndRemoveUntil(
                  context,
                  "/BusinessDetailsScreen",
                      (route) => false,
                );
              }

              return data;
            }

            // =========================================================
            // BUSINESS ACCOUNT
            //
            // Business → BUSINESS API
            //
            // Check:
            // name
            // logo_s3_key
            //
            // If both exist → HOME
            // Otherwise → BUSINESS DETAILS
            // =========================================================

            if (accountType == "business") {
              debugPrint("================================");
              debugPrint("🏢 BUSINESS ACCOUNT");
              debugPrint("Calling Business API...");
              debugPrint("================================");

              final bool businessSuccess = await commonProvider.loadBusiness(
                forceRefresh: true,
              );

              // =======================================================
              // BUSINESS API FAILED / NO BUSINESS DATA
              // =======================================================

              if (!businessSuccess) {
                debugPrint(
                  "⚠️ BUSINESS DATA NOT FOUND"
                      " → BusinessDetailsScreen",
                );

                _isVerifyLoading = false;
                notifyListeners();

                if (!context.mounted) {
                  return data;
                }

                Navigator.pushNamedAndRemoveUntil(
                  context,
                  "/BusinessDetailsScreen",
                      (route) => false,
                );

                return data;
              }

              // =======================================================
              // BUSINESS DATA
              // =======================================================

              final business = commonProvider.business;

              final String businessName =
                  business?.name?.toString().trim() ?? "";

              final String businessImage =
                  business?.logoS3Key?.toString().trim() ?? "";

              final bool hasName = businessName.isNotEmpty;

              final bool hasImage = businessImage.isNotEmpty;

              debugPrint("================================");
              debugPrint("🏢 BUSINESS DATA");
              debugPrint("BUSINESS NAME : $businessName");
              debugPrint("BUSINESS IMAGE: $businessImage");
              debugPrint("HAS NAME      : $hasName");
              debugPrint("HAS IMAGE     : $hasImage");
              debugPrint("================================");

              _isVerifyLoading = false;
              notifyListeners();

              if (!context.mounted) {
                return data;
              }

              // =======================================================
              // BUSINESS COMPLETE
              // =======================================================

              if (hasName) {
                debugPrint(
                  "✅ BUSINESS PROFILE COMPLETE"
                      " → CustomBottomNavScreen",
                );

                Navigator.pushNamedAndRemoveUntil(
                  context,
                  "/CustomBottomNavScreen",
                      (route) => false,
                );
              }
              // =======================================================
              // BUSINESS INCOMPLETE
              // =======================================================
              else {
                debugPrint(
                  "⚠️ BUSINESS PROFILE INCOMPLETE"
                      " → BusinessDetailsScreen",
                );

                Navigator.pushNamedAndRemoveUntil(
                  context,
                  "/BusinessDetailsScreen",
                      (route) => false,
                );
              }

              return data;
            }

            // =========================================================
            // UNKNOWN ACCOUNT TYPE
            //
            // NO PLAN SCREEN
            // =========================================================

            debugPrint("⚠️ UNKNOWN ACCOUNT TYPE: $accountType");

            _isVerifyLoading = false;
            notifyListeners();

            if (!context.mounted) {
              return data;
            }

            Navigator.pushNamedAndRemoveUntil(
              context,
              "/AccountTypeScreen",
                  (route) => false,
              arguments: {"showSkip": true},
            );

            return data;
          } catch (e, stackTrace) {
            debugPrint("❌ OTP SUCCESS HANDLING ERROR: $e");

            debugPrintStack(stackTrace: stackTrace);

            _isVerifyLoading = false;
            _errorMessage = e.toString();

            notifyListeners();

            return null;
          }
        },

        // =========================================================
        // OTP API FAILURE
        // =========================================================
        failure: (error) {
          _isVerifyLoading = false;
          _errorMessage = _otpErrorMessage(error);

          debugPrint(
            "❌ OTP VERIFICATION FAILED: "
                "${error.message}",
          );

          notifyListeners();

          return null;
        },
      );
    } catch (e, stackTrace) {
      _isVerifyLoading = false;
      _errorMessage = e.toString();

      debugPrint("❌ OTP API EXCEPTION: $e");

      debugPrintStack(stackTrace: stackTrace);

      notifyListeners();

      return null;
    }
  }

  Future<void> resendOtp({
    required String phoneNumber,
    required Function(String) onCodeSent,
    required Function(String) onError,
  }) async {}

  Future<void> sendOtp({
    required String phoneNumber,
    required Function(String verificationId) onCodeSent,
    required Function(String error) onError,
  }) async {
    try {
      setLoading(true);
    } catch (e) {
      setLoading(false);
      onError(e.toString());
    }
  }

  void setMobileNumber(String value) {
    _mobileNumber = value;
    notifyListeners();
  }

  void setIsEditingMobile(bool value) {
    _isEditingMobile = value;
    notifyListeners();
  }

  void updateMobile(String value) {
    setMobileNumber(value.trim());

    if (mobileNumber.isEmpty) {
      mobileError = "Mobile number required";
    } else if (mobileNumber.length < 10) {
      mobileError = "Enter valid number";
    } else {
      mobileError = null;
    }

    notifyListeners();
  }

  bool validateMobile() {
    if (mobileNumber.isEmpty) {
      mobileError = "Mobile number is required";
      return false;
    }
    if (mobileNumber.length < 10) {
      mobileError = "Enter a valid 10-digit mobile number";
      return false;
    }

    mobileError = null;
    return true;
  }

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  void toggleMobileEdit() {
    if (isEditingMobile && mobileError != null) return;

    setIsEditingMobile(!isEditingMobile);
    notifyListeners();
  }

  bool submitLogin() {
    final isValid = validateMobile();
    notifyListeners();
    return isValid;
  }

  Future<void> loadSavedMobileNumber() async {
    final prefs = await SharedPreferences.getInstance();
    final savedNumber = prefs.getString('saved_mobile_number');
    if (savedNumber != null && savedNumber.isNotEmpty) {
      _mobileNumber = savedNumber;
      fillTestOtpIfNeeded();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    super.dispose();
    for (var controller in _controllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
  }
}