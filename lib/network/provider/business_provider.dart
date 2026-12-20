import 'dart:io';
import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mmb_app/global/native_picker.dart';
import 'package:mmb_app/network/provider/common_provider.dart';
import 'package:mmb_app/ui/industry/widgets/category_refresh.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../Api Model/me_api.dart';
import '../../core/api/api_endpoints.dart';
import '../../core/api/api_repository.dart';
import '../../core/api/enums/api_method.dart';
import '../../core/api/models/api_request_config.dart';
import '../../Repository/business_repository.dart';
import '../../Repository/get_me_repository.dart';
import '../../Repository/image_upload_repository.dart';
import '../../ui/industry/edit_photo_screen.dart';
import '../../ui/industry/widgets/bg_remove_sheet.dart';
import '../../ui/industry/widgets/crop_sheet.dart';
import 'ai_hub_provider.dart';


class BusinessProvider extends ChangeNotifier {
  BusinessProvider() {
    loadSavedData();
    loadSavedBusinessImage();
  }

  String? _savedImagePath;
  String? get savedImagePath => _savedImagePath;

  int _currentIndex = 0;
  String selectedCategory = "";
  String query = "";

  String _businessName = "";
  String _email = "";
  String _mobileNumber = "";

  final ImagePicker _picker = ImagePicker();

  File? _selectedImage;
  File? _originalImage;
  File? _bgRemovedImage;

  String _selectedTool = "";
  String _selectedAspect = "Original";

  final editorKey = GlobalKey<ExtendedImageEditorState>();

  bool _hasChanges = false;
  bool _isApplied = false;

  static const platform = MethodChannel(
    'com.mobile.mmb.project_mmb/background_removal',
  );

  bool _isImageSelected = false;
  Uint8List? _processedImageBytes;
  bool _isProcessingBackground = false;

  double _liveRotationAngle = 0.0;
  double _liveScaleValue = 1.0;

  // ------------------------------------------------------------
  // GETTERS
  // ------------------------------------------------------------

  int get currentIndex => _currentIndex;

  File? get selectedImage => _selectedImage;

  File? get originalImage => _originalImage;

  File? get bgRemovedImage => _bgRemovedImage;

  String get businessName => _businessName;

  String get email => _email;

  String get mobileNumber => _mobileNumber;

  String get selectedTool => _selectedTool;

  String get selectedAspect => _selectedAspect;

  double get rotationAngle => _liveRotationAngle;

  double get scaleValue => _liveScaleValue;

  bool get isApplied => _isApplied;

  bool get hasChanges => _hasChanges;

  Uint8List? get processedImageBytes => _processedImageBytes;

  bool get isProcessingBackground => _isProcessingBackground;

  /// Why the last background removal failed (null = no error).
  String? _bgError;
  String? get bgError => _bgError;

  bool get isImageSelected => _isImageSelected;

  String? _nameError;
  String? _emailError;
  String? _mobileError;
  String? _imageError;

  String? get nameError => _nameError;
  String? get emailError => _emailError;
  String? get mobileError => _mobileError;
  String? get imageError => _imageError;

  final mobileController = TextEditingController();
  final nameController = TextEditingController();
  final emailController = TextEditingController();

  bool _isUploading = false;
  bool get isUploading => _isUploading;

  String? _businessUid;
  String? get businessUid => _businessUid;

  String? _logoS3Key;
  String? get logoS3Key => _logoS3Key;
  String? _profileS3Key;
  String? get profileS3Key => _profileS3Key;

  // True only when an image was uploaded successfully in this editing session.
  bool _isNewLogoSelected = false;
  bool _isNewProfileSelected = false;

  final CommonProvider provider = CommonProvider.instance;

  // ------------------------------------------------------------
  // ACCOUNT TYPE
  // ------------------------------------------------------------

  bool _isAccountTypeUpdating = false;

  bool get isAccountTypeUpdating => _isAccountTypeUpdating;

  Future<bool> updateAccountType() async {
    _isAccountTypeUpdating = true;
    notifyListeners();

    try {
      final selectedTitle = accountTypeList[currentIndex].title;

      final accountType = selectedTitle == "Personal Use"
          ? "personal"
          : "business";

      final result = await GetMeRepository.instance.updateMe(accountType);

      return await result.when(
        success: (data) async {
          final prefs = await SharedPreferences.getInstance();

          await prefs.setString('selected_account_type', selectedTitle);

          await prefs.setBool('is_personal_use', accountType == "personal");

          try {
            if (data is Map<String, dynamic>) {
              final meData = data['data'];

              if (meData is Map<String, dynamic>) {
                final language = Language.fromJson({
                  "success": true,
                  "data": meData,
                });

                setGetMeData(language);

                debugPrint(
                  "✅ ACCOUNT TYPE UPDATED = "
                      "${language.data.accountType}",
                );
              }
            }
          } catch (e) {
            debugPrint("⚠️ Failed to update local me after account type: $e");
          }

          _isAccountTypeUpdating = false;
          notifyListeners();

          return true;
        },
        failure: (error) {
          _errorMessage = error.message;

          _isAccountTypeUpdating = false;
          notifyListeners();

          return false;
        },
      );
    } catch (e) {
      debugPrint("❌ updateAccountType error: $e");

      _errorMessage = e.toString();

      _isAccountTypeUpdating = false;
      notifyListeners();

      return false;
    }
  }

  // ------------------------------------------------------------
  // BUSINESS UID
  // ------------------------------------------------------------

  void setBusinessUid(String uid) {
    _businessUid = uid;
    notifyListeners();
  }

  /// GET /businesses -> this user's business uid. Saves it in
  /// SharedPreferences too. Returns null when there is none or on failure.
  Future<String?> fetchBusinessUid() async {
    try {
      final result = await ApiRepository.instance.request<Map<String, dynamic>>(
        config: ApiRequestConfig(
          endpoint: ApiEndpoints.Business,
          method: ApiMethod.get,
        ),
        fromJson: (json) => Map<String, dynamic>.from(json as Map),
      );

      String? uid;
      result.when(
        success: (response) {
          debugPrint('🏢 BUSINESS API RESPONSE: $response');

          // Accepts {data: [..]}, {data: {..}} and {data: {items: [..]}}
          dynamic data = response['data'] ?? response;
          if (data is Map && data['items'] is List) data = data['items'];
          if (data is List) data = data.isNotEmpty ? data.first : null;
          if (data is Map) uid = data['uid']?.toString().trim();
        },
        failure: (error) {
          _errorMessage = error.message;
          debugPrint('❌ Business fetch failed: ${error.message}');
        },
      );

      if (uid == null || uid!.isEmpty) return null;

      _businessUid = uid;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('business_uid', uid!);

      debugPrint('🏢 BUSINESS UID = $uid');
      notifyListeners();
      return uid;
    } catch (e) {
      debugPrint('❌ fetchBusinessUid error: $e');
      return null;
    }
  }

  // ------------------------------------------------------------
  // CLEAR BUSINESS DATA
  // ------------------------------------------------------------

