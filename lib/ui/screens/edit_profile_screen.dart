import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:mmb_app/ui/screens/widget/change_number.dart';
import 'package:mmb_app/utils/theme/app.fonts.dart';
import 'package:mmb_app/widgets/button_widget.dart';
import 'package:provider/provider.dart';

import '../../component/app_toast.dart';
import '../../component/appbar_widget.dart';
import '../../component/custom_searchbar.dart';
import '../../component/custom_widget.dart';

import '../../network/provider/edit_photo_provider.dart';
import '../../network/provider/common_provider.dart';
import '../../utils/theme/app.colors.dart';
import '../../core/api/api_endpoints.dart';

class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => EditPhotoProvider(),
      child: const _EditProfileView(),
    );
  }
}

class _EditProfileView extends StatefulWidget {
  const _EditProfileView();

  @override
  State<_EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<_EditProfileView> {
  bool _getMeInitialized = false;

  // Snapshot of every editable field right after the API data is loaded.
  // null = data not loaded yet (nothing can be "changed").
  String? _baseline;

  String _signature(EditPhotoProvider p) => [
    p.emailController.text.trim(),
    p.contactController.text.trim(),
    p.whatsappController.text.trim(),
    p.facebookController.text.trim(),
    p.instagramController.text.trim(),
    p.twitterController.text.trim(),
    p.youtubeController.text.trim(),
    p.linkedinController.text.trim(),
    p.businessNameController.text.trim(),
    p.industryController.text.trim(),
    p.descriptionController.text.trim(),
    p.altContactController.text.trim(),
    p.websiteController.text.trim(),
    p.cityController.text.trim(),
    p.stateController.text.trim(),
    p.addressController.text.trim(),
    p.latitudeController.text.trim(),
    p.longitudeController.text.trim(),
    p.profilePhotoS3Key,
    p.logoS3Key,
    p.selectedImage?.path ?? '',
  ].join('|');

  void _captureBaseline() {
    if (!mounted) return;
    _baseline = _signature(context.read<EditPhotoProvider>());
  }

  bool _hasChanges(EditPhotoProvider p) =>
      _baseline != null && _signature(p) != _baseline;

  /// Back pressed: unsaved changes -> ask Save / Leave.
  Future<void> _handleBack() async {
    final provider = context.read<EditPhotoProvider>();
    if (provider.isSaving || provider.isUploadingImage) return;

    if (!_hasChanges(provider)) {
      Navigator.pop(context);
      return;
    }

    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: 28.w),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22.r),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(22.w, 26.h, 22.w, 20.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60.r,
                height: 60.r,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFECEE),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.edit_note_rounded,
                  size: 32.sp,
                  color: AppColors.appRed,
                ),
              ),
              SizedBox(height: 16.h),
              AppText(
                'Save changes?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize18,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF171A2B),
                ),
              ),
              SizedBox(height: 8.h),
              AppText(
                'You have unsaved changes. Save them before leaving, '
                    'or leave without saving.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFontSize.fontSize13,
                  height: 1.4,
                  color: Colors.black54,
                ),
              ),
              SizedBox(height: 22.h),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 46.h,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(dialogContext, 'leave'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.appRed,
                          side: BorderSide(color: AppColors.appRed),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                        ),
                        child: AppText(
                          'Leave',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.appRed,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: SizedBox(
                      height: 46.h,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(dialogContext, 'save'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.appRed,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                        ),
                        child: AppText(
                          'Save',
                          style: TextStyle(
                            fontSize: AppFontSize.fontSize14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted) return;
    if (choice == 'save') {
      // Calls the API; closes the screen on success, stays on error.
      await _saveProfile();
    } else if (choice == 'leave') {
      Navigator.pop(context);
    }
  }
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      final commonProvider = context.read<CommonProvider>();
      final accountType = commonProvider.me?.data.accountType?.toLowerCase();

      if (accountType == "personal") {
        await commonProvider.loadMe(forceRefresh: true);
      } else if (accountType == "business") {
        await commonProvider.loadBusiness(forceRefresh: true);
      }
    });
  }

  String _getFirstLetter(String? rawValue, {String fallback = 'U'}) {
    final trimmed = rawValue?.trim() ?? '';
    if (trimmed.isEmpty) return fallback;
    return trimmed.substring(0, 1).toUpperCase();
  }

  Widget _buildInitialAvatar(String letter) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.appRed.withValues(alpha: 0.14),
            AppColors.appRed.withValues(alpha: 0.28),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: AppText(
        letter,
        style: TextStyle(
          fontSize: 30.sp,
          fontWeight: FontWeight.w700,
          color: AppColors.appRed,
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final commonProvider = context.watch<CommonProvider>();
    final me = commonProvider.me;
    final business = commonProvider.business;

    final accountType = me?.data.accountType?.toLowerCase();

    if (!_getMeInitialized) {
      if (accountType == "business" && business != null) {
        _getMeInitialized = true;

        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          await context.read<EditPhotoProvider>().setBusinessApiData(business);
          _captureBaseline();
        });
      } else if (accountType == "personal" && me != null) {
        _getMeInitialized = true;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          context.read<EditPhotoProvider>().setGetMeData(me);
          _captureBaseline();
        });
      }
    }
  }

  Future<void> _confirmRemoveBusinessLogo(EditPhotoProvider provider) async {
    if (provider.logoS3Key.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Remove logo?'),
          content: const Text('Are you sure you want to remove your logo?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Remove', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;

    final success = await provider.removeBusinessLogo();

    if (!mounted) return;

    AppToast.show(
      context,
      success
          ? 'Business logo removed successfully'
          : provider.saveError ?? 'Failed to remove logo',
      type: success ? ToastType.success : ToastType.error,
    );
  }

  Future<void> _confirmRemovePersonalPhoto(EditPhotoProvider provider) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Remove photo?'),
          content: const Text(
            'Are you sure you want to remove your profile photo?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Remove', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (confirm != true || !mounted) return;

    final success = await provider.removePersonalPhoto();

    if (!mounted) return;

    AppToast.show(
      context,
      success
          ? 'Profile photo removed successfully'
          : provider.saveError ?? 'Failed to remove photo',
      type: success ? ToastType.success : ToastType.error,
    );
  }

  Future<void> _saveProfile() async {
    final provider = context.read<EditPhotoProvider>();

    final accountType = provider.provider.me?.data.accountType?.toLowerCase();

    bool success = false;

    if (accountType == "personal") {
      debugPrint("👤 PERSONAL → Saving personal profile");

      success = await provider.savePersonalDetails();
    } else if (accountType == "business") {
      debugPrint("🏢 BUSINESS → Saving business profile");

      success = await provider.saveBusinessDetails();
    } else {
      debugPrint("❌ Unknown account type: $accountType");

      provider.saveError = "Invalid account type";
    }

    if (!mounted) return;

    if (success) {
      debugPrint("✅ Profile updated successfully");

      // The previous BusinessProfileScreen is responsible for
      // refreshing the API after this screen returns true.
      // This keeps the refresh in the profile provider and avoids
      // duplicate GetMe/Business API calls here.

      if (!mounted) return;

      AppToast.show(
        context,
        "Profile updated successfully",
        type: ToastType.success,
      );

      Navigator.pop(context, true);
    } else {
      debugPrint(
        "❌ Profile update failed: "
            "${provider.saveError}",
      );

      AppToast.show(
        context,
        provider.saveError ?? "Failed to update profile",
        type: ToastType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EditPhotoProvider>();
    final accountType = provider.provider.me?.data.accountType?.toLowerCase();
    final isPersonal = accountType == "personal";

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: CustomAppBar(
          title: "Edit Photo",
          showRightIcon: false,
          // The arrow used to call Navigator.pop directly and skip PopScope.
          onBackPressed: _handleBack,
        ),

        body: SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),

            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),

            child: isPersonal
                ? _buildPersonalContent(provider)
                : _buildBusinessContent(provider),
          ),
        ),
      ),
    );
  }

  Widget _buildPersonalContent(EditPhotoProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(
          "Personal Details",
          style: TextStyle(
            fontSize: AppFontSize.fontSize22,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        SizedBox(height: 5.h),
        AppText(
          "Please provide your personal details to help\nus personalize your experience.",
          style: TextStyle(
            fontSize: AppFontSize.fontSize16,
            fontWeight: FontWeight.w400,
          ),
        ),
        SizedBox(height: 16.h),
        _buildPersonalPhotoSection(provider),
        SizedBox(height: 18.h),
        _buildPersonalMobileField(provider, context),
        SizedBox(height: 16.h),
        _buildPersonalInputField(
          label: "Email ID",
          controller: provider.emailController,
          keyboardType: TextInputType.emailAddress,
        ),
        SizedBox(height: 18.h),
        GestureDetector(
          onTap: provider.toggleSocial,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppText(
                "Social",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize17,
                  fontWeight: FontWeight.w900,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              Icon(
                provider.isSocialExpanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                color: Colors.black87,
                size: 24.sp,
              ),
            ],
          ),
        ),
        if (provider.isSocialExpanded) ...[
          SizedBox(height: 12.h),
          _buildPersonalInputField(
            label: "Facebook",
            controller: provider.facebookController,
            keyboardType: TextInputType.url,
          ),
          SizedBox(height: 10.h),
          _buildPersonalInputField(
            label: "Instagram",
            controller: provider.instagramController,
            keyboardType: TextInputType.url,
          ),
          SizedBox(height: 10.h),
          _buildPersonalInputField(
            label: "X (Twitter)",
            controller: provider.twitterController,
            keyboardType: TextInputType.url,
          ),
          SizedBox(height: 10.h),
          _buildPersonalInputField(
            label: "YouTube",
            controller: provider.youtubeController,
            keyboardType: TextInputType.url,
          ),
          SizedBox(height: 10.h),
          _buildPersonalInputField(
            label: "LinkedIn",
            controller: provider.linkedinController,
            keyboardType: TextInputType.url,
          ),
          SizedBox(height: 10.h),
          _buildPersonalInputField(
            label: "Whatsapp",
            controller: provider.whatsappController,
            keyboardType: TextInputType.url,
          ),
        ],
        SizedBox(height: 24.h),
        SizedBox(
          width: double.infinity,
          height: 50.h,
          child: ButtonWidget(
            isLoading: provider.isSaving,

            buttonPress: provider.isSaving || provider.isUploadingImage
                ? null
                : _saveProfile,
            title: provider.isUploadingImage ? 'Uploading Logo...' : 'Update',
            buttonColor: AppColors.appRed,
            textColor: AppColors.appWhite,
          ),
        ),
        SizedBox(height: 20.h),
      ],
    );
  }

  Widget _buildPersonalPhotoSection(EditPhotoProvider provider) {
    final meData = provider.provider.me?.data;
    final String personalNameSource =
        (meData?.toJson()['fullName'] as String?) ??
            (meData?.toJson()['name'] as String?) ??
            provider.emailController.text.trim();
    final String initialLetter = _getFirstLetter(
      personalNameSource,
      fallback: 'P',
    );

    final bool hasPhoto =
        (provider.selectedImage != null &&
            provider.selectedImage!.existsSync()) ||
            provider.profilePhotoS3Key.isNotEmpty;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: provider.isUploadingImage ? null : provider.pickAndUploadImage,
          child: Container(
            height: 85.h,
            width: 85.w,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: const Color(0xFFFFECEE), width: 1.5),
            ),
            child: provider.isUploadingImage
                ? Center(
              child: SizedBox(
                height: 24.h,
                width: 24.w,
                child: const CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
                : provider.selectedImage != null &&
                provider.selectedImage!.existsSync()
                ? Image.file(
              provider.selectedImage!,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
            )
                : provider.profilePhotoS3Key.isNotEmpty
                ? Image.network(
              getS3ImageUrl(provider.profilePhotoS3Key),
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  _buildInitialAvatar(initialLetter),
            )
                : _buildInitialAvatar(initialLetter),
          ),
        ),
        if (hasPhoto)
          Positioned(
            top: -6.h,
            right: -6.w,
            child: GestureDetector(
              onTap: provider.isUploadingImage || provider.isSaving
                  ? null
                  : () => _confirmRemovePersonalPhoto(provider),
              child: Container(
                height: 22.h,
                width: 22.w,
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 14.sp,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPersonalMobileField(
      EditPhotoProvider provider,
      BuildContext context,
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: const Color(0xFFE5E5E5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppText(
                    "Mobile Number",
                    style: TextStyle(
                      fontSize: AppFontSize.fontSize10,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(width: 5.w),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 6.w,
                      vertical: 2.h,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF18D34A),
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check, color: Colors.white, size: 9.sp),
                        SizedBox(width: 2.w),
                        AppText(
                          "Verified",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: AppFontSize.fontSize10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 2.h),
              AppText(
                provider.contactController.text.trim().isNotEmpty
                    ? provider.contactController.text.trim()
                    : "+91 98000 00001",
                style: TextStyle(
                  fontSize: AppFontSize.fontSize12,
                  color: Colors.black87,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: () {
              showChangeNumberBottomSheet(
                context,
                currentMobileNumber: provider.contactController.text,
              );
            },
            child: Padding(
              padding: EdgeInsets.only(top: 5.h, right: 2.w),
              child: AppText(
                "CHANGE NUMBER",
                style: TextStyle(
                  color: const Color(0xFFE91E63),
                  fontSize: AppFontSize.fontSize10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPersonalInputField({
    required String label,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            label,
            style: TextStyle(
              fontSize: AppFontSize.fontSize10,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 2.h),
          TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: TextStyle(
              fontSize: AppFontSize.fontSize12,
              color: Colors.black87,
              fontWeight: FontWeight.w500,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessContent(EditPhotoProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        AppText(
          "Find business category that matches your Products/Services",
          style: TextStyle(
            fontSize: AppFontSize.fontSize16,
            fontWeight: FontWeight.w400,
          ),
        ),

        SizedBox(height: 10.h),

        CustomSearchBar(
          hintText: "Find your Industry",
          showSuffixIcon: false,

          onChanged: (query) {
            provider.industryController.text = query;
          },
        ),

        SizedBox(height: 24.h),

        AppText(
          "Business Details",
          style: TextStyle(
            fontSize: AppFontSize.fontSize22,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),

        SizedBox(height: 4.h),

        AppText(
          "Please provide your business details to help us personalize your experience.",
          style: TextStyle(
            fontSize: AppFontSize.fontSize16,
            fontWeight: FontWeight.w400,
          ),
        ),

        SizedBox(height: 16.h),

        _buildLogoSection(provider),

        SizedBox(height: 20.h),
        _buildPersonalMobileField(provider, context),

        _buildCustomInputField(
          label: "Business Name",
          controller: provider.businessNameController,
        ),

        _buildCustomInputField(
          label: "Industry",
          controller: provider.industryController,
          edit: false,
        ),

        _buildCustomInputField(
          label: "Description",
          controller: provider.descriptionController,
          maxLines: 3,
        ),

        _buildCustomInputField(
          label: "Email ID",
          controller: provider.emailController,
          keyboardType: TextInputType.emailAddress,
        ),

        _buildCustomInputField(
          label: "WhatsApp",
          controller: provider.whatsappController,
          keyboardType: TextInputType.phone,
        ),

        SizedBox(height: 8.h),

        // =================================================
        // MORE BUSINESS INFO
        // =================================================
        GestureDetector(
          onTap: provider.toggleMoreInfo,

          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,

            children: [
              AppText(
                "More Business Info",
                style: TextStyle(
                  fontSize: 17.sp,
                  fontWeight: FontWeight.w900,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),

              Icon(
                provider.isMoreInfoExpanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,

                color: Colors.black87,

                size: 24.sp,
              ),
            ],
          ),
        ),

        // =================================================
        // MORE INFO FIELDS
        // =================================================
        if (provider.isMoreInfoExpanded) ...[
          SizedBox(height: 12.h),

          _buildCustomInputField(
            label: "Alternate Contact Number",
            controller: provider.altContactController,
            keyboardType: TextInputType.phone,
          ),

          _buildCustomInputField(
            label: "Website",
            controller: provider.websiteController,
            keyboardType: TextInputType.url,
          ),

          _buildCustomInputField(
            label: "City",
            controller: provider.cityController,
          ),

          _buildCustomInputField(
            label: "State",
            controller: provider.stateController,
          ),

          _buildCustomInputField(
            label: "Address",
            controller: provider.addressController,
            maxLines: 3,
          ),

          _buildCustomInputField(
            label: "Latitude",
            controller: provider.latitudeController,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
          ),

          _buildCustomInputField(
            label: "Longitude",
            controller: provider.longitudeController,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
          ),
        ],

        SizedBox(height: 16.h),

        // =================================================
        // SOCIAL
        // =================================================
        GestureDetector(
          onTap: provider.toggleSocial,

          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,

            children: [
              AppText(
                "Social",
                style: TextStyle(
                  fontSize: 17.sp,
                  fontWeight: FontWeight.w900,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),

              Icon(
                provider.isSocialExpanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,

                color: Colors.black87,

                size: 24.sp,
              ),
            ],
          ),
        ),

        // =================================================
        // SOCIAL FIELDS
        // =================================================
        if (provider.isSocialExpanded) ...[
          SizedBox(height: 12.h),

          _buildCustomInputField(
            label: "Facebook",
            controller: provider.facebookController,
            keyboardType: TextInputType.url,
          ),

          _buildCustomInputField(
            label: "Instagram",
            controller: provider.instagramController,
            keyboardType: TextInputType.url,
          ),

          _buildCustomInputField(
            label: "X (Twitter)",
            controller: provider.twitterController,
            keyboardType: TextInputType.url,
          ),

          _buildCustomInputField(
            label: "YouTube",
            controller: provider.youtubeController,
            keyboardType: TextInputType.url,
          ),

          _buildCustomInputField(
            label: "LinkedIn",
            controller: provider.linkedinController,
            keyboardType: TextInputType.url,
          ),
        ],

        SizedBox(height: 20.h),

        // =================================================
        // SAVE BUTTON
        // =================================================
        SizedBox(
          width: double.infinity,

          height: 52.h,

          child: ButtonWidget(
            isLoading: provider.isSaving,
            textColor: AppColors.appWhite,
            buttonPress: provider.isSaving || provider.isUploadingImage
                ? null
                : _saveProfile,
            title: provider.isUploadingImage ? 'Uploading Logo...' : 'Update',
            buttonColor: AppColors.appRed,
          ),
        ),

        SizedBox(height: 30.h),
      ],
    );
  }

  Widget _buildLogoSection(EditPhotoProvider provider) {
    final String imageKey = provider.logoS3Key.isNotEmpty
        ? provider.logoS3Key
        : provider.profilePhotoS3Key;

    final String businessNameSource =
    provider.businessNameController.text.trim().isNotEmpty
        ? provider.businessNameController.text.trim()
        : (provider.provider.business?.toJson()['businessName'] as String?) ??
        '';
    final String initialLetter = _getFirstLetter(
      businessNameSource,
      fallback: 'B',
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: provider.isUploadingImage ? null : provider.pickAndUploadImage,
          child: Container(
            height: 85.h,
            width: 85.w,
            padding: EdgeInsets.all(4.r), // logo oram-la ottaama irukka
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: const Color(0xFFFFECEE), width: 1.5),
            ),
            clipBehavior: Clip.antiAlias,
            child: provider.isUploadingImage
                ? Center(
              child: SizedBox(
                height: 24.h,
                width: 24.w,
                child: const CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
                : provider.selectedImage != null &&
                provider.selectedImage!.existsSync()
                ? Image.file(
              provider.selectedImage!,
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain, // cover -> contain
              filterQuality: FilterQuality.high,
            )
                : imageKey.isNotEmpty
                ? Image.network(
              getS3ImageUrl(imageKey),
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain, // cover -> contain
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) =>
                  _buildInitialAvatar(initialLetter),
            )
                : _buildInitialAvatar(initialLetter),
          ),
        ),
        Positioned(
          top: -6.h,
          right: -6.w,
          child: GestureDetector(
            onTap: provider.isUploadingImage || provider.isSaving
                ? null
                : () => _confirmRemoveBusinessLogo(provider),
            child: Container(
              height: 22.h,
              width: 22.w,
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.close_rounded,
                color: Colors.white,
                size: 14.sp,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================
  // CUSTOM INPUT
  // =========================================================

  Widget _buildCustomInputField({
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    int maxLines = 1,
    bool edit = true,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: edit ? Colors.white : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: edit ? Colors.grey.shade200 : Colors.grey.shade300,
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            label,
            style: TextStyle(
              fontSize: 10.5.sp,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w600,
            ),
          ),

          SizedBox(height: 2.h),

          TextField(
            controller: controller,
            keyboardType: keyboardType,
            maxLines: maxLines,
            readOnly: !edit,
            enabled: edit,
            style: TextStyle(
              fontSize: 13.5.sp,
              fontWeight: FontWeight.w600,
              color: edit ? Colors.black87 : Colors.grey.shade600,
            ),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }
}

String getS3ImageUrl(String key) {
  return "${ApiEndpoints.cdnImageUrl}/$key";
}