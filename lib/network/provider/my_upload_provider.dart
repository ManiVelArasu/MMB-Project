import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:mmb_app/Repository/image_upload_repository.dart';
import 'package:mmb_app/global/native_picker.dart';
import 'package:video_player/video_player.dart';



class UploadItem {
  final String id;
  final String path;
  final bool isVideo;

  UploadItem({
    required this.id,
    required this.path,
    required this.isVideo,
  });
}

class UploadProvider extends ChangeNotifier {
  // TODO: backend expect panra slot value inga podunga
// my_upload_provider.dart
  static const String _imageSlot = 'media_library'; // 'user_upload' -> 'media_library'

  /// Video-um same slot (media_library).
  static const String _videoSlot = 'media_library';

  final ImagePicker _picker = ImagePicker();
  final List<UploadItem> _uploads = [];

  List<UploadItem> get uploads => List.unmodifiable(_uploads);

  bool _isUploading = false;
  bool get isUploading => _isUploading;

  String _selectedTab = "Images";
  String get selectedTab => _selectedTab;

  void selectTab(String tab) {
    _selectedTab = tab;
    notifyListeners();
  }

  // ================= OLD CODE (touch panala) =================

  Future<void> pickImage() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (file == null) return;
    await uploadFile(File(file.path), isVideo: false);
  }

  Future<void> pickVideo() async {
    final file = await _picker.pickVideo(
      source: ImageSource.gallery,
    );
    if (file == null) return;
    await uploadFile(File(file.path), isVideo: true);
  }

  Future<void> uploadFile(
      File file, {
        required bool isVideo,
      }) async {
    _isUploading = true;
    notifyListeners();

    try {
      await Future.delayed(const Duration(seconds: 1));

      _uploads.insert(
        0,
        UploadItem(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          path: file.path,
          isVideo: isVideo,
        ),
      );
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }

  void deleteUpload(String id) {
    _uploads.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  // ================= NEW: REAL API UPLOAD =================

  String? _errorMessage;
  String? get errorMessage => _errorMessage;
  void clearError() => _errorMessage = null;

  /// My Uploads screen "ADD NEW" ithai call pannum.
  Future<void> pickAndUploadImage() async {
    if (_isUploading) return;

    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;

    await uploadImageToServer(File(picked.path));
  }

  /// presign -> S3 upload -> confirm
  Future<void> uploadImageToServer(File file) async {
    _isUploading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();

      final filename = file.path.split(Platform.pathSeparator).last;

      final result =
      await MediaUploadRepository.instance.uploadImageAndConfirm(
        imageFile: file,
        filename: filename,
        width: width,
        height: height,
        slot: _imageSlot,
      );

      result.when(
        success: (_) {},
        failure: (error) => _errorMessage = error.message,
      );
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }

  // ================= NEW: VIDEO UPLOAD =================

  /// My Uploads "ADD NEW" (Videos tab) ithai call pannum.
  Future<void> pickAndUploadVideo() async {
    if (_isUploading) return;

    final picked = await _picker.pickVideo(source: ImageSource.gallery);
    if (picked == null) return;

    await uploadVideoToServer(File(picked.path));
  }

  /// presign -> S3 upload -> confirm (slot: media_library)
  Future<void> uploadVideoToServer(File file) async {
    _isUploading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Confirm API-ku width / height venum -> video-oda size.
      final probe = VideoPlayerController.file(file);
      int width;
      int height;
      try {
        await probe.initialize();
        width = probe.value.size.width.round();
        height = probe.value.size.height.round();
      } finally {
        await probe.dispose();
      }

      final filename = file.path.split(Platform.pathSeparator).last;

      final result =
      await MediaUploadRepository.instance.uploadVideoAndConfirm(
        videoFile: file,
        filename: filename,
        width: width,
        height: height,
        slot: _videoSlot,
      );

      result.when(
        success: (_) {},
        failure: (error) => _errorMessage = error.message,
      );
    } catch (e) {
      debugPrint('❌ Video upload error: $e');
      _errorMessage = 'Video upload failed. Please try again.';
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }
}