  Future<void> clearBusinessDataForNewLogin() async {
    _selectedImage = null;
    _originalImage = null;
    _bgRemovedImage = null;

    _savedImagePath = null;
    _isImageSelected = false;
    _processedImageBytes = null;
    _logoS3Key = null;
    _profileS3Key = null;
    _isNewLogoSelected = false;
    _isNewProfileSelected = false;

    // Text state: the controllers AND the backing fields / errors, otherwise
    // the next login still shows the old user's values.
    nameController.clear();
    emailController.clear();
    mobileController.clear();
    _businessName = "";
    _email = "";
    _mobileNumber = "";
    _nameError = null;
    _emailError = null;
    _mobileError = null;
    _imageError = null;
    _businessUid = null;
    _savedCategorySlug = "";
    _errorMessage = null;
    _isUploading = false;
    _hasChanges = false;
    _isApplied = false;
    _resetLivePreview();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('is_business_completed');
    await prefs.remove('saved_business_name');
    await prefs.remove('saved_email');
    await prefs.remove('saved_mobile_number');
    await prefs.remove('saved_business_image_path');
    await prefs.remove('saved_category_name');
    await prefs.remove('saved_category_slug');

    await prefs.remove('profile_s3_key');
    await prefs.remove('profile_photo_s3_key');
    await prefs.remove('logo_s3_key');

    await prefs.remove('business_uid');

    notifyListeners();
  }

  // ------------------------------------------------------------
  // LOAD SAVED IMAGE
  // ------------------------------------------------------------

  Future<void> loadSavedBusinessImage() async {
    final prefs = await SharedPreferences.getInstance();

    final String? imagePath = prefs.getString('saved_business_image_path');

    // Restore the S3 key that belongs to the current account type.
    final accountType = provider.me?.data.accountType?.trim().toLowerCase();

    if (accountType == 'personal') {
      _profileS3Key = prefs.getString('profile_s3_key');
      _logoS3Key = null;
      _isNewProfileSelected = false;
      _isNewLogoSelected = false;
    } else if (accountType == 'business') {
      _logoS3Key = prefs.getString('logo_s3_key');
      _profileS3Key = null;
      _isNewLogoSelected = false;
      _isNewProfileSelected = false;
    }

    if (imagePath != null && imagePath.isNotEmpty) {
      _savedImagePath = imagePath;
      _originalImage = File(imagePath);

      notifyListeners();
    }
  }

  // ------------------------------------------------------------
  // UPLOAD IMAGE
  // ------------------------------------------------------------

