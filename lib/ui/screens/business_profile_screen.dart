import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/network/provider/common_provider.dart';
import 'package:mmb_app/ui/screens/profile_screen.dart';
import 'package:mmb_app/ui/screens/widget/business_card.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:provider/provider.dart';
import '../../component/appbar_widget.dart';
import '../shimmer/app_loading.dart';
import '../shimmer/business_profile_shimmer.dart';
import '../../component/common_heading_text.dart';
import '../../component/custom_widget.dart';
import '../../core/api/api_endpoints.dart';
import '../../network/provider/bottom_provider.dart';
import '../../network/provider/business_provider.dart';
import '../../network/provider/businessprofile_provider.dart';

import '../../network/provider/custom_theme_provider.dart';
import '../industry/widgets/image_viewer.dart';
import '../industry/widgets/scaffold_widget.dart';

class BusinessProfileScreen extends StatelessWidget {
  const BusinessProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => BusinessProfileProvider(),
      child: const BusinessProfileView(),
    );
  }
}

class BusinessProfileView extends StatelessWidget {
  const BusinessProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.of(context).size;
    final themeProvider = context.watch<CustomThemeProvider>();
    final isDark = themeProvider.isDarkMode;
    final businessProvider = context.watch<BusinessProvider>();

    final commonProvider = context.watch<CommonProvider>();
    return Consumer<BusinessProfileProvider>(
      builder: (context, provider, child) {
        final String logoUrl =
            '${ApiEndpoints.cdnImageUrl}/${provider.commonProvider.business?.logoS3Key ?? ''}';
        final String userName = provider.businessName.isEmpty
            ? (provider.commonProvider.business?.name ?? '')
            : provider.businessName;

        final String initial = userName.trim().isEmpty
            ? '?'
            : userName.trim().characters.first.toUpperCase();
        final bool hasLogo =
            (provider.commonProvider.business?.logoS3Key ?? '').trim().isNotEmpty;

        Widget initialAvatar() => Container(
          color: const Color(0xFFFF252D),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: TextStyle(
              color: Colors.white,
              fontSize: 28.sp,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
        final accountType =
            commonProvider.me?.data.accountType ??
            businessProvider.provider.me?.data.accountType;
        if (accountType == "personal") {
          return _buildPersonalProfileScreen(
            context,
            isDark,
            commonProvider,
            provider,
          );
        }

        return CommonScaffold(
          isDarkMode: isDark,
          extendBodyBehindAppBar: true,
          appBar: CustomAppBar(
            onBackPressed: () {
              debugPrint('Back pressed');

              final navProvider = context.read<BottomNavProvider>();
              navProvider.updateIndex(3);

              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                );
              }
            },
            showRightIcon: true,
            rightImage: "assets/images/edit_profile1.png",
            badgeCount: null,
            onRightIconTap: () async {
              final result = await Navigator.pushNamed(
                context,
                "/EditProfileScreen",
              );

              if (!context.mounted) return;

              if (result == true) {
                debugPrint(
                  "🔄 Edit Profile returned TRUE"
                  " → refreshing profile API",
                );

                await context
                    .read<BusinessProfileProvider>()
                    .refreshProfileAfterEdit();
              }
            },
          ),
          body: Stack(
            children: [
              Positioned.fill(child: _profileBackground(isDark)),
              SafeArea(
                child: provider.isInitialLoading
                    ? BusinessProfileShimmer(isDark: isDark)
                    : SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(
                                horizontal: size.width * 0.04,
                                vertical: 12.h,
                              ),

                              child: Column(
                                children: [
                                  Container(
                                    width: 70.w,
                                    height: 70.w,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x33000000),
                                          blurRadius: 6,
                                          offset: Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          customBorder: const CircleBorder(),
                                          // Only open the viewer when there is a real image.
                                          onTap: hasLogo
                                              ? () {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          ImageViewerScreen(
                                                            imagePath: logoUrl,
                                                          ),
                                                    ),
                                                  );
                                                }
                                              : null,
                                          child: hasLogo
                                              ? Image.network(
                                                  logoUrl,
                                                  fit: BoxFit.cover,
                                                  // Image failed to load -> first letter instead.
                                                  errorBuilder:
                                                      (
                                                        context,
                                                        error,
                                                        stackTrace,
                                                      ) => initialAvatar(),
                                                )
                                              : initialAvatar(),
                                        ),
                                      ),
                                    ),
                                  ),

                                  SizedBox(height: 10.h),

                                  AppText(
                                    provider.businessName.isEmpty
                                        ? "${provider.commonProvider.business?.name ?? ''}"
                                        : provider.businessName,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                      fontSize: AppFontSize.fontSize20,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(height: 4.h),
                                  BusinessCategoryCard(
                                    category: provider.businessName.isEmpty
                                        ? (provider
                                                  .commonProvider
                                                  .business
                                                  ?.businessCategory
                                                  ?.parent
                                                  ?.name ??
                                              '')
                                        : provider.businessName,
                                    subCategories:
                                        provider
                                            .commonProvider
                                            .business
                                            ?.businessCategory
                                            ?.name ??
                                        provider
                                            .commonProvider
                                            .business
                                            ?.businessCategory
                                            ?.parent
                                            ?.name ??
                                        '',
                                    onEditTap: () {
                                      Navigator.pushNamed(
                                        context,
                                        "/BusinessCategorySearchScreen",
                                      );
                                    },
                                  ),
                                  SizedBox(height: 8.h),
                                  Row(
                                    children: [
                                      _buildActionCard(
                                        onCallBack: () {},
                                        title: "About Business",
                                        iconAsset: "assets/images/about.png",
                                        bgColor: isDark
                                            ? const Color(0xFF1B2A38)
                                            : const Color(0xFFD3EEFD),
                                        isDark: isDark,
                                      ),
                                      SizedBox(width: 10.w),

                                      _buildActionCard(
                                        onCallBack: () {
                                          Navigator.pushNamed(
                                            context,
                                            "/ProductsScreen",
                                          );
                                        },
                                        title: "My Products",
                                        iconAsset: "assets/images/product.png",
                                        bgColor: isDark
                                            ? const Color(0xFF26223D)
                                            : const Color(0xFFEEEBFF),
                                        isDark: isDark,
                                      ),
                                      SizedBox(width: 10.w),
                                      _buildActionCard(
                                        onCallBack: () {
                                          Navigator.pushNamed(
                                            context,
                                            "/MyUploadsScreen",
                                          );
                                        },
                                        title: "Media Library",
                                        iconAsset: "assets/images/uploads.png",
                                        bgColor: isDark
                                            ? const Color(0xFF3A2F1A)
                                            : const Color(0xFFFFE8C6),
                                        isDark: isDark,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            Divider(
                              height: 1,
                              color: isDark
                                  ? Colors.grey.shade800
                                  : Colors.grey.shade200,
                            ),
                            SizedBox(height: 16.h),

                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: size.width * 0.04,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Title + Plus Button
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        children: [
                                          Image.asset(
                                            "assets/images/frames_icon.png",
                                            height: 24.h,
                                            width: 24.w,
                                            errorBuilder: (_, __, ___) => Icon(
                                              Icons.layers_rounded,
                                              color: const Color(0xFFE53935),
                                              size: 22.sp,
                                            ),
                                          ),
                                          SizedBox(width: 8.w),
                                          CommonHeadingText("Brand Frames"),
                                        ],
                                      ),
                                      Container(
                                        height: 32.h,
                                        width: 32.w,
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF2A1A1C)
                                              : const Color(0xFFFFECEE),
                                          shape: BoxShape.circle,
                                        ),
                                        child: InkWell(
                                          onTap: () {
                                            Navigator.pushNamed(
                                              context,
                                              "/BusinessFrameScreen",
                                            );
                                          },
                                          child: Icon(
                                            Icons.add_rounded,
                                            color: const Color(0xFFE53935),
                                            size: 22.sp,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),

                                  SizedBox(height: 12.h),

                                  Row(
                                    children: [
                                      GestureDetector(
                                        onTap: () => provider.updateFrameTab(0),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            AppText(
                                              "Static Frames",
                                              style: TextStyle(
                                                color:
                                                    provider.selectedFrameTab ==
                                                        0
                                                    ? (isDark
                                                          ? Colors.white
                                                          : Colors.black)
                                                    : Colors.grey,
                                                fontSize:
                                                    AppFontSize.fontSize15,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            if (provider.selectedFrameTab == 0)
                                              Container(
                                                margin: EdgeInsets.only(
                                                  top: 4.h,
                                                ),
                                                height: 3.h,
                                                width: 85.w,
                                                color: const Color(0xFFE53935),
                                              ),
                                          ],
                                        ),
                                      ),
                                      SizedBox(width: 20.w),
                                      GestureDetector(
                                        onTap: () => provider.updateFrameTab(1),
                                        child: Column(
                                          children: [
                                            AppText(
                                              "Animated Frames",
                                              style: TextStyle(
                                                color:
                                                    provider.selectedFrameTab ==
                                                        1
                                                    ? (isDark
                                                          ? Colors.white
                                                          : Colors.black)
                                                    : Colors.grey.shade400,
                                                fontSize:
                                                    AppFontSize.fontSize15,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            if (provider.selectedFrameTab == 1)
                                              Container(
                                                margin: EdgeInsets.only(
                                                  top: 4.h,
                                                ),
                                                height: 3.h,
                                                width: 85.w,
                                                color: const Color(0xFFE53935),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  SizedBox(height: 16.h),

                                  // Frames Horizontal ListView
                                  // Frames Horizontal ListView
                                  SizedBox(
                                    height: 145.h,
                                    child: provider.isFramesLoading
                                        ? AppShimmer(
                                            isDark: isDark,
                                            child: ListView.separated(
                                              scrollDirection: Axis.horizontal,
                                              physics:
                                                  const NeverScrollableScrollPhysics(),
                                              itemCount: 3,
                                              separatorBuilder: (_, __) =>
                                                  SizedBox(width: 12.w),
                                              itemBuilder: (_, __) =>
                                                  ShimmerBox(
                                                    width: 110.w,
                                                    height: 145.h,
                                                    radius: 10.r,
                                                  ),
                                            ),
                                          )
                                        : provider.selectedFrames.isEmpty
                                        ? Center(
                                            child: Text(
                                              "No frames available",
                                              style: TextStyle(
                                                color: isDark
                                                    ? Colors.white60
                                                    : Colors.grey,
                                                fontSize:
                                                    AppFontSize.fontSize12,
                                              ),
                                            ),
                                          )
                                        : ListView.builder(
                                            scrollDirection: Axis.horizontal,
                                            physics:
                                                const BouncingScrollPhysics(),
                                            itemCount:
                                                provider.selectedFrames.length,
                                            itemBuilder: (context, index) {
                                              final frame = provider
                                                  .selectedFrames[index];
                                              final image =
                                                  frame.thumbnailS3Key;

                                              return Container(
                                                width: 110.w,
                                                margin: EdgeInsets.only(
                                                  right: 12.w,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Expanded(
                                                      child: Container(
                                                        decoration: BoxDecoration(
                                                          color: isDark
                                                              ? const Color(
                                                                  0xFF1E1E1E,
                                                                )
                                                              : Colors.white,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                12.r,
                                                              ),
                                                          border: Border.all(
                                                            color: isDark
                                                                ? Colors
                                                                      .grey
                                                                      .shade800
                                                                : Colors
                                                                      .grey
                                                                      .shade300,
                                                            width: 1.2,
                                                          ),
                                                        ),
                                                        child: ClipRRect(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                10.r,
                                                              ),
                                                          child: CachedNetworkImage(
                                                            imageUrl:
                                                                "${ApiEndpoints.cdnImageUrl}/$image",
                                                            width:
                                                                double.infinity,
                                                            height:
                                                                double.infinity,
                                                            fit: BoxFit.contain,
                                                            placeholder:
                                                                (
                                                                  _,
                                                                  __,
                                                                ) => const Center(
                                                                  child: CircularProgressIndicator(
                                                                    strokeWidth:
                                                                        1.5,
                                                                    color: Color(
                                                                      0xFFE53935,
                                                                    ),
                                                                  ),
                                                                ),
                                                            errorWidget:
                                                                (
                                                                  _,
                                                                  __,
                                                                  ___,
                                                                ) => const Center(
                                                                  child: Icon(
                                                                    Icons
                                                                        .image_not_supported_rounded,
                                                                  ),
                                                                ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    SizedBox(height: 6.h),
                                                    AppText(
                                                      'RS. ${frame.price}',
                                                      style: TextStyle(
                                                        fontSize: AppFontSize
                                                            .fontSize14,
                                                        fontWeight:
                                                            FontWeight.w400,
                                                        color: isDark
                                                            ? Colors.white70
                                                            : Colors.black87,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: 12.h),
                            Divider(
                              height: 1,
                              color: isDark
                                  ? Colors.grey.shade800
                                  : Colors.grey.shade200,
                            ),
                            SizedBox(height: 16.h),

                            const _BrandKitSection(),

                            SizedBox(height: 16.h),
                            Divider(
                              height: 1,
                              color: isDark
                                  ? Colors.grey.shade800
                                  : Colors.grey.shade200,
                            ),
                            SizedBox(height: 16.h),

                            /*   Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: size.width * 0.04,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                              children: [
                                CommonHeadingText("Business Keywords"),

                                AppText(
                                  "MANAGE",
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.grey.shade400
                                        : Colors.grey.shade600,
                                    fontSize: AppFontSize.fontSize13,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),

                            SizedBox(height: 12.h),

                            Wrap(
                              spacing: 10.w,
                              runSpacing: 10.h,
                              children: provider.keyWords
                                  .where((e) => (e.name?.trim() ?? '').isNotEmpty)
                                  .map<Widget>((e) {
                                return Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 14.w,
                                    vertical: 8.h,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1E1E1E)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(25.r),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.grey.shade800
                                          : Colors.grey.shade300,
                                    ),
                                  ),
                                  child: AppText(
                                    e.name!.trim(),
                                    style: TextStyle(
                                      color: isDark ? Colors.white70 : Colors.black87,
                                      fontSize: AppFontSize.fontSize14,
                                      fontWeight: FontWeight.w400,
                                    ),
                                    maxLines: 1,
                                  ),
                                );
                              }).toList(),
                            )
                          ],
                        ),
                      ),*/
                            SizedBox(height: 16.h),
                            Divider(
                              height: 1,
                              color: isDark
                                  ? Colors.grey.shade800
                                  : Colors.grey.shade200,
                            ),
                            SizedBox(height: 16.h),

                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: size.width * 0.04,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CommonHeadingText("Marketing Assets"),

                                  SizedBox(height: 12.h),

                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildPresenceTile(
                                          title: "My Business Page",
                                          iconAsset:
                                              "assets/images/business_card.png",
                                          bgColor: isDark
                                              ? const Color(0xFF2A1A1C)
                                              : const Color(0xFFFFECEE),
                                          isDark: isDark,
                                        ),
                                      ),
                                      SizedBox(width: 12.w),
                                      Expanded(
                                        child: _buildPresenceTile(
                                          title: "Business Card",
                                          iconAsset: "assets/images/b_card.png",
                                          bgColor: isDark
                                              ? const Color(0xFF1B2A38)
                                              : const Color(0xFFE3F2FD),
                                          isDark: isDark,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: 30.h),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===========================================================================
  // PERSONAL PROFILE DESIGN
  // ===========================================================================

  Widget _buildPersonalProfileScreen(
    BuildContext context,
    bool isDark,
    CommonProvider provider,
    BusinessProfileProvider businessProfileProvider,
  ) {
    final String personalUrl =
        '${ApiEndpoints.cdnImageUrl}/${provider.me?.data.profilePhotoS3Key ?? ''}';
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: CustomAppBar(
        showRightIcon: true,
        rightImage: "assets/images/edit_profile1.png",
        badgeCount: null,
        onRightIconTap: provider.accountType == "personal"
            ? () async {
                final result = await Navigator.pushNamed(
                  context,
                  "/EditProfileScreen",
                );

                if (!context.mounted) return;

                if (result == true) {
                  debugPrint(
                    "🔄 Edit Profile returned TRUE"
                    " → refreshing profile API",
                  );

                  await context
                      .read<BusinessProfileProvider>()
                      .refreshProfileAfterEdit();
                }
              }
            : () async {
                final result = await Navigator.pushNamed(
                  context,
                  "/EditProfileScreen",
                );

                if (!context.mounted) return;

                if (result == true) {
                  debugPrint(
                    "🔄 Edit Profile returned TRUE"
                    " → refreshing profile API",
                  );

                  await context
                      .read<BusinessProfileProvider>()
                      .refreshProfileAfterEdit();
                }
              },
      ),
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 300.h,
            child: _profileBackground(isDark, alignTop: true),
          ),
          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(vertical: 12.h),
                    child: Column(
                      children: [
                        Container(
                          width: 70.w,
                          height: 70.w,
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: ClipOval(
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ImageViewerScreen(
                                        imagePath: personalUrl,
                                      ),
                                    ),
                                  );
                                },
                                child: Image.network(
                                  personalUrl,
                                  fit: BoxFit.cover,
                                  width: 70.w,
                                  height: 70.w,
                                  errorBuilder: (context, error, stackTrace) {
                                    return Image.asset(
                                      'assets/images/BName.png',
                                      fit: BoxFit.cover,
                                      width: 70.w,
                                      height: 70.w,
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),

                        SizedBox(height: 10.h),

                        AppText(
                          "${provider.me!.data.name!.isEmpty ? "${provider.me?.data.name}" : provider.me?.data.name}",
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: AppFontSize.fontSize20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        SizedBox(height: 4.h),
                      ],
                    ),
                  ),

                  // ----------------------------------------------------------------
                  // MY DOWNLOADS + MEDIA LIBRARY
                  // ----------------------------------------------------------------
                  Padding(
                    padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 12.h),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildActionCard(
                            onCallBack: () {
                              Navigator.pushNamed(
                                context,
                                '/MyDownloadsScreen',
                              );
                            },
                            title: "My Downloads".toUpperCase(),
                            iconAsset: "assets/images/document_download.png",
                            bgColor: isDark
                                ? const Color(0xFF1B2A38)
                                : const Color(0xFFD3EEFD),
                            isDark: isDark,
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: _buildActionCard(
                            onCallBack: () {
                              Navigator.pushNamed(context, '/MyUploadsScreen');
                            },
                            title: "Media Library".toUpperCase(),
                            iconAsset: "assets/images/media.png",
                            bgColor: isDark
                                ? const Color(0xFF1B2A38)
                                : const Color(0xFFD3EEFD),
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                  ),

                  Padding(
                    padding: EdgeInsets.fromLTRB(14.w, 13.h, 14.w, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.layers_rounded,
                                  color: const Color(0xFFE53935),
                                  size: 21.sp,
                                ),
                                SizedBox(width: 7.w),
                                CommonHeadingText("Your Frames"),
                              ],
                            ),
                            InkWell(
                              onTap: () {
                                Navigator.pushNamed(
                                  context,
                                  "/BusinessFrameScreen",
                                );
                              },
                              child: Container(
                                height: 30.w,
                                width: 30.w,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF3A2022)
                                      : const Color(0xFFFFE1E4),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.add_rounded,
                                  color: const Color(0xFFE53935),
                                  size: 20.sp,
                                ),
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: 11.h),

                        Row(
                          children: [
                            GestureDetector(
                              onTap: () =>
                                  businessProfileProvider.updateFrameTab(0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppText(
                                    "Static Frames",
                                    style: TextStyle(
                                      color:
                                          businessProfileProvider
                                                  .selectedFrameTab ==
                                              0
                                          ? (isDark
                                                ? Colors.white
                                                : Colors.black)
                                          : Colors.grey,
                                      fontSize: AppFontSize.fontSize15,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (businessProfileProvider
                                          .selectedFrameTab ==
                                      0)
                                    Container(
                                      margin: EdgeInsets.only(top: 4.h),
                                      height: 3.h,
                                      width: 85.w,
                                      color: const Color(0xFFE53935),
                                    ),
                                ],
                              ),
                            ),
                            SizedBox(width: 20.w),
                            GestureDetector(
                              onTap: () =>
                                  businessProfileProvider.updateFrameTab(1),
                              child: Column(
                                children: [
                                  AppText(
                                    "Animated Frames",
                                    style: TextStyle(
                                      color:
                                          businessProfileProvider
                                                  .selectedFrameTab ==
                                              1
                                          ? (isDark
                                                ? Colors.white
                                                : Colors.black)
                                          : Colors.grey.shade400,
                                      fontSize: AppFontSize.fontSize15,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (businessProfileProvider
                                          .selectedFrameTab ==
                                      1)
                                    Container(
                                      margin: EdgeInsets.only(top: 4.h),
                                      height: 3.h,
                                      width: 85.w,
                                      color: const Color(0xFFE53935),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        SizedBox(height: 16.h),

                        // Frames Horizontal ListView
                        SizedBox(
                          height: 145.h,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            itemCount:
                                businessProfileProvider.selectedFrames.length,
                            itemBuilder: (context, index) {
                              final frame =
                                  businessProfileProvider.selectedFrames[index];
                              final image = frame.thumbnailS3Key;
                              return Container(
                                width: 110.w,
                                margin: EdgeInsets.only(right: 12.w),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF1E1E1E)
                                              : Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            12.r,
                                          ),
                                          border: Border.all(
                                            color: isDark
                                                ? Colors.grey.shade800
                                                : Colors.grey.shade300,
                                            width: 1.2,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            10.r,
                                          ),
                                          child: Stack(
                                            children: [
                                              Positioned.fill(
                                                child: Container(
                                                  color: isDark
                                                      ? const Color(0xFF1E1E1E)
                                                      : Colors.white,
                                                ),
                                              ),
                                              Positioned(
                                                top: 8.h,
                                                left: 0,
                                                right: 0,
                                                child: Center(
                                                  child: CachedNetworkImage(
                                                    imageUrl:
                                                        "${ApiEndpoints.cdnImageUrl}/${image}",
                                                    errorWidget: (_, __, ___) =>
                                                        const Center(
                                                          child: Icon(
                                                            Icons
                                                                .image_not_supported_rounded,
                                                          ),
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: 6.h),
                                    AppText(
                                      frame.price ?? 'Free',
                                      style: TextStyle(
                                        fontSize: 11.sp,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),

                        SizedBox(height: 11.h),
                      ],
                    ),
                  ),

                  SizedBox(height: 20.h),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandKitSection extends StatefulWidget {
  const _BrandKitSection();

  @override
  State<_BrandKitSection> createState() => _BrandKitSectionState();
}

class _BrandKitSectionState extends State<_BrandKitSection> {
  int selectedTab = 1;

  final List<_BrandPalette> palettes = [
    _BrandPalette(
      name: "My first palette",
      colors: [
        Color(0xFF2864D7),
        Color(0xFF1E3A8A),
        Color(0xFFE53E3E),
        Color(0xFFFF4B4B),
      ],
    ),
    _BrandPalette(
      name: "My first palette",
      colors: [
        Color(0xFF2563EB),
        Color(0xFF172554),
        Color(0xFFDC2626),
        Color(0xFFEF4444),
      ],
    ),
  ];

  final List<_BrandPalette> popularPalettes = [
    _BrandPalette(
      name: "Autumn Harvest",
      colors: [
        Color(0xFFFFB703),
        Color(0xFFFFD166),
        Color(0xFFF4E3C1),
        Color(0xFF6A994E),
      ],
    ),
    _BrandPalette(
      name: "Modern Pop",
      colors: [
        Color(0xFFFF4D6D),
        Color(0xFFFF758F),
        Color(0xFFEF233C),
        Color(0xFF4361EE),
        Color(0xFF3A0CA3),
      ],
    ),
    _BrandPalette(
      name: "Warm Haven",
      colors: [
        Color(0xFFD98C8C),
        Color(0xFFE7B7A3),
        Color(0xFFEFE3C8),
        Color(0xFF6A994E),
        Color(0xFF9AA6B2),
      ],
    ),
    _BrandPalette(
      name: "Urban Slate",
      colors: [
        Color(0xFF78909C),
        Color(0xFF90A4AE),
        Color(0xFF263238),
        Color(0xFF37474F),
        Color(0xFFECEFF1),
      ],
    ),
    _BrandPalette(
      name: "Cinnamon Blend",
      colors: [
        Color(0xFFB0BEC5),
        Color(0xFF8D6E63),
        Color(0xFF795548),
        Color(0xFF6D4C41),
        Color(0xFF4E342E),
      ],
    ),
    _BrandPalette(
      name: "Golden Meadow",
      colors: [
        Color(0xFF8BC34A),
        Color(0xFFAED581),
        Color(0xFFFFCA28),
        Color(0xFF26A69A),
        Color(0xFFF5E6C8),
      ],
    ),
    _BrandPalette(
      name: "Cozy Twilight",
      colors: [
        Color(0xFFB8A9D6),
        Color(0xFF8E9AAF),
        Color(0xFF253858),
        Color(0xFFE7B8B8),
        Color(0xFFD98F8F),
      ],
    ),
    _BrandPalette(
      name: "Blush Bloom",
      colors: [
        Color(0xFFFFCAD4),
        Color(0xFFFFB3C1),
        Color(0xFFFF8FAB),
        Color(0xFFE76F9A),
        Color(0xFFD45087),
      ],
    ),
    _BrandPalette(
      name: "Sandstone",
      colors: [
        Color(0xFFF4E9D8),
        Color(0xFFE6D5B8),
        Color(0xFFD5BDAF),
        Color(0xFFC5A880),
        Color(0xFF9C755F),
      ],
    ),
    _BrandPalette(
      name: "Lavender Meadow",
      colors: [
        Color(0xFF2B2D66),
        Color(0xFF5C5AA8),
        Color(0xFF8E8CC7),
        Color(0xFFB8D8D8),
        Color(0xFF9ED8C5),
        Color(0xFF252A34),
      ],
    ),
    _BrandPalette(
      name: "Spring Blossom",
      colors: [
        Color(0xFFE63946),
        Color(0xFFFFB703),
        Color(0xFF90BE6D),
        Color(0xFFA8DADC),
        Color(0xFFB8A9D6),
      ],
    ),
    _BrandPalette(
      name: "Sunset Coral",
      colors: [
        Color(0xFFE63946),
        Color(0xFFF94144),
        Color(0xFFF3722C),
        Color(0xFF43AA8B),
        Color(0xFF577590),
      ],
    ),
    _BrandPalette(
      name: "Floral Charm",
      colors: [
        Color(0xFFFFB5C5),
        Color(0xFFF6C6D8),
        Color(0xFFA8D5BA),
        Color(0xFF8FCB9B),
        Color(0xFFB7D7C5),
      ],
    ),
  ];

  final List<_BrandFont> fonts = [
    _BrandFont("Heading", "Inter", 85),
    _BrandFont("Subheading", "Poppins", 42),
    _BrandFont("Body text", "Inter", 24),
  ];

  // Keep this list in sync with the Google Fonts already configured in the app.
  // These names are also used by the existing editor font selector.
  final List<String> availableFonts = const [
    "Inter",
    "Janda Manatee Solid",
    "JekoVariable",
    "Anton",
    "Roboto",
    "Poppins",
    "Pacifico",
    "Playfair Display",
    "Montserrat",
  ];

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<CustomThemeProvider>();
    final isDark = themeProvider.isDarkMode;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.layers_rounded,
                    color: const Color(0xFFE53935),
                    size: 21.sp,
                  ),
                  SizedBox(width: 8.w),
                  CommonHeadingText("Brand Kit"),
                ],
              ),
              _roundPlus(
                isDark: isDark,
                onTap: () => _showCustomColorDialog(context),
              ),
            ],
          ),
          SizedBox(height: 12.h),

          Row(
            children: [
              _kitTab("Logo", 0, isDark),
              SizedBox(width: 16.w),
              _kitTab("Brand Colors", 1, isDark),
              SizedBox(width: 16.w),
              _kitTab("Fonts", 2, isDark),
            ],
          ),
          SizedBox(height: 14.h),

          if (selectedTab == 0)
            _buildLogoTab(context, isDark)
          else if (selectedTab == 1)
            _buildColorsTab(context, isDark)
          else
            _buildFontsTab(context, isDark),
        ],
      ),
    );
  }

  Widget _kitTab(String title, int index, bool isDark) {
    final selected = selectedTab == index;

    return GestureDetector(
      onTap: () => setState(() => selectedTab = index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            title,
            style: TextStyle(
              color: selected
                  ? (isDark ? Colors.white : Colors.black)
                  : Colors.grey.shade500,
              fontSize: AppFontSize.fontSize15,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 5.h),
          if (selected)
            Container(
              height: 2.5.h,
              width: title == "Brand Colors" ? 82.w : 35.w,
              decoration: BoxDecoration(
                color: const Color(0xFFE53935),
                borderRadius: BorderRadius.circular(4.r),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLogoTab(BuildContext context, bool isDark) {
    final provider = context.read<BusinessProfileProvider>();
    final logoKey = provider.commonProvider.business?.logoS3Key ?? "";

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.r),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 62.w,
            height: 62.w,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? Colors.black26 : Colors.grey.shade100,
            ),
            clipBehavior: Clip.antiAlias,
            child: logoKey.isEmpty
                ? Icon(Icons.image_outlined, color: Colors.grey, size: 30.sp)
                : Image.network(
                    '${ApiEndpoints.cdnImageUrl}/$logoKey',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.image_outlined,
                      color: Colors.grey,
                      size: 30.sp,
                    ),
                  ),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  "Business Logo",
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black87,
                    fontSize: AppFontSize.fontSize12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 4.h),
                AppText(
                  "Your primary brand logo",
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.edit_outlined, size: 19.sp, color: Colors.grey.shade600),
        ],
      ),
    );
  }

  Widget _buildColorsTab(BuildContext context, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AppText(
              "Colors",
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: AppFontSize.fontSize14,
                fontWeight: FontWeight.w500,
              ),
            ),
            _smallPlus(
              isDark: isDark,
              onTap: () => _showCustomColorDialog(context),
            ),
          ],
        ),
        SizedBox(height: 10.h),

        // Only selected/custom colors are shown here.
        // Every color is independent and can be selected separately.
        if (palettes.isEmpty)
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: 18.h, horizontal: 12.w),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF171717) : Colors.white,
              borderRadius: BorderRadius.circular(9.r),
              border: Border.all(
                color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
              ),
            ),
            child: AppText(
              "No brand colors added. Tap + to add a color.",
              style: TextStyle(fontSize: 11.sp, color: Colors.grey.shade600),
            ),
          )
        else
          ...palettes.asMap().entries.map(
            (entry) =>
                _buildSingleColorCard(context, entry.key, entry.value, isDark),
          ),
      ],
    );
  }

  Widget _buildSingleColorCard(
    BuildContext context,
    int index,
    _BrandPalette palette,
    bool isDark,
  ) {
    final color = palette.colors.isEmpty ? Colors.grey : palette.colors.first;

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 8.h),
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171717) : Colors.white,
        borderRadius: BorderRadius.circular(9.r),
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 32.w,
            height: 32.w,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6.r),
              border: Border.all(color: Colors.black.withValues(alpha: .08)),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  palette.name,
                  style: TextStyle(
                    fontSize: AppFontSize.fontSize12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                SizedBox(height: 2.h),
                AppText(
                  _hex(color),
                  style: TextStyle(
                    fontSize: 10.sp,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          if (palette.isSelected)
            Icon(
              Icons.check_circle,
              size: 18.sp,
              color: const Color(0xFFE53935),
            ),
          SizedBox(width: 5.w),
          GestureDetector(
            onTap: () {
              setState(() {
                palettes.removeAt(index);
              });
            },
            child: Icon(
              Icons.delete_outline_rounded,
              size: 18.sp,
              color: const Color(0xFFE53935),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFontsTab(BuildContext context, bool isDark) {
    return Column(
      children: fonts.asMap().entries.map((entry) {
        final index = entry.key;
        final font = entry.value;

        return Container(
          margin: EdgeInsets.only(bottom: 8.h),
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF171717) : Colors.white,
            borderRadius: BorderRadius.circular(9.r),
            border: Border.all(
              color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      '${font.title}, ${font.family} - ${font.size}',
                      style: TextStyle(
                        fontFamily: font.family,
                        fontSize: AppFontSize.fontSize12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    SizedBox(height: 3.h),
                    AppText(
                      font.family,
                      style: TextStyle(
                        fontFamily: font.family,
                        fontSize: AppFontSize.fontSize11,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(20.r),
                onTap: () => _showFontEditDialog(context, index, isDark),
                child: Padding(
                  padding: EdgeInsets.all(6.r),
                  child: Icon(
                    Icons.edit_outlined,
                    size: 17.sp,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Future<void> _showFontEditDialog(
    BuildContext context,
    int index,
    bool isDark,
  ) async {
    final current = fonts[index];
    final dc = _DialogColors(isDark);
    String selectedFont = current.family;
    double selectedSize = current.size.toDouble();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: dc.background,
              surfaceTintColor: Colors.transparent,
              title: Row(
                children: [
                  Expanded(
                    child: AppText(
                      'Edit ${current.title} Font',
                      style: TextStyle(
                        color: dc.text,
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: Icon(Icons.close, color: dc.text),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      'Font Family',
                      style: TextStyle(
                        color: dc.text,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Container(
                      constraints: BoxConstraints(maxHeight: 260.h),
                      decoration: BoxDecoration(
                        border: Border.all(color: dc.border),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: availableFonts.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: isDark
                              ? Colors.grey.shade800
                              : Colors.grey.shade200,
                        ),
                        itemBuilder: (_, fontIndex) {
                          final fontName = availableFonts[fontIndex];
                          final selected = selectedFont == fontName;

                          return ListTile(
                            dense: true,
                            leading: Container(
                              width: 34.w,
                              height: 34.w,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selected
                                    ? (isDark
                                          ? const Color(0xFF3A2022)
                                          : const Color(0xFFFFECEE))
                                    : (isDark
                                          ? const Color(0xFF252525)
                                          : const Color(0xFFF5F5F5)),
                                borderRadius: BorderRadius.circular(7.r),
                              ),
                              child: AppText(
                                'Aa',
                                style: TextStyle(
                                  fontFamily: fontName,
                                  fontSize: 14.sp,
                                  color: selected
                                      ? const Color(0xFFE53935)
                                      : dc.text,
                                ),
                              ),
                            ),
                            title: AppText(
                              fontName,
                              style: TextStyle(
                                color: dc.text,
                                fontFamily: fontName,
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: selected
                                ? const Icon(
                                    Icons.check_circle,
                                    color: Color(0xFFE53935),
                                  )
                                : null,
                            onTap: () {
                              setDialogState(() => selectedFont = fontName);
                            },
                          );
                        },
                      ),
                    ),
                    SizedBox(height: 14.h),
                    AppText(
                      'Preview',
                      style: TextStyle(
                        color: dc.text,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 5.h),
                    AppText(
                      'Aa ${current.title}',
                      style: TextStyle(
                        color: dc.text,
                        fontFamily: selectedFont,
                        fontSize: 22.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Row(
                      children: [
                        AppText(
                          'Size ${selectedSize.toInt()}',
                          style: TextStyle(color: dc.text, fontSize: 11.sp),
                        ),
                        Expanded(
                          child: Slider(
                            min: 8,
                            max: 120,
                            value: selectedSize,
                            activeColor: const Color(0xFFE53935),
                            onChanged: (value) {
                              setDialogState(() => selectedSize = value);
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: AppText('CANCEL', style: TextStyle(color: dc.text)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53935),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    setState(() {
                      fonts[index] = _BrandFont(
                        current.title,
                        selectedFont,
                        selectedSize.round(),
                      );
                    });
                    Navigator.pop(dialogContext);
                  },
                  child: const AppText(
                    'SAVE',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _roundPlus({required bool isDark, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 30.h,
        width: 30.w,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2A1A1C) : const Color(0xFFFFECEE),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.add_rounded,
          color: const Color(0xFFE53935),
          size: 21.sp,
        ),
      ),
    );
  }

  Widget _smallPlus({required bool isDark, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 26.h,
        width: 26.w,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2A1A1C) : const Color(0xFFFFECEE),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.add_rounded,
          color: const Color(0xFFE53935),
          size: 18.sp,
        ),
      ),
    );
  }

  Future<void> _showCustomColorDialog(BuildContext context) async {
    final controller = TextEditingController(text: "#E53935");
    Color selectedColor = const Color(0xFFE53935);
    final isDark = context.read<CustomThemeProvider>().isDarkMode;
    final dc = _DialogColors(isDark);

    OutlineInputBorder fieldBorder(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(9.r),
      borderSide: BorderSide(color: color),
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: dc.background,
              surfaceTintColor: Colors.transparent,
              titlePadding: EdgeInsets.fromLTRB(18.w, 16.h, 12.w, 4.h),
              contentPadding: EdgeInsets.fromLTRB(18.w, 4.h, 18.w, 16.h),
              title: Row(
                children: [
                  Expanded(
                    child: AppText(
                      "Choose Your Brand Colors",
                      style: TextStyle(
                        color: dc.text,
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(dialogContext),
                    child: Icon(
                      Icons.cancel,
                      color: const Color(0xFFFF9A9A),
                      size: 20.sp,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: EdgeInsets.all(10.r),
                      decoration: BoxDecoration(
                        color: dc.panel,
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34.w,
                            height: 34.w,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: selectedColor,
                            ),
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppText(
                                  "Custom Colors",
                                  style: TextStyle(
                                    color: dc.text,
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 2.h),
                                AppText(
                                  "Add your brand color using HEX codes or the color picker.",
                                  style: TextStyle(
                                    fontSize: 10.sp,
                                    color: dc.subText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 12.h),
                    AppText(
                      "HEX Color",
                      style: TextStyle(
                        color: dc.text,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 6.h),
                    TextField(
                      controller: controller,
                      textCapitalization: TextCapitalization.characters,
                      style: TextStyle(color: dc.text),
                      cursorColor: const Color(0xFFE53935),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: dc.panel,
                        prefixIcon: Icon(Icons.tag, color: dc.subText),
                        hintText: "#E53935",
                        hintStyle: TextStyle(color: dc.subText),
                        suffixIcon: IconButton(
                          icon: Icon(
                            Icons.check_circle_outline,
                            color: dc.subText,
                          ),
                          onPressed: () {
                            final color = _colorFromHex(controller.text);
                            if (color != null) {
                              setDialogState(() => selectedColor = color);
                            }
                          },
                        ),
                        border: fieldBorder(dc.border),
                        enabledBorder: fieldBorder(dc.border),
                        focusedBorder: fieldBorder(const Color(0xFFE53935)),
                      ),
                      onSubmitted: (value) {
                        final color = _colorFromHex(value);
                        if (color != null) {
                          setDialogState(() => selectedColor = color);
                        }
                      },
                    ),
                    SizedBox(height: 14.h),
                    AppText(
                      "Popular Brand Color Palettes",
                      style: TextStyle(
                        color: dc.text,
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    ...popularPalettes.map(
                      (palette) => GestureDetector(
                        onTap: () {
                          setDialogState(() {
                            selectedColor = palette.colors.first;
                            controller.text = _hex(selectedColor);
                          });
                        },
                        child: Container(
                          margin: EdgeInsets.only(bottom: 7.h),
                          padding: EdgeInsets.symmetric(
                            horizontal: 9.w,
                            vertical: 8.h,
                          ),
                          decoration: BoxDecoration(
                            color: dc.card,
                            borderRadius: BorderRadius.circular(8.r),
                            border: Border.all(color: dc.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                palette.name,
                                style: TextStyle(
                                  color: dc.text,
                                  fontSize: 10.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 6.h),
                              Row(
                                children: palette.colors
                                    .map(
                                      (color) => Expanded(
                                        child: GestureDetector(
                                          onTap: () {
                                            setDialogState(() {
                                              selectedColor = color;
                                              controller.text = _hex(color);
                                            });
                                          },
                                          child: Container(
                                            height: 24.h,
                                            margin: EdgeInsets.only(right: 3.w),
                                            decoration: BoxDecoration(
                                              color: color,
                                              borderRadius:
                                                  BorderRadius.circular(3.r),
                                              border: Border.all(
                                                color:
                                                    selectedColor.value ==
                                                        color.value
                                                    ? const Color(0xFFE53935)
                                                    : Colors.transparent,
                                                width: 2,
                                              ),
                                            ),
                                            child:
                                                selectedColor.value ==
                                                    color.value
                                                ? const Icon(
                                                    Icons.check,
                                                    color: Colors.white,
                                                    size: 15,
                                                  )
                                                : null,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: AppText("Cancel", style: TextStyle(color: dc.text)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE53935),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final color =
                        _colorFromHex(controller.text) ?? selectedColor;

                    setState(() {
                      palettes.insert(
                        0,
                        _BrandPalette(
                          name: "Brand Color ${palettes.length + 1}",
                          colors: [color],
                          isSelected: true,
                        ),
                      );
                      selectedTab = 1;
                    });

                    Navigator.pop(dialogContext);
                  },
                  child: const AppText(
                    "Add Color",
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Color? _colorFromHex(String value) {
    var hex = value.trim().replaceAll("#", "");

    if (hex.length == 6) {
      hex = "FF$hex";
    }

    if (hex.length != 8) return null;

    try {
      return Color(int.parse(hex, radix: 16));
    } catch (_) {
      return null;
    }
  }

  String _hex(Color color) {
    return "#${color.value.toRadixString(16).substring(2).toUpperCase()}";
  }
}

class _BrandPalette {
  final String name;
  final List<Color> colors;
  final bool isSelected;

  const _BrandPalette({
    required this.name,
    required this.colors,
    this.isSelected = false,
  });
}

class _BrandFont {
  final String title;
  final String family;
  final int size;

  const _BrandFont(this.title, this.family, this.size);
}

Widget _buildActionCard({
  required String title,
  required String iconAsset,
  required Color bgColor,
  required bool isDark,
  required VoidCallback onCallBack,
}) {
  return Expanded(
    child: InkWell(
      onTap: onCallBack,
      borderRadius: BorderRadius.circular(16.r),
      child: Container(
        height: 100.h,
        padding: EdgeInsets.all(8.r),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    bgColor.withValues(alpha: 0.9),
                    bgColor.withValues(alpha: 0.5),
                  ]
                : [bgColor, bgColor.withValues(alpha: 0.5)],
          ),
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: bgColor.withValues(alpha: 0.25), width: 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              iconAsset,
              height: 36.h,
              width: 36.w,
              errorBuilder: (_, __, ___) => Icon(
                Icons.folder_outlined,
                size: 32.sp,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            SizedBox(height: 8.h),
            AppText(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontSize: AppFontSize.fontSize15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _buildPresenceTile({
  required String title,
  required String iconAsset,
  required Color bgColor,
  required bool isDark,
}) {
  return Container(
    height: 90.h,
    padding: EdgeInsets.all(4.r),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(16.r),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset(
          iconAsset,
          height: 28.h,
          width: 28.w,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.badge_outlined, size: 24.sp, color: Colors.blueAccent),
        ),
        SizedBox(width: 8.w),
        Flexible(
          child: AppText(
            title,
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontSize: AppFontSize.fontSize16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Colours for the Brand Kit dialogs so they follow the app's dark mode.
class _DialogColors {
  const _DialogColors(this.isDark);

  final bool isDark;

  Color get background => isDark ? const Color(0xFF1E1E1E) : Colors.white;
  Color get text => isDark ? Colors.white : Colors.black87;
  Color get subText => isDark ? Colors.white60 : Colors.grey.shade600;
  Color get panel => isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF8F8F8);
  Color get card => isDark ? const Color(0xFF181818) : Colors.white;
  Color get border => isDark ? Colors.grey.shade700 : Colors.grey.shade300;
}

/// Header background of the profile screens. The light gradient image would
/// cover the dark scaffold, so dark mode uses a dark gradient instead.
Widget _profileBackground(bool isDark, {bool alignTop = false}) {
  if (isDark) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A1A1C), Color(0xFF121212)],
        ),
      ),
    );
  }
  return Image.asset(
    "assets/images/plan_gradient.png",
    fit: BoxFit.cover,
    alignment: alignTop ? Alignment.topCenter : Alignment.center,
  );
}
