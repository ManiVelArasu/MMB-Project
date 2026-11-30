import 'package:cross_file/cross_file.dart';
import 'package:flutter/services.dart';

export 'package:cross_file/cross_file.dart' show XFile;

/// Replacement for the image_picker package (Android only).
enum ImageSource { camera, gallery }

class ImagePicker {
  static const MethodChannel _channel = MethodChannel('mmb_app/image_picker');

  /// Returns null when the user cancels. Throws PlatformException on error.
  Future<XFile?> pickImage({
    required ImageSource source,
    int imageQuality = 100,
  }) async {
    final path = await _channel.invokeMethod<String>('pickImage', {
      'source': source.name,
      'quality': imageQuality,
    });
    return path == null ? null : XFile(path);
  }

  /// Gallery only.
  Future<XFile?> pickVideo({required ImageSource source}) async {
    if (source != ImageSource.gallery) {
      throw UnsupportedError('Only gallery video is supported');
    }
    final path = await _channel.invokeMethod<String>('pickVideo');
    return path == null ? null : XFile(path);
  }
}