  Future<bool> uploadCurrentImage() async {
    final imageFile = _selectedImage;

    if (imageFile == null || !imageFile.existsSync()) {
      debugPrint("❌ No image available for upload");
      return false;
    }

    _isUploading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // ============================================================
      // 1. FIRST GET ACCOUNT TYPE
      // ============================================================

      final String? accountType = provider.me?.data.accountType
          ?.trim()
          .toLowerCase();

      debugPrint("======================================");
      debugPrint("ACCOUNT TYPE = $accountType");
      debugPrint("======================================");

      if (accountType == null || accountType.isEmpty) {
        _errorMessage = "Account type not found";
        _isUploading = false;
        notifyListeners();
        return false;
      }

      // ============================================================
      // 2. DETERMINE UPLOAD SLOT FROM ACCOUNT TYPE
      // ============================================================

      late final String uploadSlot;

      switch (accountType) {
        case 'personal':
        // Personal -> users/{uid}/profile/...
          uploadSlot = 'profile_photo';
          break;

        case 'business':
        // Business -> users/{uid}/logo/...
          uploadSlot = 'business_logo';
          break;

        default:
          debugPrint("❌ Invalid account type: $accountType");

          _errorMessage = "Invalid account type: $accountType";
          _isUploading = false;
          notifyListeners();
          return false;
      }

      // ============================================================
      // 3. DEBUG
      // ============================================================

      final filename = imageFile.path.split(Platform.pathSeparator).last;

      debugPrint("======================================");
      debugPrint("🚀 MEDIA UPLOAD");
      debugPrint("Account Type : $accountType");
      debugPrint("Slot         : $uploadSlot");
      debugPrint("Filename     : $filename");
      debugPrint("======================================");

      // ============================================================
      // 4. UPLOAD + CONFIRM
      // ============================================================

      final uploadResult = await MediaUploadRepository.instance
          .uploadImageAndConfirm(
        imageFile: imageFile,
        filename: filename,
        width: 1080,
        height: 1080,
        slot: uploadSlot,
      );

      bool success = false;

      await uploadResult.when(
        success: (data) async {
          String? key;

          // --------------------------------------------------------
          // Response can be:
          // {key: "..."}
          // OR
          // {keys: ["..."]}
          // OR
          // {results: [{key: "..."}]}
          // --------------------------------------------------------

          // Supports all confirm response formats:
          // {key: "..."}
          // {keys: ["..."]}
          // {results: [{key: "..."}]}
          // {data: {key/keys/results: ...}}
          key = data['key']?.toString();

          if ((key == null || key.trim().isEmpty) &&
              data['keys'] is List &&
              (data['keys'] as List).isNotEmpty) {
            key = (data['keys'] as List).first?.toString();
          }

          if ((key == null || key.trim().isEmpty) &&
              data['results'] is List &&
              (data['results'] as List).isNotEmpty) {
            final result = (data['results'] as List).first;

            if (result is Map) {
              key = result['key']?.toString();
            }
          }

          // Some repository implementations return the complete API
          // response, so the actual upload data can be nested under data.
          if ((key == null || key.trim().isEmpty) && data['data'] is Map) {
            final nested = data['data'] as Map;

            key = nested['key']?.toString();

            if ((key == null || key.trim().isEmpty) &&
                nested['keys'] is List &&
                (nested['keys'] as List).isNotEmpty) {
              key = (nested['keys'] as List).first?.toString();
            }

            if ((key == null || key.trim().isEmpty) &&
                nested['results'] is List &&
                (nested['results'] as List).isNotEmpty) {
              final result = (nested['results'] as List).first;

              if (result is Map) {
                key = result['key']?.toString();
              }
            }
          }

          // --------------------------------------------------------
          // Validate S3 key
          // --------------------------------------------------------

          if (key == null || key.trim().isEmpty) {
            _errorMessage = "Image uploaded but S3 key not found";

            debugPrint("❌ Upload response did not contain S3 key: $data");

            return;
          }

          key = key.trim();

          // --------------------------------------------------------
          // Save uploaded key
          // --------------------------------------------------------

          final prefs = await SharedPreferences.getInstance();

          // ========================================================
          // PERSONAL
          // ========================================================

          if (accountType == 'personal') {
            _profileS3Key = key;
            _logoS3Key = null;
            _isNewProfileSelected = true;
            _isNewLogoSelected = false;

            // Remove old business key
            await prefs.remove('logo_s3_key');

            // Save personal key
            await prefs.setString('profile_s3_key', key);
            await prefs.setString('profile_photo_s3_key', key);

            debugPrint("👤 PERSONAL → profile_photo_s3_key");
            debugPrint("📁 S3 KEY → $key");
          }
          // ========================================================
          // BUSINESS
          // ========================================================
          else if (accountType == 'business') {
            _logoS3Key = key;
            _profileS3Key = null;
            _isNewLogoSelected = true;
            _isNewProfileSelected = false;

            // Remove old personal key
            await prefs.remove('profile_photo_s3_key');

            // Save business key
            await prefs.setString('logo_s3_key', key);

            debugPrint("🏢 BUSINESS → logo_s3_key");
            debugPrint("📁 S3 KEY → $key");
          }

          // ========================================================
          // SUCCESS
          // ========================================================

          success = true;

          debugPrint("======================================");
          debugPrint("✅ IMAGE UPLOAD SUCCESS");
          debugPrint("Account Type : $accountType");
          debugPrint("Slot         : $uploadSlot");
          debugPrint("S3 Key       : $key");
          debugPrint("======================================");
        },

        failure: (error) {
          success = false;
          _errorMessage = error.message;

          debugPrint("❌ Image upload failed: ${error.message}");
        },
      );

      _isUploading = false;
      notifyListeners();

      return success;
    } catch (e) {
      _isUploading = false;
      _errorMessage = e.toString();

      debugPrint("❌ uploadCurrentImage error: $e");

      notifyListeners();

      return false;
    }
  }

  // ------------------------------------------------------------
  // SAVE BUSINESS DETAILS
  // ------------------------------------------------------------

  Future<bool> uploadAndSaveBusinessDetails(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setBool('is_business_completed', true);

      await prefs.setString('saved_business_name', _businessName);

      await prefs.setString('saved_email', _email);

      await prefs.setString('saved_mobile_number', _mobileNumber);

      if (_savedImagePath != null && _savedImagePath!.isNotEmpty) {
        await prefs.setString('saved_business_image_path', _savedImagePath!);
      }

      notifyListeners();

      return true;
    } catch (e) {
      debugPrint("❌ Exception in uploadAndSaveBusinessDetails: $e");

      return false;
    }
  }

  // ------------------------------------------------------------
  // CROP SAVED
  // ------------------------------------------------------------

  Future<bool> onCropSaved(BuildContext context) async {
    final uploaded = await uploadCurrentImage();

    if (!uploaded || !context.mounted) {
      return false;
    }

    await bgRemoveSheet(context);

    return true;
  }

  // ------------------------------------------------------------
  // ERROR
  // ------------------------------------------------------------

  String? _errorMessage;

  String? get errorMessage => _errorMessage;

  String _savedCategorySlug = "";

  String get savedCategorySlug => _savedCategorySlug;

  // ------------------------------------------------------------
  // BUSINESS UPDATE API
  // ------------------------------------------------------------

  // ------------------------------------------------------------
  // HELPERS FOR BUSINESS UPDATE / SKIP
  // ------------------------------------------------------------

  /// Mobile number: saved one first, then the form field, then the profile.
  /// (Profile -> Edit opens this flow when the saved number may be missing.)
  String _resolveMobile(SharedPreferences prefs) {
    final saved = (prefs.getString('saved_mobile_number') ?? '').trim();
    if (saved.isNotEmpty) return saved;

    final field = _mobileNumber.trim();
    if (field.isNotEmpty) return field;

    return (provider.me?.data.phone ?? '').toString().trim();
  }

  /// uid from the usual response shapes:
  /// {uid}, {business_uid}, {data: {uid}}, {data: [{uid}]}, {business: {uid}}
  String? _uidFromResponse(dynamic data) {
    String? pick(dynamic m) {
      if (m is! Map) return null;
      final v = (m['uid'] ?? m['business_uid'])?.toString().trim();
      return (v == null || v.isEmpty) ? null : v;
    }

    final direct = pick(data);
    if (direct != null) return direct;

    if (data is Map) {
      var inner = data['data'] ?? data['business'];
      if (inner is Map && inner['items'] is List) inner = inner['items'];
      if (inner is List) inner = inner.isNotEmpty ? inner.first : null;
      return pick(inner);
    }
    return null;
  }

  /// Business uid after update / skip. The update response can come without
  /// a uid (editing an existing business), so: response -> GET /businesses
  /// -> uid saved earlier.
  Future<String?> _resolveBusinessUid(
      dynamic data,
      SharedPreferences prefs,
      ) async {
    final fromResponse = _uidFromResponse(data);
    if (fromResponse != null) return fromResponse;

    final fetched = await fetchBusinessUid();
    if (fetched != null && fetched.isNotEmpty) return fetched;

    final saved = (prefs.getString('business_uid') ?? '').trim();
    return saved.isEmpty ? null : saved;
  }

  Future<Map<String, dynamic>?> businessUpdateApi(
      BuildContext context,
      String subIndustry,
      String other,
      ) async {
    _isUploading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();

      _savedCategorySlug = prefs.getString('saved_category_slug') ?? '';

      final mobileNumber = _resolveMobile(prefs);

      if (mobileNumber.isEmpty) {
        _isUploading = false;
        _errorMessage = "Saved mobile number not found";

        notifyListeners();
        return null;
      }

      final cleanSubIndustry = subIndustry.trim();
      final cleanOther = other.trim();

      debugPrint('🏢 Industry: $_savedCategorySlug');

      debugPrint('🏢 Sub Industry: $cleanSubIndustry');

      debugPrint('🏢 Custom Sub Industry: $cleanOther');

      final result = await BusinessRepository.instance.businessUpdate(
        _savedCategorySlug,
        cleanSubIndustry,
        mobileNumber,
        cleanOther,
      );

      return await result.when(
        success: (data) async {
          final uid = await _resolveBusinessUid(data, prefs);

          if (uid == null || uid.isEmpty) {
            _errorMessage = "Business UID not found";

            _isUploading = false;
            notifyListeners();

            return null;
          }

          await prefs.setString('business_uid', uid);

          // Category saved -> Home screen reloads its data in the background.
          CategoryRefresh.instance.notifyChanged();

          _isUploading = false;
          notifyListeners();

          if (context.mounted) {
            Navigator.pushNamed(
              context,
              "/BusinessDetailsScreen",
              arguments: uid,
            );
          }

          return data;
        },

        failure: (error) {
          _errorMessage = error.message;

          _isUploading = false;
          notifyListeners();

          return null;
        },
      );
    } catch (e) {
      _isUploading = false;
      _errorMessage = e.toString();

      notifyListeners();

      debugPrint("❌ businessUpdateApi error: $e");

      return null;
    }
  }

  Future<Map<String, dynamic>?> skipBusinessUpdateApi(
      BuildContext context,
      ) async {
    _isUploading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();

      _savedCategorySlug = prefs.getString('saved_category_slug') ?? '';

      if (_savedCategorySlug.trim().isEmpty) {
        _isUploading = false;
        _errorMessage = "Saved industry category not found";

        notifyListeners();
        return null;
      }

      debugPrint('⏭️ SKIP BUSINESS UPDATE');

      debugPrint('🏢 Industry: $_savedCategorySlug');

      final result = await BusinessRepository.instance.skipBusinessUpdate(
        _savedCategorySlug,
        _resolveMobile(prefs),
      );

      return await result.when(
        success: (data) async {
          final uid = await _resolveBusinessUid(data, prefs);

          if (uid == null || uid.isEmpty) {
            _errorMessage = "Business UID not found";

            _isUploading = false;
            notifyListeners();

            return null;
          }

          await prefs.setString('business_uid', uid);

          // Category saved -> Home screen reloads its data in the background.
          CategoryRefresh.instance.notifyChanged();

          _isUploading = false;
          notifyListeners();

          if (context.mounted) {
            Navigator.pushNamed(
              context,
              "/BusinessDetailsScreen",
              arguments: uid,
            );
          }

          return data;
        },

        failure: (error) {
          _errorMessage = error.message;

          _isUploading = false;
          notifyListeners();

          return null;
        },
      );
    } catch (e) {
      _isUploading = false;
      _errorMessage = e.toString();

      notifyListeners();

      debugPrint("❌ skipBusinessUpdateApi error: $e");

      return null;
    }
  }

  // ------------------------------------------------------------
  // UPDATE BUSINESS DETAILS
  // ------------------------------------------------------------

  Future<bool> updateBusinessDetails(
      BuildContext context,
      String businessUid,
      ) async {
    _isUploading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final mobileNumber = prefs.getString('saved_mobile_number') ?? '';
      final name = nameController.text.trim();
      final email = emailController.text.trim();
      final phone = mobileController.text.trim();

      final logoS3Key = _logoS3Key?.trim();
      final String? finalLogoKey =
      (_isNewLogoSelected &&
          _logoS3Key != null &&
          _logoS3Key!.trim().isNotEmpty)
          ? _logoS3Key!.trim()
          : null;

      final result = await BusinessRepository.instance.updateBusinessDetails(
        businessUid: businessUid,
        name: name,
        email: email,
        phone: mobileNumber,
        logo_s3_key: finalLogoKey,
      );

      return await result.when(
        success: (data) async {
          _isUploading = false;

          final prefs = await SharedPreferences.getInstance();

          if (finalLogoKey != null && finalLogoKey.isNotEmpty) {
            await prefs.setString('logo_s3_key', finalLogoKey);
          }
          _isNewLogoSelected = false;

          await prefs.setString('business_uid', businessUid);

          debugPrint("✅ BUSINESS UPDATE SUCCESS");

          notifyListeners();

          return true;
        },
        failure: (error) {
          _isUploading = false;
          _errorMessage = error.message;

          debugPrint("❌ Business update failed: ${error.message}");

          notifyListeners();

          return false;
        },
      );
    } catch (e, stackTrace) {
      _isUploading = false;
      _errorMessage = e.toString();

      debugPrint("❌ Update business details error: $e");
      debugPrintStack(stackTrace: stackTrace);

      notifyListeners();

      return false;
    }
  }
  // ============================================================
  // UPDATE PERSONAL DETAILS
  // ============================================================

  Future<bool> updatePersonalDetails(BuildContext context) async {
    _isUploading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      final name = nameController.text.trim();
      final email = emailController.text.trim();
      final phone = mobileController.text.trim();

      // Profile picture select panniruntha mattum key anuppum, illana null
      final profileS3Key = _profileS3Key?.trim();
      final String? finalProfileKey =
      (_isNewProfileSelected &&
          profileS3Key != null &&
          profileS3Key.isNotEmpty)
          ? profileS3Key
          : null;

      debugPrint("======================================");
      debugPrint("🚀 UPDATE PERSONAL DETAILS");
      debugPrint("Name           : $name");
      debugPrint("Email          : $email");
      debugPrint("Phone          : $phone");
      debugPrint("Profile S3 Key : $finalProfileKey");
      debugPrint("======================================");

      final result = await GetMeRepository.instance.updatePersonalDetail(
        name,
        email,
        finalProfileKey,
      );

      return await result.when(
        success: (data) async {
          debugPrint("================================");
          debugPrint("✅ PERSONAL UPDATE SUCCESS");
          debugPrint("API RESPONSE = $data");
          debugPrint("================================");

          try {
            if (data is Map && data['data'] is Map) {
              final language = Language.fromJson({
                "success": true,
                "data": Map<String, dynamic>.from(data['data']),
              });

              // Update CommonProvider._me.
              setGetMeData(language);
            }
          } catch (e, stackTrace) {
            debugPrint("❌ Failed to update ME: $e");
            debugPrintStack(stackTrace: stackTrace);
          }

          final prefs = await SharedPreferences.getInstance();

          if (finalProfileKey != null && finalProfileKey.isNotEmpty) {
            await prefs.setString('profile_s3_key', finalProfileKey);

            // Keep this key for compatibility with previous code.
            await prefs.setString('profile_photo_s3_key', finalProfileKey);

            // Personal account must not keep a business logo key.
            await prefs.remove('logo_s3_key');
          }

          _isNewProfileSelected = false;
          _isUploading = false;
          notifyListeners();

          return true;
        },
        failure: (error) {
          _isUploading = false;
          _errorMessage = error.message;

          debugPrint("❌ Personal update failed: ${error.message}");

          notifyListeners();

          return false;
        },
      );
    } catch (e, stackTrace) {
      _isUploading = false;
      _errorMessage = e.toString();

      debugPrint("❌ Update personal details error: $e");
      debugPrintStack(stackTrace: stackTrace);

      notifyListeners();

      return false;
    }
  }

  // ============================================================
  // LOAD SAVED DATA
  // ============================================================

  Future<void> loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();

    final savedNumber = prefs.getString('saved_mobile_number');

    if (savedNumber != null && savedNumber.isNotEmpty) {
      _mobileNumber = savedNumber;
      mobileController.text = savedNumber;
    }

    _savedImagePath = prefs.getString('saved_business_image_path');

    final savedLogoKey = prefs.getString('logo_s3_key');
    final savedProfileKey =
        prefs.getString('profile_s3_key') ??
            prefs.getString('profile_photo_s3_key');

    if (savedLogoKey != null && savedLogoKey.trim().isNotEmpty) {
      _logoS3Key = savedLogoKey.trim();
    }

    if (savedProfileKey != null && savedProfileKey.trim().isNotEmpty) {
      _profileS3Key = savedProfileKey.trim();
    }

    final savedName = prefs.getString('saved_business_name');

    if (savedName != null && savedName.isNotEmpty) {
      _businessName = savedName;
      nameController.text = savedName;
    }

    final savedEmail = prefs.getString('saved_email');

    if (savedEmail != null && savedEmail.isNotEmpty) {
      _email = savedEmail;
      emailController.text = savedEmail;
    }

    notifyListeners();
  }

  // ============================================================
  // SET GET ME DATA
  // ============================================================

  void setGetMeData(Language me) {
    // IMPORTANT:
    // CommonProvider-ын actual _me-ஐ update செய்கிறது.
    provider.setMe(me);

    _businessUid = me.data.uid;

    if (me.data.name != null) {
      _businessName = me.data.name!;
      nameController.text = me.data.name!;
    }

    if (me.data.email != null) {
      _email = me.data.email!;
      emailController.text = me.data.email!;
    }

    if (me.data.phone != null) {
      _mobileNumber = me.data.phone!;
      mobileController.text = me.data.phone!;
    }

    debugPrint("================================");

    debugPrint(
      "✅ ACCOUNT TYPE UPDATED = "
          "${provider.me?.data.accountType}",
    );

    debugPrint(
      "COMMON ACCOUNT TYPE = "
          "${provider.accountType}",
    );

    debugPrint(
      "IS PERSONAL = "
          "${provider.isPersonal}",
    );

    debugPrint("================================");

    notifyListeners();
  }

  // ============================================================
  // FORM METHODS
  // ============================================================

  void setMobileNumber(String value) {
    _mobileNumber = value.trim();

    mobileController.text = _mobileNumber;

    if (_mobileNumber.isEmpty) {
      _mobileError = "Contact number is required";
    } else if (_mobileNumber.length < 10) {
      _mobileError = "Enter a valid 10-digit contact number";
    } else {
      _mobileError = null;
    }

    notifyListeners();
  }

  void setBusinessName(String value) {
    _businessName = value;
    _nameError = null;

    notifyListeners();
  }

  void setEmail(String value) {
    _email = value;
    _emailError = null;

    notifyListeners();
  }

  bool validateForm() {
    bool isValid = true;

    // Name validation
    if (nameController.text.trim().isEmpty) {
      _nameError = "Please enter name";
      isValid = false;
    } else {
      _nameError = null;
    }

    // Email validation (Only wrong format check, empty check removed)
    final email = emailController.text.trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email)) {
      _emailError = "Please enter a valid email";
      isValid = false;
    } else {
      _emailError = null;
    }

    // Mobile validation
    final phone = mobileController.text.trim();
    if (phone.isEmpty) {
      _mobileError = "Please enter contact number";
      isValid = false;
    } else if (phone.length < 10) {
      _mobileError = "Please enter a valid contact number";
      isValid = false;
    } else {
      _mobileError = null;
    }

    _imageError = null;

    notifyListeners();
    return isValid;
  }

  void setCurrentIndex(int value) {
    _currentIndex = value;
    notifyListeners();
  }

  void setImageSelected(bool value) {
    _isImageSelected = value;

    if (value) {
      // Original image selected
      if (_originalImage != null) {
        _selectedImage = _originalImage;
      }
    } else {
      // Background removed image selected
      if (_bgRemovedImage != null) {
        _selectedImage = _bgRemovedImage;
      }
    }

    _resetLivePreview();
    _hasChanges = false;
    _isApplied = false;
    _processedImageBytes = null;

    notifyListeners();
  }

  set selectedImage(File? value) {
    _selectedImage = value;

    _resetLivePreview();

    _hasChanges = false;
    _isApplied = false;

    _processedImageBytes = null;
    _isProcessingBackground = false;

    notifyListeners();
  }

  void setSelectedTool(String tool) {
    _selectedTool = tool;

    _resetLivePreview();

    _hasChanges = false;

    notifyListeners();
  }

  void setAspect(String aspect) {
    _selectedAspect = aspect;

    _markChanged();

    notifyListeners();
  }

  void setLiveRotationAngle(double angle) {
    _liveRotationAngle = angle;

    _markChanged();

    notifyListeners();
  }

  void setLiveScaleValue(double value) {
    _liveScaleValue = value;

    _markChanged();

    notifyListeners();
  }

  void _resetLivePreview() {
    _liveRotationAngle = 0.0;
    _liveScaleValue = 1.0;
  }

  void clearImage() {
    _selectedImage = null;
    _originalImage = null;
    _bgRemovedImage = null;
    _bgError = null;
    _isNewLogoSelected = false;
    _isNewProfileSelected = false;

    _resetLivePreview();

    _hasChanges = false;
    _isApplied = false;

    _processedImageBytes = null;
    _isProcessingBackground = false;

    notifyListeners();
  }

  void _markChanged() {
    _hasChanges = true;
    _isApplied = false;
  }

  // ============================================================
  // IMAGE UPLOAD
  // ============================================================

  Future<bool> uploadEditedImage() async {
    if (_selectedImage == null) {
      debugPrint("❌ No image selected for upload");
      return false;
    }

    final imageFile = _selectedImage!;

    if (!await imageFile.exists()) {
      debugPrint("❌ Image file does not exist");
      return false;
    }

    _isUploading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final String? accountType = provider.me?.data.accountType
          ?.toString()
          .trim()
          .toLowerCase();

      debugPrint("======================================");
      debugPrint("🚀 EDITED IMAGE UPLOAD");
      debugPrint("ACCOUNT TYPE : $accountType");
      debugPrint("======================================");

      if (accountType == null || accountType.isEmpty) {
        _errorMessage = "Account type not found";
        _isUploading = false;
        notifyListeners();
        return false;
      }

      final String uploadSlot;

      if (accountType == "personal") {
        uploadSlot = "profile_photo";
      } else if (accountType == "business") {
        uploadSlot = "business_logo";
      } else {
        _errorMessage = "Invalid account type: $accountType";
        _isUploading = false;
        notifyListeners();
        return false;
      }

      debugPrint("UPLOAD SLOT : $uploadSlot");

      final filename = imageFile.path.split(Platform.pathSeparator).last;

      final uploadResult = await MediaUploadRepository.instance
          .uploadImageAndConfirm(
        imageFile: imageFile,
        filename: filename,
        width: 1080,
        height: 1080,
        slot: uploadSlot,
      );

      bool success = false;

      await uploadResult.when(
        success: (data) async {
          String? key;

          key = data['key']?.toString();

          if ((key == null || key.isEmpty) &&
              data['keys'] is List &&
              (data['keys'] as List).isNotEmpty) {
            key = (data['keys'] as List).first?.toString();
          }

          if ((key == null || key.isEmpty) &&
              data['results'] is List &&
              (data['results'] as List).isNotEmpty) {
            final first = (data['results'] as List).first;
            if (first is Map) {
              key = first['key']?.toString();
            }
          }

          if ((key == null || key.isEmpty) && data['data'] is Map) {
            final nested = data['data'];

            key = nested['key']?.toString();

            if ((key == null || key.isEmpty) &&
                nested['keys'] is List &&
                (nested['keys'] as List).isNotEmpty) {
              key = (nested['keys'] as List).first?.toString();
            }

            if ((key == null || key.isEmpty) &&
                nested['results'] is List &&
                (nested['results'] as List).isNotEmpty) {
              final first = (nested['results'] as List).first;
              if (first is Map) {
                key = first['key']?.toString();
              }
            }
          }

          if (key == null || key.trim().isEmpty) {
            debugPrint("❌ Upload succeeded but S3 key missing");
            debugPrint("UPLOAD RESPONSE: $data");
            _errorMessage = "Image uploaded but S3 key not found";
            success = false;
            return;
          }

          key = key.trim();

          final prefs = await SharedPreferences.getInstance();

          if (accountType == "personal") {
            _profileS3Key = key;
            _logoS3Key = null;
            _isNewProfileSelected = true;
            _isNewLogoSelected = false;

            await prefs.remove('logo_s3_key');
            await prefs.setString('profile_s3_key', key);
            await prefs.setString('profile_s3_key', key);
            await prefs.setString('profile_photo_s3_key', key);

            debugPrint("👤 PERSONAL → profile_photo");
            debugPrint("📁 PROFILE S3 KEY → $key");
          } else {
            _logoS3Key = key;
            _profileS3Key = null;
            _isNewLogoSelected = true;
            _isNewProfileSelected = false;

            await prefs.remove('profile_s3_key');
            await prefs.remove('profile_photo_s3_key');
            await prefs.setString('logo_s3_key', key);

            debugPrint("🏢 BUSINESS → business_logo");
            debugPrint("📁 LOGO S3 KEY → $key");
          }

          _selectedImage = imageFile;
          _originalImage = imageFile;
          _savedImagePath = imageFile.path;

          // new edited image -> the old BG removed result does not belong to it
          _bgRemovedImage = null;
          _bgError = null;
          _isImageSelected = true;

          await prefs.setString('saved_business_image_path', imageFile.path);

          success = true;

          debugPrint("======================================");
          debugPrint("✅ EDITED IMAGE UPLOAD SUCCESS");
          debugPrint("ACCOUNT TYPE : $accountType");
          debugPrint("UPLOAD SLOT  : $uploadSlot");
          debugPrint("S3 KEY       : $key");
          debugPrint("======================================");
        },
        failure: (error) {
          success = false;
          _errorMessage = error.message;
          debugPrint("❌ Image upload failed: ${error.message}");
        },
      );

      _isUploading = false;
      notifyListeners();

      return success;
    } catch (e, stackTrace) {
      _isUploading = false;
      _errorMessage = e.toString();

      debugPrint("❌ uploadEditedImage error: $e");
      debugPrintStack(stackTrace: stackTrace);

      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // SHOW UPLOAD SHEET
  // ============================================================

  Future<void> showUploadImageSheet(BuildContext context) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return ChangeNotifierProvider.value(
          value: this,
          child: const UploadImageAfterCropSheet(),
        );
      },
    );

    if (result == true) {
      await showBgRemoveScreen(context);
    }
  }

  // ============================================================
  // PICK IMAGE
  // ============================================================

  Future<void> pickImage(
      BuildContext context, {
        ImageSource source = ImageSource.gallery,
      }) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        imageQuality: 90,
      );

      if (image == null) return;

      final pickedFile = File(image.path);

      _originalImage = pickedFile;
      _bgRemovedImage = null;
      _bgError = null;
      _selectedImage = pickedFile;
      _isImageSelected = true;

      _processedImageBytes = null;
      _isProcessingBackground = false;

      _hasChanges = false;
      _isApplied = false;

      notifyListeners();

      final navigator = Navigator.of(context, rootNavigator: true);

      navigator.pop();

      await Future.delayed(const Duration(milliseconds: 300));

      if (!navigator.mounted) return;

      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChangeNotifierProvider.value(
            value: this,
            child: const EditPhotoScreen(),
          ),
        ),
      );
    } catch (e) {
      debugPrint("pickImage error: $e");
    }
  }

  // ============================================================
  // ACCOUNT TYPE LIST
  // ============================================================

  List<AccTypeModel> accountTypeList = [
    AccTypeModel(
      title: "For my Business",
      description:
      "Create branded designs tailored to your business and industry.",
    ),
    AccTypeModel(
      title: "Personal Use",
      description:
      "Create designs for festivals, birthdays, quotes, social posts, and more.",
    ),
  ];

  // ============================================================
  // OTHER HELPERS
  // ============================================================

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  void selectCategory(String category) {
    selectedCategory = category;

    notifyListeners();
  }

  double? getAspectRatio(String aspect) {
    switch (aspect) {
      case "Square":
        return 1.0;

      case "3×2":
        return 3.0 / 2.0;

      case "4×3":
        return 4.0 / 3.0;

      case "16×9":
        return 16.0 / 9.0;

      case "Original":
        return selectedImage != null ? -1.0 : null;

      default:
        return null;
    }
  }

  // ============================================================
  // APPLY CROP
  // ============================================================
  List<dynamic> _libraryImages = [];
  List<dynamic> get libraryImages => _libraryImages;

  bool _isLoadingLibrary = false;
  bool get isLoadingLibrary => _isLoadingLibrary;

  String? _libraryError;
  String? get libraryError => _libraryError;

  Future<void> fetchLibraryImages(String category) async {
    _isLoadingLibrary = true;
    _libraryError = null;
    notifyListeners();

    try {
      final result = await BusinessRepository.instance.fromLibrary(
        "profile-pics",
      );

      if (result.isSuccess && result.data != null) {
        final response = result.data;

        debugPrint('Library response: $response');

        if (response is Map<String, dynamic> && response['data'] is List) {
          _libraryImages = List<dynamic>.from(response['data'] as List);
        } else {
          _libraryImages = [];
          _libraryError = 'Invalid library response format';
        }
      } else {
        _libraryImages = [];
        _libraryError = result.error?.message ?? 'Unable to load images';
      }
    } catch (e) {
      _libraryImages = [];
      _libraryError = e.toString();
    } finally {
      _isLoadingLibrary = false;
      notifyListeners();
    }
  }

  Future<void> applyCrop() async {
    if (_selectedImage == null) {
      return;
    }

    final state = editorKey.currentState;

    if (state == null) {
      debugPrint("Editor state is null");

      return;
    }

    try {
      final cropRect = state.getCropRect();

      if (cropRect == null) {
        debugPrint("Crop rect is null");

        return;
      }

      final imageBytes = await _selectedImage!.readAsBytes();

      final codec = await ui.instantiateImageCodec(imageBytes);

      final frame = await codec.getNextFrame();

      final originalImage = frame.image;

      final recorder = ui.PictureRecorder();

      final canvas = Canvas(recorder);

      canvas.drawImageRect(
        originalImage,
        cropRect,
        Rect.fromLTWH(0, 0, cropRect.width, cropRect.height),
        Paint(),
      );

      final picture = recorder.endRecording();

      final croppedImage = await picture.toImage(
        cropRect.width.toInt(),
        cropRect.height.toInt(),
      );

      final byteData = await croppedImage.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (byteData != null) {
        final dir = await getTemporaryDirectory();

        final file = File(
          "${dir.path}/cropped_${DateTime.now().millisecondsSinceEpoch}.png",
        );

        await file.writeAsBytes(byteData.buffer.asUint8List());

        if (_selectedImage!.path.contains('temp')) {
          try {
            await _selectedImage!.delete();
          } catch (e) {
            debugPrint("Error deleting old image: $e");
          }
        }

        _selectedImage = file;

        _resetLivePreview();

        _isApplied = true;
        _hasChanges = false;

        notifyListeners();
      }
    } catch (e) {
      debugPrint("Cropping failed: $e");
    }
  }

  void setLibraryImage(File imageFile) {
    _selectedImage = imageFile;
    _originalImage = imageFile;

    _hasChanges = false;
    _isApplied = false;
    _processedImageBytes = null;
    _isProcessingBackground = false;

    _resetLivePreview();

    notifyListeners();
  }

  Future<void> applyRotate() async {
    if (_selectedImage == null) {
      return;
    }

    if (_liveRotationAngle == 0.0) {
      _isApplied = true;
      _hasChanges = false;

      notifyListeners();

      return;
    }

    try {
      final imageBytes = await _selectedImage!.readAsBytes();

      final codec = await ui.instantiateImageCodec(imageBytes);

      final frame = await codec.getNextFrame();

      final originalImage = frame.image;

      final width = originalImage.width;

      final height = originalImage.height;

      final angleInRadians = _liveRotationAngle * (math.pi / 180.0);

      final cosAngle = math.cos(angleInRadians).abs();

      final sinAngle = math.sin(angleInRadians).abs();

      final newWidth = (width * cosAngle + height * sinAngle).toInt();

      final newHeight = (width * sinAngle + height * cosAngle).toInt();

      final recorder = ui.PictureRecorder();

      final canvas = Canvas(recorder);

      canvas.translate(newWidth / 2.0, newHeight / 2.0);

      canvas.rotate(angleInRadians);

      canvas.translate(-width / 2.0, -height / 2.0);

      canvas.drawImage(originalImage, Offset.zero, Paint());

      final picture = recorder.endRecording();

      final rotatedImage = await picture.toImage(newWidth, newHeight);

      final byteData = await rotatedImage.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (byteData != null) {
        final dir = await getTemporaryDirectory();

        final file = File(
          "${dir.path}/rotated_${DateTime.now().millisecondsSinceEpoch}.png",
        );

        await file.writeAsBytes(byteData.buffer.asUint8List());

        if (_selectedImage!.path.contains('temp')) {
          try {
            await _selectedImage!.delete();
          } catch (e) {
            debugPrint("Error deleting old image: $e");
          }
        }

        _selectedImage = file;

        _resetLivePreview();

        _isApplied = true;
        _hasChanges = false;

        notifyListeners();
      }
    } catch (e) {
      debugPrint("Rotation failed: $e");
    }
  }

  // ============================================================
  // APPLY SCALE
  // ============================================================

  Future<void> applyScale() async {
    if (_selectedImage == null) {
      return;
    }

    if (_liveScaleValue == 1.0) {
      _isApplied = true;
      _hasChanges = false;

      notifyListeners();

      return;
    }

    try {
      final imageBytes = await _selectedImage!.readAsBytes();

      final codec = await ui.instantiateImageCodec(imageBytes);

      final frame = await codec.getNextFrame();

      final originalImage = frame.image;

      final width = originalImage.width;

      final height = originalImage.height;

      final newWidth = (width * _liveScaleValue).toInt();

      final newHeight = (height * _liveScaleValue).toInt();

      final recorder = ui.PictureRecorder();

      final canvas = Canvas(recorder);

      canvas.drawImageRect(
        originalImage,
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Rect.fromLTWH(0, 0, newWidth.toDouble(), newHeight.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );

      final picture = recorder.endRecording();

      final scaledImage = await picture.toImage(newWidth, newHeight);

      final byteData = await scaledImage.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (byteData != null) {
        final dir = await getTemporaryDirectory();

        final file = File(
          "${dir.path}/scaled_${DateTime.now().millisecondsSinceEpoch}.png",
        );

        await file.writeAsBytes(byteData.buffer.asUint8List());

        if (_selectedImage!.path.contains('temp')) {
          try {
            await _selectedImage!.delete();
          } catch (e) {
            debugPrint("Error deleting old image: $e");
          }
        }

        _selectedImage = file;

        _resetLivePreview();

        _isApplied = true;
        _hasChanges = false;

        notifyListeners();
      }
    } catch (e) {
      debugPrint("Scaling failed: $e");
    }
  }

  void resetRotation() {
    _liveRotationAngle = 0.0;

    _markChanged();

    notifyListeners();
  }

  // ============================================================
  // BG REMOVE
  // ============================================================

  Future<void> bgRemoveSheet(BuildContext context) async {
    final businessProvider = this;

    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return ChangeNotifierProvider.value(
          value: businessProvider,
          child: BgRemoveSheet(
            onSuccess: () {
              //Navigator.of(modalContext).pop(true);
            },
          ),
        );
      },
    );
  }

  Future<void> showBgRemoveScreen(BuildContext context) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return ChangeNotifierProvider.value(
          value: this,
          child: BgRemoveSheet(
            onSuccess: () {
              //  Navigator.of(modalContext).pop(true);
            },
          ),
        );
      },
    );
  }

  Future<void> showEditImageQuestion(BuildContext context) async {
    if (!context.mounted) {
      return;
    }

    final shouldEdit = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 70,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Edit Image',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text('Do you want to crop/edit this image?'),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetContext, false),
                        child: const Text('No'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(sheetContext, true),
                        child: const Text('Yes'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!context.mounted) {
      return;
    }

    if (shouldEdit == true) {
      Navigator.pushNamed(context, "/EditPhotoScreen", arguments: this);
    } else if (shouldEdit == false) {
      await bgRemoveSheet(context);
    }
  }

  // ============================================================
  // BG REMOVE
  // ============================================================

  Future<bool> removeBackground() async {
    final originalFile = _originalImage ?? _selectedImage;

    if (originalFile == null || !await originalFile.exists()) {
      debugPrint("❌ No image for background removal");
      _bgError = 'Please select an image first.';
      notifyListeners();
      return false;
    }

    if (_isProcessingBackground) return false;

    // Keep the original file untouched.
    _originalImage = originalFile;
    _isProcessingBackground = true;
    _processedImageBytes = null;
    _bgError = null;
    notifyListeners();

    // Same API flow as the AI Hub:
    // upload -> ai/operations/ai_bg_remover -> ai/jobs/{id} -> download
    final ai = AiHubProvider()..selectedBgImage = originalFile;

    File? result;
    String? error;

    try {
      await ai.removeImageBackground();
      result = ai.removedBgImage;
      error = ai.bgErrorMessage;
    } catch (e, stackTrace) {
      debugPrint("❌ Background removal error: $e");
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      ai.dispose();
    }

    // Another image was picked / cleared while waiting -> ignore this result.
    if (_originalImage?.path != originalFile.path) return false;

    _isProcessingBackground = false;

    if (result == null) {
      _bgError = error ?? 'Background removal failed.';
      notifyListeners();
      return false;
    }

    // Keep both files separately.
    _bgRemovedImage = result;
    _processedImageBytes = await result.readAsBytes();

    // ORIGINAL stays selected; the user taps a card to choose.
    _selectedImage = _originalImage;
    _isImageSelected = true;

    _resetLivePreview();
    _isApplied = true;
    _hasChanges = false;

    notifyListeners();
    return true;
  }

  // ============================================================
  // APPLY PROCESSED IMAGE
  // ============================================================

  Future<bool> applyProcessedImageToSelected() async {
    if (_processedImageBytes == null) {
      return false;
    }

    try {
      final dir = await getTemporaryDirectory();

      final fileName =
          'applied_bg_removed_${DateTime.now().millisecondsSinceEpoch}.png';

      final processedFile = File('${dir.path}/$fileName');

      await processedFile.writeAsBytes(_processedImageBytes!);

      _bgRemovedImage = processedFile;
      _selectedImage = _originalImage;
      _isImageSelected = true;

      _resetLivePreview();

      _isApplied = true;
      _hasChanges = false;

      notifyListeners();

      return true;
    } catch (e) {
      debugPrint("Failed to apply processed image: $e");

      return false;
    }
  }

  // ============================================================
  // SAVED IMAGE PATH
  // ============================================================

  void updateSavedImagePath(String path) {
    _savedImagePath = path;

    notifyListeners();
  }

  Future<bool> uploadBgRemovedImage() async {
    if (_selectedImage == null) {
      debugPrint("❌ No background removed image selected");
      return false;
    }

    final imageFile = _selectedImage!;

    if (!await imageFile.exists()) {
      debugPrint("❌ Image file does not exist");
      return false;
    }

    _isUploading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      // ============================================================
      // ACCOUNT TYPE + SLOT
      // ============================================================

      final uploadSlot = _getUploadSlot();

      if (uploadSlot == null) {
        _isUploading = false;
        _errorMessage = "Invalid account type";

        notifyListeners();

        return false;
      }

      final accountType = provider.me?.data.accountType
          ?.toString()
          .toLowerCase()
          .trim();

      debugPrint("======================================");
      debugPrint("🚀 BG REMOVED IMAGE UPLOAD");
      debugPrint("ACCOUNT TYPE : $accountType");
      debugPrint("UPLOAD SLOT  : $uploadSlot");
      debugPrint("======================================");

      final filename = imageFile.path.split(Platform.pathSeparator).last;

      // ============================================================
      // UPLOAD
      // ============================================================

      final result = await MediaUploadRepository.instance.uploadImageAndConfirm(
        imageFile: imageFile,
        filename: filename,
        width: 1080,
        height: 1080,
        slot: uploadSlot,
      );

      bool success = false;

      await result.when(
        success: (data) async {
          debugPrint("======================================");
          debugPrint("✅ BG REMOVE UPLOAD SUCCESS");
          debugPrint("RESPONSE : $data");
          debugPrint("======================================");
          final responseData = data;

          String? s3Key;

          final directKey = responseData['key'];

          if (directKey != null && directKey.toString().trim().isNotEmpty) {
            s3Key = directKey.toString().trim();
          }

          // 2. keys[]
          if (s3Key == null) {
            final keys = responseData['keys'];

            if (keys is List && keys.isNotEmpty) {
              final key = keys.first;

              if (key != null && key.toString().trim().isNotEmpty) {
                s3Key = key.toString().trim();
              }
            }
          }

          // 3. results[].key
          if (s3Key == null) {
            final results = responseData['results'];

            if (results is List && results.isNotEmpty) {
              final firstResult = results.first;

              if (firstResult is Map) {
                final key = firstResult['key'];

                if (key != null && key.toString().trim().isNotEmpty) {
                  s3Key = key.toString().trim();
                }
              }
            }
          }
          debugPrint("======================================");
          debugPrint("🔍 EXTRACTED S3 KEY");
          debugPrint("S3 KEY : $s3Key");
          debugPrint("======================================");

          if (s3Key == null || s3Key.isEmpty) {
            debugPrint("❌ Upload success but S3 key not found");

            debugPrint("❌ Response was: $responseData");

            success = false;
            return;
          }
          final prefs = await SharedPreferences.getInstance();
          if (accountType == 'personal') {
            _profileS3Key = s3Key;
            _logoS3Key = null;
            _isNewProfileSelected = true;
            _isNewLogoSelected = false;
            await prefs.remove('logo_s3_key');
            await prefs.setString('profile_s3_key', s3Key);
            await prefs.setString('profile_photo_s3_key', s3Key);
          } else if (accountType == 'business') {
            _logoS3Key = s3Key;
            _profileS3Key = null;
            _isNewLogoSelected = true;
            _isNewProfileSelected = false;
            await prefs.remove('profile_s3_key');
            await prefs.remove('profile_photo_s3_key');
            await prefs.setString('logo_s3_key', s3Key);
          } else {
            _errorMessage = 'Invalid account type';
            success = false;
            return;
          }
          success = true;

          debugPrint("======================================");
          debugPrint("✅ S3 KEY SAVED");
          debugPrint("S3 KEY: $s3Key");
          debugPrint("======================================");
        },

        failure: (error) {
          debugPrint("❌ Upload failed: ${error.message}");

          _errorMessage = error.message;

          success = false;
        },
      );
      _isUploading = false;

      notifyListeners();

      return success;
    } catch (e, stackTrace) {
      debugPrint("❌ uploadBgRemovedImage error: $e");

      debugPrintStack(stackTrace: stackTrace);

      _isUploading = false;

      _errorMessage = e.toString();

      notifyListeners();

      return false;
    }
  }

  String? _getUploadSlot() {
    final accountType = provider.me?.data.accountType
        ?.toString()
        .toLowerCase()
        .trim();

    debugPrint("======================================");
    debugPrint("ACCOUNT TYPE : $accountType");

    if (accountType == "personal") {
      debugPrint("UPLOAD SLOT  : profile");
      debugPrint("======================================");

      return "profile_photo";
    }

    if (accountType == "business") {
      debugPrint("UPLOAD SLOT  : logo");
      debugPrint("======================================");

      return "business_logo";
    }

    debugPrint("❌ Invalid account type: $accountType");
    debugPrint("======================================");

    return null;
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    mobileController.dispose();
    nameController.dispose();
    emailController.dispose();

    _cleanupTempFiles();

    super.dispose();
  }

  Future<void> _cleanupTempFiles() async {
    try {
      final dir = await getTemporaryDirectory();

      final files = dir.listSync();

      for (var file in files) {
        if (file is File &&
            (file.path.contains('cropped_') ||
                file.path.contains('rotated_') ||
                file.path.contains('scaled_'))) {
          await file.delete();
        }
      }
    } catch (e) {
      debugPrint("Error cleaning up temp files: $e");
    }
  }
}

class AccTypeModel {
  final String title;
  final String description;

  AccTypeModel({required this.title, required this.description});
}