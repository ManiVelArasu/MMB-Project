import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../network/provider/auth_provider.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../utils/constants.dart';
import '../../utils/height_measure.dart';
import '../../utils/theme/app.fonts.dart';
import '../../widgets/button_widget.dart';
import '../../widgets/title_value_widget.dart';

/// Test number (9000000001) kudutha OTP fill aana udane auto-verify aaganuma?
const bool kAutoVerifyTestOtp = true;

class OtpScreen extends StatelessWidget {
  const OtpScreen({super.key});

  /// Max width of the content on wide screens (landscape / tablet).
  static const double _maxContentWidth = 480;

  @override
  Widget build(BuildContext context) {
    final args =
    ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final String receivedOtp = args?['otp'] ?? "";
    final String phone = args?['phone'] ?? "";

    return ChangeNotifierProvider(
      create: (_) {
        final provider = AuthProvider();
        if (phone.isNotEmpty) {
          provider.setMobileNumber(phone);
          provider.fillTestOtpIfNeeded();
        } else {
          provider.loadSavedMobileNumber();
        }
        return provider;
      },
      builder: (context, child) {
        final customColor = Provider.of<CustomThemeProvider>(context).colors;
        final theme = Theme.of(context).textTheme;

        return Consumer<AuthProvider>(
          builder: (context, authProvider, child) {
            // -----------------------------------------------------------
            // AUTO VERIFY: test number + OTP boxes full -> verify API call
            // -----------------------------------------------------------
            if (kAutoVerifyTestOtp && authProvider.shouldAutoVerify) {
              authProvider.markAutoVerifyDone();
              WidgetsBinding.instance.addPostFrameCallback((_) async {
                if (!context.mounted) return;
                debugPrint(
                  "🔥 AUTO VERIFY STARTED, OTP: ${authProvider.getOtp()}",
                );
                final res = await authProvider.verifyOtpApi(context);
                if (res == null) {
                  Fluttertoast.showToast(
                    msg: authProvider.errorMessage ??
                        "OTP verification failed",
                  );
                }
              });
            }

            final isLandscape =
                MediaQuery.orientationOf(context) == Orientation.landscape;

            // .h is based on the screen height (small in landscape) and .w on
            // the screen width (huge on tablets), so use fixed sizes there.
            final double boxW = isLandscape ? 48.0 : min(50.w, 56.0);
            final double boxH = isLandscape ? 48.0 : 50.h;
            final double boxRadius = isLandscape ? 14.0 : 16.r;
            final double buttonH = isLandscape ? 50.0 : 54.h;

            // ------------------------ main content ------------------------
            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                TitleValueWidget(
                  title: "OTP Verification",
                  subTitle:
                  "Enter the 6-digit verification code sent to your mobile number.",
                ),
                const SizedBox(height: 10),
                if (receivedOtp.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppText(
                      "Your OTP is: $receivedOtp",
                      style: TextStyle(
                        color: customColor.redColor,
                        fontWeight: FontWeight.bold,
                        fontSize: AppFontSize.fontSize16,
                      ),
                    ),
                  ),

                Container(
                  padding: EdgeInsets.symmetric(
                    vertical: isLandscape ? 10 : 16,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: customColor.borderColor),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: authProvider.isEditingMobile
                            ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextFormField(
                              keyboardType: TextInputType.phone,
                              autofocus: authProvider.isEditingMobile,
                              initialValue: authProvider.mobileNumber,
                              onChanged: authProvider.updateMobile,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                              style: theme.bodyMedium!.copyWith(
                                fontWeight: FontWeight.w600,
                                color: customColor.baseColor,
                              ),
                              enabled: authProvider.isEditingMobile,
                            ),
                            if (authProvider.mobileError != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: AppText(
                                  authProvider.mobileError!,
                                  style: TextStyle(
                                    color: Colors.red,
                                    fontSize: AppFontSize.fontSize12,
                                  ),
                                ),
                              ),
                          ],
                        )
                            : Text(
                          authProvider.mobileNumber.isEmpty
                              ? "Enter mobile number"
                              : authProvider.mobileNumber,
                          style: theme.bodyMedium!.copyWith(
                            color: authProvider.mobileNumber.isEmpty
                                ? Colors.grey
                                : customColor.baseColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          _showEditMobileDialog(
                            context,
                            authProvider,
                            customColor,
                            theme,
                          );
                        },
                        child: SvgPicture.asset("assets/icons/edit_ic.svg"),
                      ),
                    ],
                  ),
                ),
                height16,

                Stack(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: List.generate(6, (index) {
                        final bool isCurrentBox =
                            authProvider.controllers[index].text.isEmpty &&
                                (index == 0 ||
                                    authProvider
                                        .controllers[index - 1]
                                        .text
                                        .isNotEmpty);

                        return Container(
                          width: boxW,
                          height: boxH,
                          decoration: BoxDecoration(
                            color: const Color(0xffF8F8F8),
                            borderRadius: BorderRadius.circular(boxRadius),
                            border: Border.all(
                              color: isCurrentBox
                                  ? customColor.redColor
                                  : customColor.borderColor,
                              width: isCurrentBox ? 2.0 : 1.0,
                            ),
                          ),
                          child: Center(
                            child: authProvider
                                .controllers[index]
                                .text
                                .isEmpty &&
                                isCurrentBox
                                ? Container(
                              width: 12,
                              height: 2,
                              color: customColor.redColor,
                            )
                                : Text(
                              authProvider.controllers[index].text,
                              style: theme.bodyLarge!.copyWith(
                                fontWeight: FontWeight.w600,
                                color: customColor.blackColor,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),

                    // Hidden field that receives the typed / autofilled OTP.
                    // NOTE: no ValueKey(mobileNumber) here any more. Changing
                    // the key re-created the field while the keyboard was
                    // still connected to the old one -> 'attached' assertion.
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0.0,
                        child: _HiddenOtpField(
                          resetKey: authProvider.mobileNumber,
                          initialText: authProvider.isTestNumber
                              ? AuthProvider.testOtp
                              : null,
                          onChanged: (value) async {
                            for (int i = 0; i < 6; i++) {
                              if (i < value.length) {
                                authProvider.controllers[i].text = value[i];
                              } else {
                                authProvider.controllers[i].clear();
                              }
                            }

                            authProvider.notifyListeners();

                            // OTP 6 digits completed
                            if (value.length == 6 &&
                                !authProvider.isVerifyLoading) {
                              debugPrint("🔥 onChanged 6 digits -> verify");
                              final res =
                              await authProvider.verifyOtpApi(context);
                              if (res == null) {
                                Fluttertoast.showToast(
                                  msg: authProvider.errorMessage ??
                                      "OTP verification failed",
                                );
                              }
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),

                height12,
                Center(
                  child: Padding(
                    padding: EdgeInsets.all(isLandscape ? 6.0 : 12.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          "Didn't receive the code?",
                          style: theme.titleMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: customColor.baseColor,
                          ),
                        ),
                        InkWell(
                          onTap: authProvider.isReSendLoading
                              ? null
                              : () async {
                            if (authProvider.submitLogin()) {
                              String? otp = await authProvider.reSendOtp(
                                authProvider.mobileNumber,
                                "login",
                              );

                              if (otp != null && context.mounted) {
                                final prefs =
                                await SharedPreferences.getInstance();
                                await prefs.setString(
                                  'saved_mobile_number',
                                  authProvider.mobileNumber,
                                );

                                Fluttertoast.showToast(
                                  msg: "OTP Resent Successfully!",
                                );
                              }
                            }
                          },
                          child: authProvider.isReSendLoading
                              ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: customColor.redColor,
                            ),
                          )
                              : Text(
                            "Resend the code",
                            style: theme.titleMedium!.copyWith(
                              fontWeight: FontWeight.w600,
                              color: customColor.redColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );

            // ------------------------ CONTINUE button ------------------------
            final continueButton = ButtonWidget(
              isLoading: authProvider.isVerifyLoading,
              title: "CONTINUE",
              height: buttonH,
              textStyle: theme.titleLarge!.copyWith(
                color: customColor.whiteColor,
                fontWeight: FontWeight.w700,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: customColor.redColor,
              ),
              buttonPress: () async {
                debugPrint(
                  "🔥 CONTINUE clicked, OTP: ${authProvider.getOtp()}",
                );

                if (!authProvider.isOtpComplete()) {
                  Fluttertoast.showToast(msg: "Enter complete 6-digit OTP");
                  return;
                }

                final res = await authProvider.verifyOtpApi(context);
                if (res == null) {
                  Fluttertoast.showToast(
                    msg: authProvider.errorMessage ?? "OTP verification failed",
                  );
                }
              },
            );

            return Scaffold(
              // Landscape: the keyboard covers most of the screen, so the
              // content must move / scroll above it.
              resizeToAvoidBottomInset: isLandscape,
              appBar: AppBar(
                leading: IconButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  icon: SvgPicture.asset("assets/icons/back_icon.svg"),
                ),
                backgroundColor: customColor.whiteColor,
                surfaceTintColor: customColor.whiteColor,
              ),
              body: Stack(
                children: [
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final contentWidth = min(
                            constraints.maxWidth,
                            _maxContentWidth,
                          );

                          return Align(
                            alignment: isLandscape
                                ? Alignment.center
                                : Alignment.topCenter,
                            child: SizedBox(
                              width: contentWidth,
                              child: isLandscape
                              // landscape: everything scrolls together
                                  ? SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    content,
                                    const SizedBox(height: 8),
                                    continueButton,
                                    height12,
                                  ],
                                ),
                              )
                              // portrait: button stays at the bottom
                                  : Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: SingleChildScrollView(
                                      child: content,
                                    ),
                                  ),
                                  continueButton,
                                  height12,
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  if (authProvider.isVerifyLoading)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black26,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: customColor.redColor,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showEditMobileDialog(
      BuildContext context,
      AuthProvider authProvider,
      CustomColors customColor,
      TextTheme theme,
      ) {
    final currentNumber = authProvider.mobileNumber
        .replaceFirst(RegExp(r'^\+91'), '')
        .trim();

    final controller = TextEditingController(text: currentNumber);
    authProvider.newMobileInput = currentNumber;

    bool saving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return PopScope(
              // No back / outside close while the login API is running.
              canPop: !saving,
              child: AlertDialog(
                backgroundColor: customColor.whiteColor,
                title: Text(
                  "Change Mobile Number",
                  style: theme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: customColor.baseColor,
                  ),
                ),
                content: TextField(
                  controller: controller,
                  enabled: !saving,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  autofocus: true,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  onChanged: (value) {
                    authProvider.setNewMobileInput(value);
                  },
                  decoration: const InputDecoration(
                    counterText: "",
                    prefixText: "+91 ",
                    hintText: "Enter mobile number",
                  ),
                  style: theme.bodyMedium!.copyWith(
                    color: customColor.baseColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed:
                    saving ? null : () => Navigator.pop(dialogContext),
                    child: const Text(
                      "Cancel",
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: customColor.redColor,
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                      final number = controller.text;
                      if (number.length != 10) {
                        Fluttertoast.showToast(
                          msg: "Enter a valid 10-digit mobile number",
                        );
                        return;
                      }

                      // Close the keyboard connection first.
                      FocusScope.of(dialogContext).unfocus();

                      authProvider.setNewMobileInput(number);
                      setDialogState(() => saving = true);

                      // Calls the LOGIN send-OTP API for the new number.
                      final success =
                      await authProvider.updateAndSaveNewMobile();

                      if (!dialogContext.mounted) return;
                      setDialogState(() => saving = false);

                      if (success) {
                        Navigator.pop(dialogContext);
                        Fluttertoast.showToast(
                          msg: "OTP sent to +91 $number",
                        );
                      } else {
                        Fluttertoast.showToast(
                          msg: authProvider.errorMessage ??
                              authProvider.mobileError ??
                              "Unable to send OTP. Please try again.",
                        );
                      }
                    },
                    child: saving
                        ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Text(
                      "Save",
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then(
      // Dispose only AFTER the dialog close animation is over.
          (_) => Future.delayed(
        const Duration(milliseconds: 400),
        controller.dispose,
      ),
    );
  }
}

/// Invisible OTP input. It owns its own [TextEditingController], so when the
/// mobile number changes the SAME field is kept and only its text is reset
/// (no widget re-creation, no detached RenderEditable).
class _HiddenOtpField extends StatefulWidget {
  final String? initialText;

  /// Changes whenever the field text must be reset (the mobile number).
  final String resetKey;
  final ValueChanged<String> onChanged;

  const _HiddenOtpField({
    required this.initialText,
    required this.resetKey,
    required this.onChanged,
  });

  @override
  State<_HiddenOtpField> createState() => _HiddenOtpFieldState();
}

class _HiddenOtpFieldState extends State<_HiddenOtpField> {
  late final TextEditingController _controller =
  TextEditingController(text: widget.initialText ?? '');

  @override
  void didUpdateWidget(covariant _HiddenOtpField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetKey != widget.resetKey) {
      _controller.text = widget.initialText ?? '';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      autofillHints: const [AutofillHints.oneTimeCode],
      maxLength: 6,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: const InputDecoration(
        counterText: '',
        border: InputBorder.none,
      ),
      onChanged: widget.onChanged,
    );
  }
}