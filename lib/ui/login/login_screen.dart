import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../component/custom_widget.dart';
import '../../network/provider/auth_provider.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../utils/height_measure.dart';
import '../../widgets/button_widget.dart';
import '../../widgets/title_value_widget.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  /// Max width of the form on wide screens (landscape / tablet).
  static const double _maxFormWidth = 480;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const double _maxFormWidth = LoginScreen._maxFormWidth;

  /// Lets a tap anywhere on the mobile-number box open the keyboard.
  final FocusNode _mobileFocus = FocusNode();

  @override
  void dispose() {
    _mobileFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AuthProvider(),
      builder: (context, child) {
        final customColor = context.watch<CustomThemeProvider>().colors;
        final authProvider = context.watch<AuthProvider>();
        final theme = Theme.of(context).textTheme;

        return Scaffold(
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isLandscape = constraints.maxWidth > constraints.maxHeight;

              // ---------------- form (same in both layouts) ----------------
              final form = Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isLandscape) height20,
                    const TitleValueWidget(
                      title: "Create Professional Social Media Posts in Minutes",
                      subTitle:
                      "Join businesses creating eye-catching social media content with ready-made templates and powerful AI tools",
                      subTitleColor: Colors.red,
                    ),
                    const SizedBox(height: 10),

                    AppText(
                      "Get started with your mobile number",
                      style: TextStyle(
                        fontSize: AppFontSize.fontSize16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 10),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _mobileFocus.requestFocus(),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: customColor.borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText(
                              "Mobile number",
                              style: theme.bodySmall!.copyWith(
                                fontWeight: FontWeight.w600,
                                color: customColor.baseColor,
                              ),
                            ),
                            const SizedBox(height: 6),

                            TextFormField(
                              focusNode: _mobileFocus,
                              keyboardType: TextInputType.number,
                              onChanged: authProvider.updateMobile,
                              maxLength: 10,
                              decoration: const InputDecoration(
                                counterText: "",
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                              style: theme.bodyMedium!.copyWith(
                                fontWeight: FontWeight.w600,
                                color: customColor.baseColor,
                              ),
                            ),

                            // Validation error
                            if (authProvider.mobileError != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  authProvider.mobileError!,
                                  style: TextStyle(
                                    color: Colors.red,
                                    fontSize: AppFontSize.fontSize12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    height12,

                    ButtonWidget(
                      isLoading: authProvider.isLoginLoading,
                      buttonPress: () async {
                        debugPrint("🔥 GET OTP clicked");

                        final isValid = authProvider.submitLogin();

                        debugPrint("🔥 submitLogin result: $isValid");

                        if (!isValid) {
                          debugPrint("❌ submitLogin returned FALSE");
                          return;
                        }

                        debugPrint("✅ Calling apiSendOtp...");

                        final otpSent = await authProvider.apiSendOtp(
                          authProvider.mobileNumber,
                          "login",
                        );

                        if (otpSent && context.mounted) {
                          final prefs = await SharedPreferences.getInstance();

                          await prefs.setString(
                            'saved_mobile_number',
                            authProvider.mobileNumber,
                          );

                          if (!context.mounted) return;
                          Navigator.pushNamed(
                            context,
                            "/OtpScreen",
                            arguments: {'phone': authProvider.mobileNumber},
                          );
                        }
                      },
                      title: "GET OTP",
                      textStyle: theme.titleLarge!.copyWith(
                        color: customColor.whiteColor,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: customColor.redColor,
                      ),
                      // .h is based on screen height, which is small in
                      // landscape, so use a fixed height there.
                      height: isLandscape ? 50.0 : 54.h,
                    ),

                    isLandscape ? const SizedBox(height: 12) : height20,

                    // Terms and Privacy links
                    Center(
                      child: Padding(
                        padding: EdgeInsets.all(isLandscape ? 8.0 : 12.0.r),
                        child: RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            style: theme.bodyMedium!.copyWith(
                              fontSize: AppFontSize.fontSize14,
                            ),
                            children: [
                              TextSpan(
                                text: "By continuing, you agree to our ",
                                style: theme.bodyMedium!.copyWith(
                                  color: customColor.textColor,
                                ),
                              ),
                              TextSpan(
                                text: "Terms & Conditions",
                                style: theme.bodyMedium!.copyWith(
                                  color: customColor.baseColor,
                                ),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {},
                              ),
                              TextSpan(
                                text: " and ",
                                style: theme.bodyMedium!.copyWith(
                                  color: customColor.textColor,
                                ),
                              ),
                              TextSpan(
                                text: "Privacy Policy",
                                style: theme.bodyMedium!.copyWith(
                                  color: customColor.baseColor,
                                ),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {},
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );

              // ---------------- landscape: image left, form right ----------------
              if (isLandscape) {
                return SafeArea(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Image.asset(
                            "assets/images/login.png",
                            fit: BoxFit.contain,
                            alignment: Alignment.center,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 6,
                        child: Center(
                          child: SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxWidth: _maxFormWidth,
                              ),
                              child: form,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              // ---------------- portrait: image on top, form below ----------------
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 180.h,
                      width: double.infinity,
                      child: Image.asset(
                        "assets/images/login.png",
                        fit: BoxFit.fitWidth,
                        alignment: Alignment.topCenter,
                      ),
                    ),
                    // keeps the form readable on tablets in portrait
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: _maxFormWidth,
                        ),
                        child: form,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}