import 'package:mmb_app/component/app_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/component/custom_widget.dart';
import 'package:mmb_app/ui/screens/favourite_templates_screen.dart';
import 'package:mmb_app/ui/screens/nearme_screen.dart';
import 'package:mmb_app/ui/screens/widget/legal_web_view_screen.dart';
import 'package:mmb_app/ui/subscription/seven_days_plan.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../component/home_appbar.dart';
import '../../network/provider/bottom_provider.dart';
import '../../network/provider/business_provider.dart';
import '../../network/provider/common_provider.dart';
import '../../network/provider/custom_theme_provider.dart';
import '../../network/provider/home_screen_provider.dart';
import '../../network/provider/plan_provider.dart';
import '../../network/provider/profile_screen_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../utils/theme/app.colors.dart';
import '../../widgets/button_widget.dart';
import '../industry/widgets/scaffold_widget.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String accountType = '';
  bool isLoading = true;
  String appVersion = '';

  @override
  void initState() {
    super.initState();
    _checkAccountType();
    _loadAppVersion();
  }

  bool _isPlanLoading = false;
  Future<void> _openMyPlan() async {
    if (_isPlanLoading) return; // double tap block
    _isPlanLoading = true;

    final navigator = Navigator.of(context, rootNavigator: true);

    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator(color: Colors.red)),
      ),
    );

    final planProvider = PlanProvider();
    bool hasActivePlan = false;

    try {
      hasActivePlan = await planProvider.fetchMySubscription();
    } finally {
      if (navigator.mounted) navigator.pop(); // loader close
      _isPlanLoading = false;
    }

    if (!mounted) return;

    // API fail aana (network / timeout / invalid response) -> screen open panna koodathu
    if (planProvider.subscriptionError != null) {
      AppToast.show(
        context,
        planProvider.subscriptionError!,
        type: ToastType.error,
      );
      return;
    }

    // Access pass (active / ended) -> pudhu design screen
    final passScreen = SevenDayPassScreen.fromResponse(
      planProvider.subscriptionData,
    );

    if (passScreen != null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => passScreen),
      );
      return;
    }

    if (hasActivePlan) {
      Navigator.pushNamed(context, "/MySubscriptionScreen");
    } else {
      Navigator.pushNamed(
        context,
        "/FreePlanScreen",
        arguments: {"showSkip": true},
      );
    }
  }

  /// Version from pubspec.yaml (`version: 1.2.0+5` -> "1.2.0").
  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => appVersion = info.version);
    } catch (e) {
      debugPrint('App version load error: $e');
    }
  }

  Future<void> _checkAccountType() async {
    final prefs = await SharedPreferences.getInstance();

    String type =
        CommonProvider.instance.accountType?.trim().toLowerCase() ?? '';
    if (type.isEmpty) {
      await CommonProvider.instance.loadMe(forceRefresh: true);

      type = CommonProvider.instance.accountType?.trim().toLowerCase() ?? '';
    }

    if (type.isEmpty) {
      type = (prefs.getString('account_type') ?? '').trim().toLowerCase();
    }

    if (!mounted) return;

    setState(() {
      accountType = type;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<CustomThemeProvider>();
    final isDark = themeProvider.isDarkMode;

    if (isLoading) {
      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF121212) : Colors.white,
        body: const Center(child: CircularProgressIndicator(color: Colors.red)),
      );
    }

    final Size size = MediaQuery.of(context).size;

    return Consumer<ProfileScreenProvider>(
      builder: (context, provider, child) {
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isDark
                ? Brightness.light
                : Brightness.dark,
            statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          ),
          child: CommonScaffold(
            isDarkMode: isDark,
            extendBodyBehindAppBar: true,
            appBar: PreferredSize(
              preferredSize: Size.fromHeight(70.h),
              child: HomeCustomAppBar(),
            ),

            body: Stack(
              children: [
                // Background starts from the top, behind the AppBar
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 300.h,
                  child: _profileBackground(
                    isDark,
                    Theme.of(context).scaffoldBackgroundColor,
                  ),
                ),

                // Existing body content
                SafeArea(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: size.width * 0.04,
                        vertical: 12.h,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (accountType == 'personal') ...[
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.fromLTRB(
                                20.w,
                                14.h,
                                20.w,
                                10.h,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1A1A1A)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(28.r),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF3A2022)
                                      : const Color(0xFFFFDADA),
                                  width: 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // =====================================================
                                  // TITLE + GIFT IMAGE
                                  // =====================================================

                                  Row(
                                    mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                    CrossAxisAlignment.center,
                                    children: [
                                      AppText(
                                        'Great News!',
                                        style: TextStyle(
                                          fontSize: AppFontSize.fontSize24,
                                          height: 1.1,
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? Colors.white
                                              : Colors.black,
                                        ),
                                      ),

                                      SizedBox(
                                        width: 48.w,
                                        height: 48.w,
                                        child: Image.asset(
                                          'assets/images/gift.png',
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                    ],
                                  ),

                                  SizedBox(height: 4.h),

                                  Row(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.center,
                                    children: [
                                      AppText(
                                        '20',
                                        style: TextStyle(
                                          fontSize: 52.sp,
                                          height: 0.9,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFFF5222D),
                                        ),
                                      ),

                                      SizedBox(width: 12.w),

                                      Expanded(
                                        child: AppText(
                                          'Free AI Credits\nhave been added to your account',
                                          style: TextStyle(
                                            fontSize: AppFontSize.fontSize13,
                                            height: 1.18,
                                            fontWeight: FontWeight.w600,
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),

                                  SizedBox(height: 4.h),

                                  // =====================================================
                                  // DESCRIPTION
                                  // =====================================================
                                  AppText(
                                    'Use your credits to explore AI tools and create\namazing content for yourself.',
                                    style: TextStyle(
                                      fontSize: AppFontSize.fontSize13,
                                      height: 1.25,
                                      fontWeight: FontWeight.w400,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF555555),
                                    ),
                                  ),

                                  SizedBox(height: 7.h),

                                  Row(
                                    children: [
                                      SizedBox(
                                        height: 42.h,
                                        child: ElevatedButton(
                                          onPressed: () {
                                            Navigator.pushNamed(
                                              context,
                                              "/ExploreAiToolScreen",
                                            );
                                          },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFFF5222D,
                                            ),
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 12.w,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                              BorderRadius.circular(10.r),
                                            ),
                                          ),
                                          child: AppText(
                                            'EXPLORE AI TOOLS',
                                            style: TextStyle(
                                              fontSize: AppFontSize.fontSize13,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),

                                      SizedBox(width: 10.w),

                                      TextButton(
                                        onPressed: () {
                                          // Credit usage
                                          Navigator.pushNamed(
                                            context,
                                            "/PlanUsageScreen",
                                          );
                                        },
                                        style: TextButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: AppText(
                                          'CREDIT USAGE',
                                          style: TextStyle(
                                            fontSize: AppFontSize.fontSize13,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFFF5222D),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: 6.h),

                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.fromLTRB(
                                20.w,
                                20.h,
                                20.w,
                                18.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF700000),
                                borderRadius: BorderRadius.circular(28.r),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppText(
                                    'Set Up Your Business',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: AppFontSize.fontSize21,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  SizedBox(height: 5.h),

                                  AppText(
                                    accountType == 'personal'
                                        ? 'Add your profile details, interests, and other information once, it makes your personal experience easier.'
                                        : 'Add your business name, category, contact details, and other information once, it makes creating content for your business easier.',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: AppFontSize.fontSize13,
                                      height: 1.4,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),

                                  SizedBox(height: 10.h),

                                  SizedBox(
                                    height: 42.h,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        if (accountType == 'personal') {
                                          provider.updateAccountType(context);
                                        } else {
                                          Navigator.pushNamed(
                                            context,
                                            "/BusinessDetailsScreen",
                                          );
                                        }
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFFF5222D,
                                        ),
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 16.w,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10.r,
                                          ),
                                        ),
                                      ),
                                      child: AppText(
                                        accountType == 'personal'
                                            ? 'COMPLETE MY PROFILE →'
                                            : 'SET UP MY BUSINESS →',
                                        style: TextStyle(
                                          fontSize: AppFontSize.fontSize13,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: 10.h),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildActionCard(
                                    title: 'My Profile',
                                    imagePath: "assets/images/personalcard.png",
                                    background: isDark
                                        ? const Color(0xFF1B2A38)
                                        : const Color(0xFFD3EEFD),
                                    onTap: () {
                                      Navigator.pushNamed(
                                        context,
                                        "/BusinessProfileScreen",
                                      );
                                    },
                                    isDark: isDark,
                                  ),
                                ),
                                SizedBox(width: 8.w),
                                Expanded(
                                  child: _buildActionCard(
                                    title: 'My Downloads',
                                    imagePath:
                                    "assets/images/document_download.png",
                                    background: isDark
                                        ? const Color(0xFF241D32)
                                        : const Color(0xFFF0EAFE),
                                    onTap: () {
                                      Navigator.pushNamed(
                                        context,
                                        "/MyDownloadsScreen",
                                      );
                                    },
                                    isDark: isDark,
                                  ),
                                ),
                              ],
                            ),

                            SizedBox(height: 10.h),

                            _buildSectionCard(
                              title: 'My Zone',
                              isDark: isDark,
                              children: [
                                _buildSettingsTile(
                                  title: 'My Plan',
                                  iconAsset: "assets/images/my_plan.png",
                                  isDark: isDark,
                                  onTap: _openMyPlan,
                                ),
                                _buildSettingsTile(
                                  title: 'Favourites',
                                  icon: Icons.favorite_border_rounded,
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const FavouriteTemplatesScreen(),
                                      ),
                                    );
                                  },
                                ),

                                _buildSettingsTile(
                                  title: 'Near Me',
                                  iconAsset: "assets/images/shop.png",
                                  isDark: isDark,
                                  onTap: () {
                                    /*Navigator.pushNamed(
                                  context,
                                  "/BusinessDetailsScreen",
                                );*/
                                  },
                                ),
                                _buildSettingsTile(
                                  title: 'AI Hub',
                                  iconAsset: "assets/images/ai_tool.png",
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.pushNamed(
                                      context,
                                      "/ExploreAiToolScreen",
                                    );
                                  },
                                  isLast: true,
                                ),
                              ],
                            ),

                            SizedBox(height: 20.h),
                          ] else ...[
                            Row(
                              children: provider.quickActions.map((item) {
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () => item.onTap(context),
                                    child: Container(
                                      margin: EdgeInsets.symmetric(
                                        horizontal: 3.w,
                                      ),
                                      height: 110,
                                      width: 110,
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF1D1D1D)
                                            : null,
                                        gradient: isDark
                                            ? null
                                            : LinearGradient(
                                          colors: item.gradientColors,
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          10.r,
                                        ),
                                        border: Border.all(
                                          color: isDark
                                              ? Colors.white10
                                              : Colors.black.withValues(
                                            alpha: .05,
                                          ),
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                        MainAxisAlignment.center,
                                        children: [
                                          Image.asset(
                                            item.iconPath,
                                            height: 30.h,
                                            width: 30.w,
                                            errorBuilder: (_, __, ___) {
                                              return Icon(
                                                Icons
                                                    .dashboard_customize_rounded,
                                                size: 24.sp,
                                                color: const Color(0xFFE53935),
                                              );
                                            },
                                          ),
                                          SizedBox(height: 5.h),
                                          AppText(
                                            item.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: isDark
                                                  ? Colors.white
                                                  : Colors.black,
                                              fontSize: AppFontSize.fontSize15,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            SizedBox(height: 10),
                            _buildSectionCard(
                              title: 'My Zone',
                              isDark: isDark,
                              children: [
                                _buildSettingsTile(
                                  title: 'My Plan',
                                  iconAsset: "assets/images/my_plan.png",
                                  isDark: isDark,
                                  onTap: _openMyPlan,
                                ),
                                _buildSettingsTile(
                                  title: 'Favourites',
                                  icon: Icons.favorite_border_rounded,
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const FavouriteTemplatesScreen(),
                                      ),
                                    );
                                  },
                                ),
                                _buildSettingsTile(
                                  title: 'Brand Series',
                                  iconAsset: "assets/images/direct.png",
                                  isDark: isDark,
                                  onTap: () {
                                    context
                                        .read<BottomNavProvider>()
                                        .updateIndex(1);
                                  },
                                ),

                                _buildSettingsTile(
                                  title: 'Near Me',
                                  iconAsset: "assets/images/shop.png",
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => const NearMeScreen()),
                                    );
                                  },
                                ),
                                _buildSettingsTile(
                                  title: 'AI Hub',
                                  iconAsset: "assets/images/ai_tool.png",
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.pushNamed(
                                      context,
                                      "/ExploreAiToolScreen",
                                    );
                                  },
                                  isLast: true,
                                ),
                              ],
                            ),
                            SizedBox(height: 10.h),

                            _buildSectionCard(
                              title: "My Business Settings",
                              isDark: isDark,
                              children: [
                                _buildSettingsTile(
                                  title: "Preferred Languages",
                                  subtitle: _languageSubtitle(provider),
                                  iconAsset: "assets/images/message_favorite.png",
                                  isDark: isDark,
                                  onTap: () async {
                                    await provider.fetchLanguage();

                                    if (!context.mounted) return;

                                    await _showLanguagesBottomSheet(context, provider, isDark);

                                    // Save pannina aprom tile-la latest data kaattanum
                                    if (!context.mounted) return;
                                    await provider.fetchLanguage();
                                  },
                                ),
                                /*  _buildSettingsTile(
                                  title: "Add Watermark",
                                  iconAsset: "assets/images/pet.png",
                                  isDark: isDark,
                                  trailingWidget: Switch(
                                    value: provider.isWatermarkEnabled,
                                    activeThumbColor: AppColors.appRed,
                                    onChanged: (value) {
                                      provider.toggleWatermark(value);
                                    },
                                  ),
                                  isLast: true,
                                ),*/
                              ],
                            ),

                            SizedBox(height: 20.h),
                          ],

                          _buildSectionCard(
                            title: "Help & Support",
                            isDark: isDark,
                            children: [
                              _buildSettingsTile(
                                title: "Help & Support",
                                iconAsset: "assets/images/help.png",
                                isDark: isDark,
                                onTap: () {
                                  Navigator.pushNamed(
                                    context,
                                    "/HelpSupportScreen",
                                  );
                                },
                              ),
                              _buildSettingsTile(
                                title: "FAQs",
                                iconAsset: "assets/images/faq.png",
                                isDark: isDark,
                                onTap: () {
                                  Navigator.pushNamed(context, "/FaqScreen");
                                },
                                isLast: true,
                              ),
                            ],
                          ),
                          SizedBox(height: 20.h),

                          _buildSectionCard(
                            title: "App Settings",
                            isDark: isDark,
                            children: [
                              _buildSettingsTile(
                                title: "Dark Mode",
                                iconAsset: "assets/images/moon.png",
                                isDark: isDark,
                                trailingWidget: Switch(
                                  value: isDark,
                                  activeThumbColor: AppColors.appRed,
                                  onChanged: (bool value) {
                                    themeProvider.toggleTheme(value);
                                  },
                                ),
                              ),
                              _buildSettingsTile(
                                title: "Notifications",
                                iconAsset: "assets/images/notification.png",
                                isDark: isDark,
                                onTap: () {
                                  Navigator.pushNamed(
                                    context,
                                    "/NotificationScreen",
                                  );
                                },
                                isLast: true,
                              ),
                            ],
                          ),

                          SizedBox(height: 20.h),

                          _buildSectionCard(
                            title: "About App",
                            isDark: isDark,
                            children: [
                              _buildSettingsTile(
                                title: "Feedback",
                                iconAsset: "assets/images/feedback.png",
                                isDark: isDark,
                                onTap: () {
                                  Navigator.pushNamed(
                                    context,
                                    "/FeedbackScreen",
                                  );
                                },
                              ),
                              _buildSettingsTile(
                                title: "Privacy Policy",
                                iconAsset: "assets/images/document_text.png",
                                isDark: isDark,
                                onTap: () => LegalWebViewScreen.open(
                                  context,
                                  title: "Privacy Policy",
                                  url: LegalLinks.privacyPolicy,
                                ),
                              ),
                              _buildSettingsTile(
                                title: "Terms & Conditions",
                                iconAsset: "assets/images/document_text.png",
                                isDark: isDark,
                                onTap: () => LegalWebViewScreen.open(
                                  context,
                                  title: "Terms & Conditions",
                                  url: LegalLinks.terms,
                                ),
                              ),
                              _buildSettingsTile(
                                title: "Refund Policy",
                                iconAsset: "assets/images/bill.png",
                                isDark: isDark,
                                onTap: () => LegalWebViewScreen.open(
                                  context,
                                  title: "Refund Policy",
                                  url: LegalLinks.refundPolicy,
                                ),
                              ),
                              _buildSettingsTile(
                                title: "Follow Us",
                                iconAsset: "assets/images/people.png",
                                isDark: isDark,
                                onTap: () => _showFollowUsSheet(context, isDark),
                              ),
                              _buildSettingsTile(
                                title: "Delete my Account",
                                iconAsset: "assets/images/user_remove.png",
                                isDark: isDark,
                                onTap: provider.isDeactivateLoading
                                    ? null
                                    : () {
                                  provider.showDeactivateDialog(context);
                                },
                                trailingWidget: provider.isDeactivateLoading
                                    ? SizedBox(
                                  width: 20.w,
                                  height: 20.w,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.red,
                                  ),
                                )
                                    : Icon(
                                  Icons.chevron_right_rounded,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87,
                                  size: 20.sp,
                                ),
                                isLast: true,
                              ),
                            ],
                          ),

                          SizedBox(height: 24.h),

                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.all(18.r),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20.r),
                              image: const DecorationImage(
                                image: AssetImage("assets/images/offer bg.png"),
                                fit: BoxFit.cover,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppText(
                                  "Build Your Brand with Brand Series",
                                  style: TextStyle(
                                    color: const Color(0xFF303F9F),
                                    fontSize: AppFontSize.fontSize18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                SizedBox(height: 6.h),
                                AppText(
                                  "Create consistent social media designs \nfor your business, all in one place.",
                                  style: TextStyle(
                                    color: Colors.black87,
                                    fontSize: AppFontSize.fontSize13,
                                  ),
                                ),
                                SizedBox(height: 12.h),
                                ElevatedButton(
                                  onPressed: () {
                                    context
                                        .read<BottomNavProvider>()
                                        .updateIndex(1);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF8C74F5),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10.r),
                                    ),
                                  ),
                                  child: const AppText(
                                    "Explore Now",
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          SizedBox(height: 20.h),

                          ButtonWidget(
                            isLoading: provider.isLogoutLoading,
                            buttonPress: () {
                              final parentContext = context;

                              showDialog(
                                context: parentContext,
                                builder: (dialogContext) {
                                  return AlertDialog(
                                    backgroundColor: isDark
                                        ? const Color(0xFF1E1E1E)
                                        : Colors.white,
                                    surfaceTintColor: Colors.transparent,
                                    title: AppText(
                                      "Logout",
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                    content: AppText(
                                      "Are you sure you want to logout?",
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () {
                                          Navigator.pop(dialogContext);
                                        },
                                        child: AppText(
                                          "Cancel",
                                          style: TextStyle(
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () async {
                                          Navigator.pop(dialogContext);

                                          await provider.logoutApi(
                                            parentContext,
                                          );
                                        },
                                        child: const AppText(
                                          "Logout",
                                          style: TextStyle(color: Colors.red),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                            title: "Logout",
                            textStyle: TextStyle(
                              color: Colors.red,
                              fontSize: AppFontSize.fontSize16,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(16.r),
                            ),
                            height: 54.h,
                          ),

                          SizedBox(height: 12.h),

                          Center(
                            child: AppText(
                              appVersion.isEmpty
                                  ? ""
                                  : "App Version $appVersion",
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 12.sp,
                              ),
                            ),
                          ),

                          SizedBox(height: 20.h),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
  /// API-la isActive == 1 irukkura languages-oda names.
  String? _languageSubtitle(ProfileScreenProvider provider) {
    final data = provider.plansData?.data;
    if (data == null) return null; // innum load aagala

    final names = data
        .where((l) => l.isActive == 1)
        .map((l) => l.name.trim())
        .where((n) => n.isNotEmpty)
        .toList();

    return names.isEmpty ? 'Select languages' : names.join(', ');
  }
  Widget _buildActionCard({
    required String title,
    required String imagePath,
    required Color background,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 10.h),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(
            color: isDark
                ? Colors.white10
                : Colors.black.withValues(alpha: .05),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              imagePath,
              width: 36.w,
              height: 36.w,
              fit: BoxFit.contain,
            ),

            SizedBox(height: 5.h),

            AppText(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark ? Colors.white : AppColors.darkBlack,
                fontSize: AppFontSize.fontSize16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SETTINGS TILE
  // ============================================================

  Widget _buildSettingsTile({
    required String title,
    required bool isDark,
    IconData? icon,
    String? iconAsset,
    String? subtitle,
    VoidCallback? onTap,
    Widget? trailingWidget,
    Color? iconColor,
    bool isLast = false,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8.r),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
            child: Row(
              children: [
                Container(
                  width: 27.w,
                  height: 27.w,
                  alignment: Alignment.center,
                  child: iconAsset != null
                      ? Image.asset(
                    iconAsset,
                    width: 16.w,
                    height: 16.w,
                    errorBuilder: (_, __, ___) {
                      return Icon(
                        icon ?? Icons.tune_rounded,
                        size: 16.sp,
                        color: iconColor ?? const Color(0xFFE53935),
                      );
                    },
                  )
                      : Icon(
                    icon ?? Icons.tune_rounded,
                    size: 16.sp,
                    color: iconColor ?? const Color(0xFFE53935),
                  ),
                ),

                SizedBox(width: 9.w),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isDark ? Colors.white : AppColors.appBlack,
                          fontSize: AppFontSize.fontSize15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      if (subtitle != null) ...[
                        SizedBox(height: 1.h),
                        AppText(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark
                                ? Colors.white38
                                : AppColors.lightedGrey,
                            fontSize: AppFontSize.fontSize14,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                trailingWidget ??
                    Icon(
                      Icons.chevron_right_rounded,
                      color: isDark ? Colors.white38 : Colors.black45,
                      size: 17.sp,
                    ),
              ],
            ),
          ),
        ),

        if (!isLast)
          Divider(
            height: 1,
            thickness: .5,
            indent: 46.w,
            endIndent: 10.w,
            color: isDark ? Colors.white10 : const Color(0xFFF0F0F0),
          ),
      ],
    );
  }

  Widget _buildSectionCard({
    required String title,
    required bool isDark,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE8E8E8),
        ),
        boxShadow: isDark
            ? null
            : [
          BoxShadow(
            color: Colors.black.withValues(alpha: .025),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12.w, 9.h, 12.w, 4.h),
            child: AppText(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark ? Colors.white : AppColors.darkBlack,
                fontSize: AppFontSize.fontSize18,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

// Replace clearUserSession() in profile_screen.dart with this.
Future<void> clearUserSession(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();

  // =========================================================
  // EXACT KEYS
  // =========================================================
  const exactKeys = <String>[
    // auth
    'is_logged_in', 'auth_token', 'refresh_token',
    // user
    'user_id', 'uid', 'mobile_number', 'phone_number',
    // account
    'account_type', 'role',
    // business / profile
    'is_business_completed',
    'business_uid', // used by BusinessDetailsScreen
    'business_name',
    'logo_s3_key', 'profile_s3_key', 'profile_photo_s3_key',
    // account selection / continue
    'continue', 'continue_status', 'showSkip',
    'selected_account', 'selected_account_type',
    // per-user preferences
    'selected_language_codes', 'recent_searches',
  ];
  for (final k in exactKeys) {
    await prefs.remove(k);
  }

  // =========================================================
  // PREFIX KEYS  (every saved_* / business_* value of the old user:
  // saved_business_name, saved_email, saved_mobile_number,
  // saved_business_image_path, saved_category_name, saved_category_slug ...)
  // Theme / onboarding keys are NOT touched.
  // =========================================================
  for (final k in prefs.getKeys().toList()) {
    if (k.startsWith('saved_') || k.startsWith('business_')) {
      await prefs.remove(k);
    }
  }

  // =========================================================
  // PROVIDER CLEAR
  // =========================================================
  try {
    final bp = context.read<BusinessProvider>();
    // BusinessProvider lives for the whole app run, so its text fields must
    // be emptied too, otherwise the next login shows the old user's data.
    bp.clearImage();
    bp.nameController.clear();
    bp.emailController.clear();
    bp.mobileController.clear();
    bp.setBusinessName('');
    bp.setEmail('');
    bp.setMobileNumber('');
  } catch (e) {
    debugPrint('BusinessProvider clear error: $e');
  }

  try {
    CommonProvider.instance.clearAll();
  } catch (e) {
    debugPrint('CommonProvider.instance clear error: $e');
  }

  try {
    context.read<HomeScreenProvider>().clearUserData();
  } catch (e) {
    debugPrint('HomeScreenProvider clear error: $e');
  }

  try {
    context.read<CommonProvider>().clearAll();
  } catch (e) {
    debugPrint('AuthProvider clear error: $e');
  }

  debugPrint('✅ COMPLETE USER SESSION CLEARED');
}

// ============================================================
// FOLLOW US  (social links bottom sheet)
// ============================================================

class _SocialLink {
  final String title;
  final String url;
  final IconData fallbackIcon;
  final String? iconAsset; // optional: unga pink icon assets irundha kudunga
  const _SocialLink(this.title, this.url, this.fallbackIcon, [this.iconAsset]);
}

const List<_SocialLink> _socialLinks = [
  _SocialLink(
    'Instagram',
    'https://www.instagram.com/makemybrandlive/',
    Icons.camera_alt_rounded,
    // "assets/images/instagram.png",
  ),
  _SocialLink(
    'Facebook',
    'https://www.facebook.com/people/Makemybrandlive/61567510457897/',
    Icons.facebook_rounded,
    // "assets/images/facebook.png",
  ),
  _SocialLink(
    'YouTube',
    'https://www.youtube.com/@makemybrandlive',
    Icons.play_circle_fill_rounded,
    // "assets/images/youtube.png",
  ),
  _SocialLink(
    'Threads',
    'https://www.threads.com/@makemybrandlive',
    Icons.alternate_email_rounded,
    // "assets/images/threads.png",
  ),
  _SocialLink(
    'X (Twitter)',
    'https://x.com/makemybrandlive',
    Icons.close_rounded,
    // "assets/images/x.png",
  ),
];

Future<void> _openSocialLink(BuildContext context, String url) async {
  try {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication, // app irundha app-la, illana browser-la
    );
    if (!ok && context.mounted) {
      AppToast.show(context, 'Could not open link', type: ToastType.error);
    }
  } catch (e) {
    debugPrint('Open link error: $e');
    if (context.mounted) {
      AppToast.show(context, 'Could not open link', type: ToastType.error);
    }
  }
}

void _showFollowUsSheet(BuildContext context, bool isDark) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true, // default 9/16 height limit remove aagum
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return Container(
        padding: EdgeInsets.fromLTRB(20.w, 20.h, 20.w, 12.h),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF181818) : Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  'Follow Us',
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize18,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                ),
                SizedBox(height: 16.h),
                ..._socialLinks.map((item) {
                  return Padding(
                    padding: EdgeInsets.only(bottom: 12.h),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16.r),
                      onTap: () async {
                        Navigator.pop(sheetContext);
                        await _openSocialLink(context, item.url);
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 14.w,
                          vertical: 16.h,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF252525)
                              : const Color(0xFFF8F8F8),
                          borderRadius: BorderRadius.circular(16.r),
                        ),
                        child: Row(
                          children: [
                            item.iconAsset != null
                                ? Image.asset(
                              item.iconAsset!,
                              width: 22.w,
                              height: 22.w,
                              errorBuilder: (_, __, ___) => Icon(
                                item.fallbackIcon,
                                size: 22.sp,
                                color: const Color(0xFFF5222D),
                              ),
                            )
                                : Icon(
                              item.fallbackIcon,
                              size: 22.sp,
                              color: const Color(0xFFF5222D),
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: AppText(
                                item.title,
                                style: TextStyle(
                                  fontSize: AppFontSize.fontSize16,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 20.sp,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> _showLanguagesBottomSheet(
    BuildContext context,
    ProfileScreenProvider provider,
    bool isDark,
    ) async {
  final languages = provider.plansData?.data ?? [];

  final List<String> selectedCodes = languages
      .where((language) => language.isActive == 1)
      .map((language) => language.code.trim())
      .where((code) => code.isNotEmpty)
      .toList();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            padding: EdgeInsets.all(20.w),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF181818) : Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      Expanded(
                        child: AppText(
                          'Languages',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize18,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                        },
                        icon: Icon(
                          Icons.close,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                    ],
                  ),

                  SizedBox(height: 8.h),

                  AppText(
                    'Your post, their language – connect better, reach wider!',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),

                  SizedBox(height: 16.h),

                  // Selected count
                  AppText(
                    '${selectedCodes.length} languages selected',
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize14,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),

                  SizedBox(height: 16.h),

                  // Language list from API
                  Wrap(
                    spacing: 10.w,
                    runSpacing: 10.h,
                    children: languages.map((language) {
                      final String code = language.code.trim();
                      final bool isActive = language.isActive == 1;
                      final bool isSelected = selectedCodes.contains(code);

                      return GestureDetector(
                        onTap: () {
                          if (!isActive || code.isEmpty) return;

                          setModalState(() {
                            if (isSelected) {
                              selectedCodes.remove(code);
                            } else {
                              selectedCodes.add(code);
                            }
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: EdgeInsets.symmetric(
                            horizontal: 16.w,
                            vertical: 10.h,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFFFFD3D3)
                                : (isDark
                                ? const Color(0xFF252525)
                                : Colors.white),
                            borderRadius: BorderRadius.circular(22.r),
                            border: !isSelected
                                ? Border.all(color: const Color(0xFFFFD3D3))
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppText(
                                language.name,
                                style: TextStyle(
                                  color: isSelected
                                      ? AppColors.appBlack
                                      : (isDark ? Colors.white : Colors.black),
                                  fontSize: AppFontSize.fontSize14,
                                  fontWeight: isSelected
                                      ? FontWeight.w400
                                      : FontWeight.w400,
                                ),
                              ),

                              // Select pannina mattum tick varum
                              /*  if (isSelected) ...[
                                SizedBox(width: 6.w),
                                Icon(
                                  Icons.check_circle,
                                  size: 16.sp,
                                  color: Colors.red,
                                ),
                              ],*/
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  SizedBox(height: 24.h),

                  // Save button
                  SizedBox(
                    width: double.infinity,
                    height: 48.h,
                    child: ElevatedButton(
                      onPressed: provider.isLanguageSaving
                          ? null
                          : () async {
                        final List<String> selectedLanguageCodes =
                        List<String>.from(selectedCodes);

                        debugPrint(
                          'Selected language codes: '
                              '$selectedLanguageCodes',
                        );

                        final prefs =
                        await SharedPreferences.getInstance();

                        await prefs.setStringList(
                          'selected_language_codes',
                          selectedLanguageCodes,
                        );

                        final success = await provider.saveLanguages(
                          languages: selectedLanguageCodes,
                          notifyPush: true,
                          notifyEmail: false,
                          notifyWhatsapp: true,
                        );

                        if (!sheetContext.mounted) return;

                        final overlay = Overlay.of(
                          sheetContext,
                          rootOverlay: true,
                        );

                        if (success) {
                          Navigator.pop(sheetContext);

                          AppToast.showOn(
                            overlay,
                            'Language preferences updated successfully',
                            type: ToastType.success,
                          );
                        } else {
                          AppToast.showOn(
                            overlay,
                            'Failed to update language preferences',
                            type: ToastType.error,
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      child: provider.isLanguageSaving
                          ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                          : AppText(
                        'Save',
                        style: TextStyle(
                          fontSize: AppFontSize.fontSize16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),

                  SizedBox(height: 8.h),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Header background. The light gradient image would cover the dark scaffold,
/// so dark mode uses a dark gradient that fades into the scaffold colour.
Widget _profileBackground(bool isDark, Color scaffoldColor) {
  if (isDark) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFF2A1A1C), scaffoldColor],
        ),
      ),
    );
  }
  return Image.asset(
    "assets/images/plan_gradient.png",
    fit: BoxFit.cover,
    alignment: Alignment.topCenter,
  );
}