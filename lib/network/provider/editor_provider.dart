import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:mmb_app/Repository/get_me_repository.dart';
import 'package:mmb_app/network/provider/common_provider.dart';
import 'package:mmb_app/ui/industry/widgets/editable.dart';

import '../../Api Model/template_edit_model.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:convert';
import 'package:dio/dio.dart';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../Api Model/editor_model.dart';
import '../../ui/industry/widgets/animation.dart';
import '../../ui/industry/widgets/text_effect.dart';
import '../../Repository/freePic.dart';
import '../../Repository/home_repository.dart';
import '../../Repository/business_profile_repository.dart';
import '../../Api Model/frames_model.dart';
import '../../Api Model/templatecategories.dart';
import '../../Api Model/Template_model.dart';
import '../../Repository/template_edit_repository.dart';
import '../../core/api/api_endpoints.dart';
import '../../core/api/api_repository.dart';
import '../../core/api/enums/api_error_type.dart';
import '../../core/api/enums/api_method.dart';
import '../../core/api/models/api_error.dart';
import '../../core/api/models/api_request_config.dart';
import '../../core/api/models/api_result.dart';
import '../../core/app_provider/my_notifier.dart';
import '../../ui/screens/widget/subscriotion_refresh.dart';

/// One chip of the editor's Templates sheet: a top-level category or one of
/// its children, flattened into a single row (same as the web editor).
/// One undo/redo step: the items plus everything that is stored OUTSIDE the
/// items (page background, text formatting maps, animations, fills ...), so
/// undo / redo really brings back what the user saw.
class _EditorSnapshot {
  final List<EditorItem> items;
  final Color backgroundColor;
  final Gradient? gradient;
  final Map<String, dynamic>? gradientRaw;
  final List<void Function()> restorers;

  const _EditorSnapshot({
    required this.items,
    required this.backgroundColor,
    required this.gradient,
    required this.gradientRaw,
    required this.restorers,
  });
}

class EditorTemplateChip {
  final String name;
  final String slug;

  /// Child slugs of a parent chip (used only when the parent has no templates
  /// of its own).
  final List<String> childSlugs;

  const EditorTemplateChip({
    required this.name,
    required this.slug,
    this.childSlugs = const <String>[],
  });
}

class EditorProvider extends ChangeNotifier with MyNotifier {
  EditorProvider() {
    // Plan bought / activated -> Templates sheet must reload with fresh
    // `is_locked` values (it caches every category by slug).
    SubscriptionRefresh.instance.addListener(_onSubscriptionChanged);
  }

  void _onSubscriptionChanged() {
    if (_isDisposed) return;
    debugPrint('🔄 EDITOR: subscription changed -> reload templates sheet');
    _editorTemplatesByCategory.clear();
    _editorTemplateErrorByCategory.clear();
    // Shapes already loaded -> fetch again for fresh `is_locked` values.
    if (_assetCategoryItems['shapes']?.isNotEmpty ?? false) {
      unawaited(reloadShapes());
    }
    notifyListeners();
    if (_editorTemplateChips.isNotEmpty) {
      // Reloads the selected chip (and its children) from the API.
      unawaited(retrySelectedEditorCategory());
    }
  }

  /// User-uploaded media, available in Media > Uploads.
  /// `key` is the S3 object key; `url` is the CDN URL used for preview.
  final List<Map<String, String>> uploadedMediaImages = <Map<String, String>>[];
  String? lastUploadedS3Key;
  String? selectedMediaS3Key;
  int _activeMediaUploads = 0;
  bool get isUploadingMediaImage => _activeMediaUploads > 0;
  bool isLoadingMyUploads = false;
  bool hasFetchedMyUploads = false;
  String? myUploadsError;
  final CommonProvider provider = CommonProvider.instance;
  /// Loads the user's previously uploaded Media Library images from the API.
  /// Keeps any in-progress local preview tiles already shown in the grid.
  Future<void> loadMyUploads({bool forceRefresh = false}) async {
    if (isLoadingMyUploads) return;
    if (hasFetchedMyUploads && !forceRefresh) return;

    isLoadingMyUploads = true;
    myUploadsError = null;
    notifyListeners();

    try {
      final result = await ApiRepository.instance.request<Map<String, dynamic>>(
        config: ApiRequestConfig(
          endpoint: ApiEndpoints.upload,
          method: ApiMethod.get,
        ),
        fromJson: (json) => Map<String, dynamic>.from(json as Map),
      );

      result.when(
        success: (response) {
          final rawData = response['data'];
          if (rawData is! List) {
            throw const FormatException(
              'Invalid MyUploads response: data is not a list',
            );
          }

          final apiImages = <Map<String, String>>[];
          for (final rawItem in rawData) {
            if (rawItem is! Map) continue;
            final item = Map<String, dynamic>.from(rawItem);
            final key = (item['s3_key'] ?? item['key'] ?? '').toString();
            if (key.isEmpty) continue;
            apiImages.add({
              'key': key,
              'url': assetCdnUrl(key),
              'filename': (item['original_filename'] ?? item['filename'] ?? '')
                  .toString(),
              'localPath': '',
              'uploading': 'false',
            });
          }

          // Keep local/in-progress previews; replace server-backed items with
          // the latest API result to avoid duplicates after each refresh.
          final localPreviews = uploadedMediaImages
              .where(
                (item) =>
            (item['uploading'] == 'true') ||
                ((item['key'] ?? '').isEmpty &&
                    (item['localPath'] ?? '').isNotEmpty),
          )
              .toList();
          uploadedMediaImages
            ..clear()
            ..addAll(localPreviews)
            ..addAll(apiImages);
          hasFetchedMyUploads = true;
        },
        failure: (error) {
          myUploadsError = error.message;
        },
      );
    } catch (e) {
      myUploadsError = e.toString();
    } finally {
      isLoadingMyUploads = false;
      notifyListeners();
    }
  }

  /// Presign -> upload bytes to S3 -> confirm the uploaded object.
  /// `slot` must be one accepted by the backend upload API.
  Future<ApiResult<Map<String, dynamic>>> uploadImageAndConfirm({
    required File imageFile,
    required String filename,
    required int width,
    required int height,
    required String slot,
    String? contentType,
  }) async {
    try {
      final dio = Dio();
      final resolvedContentType =
          contentType ??
              (filename.toLowerCase().endsWith('.png')
                  ? 'image/png'
                  : 'image/jpeg');

      final initResult = await ApiRepository.instance
          .request<Map<String, dynamic>>(
        config: ApiRequestConfig(
          endpoint: ApiEndpoints.fileUpload,
          method: ApiMethod.post,
          body: {
            "target": {"slot": slot},
            "filename": filename,
            "content_type": resolvedContentType,
          },
        ),
        fromJson: (json) {
          return Map<String, dynamic>.from(json['data'] as Map);
        },
      );

      String? uploadUrl;
      String? uploadKey;
      Map<String, dynamic>? requiredHeaders;

      final initSuccess = initResult.when(
        success: (data) {
          uploadUrl = data['upload_url']?.toString();
          uploadKey = data['key']?.toString();
          final headers = data['required_headers'];
          if (headers is Map) {
            requiredHeaders = Map<String, dynamic>.from(headers);
          }
          return true;
        },
        failure: (error) {
          return false;
        },
      );

      if (!initSuccess ||
          uploadUrl == null ||
          uploadUrl!.isEmpty ||
          uploadKey == null ||
          uploadKey!.isEmpty) {
        return ApiResult.failure(
          ApiError(
            message: 'Failed to get presign URL from server',
            type: ApiErrorType.unknown,
          ),
        );
      }

      final bytes = await imageFile.readAsBytes();
      final s3Headers = <String, dynamic>{
        Headers.contentLengthHeader: bytes.length,
        ...?requiredHeaders,
      };
      final s3Response = await dio.put(
        uploadUrl!,
        data: Stream<List<int>>.fromIterable([bytes]),
        options: Options(headers: s3Headers, contentType: resolvedContentType),
      );

      if (s3Response.statusCode != 200 && s3Response.statusCode != 204) {
        return ApiResult.failure(
          ApiError(
            message: 'S3 upload failed: ${s3Response.statusCode}',
            type: ApiErrorType.unknown,
          ),
        );
      }

      final confirmResult = await ApiRepository.instance
          .request<Map<String, dynamic>>(
        config: ApiRequestConfig(
          endpoint: '/uploads/confirm',
          method: ApiMethod.post,
          body: {
            'uploads': [
              {
                'key': uploadKey,
                'width': width,
                'height': height,
                'filename': filename,
              },
            ],
          },
        ),
        fromJson: (json) => Map<String, dynamic>.from(json['data'] as Map),
      );

      confirmResult.when(
        success: (data) {
          lastUploadedS3Key = uploadKey;
          if (slot == 'media_library') {
            // Replace the temporary local preview only after S3 upload AND
            // confirm succeed, so the thumbnail remains visible throughout.
            uploadedMediaImages.removeWhere(
                  (item) =>
              item['key'] == uploadKey ||
                  item['localPath'] == imageFile.path,
            );
            uploadedMediaImages.insert(0, {
              'key': uploadKey!,
              'url': assetCdnUrl(uploadKey),
              'filename': filename,
              'localPath': imageFile.path,
              'uploading': 'false',
            });
          }
          notifyListeners();
        },
        failure: (error) =>
            debugPrint('❌ Upload confirmation failed: ${error.message}'),
      );
      return confirmResult;
    } catch (e, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      return ApiResult.failure(
        ApiError(message: e.toString(), type: ApiErrorType.unknown),
      );
    }
  }

  /// Computes the pixel dimensions and uploads one picked image to Media.
  /// Safe to call for many files at once (multi-select).
  Future<bool> uploadPickedMediaImage(File imageFile) async {
    _activeMediaUploads++;
    // Show the picked image immediately while presign/S3/confirm runs.
    uploadedMediaImages.removeWhere(
          (item) => item['localPath'] == imageFile.path,
    );
    uploadedMediaImages.insert(0, {
      'key': '',
      'url': '',
      'filename': imageFile.uri.pathSegments.isNotEmpty
          ? imageFile.uri.pathSegments.last
          : 'uploading_image.jpg',
      'localPath': imageFile.path,
      'uploading': 'true',
    });
    notifyListeners();
    try {
      final bytes = await imageFile.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();
      codec.dispose();
      final filename = imageFile.uri.pathSegments.isNotEmpty
          ? imageFile.uri.pathSegments.last
          : 'upload_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final result = await uploadImageAndConfirm(
        imageFile: imageFile,
        filename: filename,
        width: width,
        height: height,
        slot: 'media_library',
      );
      return result.when(success: (_) => true, failure: (_) => false);
    } catch (e) {
      return false;
    } finally {
      // Remove the temporary tile on failure; successful uploads have already
      // replaced it with the confirmed media item above.
      final stillTemporary = uploadedMediaImages.any(
            (item) =>
        item['localPath'] == imageFile.path && item['uploading'] == 'true',
      );
      if (stillTemporary) {
        uploadedMediaImages.removeWhere(
              (item) => item['localPath'] == imageFile.path,
        );
      }
      _activeMediaUploads--;
      notifyListeners();
    }
  }

  /// Uploads many images, [concurrency] at a time.
  /// Returns how many uploads succeeded.
  Future<int> uploadPickedMediaImages(
      List<File> files, {
        int concurrency = 3,
      }) async {
    if (files.isEmpty) return 0;
    var success = 0;
    var next = 0;
    Future<void> worker() async {
      while (next < files.length) {
        final file = files[next++];
        if (await uploadPickedMediaImage(file)) success++;
      }
    }

    await Future.wait(
      List.generate(concurrency.clamp(1, files.length), (_) => worker()),
    );
    return success;
  }

  final List<EditorItem> _items = [];
  List<EditorItem> get items => _items;
  final Map<String, String> _imageMaskUrls = {};
  final Map<String, String> _imageMaskNames = {};
  final Map<String, String> _outlineStyles = {};
  final Map<String, String> _outlineJoins = {};

  // Item animations + lock. Kept in side maps (like the outline styles) so
  // the existing EditorItem model stays untouched.
  final Map<String, ItemAnimation> _itemAnimations = {};
  final Map<String, int> _animationPreviewTicks = {};
  final Set<String> _lockedItems = <String>{};

  ItemAnimation itemAnimation(String id) =>
      _itemAnimations[id] ?? ItemAnimation.empty;

  /// Changes every time a preview is requested; the canvas item listens to it.
  int animationPreviewTick(String id) => _animationPreviewTicks[id] ?? 0;

  bool isItemLocked(String id) => _lockedItems.contains(id);

  // ---- Multi-select + GROUP animation ----
  bool _multiSelectMode = false;
  // Insertion order = tap order (drives the cascade delay).
  final Set<String> _multiSelectedIds = <String>{};

  bool get multiSelectMode => _multiSelectMode;
  List<String> get multiSelectedIds => _multiSelectedIds.toList();
  bool isMultiSelected(String id) => _multiSelectedIds.contains(id);

  void setMultiSelectMode(bool on) {
    _multiSelectMode = on;
    _multiSelectedIds.clear();
    _selectedGroupId = null;
    _enteredGroupId = null;
    if (on) {
      selectedItemType = null;
      selectedItemId = null;
    }
    notifyListeners();
  }

  void toggleMultiSelect(String id) {
    if (!_multiSelectMode) return;
    final i = _items.indexWhere((e) => e.id == id);
    if (i == -1 || isCanvasBackgroundItem(_items[i])) return;
    if (!_multiSelectedIds.add(id)) _multiSelectedIds.remove(id);
    notifyListeners();
  }

  void selectAllForMulti() {
    _multiSelectedIds
      ..clear()
      ..addAll(
        _items
            .where((e) => e.id != null && !isCanvasBackgroundItem(e))
            .map((e) => e.id!),
      );
    notifyListeners();
  }

  void clearMultiSelection() {
    _multiSelectedIds.clear();
    notifyListeners();
  }

  /// Applies ONE animation to every multi-selected item. Item N (tap order)
  /// starts at baseDelay + N * stagger seconds -> cascade. stagger 0 = together.
  void applyGroupAnimation({
    required ItemAnimationType type,
    required ItemAnimationMode mode,
    required ItemAnimDirection direction,
    required ItemAnimAxis axis,
    double baseDelay = 0.0,
    double stagger = 0.0,
    bool preview = true,
  }) {
    final ids = _multiSelectedIds
        .where((id) => _items.any((e) => e.id == id))
        .toList();
    if (ids.isEmpty) return;
    _saveState();
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      if (type == ItemAnimationType.none) {
        _itemAnimations.remove(id);
        continue;
      }
      final delay = (baseDelay + stagger * i).clamp(0.0, 2.9).toDouble();
      _itemAnimations[id] = itemAnimation(id).copyWith(
        type: type,
        mode: mode,
        direction: direction,
        axis: axis,
        delay: delay,
      );
      if (preview) _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    notifyListeners();
  }

  /// Replays EVERY animated item of the current page at once. Each item
  /// starts after its own delay (the one set in its ANIMATE panel), so the
  /// whole page plays like the final design. Returns false when no item has
  /// an animation.
  bool previewAllAnimations() {
    var any = false;
    for (final item in _items) {
      final id = item.id;
      if (id == null) continue;
      if (itemAnimation(id).isNone) continue;
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
      any = true;
    }
    if (any) notifyListeners();
    return any;
  }

  void previewGroupAnimation() {
    var any = false;
    for (final id in _multiSelectedIds) {
      if (!_items.any((e) => e.id == id)) continue;
      if (itemAnimation(id).isNone) continue;
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
      any = true;
    }
    if (any) notifyListeners();
  }

  // ---- Real GROUP: "Group elements" / "Ungroup elements" ----
  // Separate from the cascade "apply group animation" above (that one is
  // untouched). Members stay normal items (export, layers, undo keep
  // working); this side map only remembers which items belong together, and
  // the canvas treats them as ONE selectable / movable / animatable object.
  // Lists inside the map are never mutated in place (always replaced), so the
  // shallow copy taken for undo/redo stays valid.
  final Map<String, List<String>> _groups = {};
  String? _selectedGroupId;
  // Group the user stepped INTO to edit one element (its text / image ...).
  String? _enteredGroupId;
  int _groupSeq = 0;

  String? get enteredGroupId {
    final g = _enteredGroupId;
    return (g != null && _groups.containsKey(g)) ? g : null;
  }

  /// Selects ONE element of a group (the group itself stays intact) so its
  /// normal text / image tools open.
  void selectItemInGroup(String id) {
    final g = groupIdOf(id);
    if (g == null) return;
    final i = _items.indexWhere((e) => e.id == id);
    if (i == -1) return;
    _enteredGroupId = g;
    setSelectedItem(_items[i].type, id);
  }

  /// Back from editing one element to the whole group.
  void selectEnteredGroup() {
    final g = enteredGroupId;
    if (g != null) setSelectedGroup(g);
  }

  String? get selectedGroupId {
    final g = _selectedGroupId;
    return (g != null && _groups.containsKey(g)) ? g : null;
  }

  bool get hasGroupSelected => selectedGroupId != null;

  String? groupIdOf(String? itemId) {
    if (itemId == null) return null;
    for (final e in _groups.entries) {
      if (e.value.contains(itemId)) return e.key;
    }
    return null;
  }

  /// Members of [gid] that exist on the open page (layer order).
  List<EditorItem> groupItems(String gid) {
    final ids = _groups[gid];
    if (ids == null) return const [];
    return _items.where((e) => e.id != null && ids.contains(e.id)).toList();
  }

  void setSelectedGroup(String gid) {
    if (!_groups.containsKey(gid)) return;
    if (_clipEditId != null) _endClipEdit();
    _cropEditId = null;
    _multiSelectMode = false;
    _multiSelectedIds.clear();
    _enteredGroupId = null;
    _selectedGroupId = gid;
    selectedItemType = null;
    selectedItemId = null;
    notifyListeners();
  }

  /// Groups the multi-selected items ("Group elements"). Needs >= 2 items.
  /// Items that already sit in a group pull their whole group in.
  bool groupSelectedItems() {
    final ids = <String>{};
    final oldGroups = <String>{};
    for (final id in _multiSelectedIds) {
      if (!_items.any((e) => e.id == id)) continue;
      final g = groupIdOf(id);
      if (g != null) {
        oldGroups.add(g);
        ids.addAll(_groups[g] ?? const <String>[]);
      } else {
        ids.add(id);
      }
    }
    final ordered = _items
        .where((e) => e.id != null && ids.contains(e.id))
        .map((e) => e.id!)
        .toList();
    if (ordered.length < 2) return false;
    _saveState();
    for (final g in oldGroups) {
      _groups.remove(g);
    }
    final gid = 'group_${DateTime.now().microsecondsSinceEpoch}_${_groupSeq++}';
    _groups[gid] = ordered;
    _multiSelectMode = false;
    _multiSelectedIds.clear();
    _selectedGroupId = gid;
    selectedItemType = null;
    selectedItemId = null;
    notifyListeners();
    return true;
  }

  /// "Ungroup elements": members stay where they are and become normal items.
  void ungroupSelected() {
    final gid = selectedGroupId;
    if (gid == null) return;
    _saveState();
    _groups.remove(gid);
    _selectedGroupId = null;
    notifyListeners();
  }

  void removeSelectedGroup() {
    final gid = selectedGroupId;
    if (gid == null) return;
    final ids = List<String>.of(_groups[gid] ?? const <String>[]);
    _saveState();
    _items.removeWhere((e) => e.id != null && ids.contains(e.id));
    _groups.remove(gid);
    _selectedGroupId = null;
    notifyListeners();
  }

  void _dropFromGroups(String id) {
    final gid = groupIdOf(id);
    if (gid == null) return;
    final rest = (_groups[gid] ?? const <String>[])
        .where((e) => e != id)
        .toList();
    if (rest.length < 2) {
      _groups.remove(gid);
    } else {
      _groups[gid] = rest;
    }
  }

  Size _groupBodySize(EditorItem it) => EditableItemWidget.isTextType(it.type)
      ? EditableItemWidget.measureTextBox(it, this)
      : Size(math.max(1.0, it.width), math.max(1.0, it.height));

  /// Axis-aligned box (canvas units) around every member, rotation included.
  Rect? groupBounds(String gid) {
    final members = groupItems(gid);
    if (members.isEmpty) return null;
    double? l, t, r, b;
    for (final it in members) {
      final body = _groupBodySize(it);
      final s = it.scale.isFinite ? it.scale : 1.0;
      final hw = body.width * s / 2, hh = body.height * s / 2;
      final c = it.position + Offset(hw, hh);
      final a = it.rotation.isFinite ? it.rotation : 0.0;
      final ca = math.cos(a), sa = math.sin(a);
      for (final k in const [
        Offset(-1, -1),
        Offset(1, -1),
        Offset(1, 1),
        Offset(-1, 1),
      ]) {
        final x = k.dx * hw, y = k.dy * hh;
        final px = c.dx + x * ca - y * sa;
        final py = c.dy + x * sa + y * ca;
        l = l == null ? px : math.min(l, px);
        r = r == null ? px : math.max(r, px);
        t = t == null ? py : math.min(t, py);
        b = b == null ? py : math.max(b, py);
      }
    }
    return Rect.fromLTRB(l!, t!, r!, b!);
  }

  /// Moves / scales / rotates every member together. Call it with the change
  /// since the previous frame (scaleBy / rotateBy are factors / radians around
  /// [pivot]), then [commitTransform] when the gesture ends (one undo step).
  void transformGroup(
      String gid, {
        Offset pivot = Offset.zero,
        Offset delta = Offset.zero,
        double scaleBy = 1.0,
        double rotateBy = 0.0,
      }) {
    final ids = _groups[gid];
    if (ids == null) return;
    if (delta == Offset.zero && scaleBy == 1.0 && rotateBy == 0.0) return;
    _transformBaseline ??= _takeSnapshot();
    _lastMovedId = null;
    guideX = null;
    guideY = null;
    final ca = math.cos(rotateBy), sa = math.sin(rotateBy);
    final pureMove = scaleBy == 1.0 && rotateBy == 0.0;
    for (final id in ids) {
      if (_lockedItems.contains(id)) continue;
      final i = _items.indexWhere((e) => e.id == id);
      if (i == -1) continue;
      final it = _items[i];
      final body = _groupBodySize(it);
      final s = it.scale.isFinite ? it.scale : 1.0;
      final c = it.position + Offset(body.width * s / 2, body.height * s / 2);
      var v = c - pivot;
      v = Offset(v.dx * ca - v.dy * sa, v.dx * sa + v.dy * ca) * scaleBy;
      final nc = pivot + v + delta;
      final ns = (s * scaleBy).clamp(0.02, 20.0).toDouble();
      final newPos = nc - Offset(body.width * ns / 2, body.height * ns / 2);
      _items[i] = it.copyWith(
        position: newPos,
        scale: ns,
        rotation: (it.rotation.isFinite ? it.rotation : 0.0) + rotateBy,
      );
      // A mask window pinned on the canvas travels with its picture.
      if (pureMove && _clipEditId != id) {
        final win = _clipWindows[id];
        if (win != null &&
            win['released'] != true &&
            win['absolutePositioned'] == true) {
          _shiftClipWindow(id, newPos - it.position);
        }
      }
    }
    notifyListeners();
  }

  void setSelectedGroupOpacity(double op) {
    final gid = selectedGroupId;
    if (gid == null) return;
    final ids = _groups[gid] ?? const <String>[];
    _saveState();
    final v = op.clamp(0.0, 1.0).toDouble();
    for (final id in ids) {
      final i = _items.indexWhere((e) => e.id == id);
      if (i == -1) continue;
      _items[i] = _items[i].copyWith(opacity: v);
    }
    notifyListeners();
  }

  /// ONE animation for the whole group: every member gets the same settings
  /// and the same delay (no cascade), so the group plays as a single object.
  /// Only the passed values change; the rest of each member's animation is
  /// kept.
  void setSelectedGroupAnimation({
    ItemAnimationType? type,
    ItemAnimationMode? mode,
    ItemAnimDirection? direction,
    ItemAnimAxis? axis,
    double? delay,
    double? speed,
    bool? clockwise,
    bool preview = true,
  }) {
    final gid = selectedGroupId;
    if (gid == null) return;
    final ids = (_groups[gid] ?? const <String>[])
        .where((id) => _items.any((e) => e.id == id))
        .toList();
    if (ids.isEmpty) return;
    _saveState();
    // Everyone follows the first member so the group stays consistent.
    final base = itemAnimation(ids.first);
    for (final id in ids) {
      if (type == ItemAnimationType.none) {
        _itemAnimations.remove(id);
        continue;
      }
      final next = base.copyWith(
        type: type ?? base.type,
        mode: mode ??
            ((type != null && base.isNone)
                ? ItemAnimationMode.entrance
                : base.mode),
        direction: direction ?? base.direction,
        axis: axis ?? base.axis,
        delay: (delay ?? base.delay).clamp(0.0, 2.9).toDouble(),
        speed: (speed ?? base.speed).clamp(0.5, 3.0).toDouble(),
        clockwise: clockwise ?? base.clockwise,
      );
      _itemAnimations[id] = next;
      if (preview && !next.isNone) {
        _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
      }
    }
    notifyListeners();
  }

  void previewSelectedGroupAnimation() {
    final gid = selectedGroupId;
    if (gid == null) return;
    var any = false;
    for (final id in _groups[gid] ?? const <String>[]) {
      if (!_items.any((e) => e.id == id)) continue;
      if (itemAnimation(id).isNone) continue;
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
      any = true;
    }
    if (any) notifyListeners();
  }

  // ---- Text effects (outline / text box / shadow / curve / ...) ----
  final Map<String, TextEffect> _textEffects = {};

  TextEffect textEffect(String id) => _textEffects[id] ?? TextEffect.empty;

  /// Switching effect resets the settings to that effect's defaults.
  void setTextEffectType(String id, TextEffectType type) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    if (type == TextEffectType.none) {
      _textEffects.remove(id);
    } else {
      _textEffects[id] = TextEffect.defaults(type);
    }
    notifyListeners();
  }

  void updateTextEffect(String id, TextEffect Function(TextEffect) update) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    final next = update(textEffect(id));
    if (next.isNone) {
      _textEffects.remove(id);
    } else {
      _textEffects[id] = next;
    }
    notifyListeners();
  }

  void setItemAnimationType(
      String id,
      ItemAnimationType type, {
        bool preview = true,
      }) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    _itemAnimations[id] = itemAnimation(id).copyWith(type: type);
    if (preview && type != ItemAnimationType.none) {
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    notifyListeners();
  }

  void setItemAnimationMode(
      String id,
      ItemAnimationMode mode, {
        bool preview = true,
      }) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    final current = itemAnimation(id);
    _itemAnimations[id] = current.copyWith(mode: mode);
    if (preview && !current.isNone) {
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    notifyListeners();
  }

  void setItemAnimationDirection(String id, ItemAnimDirection direction) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    final current = itemAnimation(id);
    _itemAnimations[id] = current.copyWith(direction: direction);
    if (!current.isNone) {
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    notifyListeners();
  }

  void setItemAnimationAxis(String id, ItemAnimAxis axis) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    final current = itemAnimation(id);
    _itemAnimations[id] = current.copyWith(axis: axis);
    if (!current.isNone) {
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    notifyListeners();
  }

  /// Rotate: number of full turns (0.5 - 3). Call [previewItemAnimation]
  /// when the slider is released.
  void setItemAnimationSpeed(String id, double speed) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    _itemAnimations[id] = itemAnimation(
      id,
    ).copyWith(speed: speed.clamp(0.5, 3.0).toDouble());
    notifyListeners();
  }

  /// Rotate: true = clockwise, false = anticlockwise.
  void setItemAnimationClockwise(String id, bool clockwise) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    final current = itemAnimation(id);
    _itemAnimations[id] = current.copyWith(clockwise: clockwise);
    if (!current.isNone) {
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    notifyListeners();
  }

  /// Delay in seconds (0 - 2.9). Call [previewItemAnimation] when the slider
  /// is released.
  void setItemAnimationDelay(String id, double seconds) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    _itemAnimations[id] = itemAnimation(
      id,
    ).copyWith(delay: seconds.clamp(0.0, 2.9).toDouble());
    notifyListeners();
  }

  void previewItemAnimation(String id) {
    if (!_items.any((e) => e.id == id)) return;
    if (itemAnimation(id).isNone) return;
    _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    notifyListeners();
  }

  void toggleItemLock(String id) {
    if (!_items.any((e) => e.id == id)) return;
    if (!_lockedItems.add(id)) _lockedItems.remove(id);
    notifyListeners();
  }

  final Map<String, Map<String, dynamic>> _templateRawObjects = {};
  final Set<String> _templateBackgroundIds = <String>{};

  final Map<String, bool> _templateFlipX = {};
  final Map<String, bool> _templateFlipY = {};
  Map<String, dynamic>? templateRawObject(String id) => _templateRawObjects[id];

  bool templateFlipX(String id) => _templateFlipX[id] ?? false;
  bool templateFlipY(String id) => _templateFlipY[id] ?? false;

  String? imageMaskUrl(String id) => _imageMaskUrls[id];
  String? imageMaskName(String id) => _imageMaskNames[id];

  String outlineStyle(String id) => _outlineStyles[id] ?? 'none';
  String outlineJoin(String id) => _outlineJoins[id] ?? 'round';

  void updateOutlineJoin(String id, String join) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    _outlineJoins[id] = join;
    final raw = _templateRawObjects[id];
    if (raw != null) raw['strokeLineJoin'] = join;
    notifyListeners();
  }

  void updateOutlineStyle(String id, String style) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    _outlineStyles[id] = style;
    final raw = _templateRawObjects[id];
    if (raw != null) {
      switch (style) {
        case 'none':
          raw['strokeDashArray'] = null;
          raw['strokeWidth'] = 0;
          break;
        case 'solid':
          raw['strokeDashArray'] = null;
          break;
        case 'dashed':
          raw['strokeDashArray'] = [12, 8];
          break;
        case 'dotted':
          raw['strokeDashArray'] = [1, 6];
          raw['strokeLineCap'] = 'round';
          break;
        case 'fine_dotted':
          raw['strokeDashArray'] = [1, 3];
          raw['strokeLineCap'] = 'round';
          break;
      }
    }
    if (style != 'none') {
      final index = _items.indexWhere((e) => e.id == id);
      if (index != -1) {
        final current = _items[index];
        final width = current.outlineWidth > 0 ? current.outlineWidth : 3.0;
        final color = current.outlineColor ?? const Color(0xFFD9D9D9);
        _items[index] = current.copyWith(
          outlineWidth: width,
          outlineColor: color,
        );
        if (raw != null) {
          raw['stroke'] = colorToHex(color);
          raw['strokeWidth'] = width;
        }
      }
    }
    notifyListeners();
  }

  String assetCdnUrl(String? key) {
    if (key == null || key.trim().isEmpty) return '';
    final value = key.trim();
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    final base = ApiEndpoints.cdnImageUrl.replaceFirst(RegExp(r'/$'), '');
    return '$base/${value.replaceFirst(RegExp(r'^/'), '')}';
  }

  void setImageMask(String id, {required String name, required String url}) {
    if (!_items.any((e) => e.id == id)) return;
    if (_maskPlaceholders.containsKey(id)) {
      // Stand-alone mask layer: only its SHAPE changes.
      _saveState();
      final fullUrl = assetCdnUrl(url);
      _maskPlaceholders[id] = <String, dynamic>{'url': fullUrl, 'name': name};
      final i = _items.indexWhere((e) => e.id == id);
      _items[i] = _items[i].copyWith(contentUrl: fullUrl);
      _syncCurrentPage();
      notifyListeners();
      return;
    }
    _saveState();
    _imageMaskNames[id] = name;
    _imageMaskUrls[id] = assetCdnUrl(url);
    _imageMaskOffsets.remove(id);
    _imageMaskScales.remove(id);
    // A mask picked by the user REPLACES the template's own clip mask.
    if (hasImageClip(id)) {
      if (_clipEditId == id) _endClipEdit();
      _clipWindows[id] = <String, dynamic>{'released': true};
    }
    notifyListeners();
  }

  void clearImageMask(String id) {
    _saveState();
    _imageMaskNames.remove(id);
    _imageMaskUrls.remove(id);
    _imageMaskOffsets.remove(id);
    _imageMaskScales.remove(id);
    notifyListeners();
  }

  // ---------------- Mask position / size (EDIT MASK) ----------------
  // Offset is in fractions of the image box (0.1 = 10 % of the width/height),
  // scale 1.0 = mask covers the whole image box.
  final Map<String, Offset> _imageMaskOffsets = {};
  final Map<String, double> _imageMaskScales = {};

  Offset imageMaskOffset(String id) => _imageMaskOffsets[id] ?? Offset.zero;
  double imageMaskScale(String id) => _imageMaskScales[id] ?? 1.0;

  /// Moves / resizes the mask on the image. Slider ticks that follow each
  /// other quickly are merged into ONE undo step by _saveState().
  void updateImageMaskTransform(String id, {Offset? offset, double? scale}) {
    if (!_items.any((e) => e.id == id)) return;
    if (!_imageMaskUrls.containsKey(id)) return;
    _saveState();
    if (offset != null) {
      _imageMaskOffsets[id] = Offset(
        offset.dx.clamp(-1.0, 1.0).toDouble(),
        offset.dy.clamp(-1.0, 1.0).toDouble(),
      );
    }
    if (scale != null) {
      _imageMaskScales[id] = scale.clamp(0.1, 3.0).toDouble();
    }
    _syncCurrentPage();
    notifyListeners();
  }

  void resetImageMaskTransform(String id) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    _imageMaskOffsets.remove(id);
    _imageMaskScales.remove(id);
    _syncCurrentPage();
    notifyListeners();
  }

  // ---------------- Mask window: API clipPath + EDIT MASK ----------------
  // A Fabric `clipPath` that comes from the API IS the image's mask (the
  // circle around the portrait, for example). EDIT MASK pins that window on
  // the canvas (absolutePositioned) so the picture can be dragged / scaled
  // behind it, exactly like the web editor. The window is kept here, not in
  // the raw template map, so undo / save / re-open all see it.
  //   value == {'released': true}  ->  mask removed by the user.
  final Map<String, Map<String, dynamic>> _clipWindows = {};
  String? _clipEditId;
  EditorItem? _clipEditBackupItem;
  Map<String, dynamic>? _clipEditBackupWindow;
  String? _clipEditBackupMaskUrl;
  String? _clipEditBackupMaskName;
  int _clipEditUndoLen = 0;

  // ---------------- Released masks = stand-alone MASK layers ----------------
  // RELEASE in EDIT MASK leaves the picture unmasked and drops the mask shape
  // on the canvas as its own layer (an `image` item that is drawn as an empty
  // placeholder). It can be moved / rotated / resized anywhere and an image
  // can be dropped onto it (or added with ADD IMAGE) to fill it.
  //   value = {'url': maskPictureUrl, 'name': ..}   (picked mask picture)
  //        or {'clip': fabricClipMap}               (mask from the template)
  final Map<String, Map<String, dynamic>> _maskPlaceholders = {};

  bool isMaskPlaceholder(String id) => _maskPlaceholders.containsKey(id);

  // Width / height of every decoded mask picture (filled by the canvas when
  // the mask loads). Needed so a RELEASED mask gets a box with the mask's own
  // proportions instead of the full (contain-fitted) image box.
  static final Map<String, double> _maskAspects = {};

  static void registerMaskAspect(String url, double width, double height) {
    if (url.isEmpty || !(width > 0) || !(height > 0)) return;
    _maskAspects[url.trim()] = width / height;
  }

  /// Shrinks [slot] (the box the mask is fitted into) to the area the mask
  /// picture really covers: same proportions as the picture (contain fit).
  Rect _fitMaskToAspect(Rect slot, String? maskUrl) {
    final a = maskUrl == null ? null : _maskAspects[maskUrl.trim()];
    if (a == null || !(a > 0) || slot.isEmpty) return slot;
    var w = slot.width, h = slot.height;
    if (a > w / h) {
      h = w / a;
    } else {
      w = h * a;
    }
    return Rect.fromCenter(center: slot.center, width: w, height: h);
  }

  Map<String, dynamic>? maskPlaceholder(String id) => _maskPlaceholders[id];

  /// Image that is currently in EDIT MASK mode (null = none).
  String? get clipEditItemId => _clipEditId;

  /// The mask window of an image: the user's window if there is one,
  /// otherwise the template's own `clipPath`. Null = the image is not masked.
  Map? imageClipPath(String id) {
    final win = _clipWindows[id];
    if (win != null) return win['released'] == true ? null : win;
    final clip = _templateRawObjects[id]?['clipPath'];
    return clip is Map ? clip : null;
  }

  /// The VISIBLE (masked) part of an image, in the image's own un-scaled
  /// layout units (0..width, 0..height). The selection box wraps this rect so
  /// it hugs the visible picture instead of the full (partly hidden) box.
  /// Null = not masked, or EDIT MASK is open -> the full box is used.
  /// [maskContent] = non-transparent part of the picked mask picture as
  /// fractions (0..1) of that picture; null = the whole mask picture.
  Rect? imageVisibleLocalRect(
      String id, {
        Rect? maskContent,
        double? maskAspect,
      }) {
    if (_clipEditId == id) return null;
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return null;
    final it = _items[index];
    final w = it.width, h = it.height;
    if (!(w > 0) || !(h > 0)) return null;

    Rect r;
    if (_imageMaskUrls[id] != null) {
      // Mask picked from the MASK sheet.
      final off = imageMaskOffset(id);
      final sm = imageMaskScale(id);
      final mw = w * sm, mh = h * sm;
      final ml = w * (0.5 - sm / 2 + off.dx);
      final mt = h * (0.5 - sm / 2 + off.dy);
      final c = maskContent ?? const Rect.fromLTWH(0, 0, 1, 1);
      // The mask picture is fitted (contain) inside its slot, never stretched.
      var pl = ml, pt = mt, pw = mw, ph = mh;
      if (maskAspect != null && maskAspect > 0 && mw > 0 && mh > 0) {
        if (maskAspect > mw / mh) {
          ph = mw / maskAspect;
          pt = mt + (mh - ph) / 2;
        } else {
          pw = mh * maskAspect;
          pl = ml + (mw - pw) / 2;
        }
      }
      r = Rect.fromLTWH(
        pl + c.left * pw,
        pt + c.top * ph,
        c.width * pw,
        c.height * ph,
      );
    } else {
      final clip = imageClipPath(id);
      if (clip == null || clip['inverted'] == true) return null;

      final shape = _clipShapeSize(clip);
      final csx = (_toDouble(clip['scaleX']) ?? 1.0).abs();
      final csy = (_toDouble(clip['scaleY']) ?? 1.0).abs();
      final ang = (_toDouble(clip['angle']) ?? 0.0) * math.pi / 180.0;
      final ox = _clipOrigin(clip['originX'], 0.0);
      final oy = _clipOrigin(clip['originY'], 0.0);

      if (clip['absolutePositioned'] == true) {
        // Window pinned on the canvas (after EDIT MASK).
        final cw = shape.width * csx, ch = shape.height * csy;
        if (!(cw > 0) || !(ch > 0)) return null;
        final dx = (0.5 - ox) * cw, dy = (0.5 - oy) * ch;
        final centre = Offset(
          (_toDouble(clip['left']) ?? 0.0) +
              dx * math.cos(ang) -
              dy * math.sin(ang),
          (_toDouble(clip['top']) ?? 0.0) +
              dx * math.sin(ang) +
              dy * math.cos(ang),
        );
        final s = it.scale.isFinite && it.scale > 0 ? it.scale : 1.0;
        final rot = it.rotation.isFinite ? it.rotation : 0.0;
        final itemCentre = it.position + Offset(w * s / 2, h * s / 2);
        final rel = centre - itemCentre;
        final cr = math.cos(-rot), sr = math.sin(-rot);
        final lx = (rel.dx * cr - rel.dy * sr) / s + w / 2;
        final ly = (rel.dx * sr + rel.dy * cr) / s + h / 2;
        final ra = ang - rot;
        final bw = (cw * math.cos(ra).abs() + ch * math.sin(ra).abs()) / s;
        final bh = (cw * math.sin(ra).abs() + ch * math.cos(ra).abs()) / s;
        r = Rect.fromCenter(center: Offset(lx, ly), width: bw, height: bh);
      } else {
        // Template clipPath, relative to the image centre.
        final raw = _templateRawObjects[id];
        if (raw == null) return null;
        final ow = (_toDouble(raw['width']) ?? w).abs();
        final oh = (_toDouble(raw['height']) ?? h).abs();
        if (!(ow > 0) || !(oh > 0)) return null;
        final kx = w / ow, ky = h / oh;
        final cw = shape.width * csx, ch = shape.height * csy;
        if (!(cw > 0) || !(ch > 0)) return null;
        final dx = (0.5 - ox) * cw, dy = (0.5 - oy) * ch;
        final ccx =
            (_toDouble(clip['left']) ?? 0.0) +
                dx * math.cos(ang) -
                dy * math.sin(ang);
        final ccy =
            (_toDouble(clip['top']) ?? 0.0) +
                dx * math.sin(ang) +
                dy * math.cos(ang);
        final bw = (cw * math.cos(ang).abs() + ch * math.sin(ang).abs()) * kx;
        final bh = (cw * math.sin(ang).abs() + ch * math.cos(ang).abs()) * ky;
        r = Rect.fromCenter(
          center: Offset(w / 2 + ccx * kx, h / 2 + ccy * ky),
          width: bw,
          height: bh,
        );
      }
    }

    if (!r.left.isFinite ||
        !r.top.isFinite ||
        !r.width.isFinite ||
        !r.height.isFinite) {
      return null;
    }
    // A picked mask / image-relative clip is flipped together with the media;
    // a canvas-pinned (absolute) window is not.
    if (_imageMaskUrls[id] != null ||
        imageClipPath(id)?['absolutePositioned'] != true) {
      if (templateFlipX(id)) {
        r = Rect.fromLTWH(w - r.right, r.top, r.width, r.height);
      }
      if (templateFlipY(id)) {
        r = Rect.fromLTWH(r.left, h - r.bottom, r.width, r.height);
      }
    }
    r = r.intersect(Rect.fromLTWH(0, 0, w, h));
    if (r.width <= 1 || r.height <= 1) return null;
    // Practically the whole image is visible -> normal box.
    if (r.width >= w * 0.995 && r.height >= h * 0.995) return null;
    return r;
  }

  bool hasImageClip(String id) {
    final c = imageClipPath(id);
    return c != null && c['inverted'] != true;
  }

  void _endClipEdit() {
    _clipEditId = null;
    _clipEditBackupItem = null;
    _clipEditBackupWindow = null;
    _clipEditBackupMaskUrl = null;
    _clipEditBackupMaskName = null;
    _clipEditBackupMaskOffset = null;
    _clipEditBackupMaskScale = null;
    _maskEditRect = null;
  }

  // ---- picked mask (mask image from the MASK sheet) as a fixed window ----
  // Canvas rectangle the mask covers while EDIT MASK is open (null = the
  // open edit is for a Fabric clipPath instead).
  Rect? _maskEditRect;
  Offset? _clipEditBackupMaskOffset;
  double? _clipEditBackupMaskScale;

  /// An image can be edited with EDIT MASK when it has a picked mask image
  /// or a Fabric clipPath mask from the API.
  bool hasEditableMask(String id) =>
      _imageMaskUrls[id] != null || hasImageClip(id);

  /// Canvas rectangle currently covered by the picked mask of [id].
  /// (mask offset / scale are fractions of the image box.)
  Rect? _maskRectOf(String id) {
    if (_imageMaskUrls[id] == null) return null;
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return null;
    final it = _items[index];
    final wc = it.width * it.scale;
    final hc = it.height * it.scale;
    final off = imageMaskOffset(id);
    final sm = imageMaskScale(id);
    return Rect.fromLTWH(
      it.position.dx + wc * (0.5 - sm / 2 + off.dx),
      it.position.dy + hc * (0.5 - sm / 2 + off.dy),
      wc * sm,
      hc * sm,
    );
  }

  /// Re-computes the mask offset / scale so the mask keeps covering [rect]
  /// (canvas coordinates) after the image box moved or changed size.
  void _applyMaskRect(String id, Rect rect) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final it = _items[index];
    final wc = it.width * it.scale;
    final hc = it.height * it.scale;
    if (!(wc > 0) || !(hc > 0)) return;
    final sm = (rect.width / wc + rect.height / hc) / 2;
    if (!sm.isFinite || sm <= 0) return;
    _imageMaskScales[id] = sm;
    _imageMaskOffsets[id] = Offset(
      (rect.left - it.position.dx) / wc - 0.5 + sm / 2,
      (rect.top - it.position.dy) / hc - 0.5 + sm / 2,
    );
  }

  double _clipOrigin(dynamic v, double fallback) {
    if (v is num) return v.toDouble();
    switch ('$v') {
      case 'center':
        return 0.5;
      case 'right':
      case 'bottom':
        return 1.0;
      case 'left':
      case 'top':
        return 0.0;
    }
    return fallback;
  }

  /// Width / height of the clip shape before its own scale.
  Size _clipShapeSize(Map c) {
    final type = (c['type'] ?? '').toString().toLowerCase();
    if (type == 'circle') {
      final r = _toDouble(c['radius']) ?? 0.0;
      return Size(r * 2, r * 2);
    }
    if (type == 'ellipse') {
      return Size(
        (_toDouble(c['rx']) ?? 0.0) * 2,
        (_toDouble(c['ry']) ?? 0.0) * 2,
      );
    }
    return Size(_toDouble(c['width']) ?? 0.0, _toDouble(c['height']) ?? 0.0);
  }

  /// Same mask, but described in CANVAS coordinates (Fabric
  /// `absolutePositioned`), so it stays put while the image moves / scales.
  /// The result looks exactly like the current (image-relative) mask.
  Map<String, dynamic>? _absoluteClipFor(
      EditorItem item,
      Map clip,
      Map<String, dynamic> raw,
      ) {
    final out = Map<String, dynamic>.from(jsonDecode(jsonEncode(clip)) as Map);
    if (clip['absolutePositioned'] == true) return out;

    final ow = (_toDouble(raw['width']) ?? item.width).abs();
    final oh = (_toDouble(raw['height']) ?? item.height).abs();
    if (ow <= 0 || oh <= 0) return null;

    final csx = _toDouble(clip['scaleX']) ?? 1.0;
    final csy = _toDouble(clip['scaleY']) ?? 1.0;
    final cAngle = (_toDouble(clip['angle']) ?? 0.0) * math.pi / 180.0;
    final shape = _clipShapeSize(clip);
    final ox = _clipOrigin(clip['originX'], 0.0);
    final oy = _clipOrigin(clip['originY'], 0.0);
    final dx = (0.5 - ox) * shape.width * csx;
    final dy = (0.5 - oy) * shape.height * csy;
    // Centre of the clip inside the image, centre-origin, un-scaled units.
    final ccx =
        (_toDouble(clip['left']) ?? 0.0) +
            dx * math.cos(cAngle) -
            dy * math.sin(cAngle);
    final ccy =
        (_toDouble(clip['top']) ?? 0.0) +
            dx * math.sin(cAngle) +
            dy * math.cos(cAngle);

    // image-box units per Fabric unit (box may differ from the raw size).
    final kx = item.width / ow;
    final ky = item.height / oh;
    final s = item.scale.isFinite && item.scale > 0 ? item.scale : 1.0;
    final rot = item.rotation.isFinite ? item.rotation : 0.0;

    // Layout: canvas = position + s * (boxCentre + R(rot) * q)
    final qx = ccx * kx;
    final qy = ccy * ky;
    final rx = qx * math.cos(rot) - qy * math.sin(rot);
    final ry = qx * math.sin(rot) + qy * math.cos(rot);
    final cx = item.position.dx + s * (item.width / 2 + rx);
    final cy = item.position.dy + s * (item.height / 2 + ry);

    out['absolutePositioned'] = true;
    out['originX'] = 'center';
    out['originY'] = 'center';
    out['left'] = cx;
    out['top'] = cy;
    out['angle'] = (rot + cAngle) * 180.0 / math.pi;
    out['scaleX'] = s * kx * csx;
    out['scaleY'] = s * ky * csy;
    return out;
  }

  /// Canvas rectangle covered by an absolute mask window.
  Rect? _clipWindowBounds(Map c) {
    final shape = _clipShapeSize(c);
    final sx = (_toDouble(c['scaleX']) ?? 1.0).abs();
    final sy = (_toDouble(c['scaleY']) ?? 1.0).abs();
    final w = shape.width * sx;
    final h = shape.height * sy;
    if (!(w > 0) || !(h > 0)) return null;
    final a = (_toDouble(c['angle']) ?? 0.0) * math.pi / 180.0;
    final bw = w * math.cos(a).abs() + h * math.sin(a).abs();
    final bh = w * math.sin(a).abs() + h * math.cos(a).abs();
    final ox = _clipOrigin(c['originX'], 0.0);
    final oy = _clipOrigin(c['originY'], 0.0);
    final dx = (0.5 - ox) * w;
    final dy = (0.5 - oy) * h;
    final centre = Offset(
      (_toDouble(c['left']) ?? 0.0) + dx * math.cos(a) - dy * math.sin(a),
      (_toDouble(c['top']) ?? 0.0) + dx * math.sin(a) + dy * math.cos(a),
    );
    return Rect.fromCenter(center: centre, width: bw, height: bh);
  }

  /// EDIT MASK: the mask window stays fixed on the canvas while the picture
  /// is dragged / scaled behind it. Returns false if [id] has no usable mask.
  bool beginClipEdit(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return false;
    if (_clipEditId != null) commitClipEdit();
    final item = _items[index];

    // 1) A mask picked from the MASK sheet.
    final maskRect = _maskRectOf(id);
    // 2) Otherwise the Fabric clipPath that came with the template.
    Map<String, dynamic>? window;
    if (maskRect == null) {
      final clip = imageClipPath(id);
      final raw = _templateRawObjects[id];
      if (clip == null || raw == null || clip['inverted'] == true) {
        return false;
      }
      window = _absoluteClipFor(item, clip, raw);
      if (window == null) return false;
    }

    _clipEditUndoLen = _undoStack.length;
    _saveState();
    _clipEditBackupItem = item.copyWith();
    // Everything EDIT MASK can touch (the mask can also be swapped inside it).
    _clipEditBackupMaskUrl = _imageMaskUrls[id];
    _clipEditBackupMaskName = _imageMaskNames[id];
    _clipEditBackupMaskOffset = _imageMaskOffsets[id];
    _clipEditBackupMaskScale = _imageMaskScales[id];
    _clipEditBackupWindow = _clipWindows[id];
    if (maskRect != null) {
      _maskEditRect = maskRect;
    } else {
      _clipWindows[id] = window!;
    }
    _clipEditId = id;
    selectedItemType = 'image';
    selectedItemId = id;
    _syncCurrentPage();
    notifyListeners();
    return true;
  }

  /// DONE: keep the new picture position behind the mask window.
  void commitClipEdit() {
    if (_clipEditId == null) return;
    _endClipEdit();
    _syncCurrentPage();
    notifyListeners();
  }

  /// CANCEL: back to how the image looked before EDIT MASK.
  void cancelClipEdit() {
    final id = _clipEditId;
    if (id == null) return;
    final backupItem = _clipEditBackupItem;
    final index = _items.indexWhere((e) => e.id == id);
    if (backupItem != null && index != -1) {
      _items[index] = backupItem;
    }
    void restore<V>(Map<String, V> map, V? value) {
      if (value == null) {
        map.remove(id);
      } else {
        map[id] = value;
      }
    }

    restore(_imageMaskUrls, _clipEditBackupMaskUrl);
    restore(_imageMaskNames, _clipEditBackupMaskName);
    restore(_imageMaskOffsets, _clipEditBackupMaskOffset);
    restore(_imageMaskScales, _clipEditBackupMaskScale);
    restore(_clipWindows, _clipEditBackupWindow);
    while (_undoStack.length > _clipEditUndoLen) {
      _undoStack.removeLast();
    }
    _transformBaseline = null;
    _endClipEdit();
    _syncCurrentPage();
    notifyListeners();
  }

  /// Geometry of a Fabric mask window (canvas units, un-rotated size).
  ({Offset center, double w, double h, double angle})? _clipWindowGeometry(
      Map c,
      ) {
    final shape = _clipShapeSize(c);
    final sx = (_toDouble(c['scaleX']) ?? 1.0).abs();
    final sy = (_toDouble(c['scaleY']) ?? 1.0).abs();
    final w = shape.width * sx;
    final h = shape.height * sy;
    if (!(w > 0) || !(h > 0)) return null;
    final a = (_toDouble(c['angle']) ?? 0.0) * math.pi / 180.0;
    final ox = _clipOrigin(c['originX'], 0.0);
    final oy = _clipOrigin(c['originY'], 0.0);
    final dx = (0.5 - ox) * w;
    final dy = (0.5 - oy) * h;
    final centre = Offset(
      (_toDouble(c['left']) ?? 0.0) + dx * math.cos(a) - dy * math.sin(a),
      (_toDouble(c['top']) ?? 0.0) + dx * math.sin(a) + dy * math.cos(a),
    );
    return (center: centre, w: w, h: h, angle: a);
  }

  /// EDIT MASK only: change the mask SHAPE. The window stays where it is on
  /// the canvas and the picture behind it is not touched.
  void swapMaskInEdit(String id, {required String name, required String url}) {
    if (_clipEditId != id) {
      setImageMask(id, name: name, url: url);
      return;
    }
    if (!_items.any((e) => e.id == id)) return;
    Rect? rect = _maskEditRect;
    if (rect == null) {
      final win = _clipWindows[id];
      if (win != null && win['released'] != true) {
        rect = _clipWindowBounds(win);
      }
    }
    if (rect == null || rect.isEmpty) return;
    _imageMaskNames[id] = name;
    _imageMaskUrls[id] = assetCdnUrl(url);
    // The template's own clip is replaced by the picked mask.
    _clipWindows[id] = <String, dynamic>{'released': true};
    _maskEditRect = rect;
    _applyMaskRect(id, rect);
    // Mask changed inside EDIT MASK -> auto save at once.
    _editRevision++;
    _syncCurrentPage();
    notifyListeners();
  }

  /// RELEASE (EDIT MASK): the picture shows in full again and the mask comes
  /// out as its OWN layer that can be moved / rotated / resized anywhere.
  /// Drop an image on it (or ADD IMAGE) to fill it.
  void releaseImageClip(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final item = _items[index];

    // 1) Describe the mask as a stand-alone layer BEFORE it is removed.
    Map<String, dynamic>? placeholder;
    Offset? phCentre;
    var phW = 0.0, phH = 0.0, phAngle = 0.0;

    if (_imageMaskUrls[id] != null) {
      var rect = (_clipEditId == id ? _maskEditRect : null) ?? _maskRectOf(id);
      // The selection box must hug the mask shape, not the whole slot.
      if (rect != null) rect = _fitMaskToAspect(rect, _imageMaskUrls[id]);
      if (rect != null && !rect.isEmpty) {
        final s = item.scale.isFinite && item.scale > 0 ? item.scale : 1.0;
        final rot = item.rotation.isFinite ? item.rotation : 0.0;
        final itemCentre =
            item.position + Offset(item.width * s / 2, item.height * s / 2);
        final rel = rect.center - itemCentre;
        // The mask turns with its picture.
        phCentre =
            itemCentre +
                Offset(
                  rel.dx * math.cos(rot) - rel.dy * math.sin(rot),
                  rel.dx * math.sin(rot) + rel.dy * math.cos(rot),
                );
        phW = rect.width;
        phH = rect.height;
        phAngle = rot;
        placeholder = <String, dynamic>{
          'url': _imageMaskUrls[id],
          'name': _imageMaskNames[id] ?? '',
        };
      }
    } else if (hasImageClip(id)) {
      final clipNow = imageClipPath(id);
      final own = _clipWindows[id];
      Map<String, dynamic>? window;
      if (own != null && own['released'] != true) {
        window = Map<String, dynamic>.from(own);
      } else if (clipNow != null && _templateRawObjects[id] != null) {
        window = _absoluteClipFor(item, clipNow, _templateRawObjects[id]!);
      }
      final g = window == null ? null : _clipWindowGeometry(window);
      if (window != null && g != null) {
        phCentre = g.center;
        phW = g.w;
        phH = g.h;
        phAngle = g.angle;
        placeholder = <String, dynamic>{
          'clip': Map<String, dynamic>.from(
            jsonDecode(jsonEncode(window)) as Map,
          ),
        };
      }
    }

    // 2) Take the mask off the picture.
    if (_clipEditId == id) {
      _endClipEdit();
    }
    _saveState();
    if (_imageMaskUrls[id] != null) {
      // picked mask image
      _imageMaskNames.remove(id);
      _imageMaskUrls.remove(id);
      _imageMaskOffsets.remove(id);
      _imageMaskScales.remove(id);
    }
    if (hasImageClip(id)) {
      _clipWindows[id] = <String, dynamic>{'released': true};
    }

    // 3) The mask becomes its own layer, just above the picture.
    if (placeholder != null && phCentre != null) {
      final w = math.max(12.0, phW);
      final h = math.max(12.0, phH);
      final phId = 'maskph_${DateTime.now().microsecondsSinceEpoch}';
      final at = _items.indexWhere((e) => e.id == id);
      _items.insert(
        at == -1 ? _items.length : at + 1,
        EditorItem(
          id: phId,
          type: 'image',
          contentUrl: (placeholder['url'] ?? '').toString(),
          position: Offset(phCentre.dx - w / 2, phCentre.dy - h / 2),
          width: w,
          height: h,
          scale: 1.0,
          rotation: phAngle,
          opacity: 1.0,
          isLocal: false,
        ),
      );
      _maskPlaceholders[phId] = placeholder;
      selectedItemType = 'image';
      selectedItemId = phId;
    }
    _syncCurrentPage();
    notifyListeners();
  }

  /// Turns a stand-alone mask layer into a normal masked picture layer (the
  /// mask keeps exactly the place / size / rotation the layer has now).
  void _convertPlaceholderToMask(String id) {
    final ph = _maskPlaceholders.remove(id);
    final index = _items.indexWhere((e) => e.id == id);
    if (ph == null || index == -1) return;
    final item = _items[index];
    final maskUrl = (ph['url'] ?? '').toString();
    if (maskUrl.isNotEmpty) {
      _imageMaskUrls[id] = maskUrl;
      _imageMaskNames[id] = (ph['name'] ?? '').toString();
      _imageMaskOffsets.remove(id);
      _imageMaskScales.remove(id);
      return;
    }
    final clip = ph['clip'];
    if (clip is! Map) return;
    final window = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(clip)) as Map,
    );
    final shape = _clipShapeSize(window);
    if (!(shape.width > 0) || !(shape.height > 0)) return;
    final s = item.scale.isFinite && item.scale > 0 ? item.scale : 1.0;
    final centre =
        item.position + Offset(item.width * s / 2, item.height * s / 2);
    window['absolutePositioned'] = true;
    window['originX'] = 'center';
    window['originY'] = 'center';
    window['left'] = centre.dx;
    window['top'] = centre.dy;
    window['angle'] = item.rotation * 180.0 / math.pi;
    window['scaleX'] = item.width * s / shape.width;
    window['scaleY'] = item.height * s / shape.height;
    _clipWindows[id] = window;
  }

  /// A picture was dropped (drag released) on a stand-alone mask layer ->
  /// the mask is filled with that picture.
  void _tryDropFillMask(String? dragId) {
    if (dragId == null || _maskPlaceholders.isEmpty) return;
    final di = _items.indexWhere((e) => e.id == dragId);
    if (di == -1) return;
    final drag = _items[di];
    if ((drag.type != 'image' && drag.type != 'video') ||
        _maskPlaceholders.containsKey(dragId) ||
        _isBackgroundLayer(drag) ||
        _imageMaskUrls[dragId] != null ||
        hasImageClip(dragId)) {
      return;
    }
    final url = (drag.contentUrl ?? '').trim();
    if (url.isEmpty) return;
    final ds = drag.scale.isFinite && drag.scale > 0 ? drag.scale : 1.0;
    final dropPoint =
        drag.position + Offset(drag.width * ds / 2, drag.height * ds / 2);

    for (var i = _items.length - 1; i >= 0; i--) {
      final p = _items[i];
      final pid = p.id;
      if (pid == null || !_maskPlaceholders.containsKey(pid)) continue;
      final ps = p.scale.isFinite && p.scale > 0 ? p.scale : 1.0;
      final pc = p.position + Offset(p.width * ps / 2, p.height * ps / 2);
      final rel = dropPoint - pc;
      final a = -(p.rotation.isFinite ? p.rotation : 0.0);
      final lx = rel.dx * math.cos(a) - rel.dy * math.sin(a);
      final ly = rel.dx * math.sin(a) + rel.dy * math.cos(a);
      if (lx.abs() > p.width * ps / 2 || ly.abs() > p.height * ps / 2) {
        continue;
      }
      final isLocal = drag.isLocal;
      final dragAnim = _itemAnimations[dragId];
      if (drag.type == 'video') {
        replaceVideoContent(pid, url, isLocal: isLocal);
      } else {
        replaceImageContent(pid, url, isLocal: isLocal);
      }
      // The dropped layer's animation is not lost: it moves to the filled
      // mask (unless the mask layer has its own).
      if (dragAnim != null && _itemAnimations[pid] == null) {
        _itemAnimations[pid] = dragAnim;
        _animationPreviewTicks[pid] = animationPreviewTick(pid) + 1;
      }
      _items.removeWhere((e) => e.id == dragId);
      selectedItemType = drag.type;
      selectedItemId = pid;
      _syncCurrentPage();
      notifyListeners();
      return;
    }
  }

  /// Moves the mask window together with its image (duplicate / paste).
  void _shiftClipWindow(String id, Offset delta) {
    final win = _clipWindows[id];
    if (win == null || win['released'] == true) return;
    final moved = Map<String, dynamic>.from(win);
    moved['left'] = (_toDouble(win['left']) ?? 0.0) + delta.dx;
    moved['top'] = (_toDouble(win['top']) ?? 0.0) + delta.dy;
    _clipWindows[id] = moved;
  }

  // ---------------- Replace image (keeps animation & all settings) --------
  String? _pendingReplaceImageId;
  String? get pendingReplaceImageId => _pendingReplaceImageId;

  /// The next image picked from the media sheet REPLACES [id] instead of
  /// being added as a new layer.
  void beginReplaceImage(String id) {
    _pendingReplaceImageId = id;
  }

  void cancelReplaceImage() {
    _pendingReplaceImageId = null;
  }

  /// Swaps only the picture of an image layer. Position, size, rotation,
  /// opacity, animation, mask, filters, outline, flip and layer order stay as
  /// they were - only the old image content is gone.
  void replaceImageContent(String id, String url, {bool isLocal = false}) {
    final value = url.trim();
    final index = _items.indexWhere((e) => e.id == id);
    if (value.isEmpty || index == -1) return;
    _saveState();
    // Filling a stand-alone mask layer: it becomes a masked picture first.
    if (_maskPlaceholders.containsKey(id)) _convertPlaceholderToMask(id);
    // A VIDEO layer replaced by a picture becomes a picture layer (same id, so
    // animation / mask / outline / flip / layer order stay).
    if (_items[index].type == 'video') _swapMediaType(id, 'image');
    final old = _items[index];
    _items[index] = old.copyWith(contentUrl: value, isLocal: isLocal);
    // Same aspect-ratio correction as a freshly added image, but only for
    // normal layers (a background always covers the canvas).
    if (!_isBackgroundLayer(old)) {
      // MASKED image (API clipPath / EDIT MASK window): the mask window stays
      // where it is and the new picture COVERS it (no gaps inside the mask),
      // like the web editor. The user can then drag / scale it with EDIT MASK.
      Rect? windowBounds;
      Rect? keepMaskRect;
      final pickedMaskRect = _maskRectOf(id);
      if (pickedMaskRect != null && !pickedMaskRect.isEmpty) {
        // mask picked from the MASK sheet: same rule, the mask stays put.
        windowBounds = pickedMaskRect;
        keepMaskRect = pickedMaskRect;
      }
      final clip = windowBounds != null ? null : imageClipPath(id);
      final raw = _templateRawObjects[id];
      if (clip != null &&
          clip['inverted'] != true &&
          (raw != null || clip['absolutePositioned'] == true)) {
        final window = raw != null
            ? _absoluteClipFor(old, clip, raw)
            : Map<String, dynamic>.from(clip);
        final bounds = window == null ? null : _clipWindowBounds(window);
        if (window != null && bounds != null && !bounds.isEmpty) {
          _clipWindows[id] = window;
          windowBounds = bounds;
        }
      }
      if (windowBounds != null) {
        _fitItemToImageAspect(
          id,
          value,
          isLocal,
          boxW: windowBounds.width,
          boxH: windowBounds.height,
          center: windowBounds.center,
          cover: true,
          maskRect: keepMaskRect,
        );
      } else {
        _fitItemToImageAspect(
          id,
          value,
          isLocal,
          boxW: old.width * old.scale,
          boxH: old.height * old.scale,
          center:
          old.position +
              Offset(old.width * old.scale / 2, old.height * old.scale / 2),
        );
      }
    }
    // Play the entrance animation again so the user sees it on the new image.
    if (_itemAnimations[id] != null) {
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    selectedItemType = 'image';
    selectedItemId = id;
    _syncCurrentPage();
    notifyListeners();
  }

  /// Changes the media kind of a layer ('image' <-> 'video') but keeps its id,
  /// so everything stored per id (animation, mask, outline, flip, lock, layer
  /// order) stays on the layer.
  void _swapMediaType(String id, String newType) {
    final i = _items.indexWhere((e) => e.id == id);
    if (i == -1 || _items[i].type == newType) return;
    final o = _items[i];
    _items[i] = EditorItem(
      id: o.id,
      type: newType,
      contentUrl: o.contentUrl,
      position: o.position,
      width: o.width,
      height: o.height,
      scale: o.scale,
      rotation: o.rotation,
      opacity: o.opacity,
      isLocal: o.isLocal,
    );
  }

  /// Swaps only the VIDEO of a layer (or puts a video into a picture layer /
  /// an empty mask layer). Position, rotation, opacity, ANIMATION, mask,
  /// outline, flip and layer order stay exactly as they were.
  void replaceVideoContent(
      String id,
      String url, {
        bool isLocal = false,
        double? width,
        double? height,
      }) {
    final value = url.trim();
    final index = _items.indexWhere((e) => e.id == id);
    if (value.isEmpty || index == -1) return;
    _saveState();
    // Filling a stand-alone mask layer: it becomes a masked layer first.
    if (_maskPlaceholders.containsKey(id)) _convertPlaceholderToMask(id);
    if (_items[index].type != 'video') _swapMediaType(id, 'video');
    final old = _items[index];
    _items[index] = old.copyWith(contentUrl: value, isLocal: isLocal);
    final masked = _imageMaskUrls[id] != null || hasImageClip(id);
    // Not masked: fit the new video's own ratio inside the old box (centred).
    // Masked: the mask window / box stays exactly where it is.
    if (!masked &&
        !_isBackgroundLayer(old) &&
        width != null &&
        height != null &&
        width > 0 &&
        height > 0) {
      final s = old.scale.isFinite && old.scale > 0 ? old.scale : 1.0;
      final boxW = old.width * s;
      final boxH = old.height * s;
      final centre = old.position + Offset(boxW / 2, boxH / 2);
      final k = math.min(boxW / width, boxH / height);
      final nw = width * k;
      final nh = height * k;
      _items[index] = _items[index].copyWith(
        width: nw,
        height: nh,
        scale: 1.0,
        position: centre - Offset(nw / 2, nh / 2),
      );
    }
    // Play the entrance animation again so the user sees it on the new video.
    if (_itemAnimations[id] != null) {
      _animationPreviewTicks[id] = animationPreviewTick(id) + 1;
    }
    selectedItemType = 'video';
    selectedItemId = id;
    _syncCurrentPage();
    notifyListeners();
  }

  /// Resolves the real picture size and re-fits the layer inside [boxW]x[boxH]
  /// (aspect ratio preserved, centred on [center]) so nothing looks stretched.
  void _fitItemToImageAspect(
      String id,
      String url,
      bool isLocal, {
        required double boxW,
        required double boxH,
        required Offset center,
        bool cover = false,
        Rect? maskRect,
      }) {
    try {
      final ImageProvider provider =
      (url.startsWith('http://') || url.startsWith('https://'))
          ? CachedNetworkImageProvider(url)
          : FileImage(File(url.replaceFirst('file://', '')));
      final stream = provider.resolve(const ImageConfiguration());
      late ImageStreamListener listener;
      listener = ImageStreamListener((info, _) {
        stream.removeListener(listener);
        final iw = info.image.width.toDouble();
        final ih = info.image.height.toDouble();
        final index = _items.indexWhere((e) => e.id == id);
        if (index == -1 || iw <= 0 || ih <= 0) return;
        if (_items[index].contentUrl != url) return; // replaced again meanwhile
        // cover: fill the whole box (extra is hidden by the mask window);
        // otherwise fit INSIDE it so nothing is cropped.
        final k = cover
            ? math.max(boxW / iw, boxH / ih)
            : math.min(boxW / iw, boxH / ih);
        final w = iw * k, h = ih * k;
        final cur = _items[index];
        // Layer keeps its own scale; width/height are the un-scaled box.
        final sc = cur.scale <= 0 ? 1.0 : cur.scale;
        _items[index] = cur.copyWith(
          width: w / sc,
          height: h / sc,
          position: Offset(center.dx - w / 2, center.dy - h / 2),
        );
        // Picked mask: keep it exactly where it was on the canvas.
        if (maskRect != null) _applyMaskRect(id, maskRect);
        _syncCurrentPage();
        notifyListeners();
      }, onError: (_, __) => stream.removeListener(listener));
      stream.addListener(listener);
    } catch (_) {}
  }

  // ---------------- Detach background ----------------
  final Set<String> _detachedBackgroundIds = <String>{};

  /// Turns the canvas background picture into a normal layer that can be
  /// moved, resized, masked, animated... The canvas behind it becomes white.
  void detachBackground(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final item = _items[index];
    if (item.type != 'image' || !_isBackgroundLayer(item)) return;
    _saveState();
    _templateBackgroundIds.remove(id);
    _detachedBackgroundIds.add(id);
    if (_backgroundColor == Colors.transparent) {
      _backgroundColor = Colors.white;
    }
    // Slightly smaller + centred so the user immediately sees it is free.
    const factor = 0.85;
    final boxW = canvasWidth * factor;
    final boxH = canvasHeight * factor;
    final center = Offset(canvasWidth / 2, canvasHeight / 2);
    _items[index] = item.copyWith(
      width: boxW,
      height: boxH,
      scale: 1.0,
      position: Offset(center.dx - boxW / 2, center.dy - boxH / 2),
    );
    final url = (item.contentUrl ?? '').trim();
    if (url.isNotEmpty) {
      _fitItemToImageAspect(
        id,
        url,
        item.isLocal,
        boxW: boxW,
        boxH: boxH,
        center: center,
      );
    }
    selectedItemType = 'image';
    selectedItemId = id;
    _syncCurrentPage();
    notifyListeners();
  }

  // Undo / redo: two stacks of snapshots. _saveState() is called by every
  // edit BEFORE it changes anything, so the undo stack always holds "the state
  // before the latest change".
  final List<_EditorSnapshot> _undoStack = [];
  final List<_EditorSnapshot> _redoStack = [];
  static const int _maxHistory = 100;

  // Snapshot taken before the first frame of a drag / pinch / rotate; it is
  // committed as ONE undo step when the gesture ends (commitTransform).
  _EditorSnapshot? _transformBaseline;

  /// True while a move / resize / rotate gesture is running (between the
  /// first updateItemTransform and commitTransform). The editor's auto save
  /// skips its heavy work during this time, so dragging stays smooth.
  bool get isTransforming => _transformBaseline != null;
  DateTime? _lastSnapshotAt;

  bool get canUndo => _undoStack.isNotEmpty || _transformBaseline != null;
  bool get canRedo => _redoStack.isNotEmpty;
  Color _backgroundColor = Colors.white;
  Gradient? _importedBackgroundGradient;
  // Raw Fabric gradient map of the template background (kept so a saved
  // project re-opens with the same gradient instead of a blank canvas).
  Map<String, dynamic>? _importedBackgroundGradientRaw;
  Gradient? get importedBackgroundGradient => _importedBackgroundGradient;
  Map<String, dynamic>? get importedBackgroundGradientRaw =>
      _importedBackgroundGradientRaw;
  bool _hasImportedRootBackground = false;

  // Editor music state. The actual audio file is kept as a local path so it
  // can be bundled with the project export/download.
  String? _selectedMusicPath;
  String? _selectedMusicTitle;
  bool _isEditorMusicPlaying = false;
  // Position/duration tick ~5 times a second while playing. They live in
  // ValueNotifiers (not notifyListeners) so the whole editor does not rebuild
  // and re-encode the page JSON for autosave on every tick.
  final ValueNotifier<Duration> musicPositionNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  final ValueNotifier<Duration> musicDurationNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );

  String? get selectedMusicPath => _selectedMusicPath;
  String? get selectedMusicTitle => _selectedMusicTitle;
  bool get isEditorMusicPlaying => _isEditorMusicPlaying;
  Duration get musicPosition => musicPositionNotifier.value;
  Duration get musicDuration => musicDurationNotifier.value;

  void setSelectedMusic({required String path, required String title}) {
    _selectedMusicPath = path;
    _selectedMusicTitle = title;
    musicPositionNotifier.value = Duration.zero;
    musicDurationNotifier.value = Duration.zero;
    notifyListeners();
  }

  void setMusicPlaying(bool value) {
    if (_isEditorMusicPlaying == value) return;
    _isEditorMusicPlaying = value;
    notifyListeners();
  }

  void setMusicPosition(Duration value) {
    if (_isDisposed) return;
    musicPositionNotifier.value = value;
  }

  void setMusicDuration(Duration value) {
    if (_isDisposed) return;
    musicDurationNotifier.value = value;
  }

  void clearMusic() {
    _selectedMusicPath = null;
    _selectedMusicTitle = null;
    _isEditorMusicPlaying = false;
    musicPositionNotifier.value = Duration.zero;
    musicDurationNotifier.value = Duration.zero;
    notifyListeners();
  }

  final Map<String, double> _textLetterSpacing = {};
  final Map<String, double> _textLineSpacing = {};
  final Map<String, TextAlign> _textAlignment = {};
  final Map<String, FontWeight> _textWeight = {};
  // Text items the user stretched with a side handle: they wrap inside their
  // box width (Canva style) instead of staying on one line.
  final Set<String> _textWrap = {};
  final Map<String, FontStyle> _textStyle = {};
  final Map<String, bool> _textUnderline = {};
  final Map<String, bool> _textStrike = {};

  double textLetterSpacing(String id) => _textLetterSpacing[id] ?? 0.0;
  double textLineSpacing(String id) => _textLineSpacing[id] ?? 1.0;
  TextAlign textAlignment(String id) => _textAlignment[id] ?? TextAlign.left;
  FontWeight textWeight(String id) => _textWeight[id] ?? FontWeight.bold;
  FontStyle textStyle(String id) => _textStyle[id] ?? FontStyle.normal;
  bool textUnderline(String id) => _textUnderline[id] ?? false;
  bool textStrike(String id) => _textStrike[id] ?? false;
  bool isTextWrapped(String id) => _textWrap.contains(id);
  EditorItem? _copiedItem;
  int? _copiedFromPageIndex;

  List<EditorItem>? _copiedPageItems;
  int? _copiedPageIndex;
  Color? _copiedPageBackgroundColor;

  final Map<String, double> _copiedLetterSpacing = {};
  final Map<String, double> _copiedLineSpacing = {};
  final Map<String, TextAlign> _copiedAlignment = {};
  final Map<String, FontWeight> _copiedWeight = {};
  final Set<String> _copiedWrap = {};
  final Map<String, FontStyle> _copiedStyle = {};
  final Map<String, bool> _copiedUnderline = {};
  final Map<String, bool> _copiedStrike = {};
  final Map<String, double> _copiedFilterIntensity = {};

  bool get hasCopiedPage =>
      _copiedPageItems != null && _copiedPageItems!.isNotEmpty;

  bool get canPasteCopiedPage => hasCopiedPage;

  bool get hasCopiedItem => _copiedItem != null;

  bool get canPasteCopiedItem {
    return _copiedItem != null &&
        _copiedFromPageIndex != null &&
        _copiedFromPageIndex != _currentPageIndex;
  }

  void updateTextLetterSpacing(String id, double value) {
    _saveState();
    _textLetterSpacing[id] = value.clamp(-2.0, 20.0);
    notifyListeners();
  }

  void updateTextLineSpacing(String id, double value) {
    _saveState();
    _textLineSpacing[id] = value.clamp(0.7, 3.0);
    notifyListeners();
  }

  void updateTextAlignment(String id, TextAlign value) {
    _saveState();
    _textAlignment[id] = value;
    notifyListeners();
  }

  void toggleTextBold(String id) {
    _saveState();
    // Any heavy weight (700 / 800 / 900) counts as "bold" -> back to normal.
    _textWeight[id] = textWeight(id).value >= 700
        ? FontWeight.normal
        : FontWeight.bold;
    notifyListeners();
  }

  /// Weight picker: Regular 400, Bold 700, Extra Bold 800, Black 900.
  void setTextWeight(String id, FontWeight weight) {
    if (textWeight(id) == weight) return;
    _saveState();
    _textWeight[id] = weight;
    notifyListeners();
  }

  void toggleTextItalic(String id) {
    _saveState();
    _textStyle[id] = textStyle(id) == FontStyle.italic
        ? FontStyle.normal
        : FontStyle.italic;
    notifyListeners();
  }

  // ---- Text case (the "Tт" button): UPPERCASE <-> original case ----------
  final Map<String, String> _textOriginalCase = {};

  /// True when the item's text is entirely upper case (button shows selected).
  bool isTextUpperCase(String id) {
    final t = _items.where((e) => e.id == id).firstOrNull?.text ?? '';
    return t.isNotEmpty && t == t.toUpperCase() && t != t.toLowerCase();
  }

  void toggleTextCase(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final current = _items[index].text ?? '';
    if (current.isEmpty) return;

    String next;
    if (isTextUpperCase(id)) {
      // Back to what the user had before; if text was edited meanwhile,
      // fall back to lower case.
      final original = _textOriginalCase[id];
      next = (original != null && original.toUpperCase() == current)
          ? original
          : current.toLowerCase();
      _textOriginalCase.remove(id);
    } else {
      _textOriginalCase[id] = current;
      next = current.toUpperCase();
    }

    _saveState();
    _items[index] = _items[index].copyWith(text: next);
    _syncCurrentPage();
    notifyListeners();
  }

  void toggleTextUnderline(String id) {
    _saveState();
    _textUnderline[id] = !textUnderline(id);
    notifyListeners();
  }

  void toggleTextStrike(String id) {
    _saveState();
    _textStrike[id] = !textStrike(id);
    notifyListeners();
  }

  void setTextNormal(String id) {
    _saveState();
    _textWeight[id] = FontWeight.normal;
    _textStyle[id] = FontStyle.normal;
    _textUnderline[id] = false;
    _textStrike[id] = false;
    notifyListeners();
  }

  _EditorSnapshot _takeSnapshot() {
    final restorers = <void Function()>[];

    void keep<K, V>(Map<K, V> map) {
      final copy = Map<K, V>.of(map);
      restorers.add(() {
        map
          ..clear()
          ..addAll(copy);
      });
    }

    void keepSet<T>(Set<T> set) {
      final copy = Set<T>.of(set);
      restorers.add(() {
        set
          ..clear()
          ..addAll(copy);
      });
    }

    keep(_imageMaskUrls);
    keep(_imageMaskNames);
    keep(_imageMaskOffsets);
    keep(_imageMaskScales);
    keep(_clipWindows);
    keep(_maskPlaceholders);
    keepSet(_detachedBackgroundIds);
    keepSet(_textWrap);
    keep(_outlineStyles);
    keep(_outlineJoins);
    keep(_itemAnimations);
    keep(_groups);
    keep(_textEffects);
    keep(_textLetterSpacing);
    keep(_textLineSpacing);
    keep(_textAlignment);
    keep(_textWeight);
    keep(_textStyle);
    keep(_textUnderline);
    keep(_textStrike);
    keep(_imageFilterIntensity);
    keep(_imageTint);
    keep(_imageBlur);
    keep(_imageFill);
    keep(_imageFlipX);
    keep(_imageFlipY);
    keep(_templateFlipX);
    keep(_templateFlipY);
    keepSet(_lockedItems);
    keepSet(_templateBackgroundIds);
    keepSet(_shapeImageIds);

    return _EditorSnapshot(
      items: _items.map((e) => e.copyWith()).toList(),
      backgroundColor: _backgroundColor,
      gradient: _importedBackgroundGradient,
      gradientRaw: _importedBackgroundGradientRaw == null
          ? null
          : Map<String, dynamic>.of(_importedBackgroundGradientRaw!),
      restorers: restorers,
    );
  }

  void _applySnapshot(_EditorSnapshot snap) {
    _items
      ..clear()
      ..addAll(snap.items.map((e) => e.copyWith()));
    _backgroundColor = snap.backgroundColor;
    _importedBackgroundGradient = snap.gradient;
    _importedBackgroundGradientRaw = snap.gradientRaw == null
        ? null
        : Map<String, dynamic>.of(snap.gradientRaw!);
    for (final restore in snap.restorers) {
      restore();
    }

    // The selected item may not exist in the restored state.
    final selected = selectedItemId;
    if (selected != null && !_items.any((e) => e.id == selected)) {
      selectedItemType = null;
      selectedItemId = null;
    }
    _syncCurrentPage();
  }

  void _pushUndo(_EditorSnapshot snap) {
    _undoStack.add(snap);
    if (_undoStack.length > _maxHistory) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  /// Forget all undo/redo steps (new project, template load, page switch).
  void _resetHistory() {
    _multiSelectMode = false;
    _multiSelectedIds.clear();
    _undoStack.clear();
    _redoStack.clear();
    _transformBaseline = null;
    _lastSnapshotAt = null;
  }

  /// Goes up on every user edit. The editor's auto save watches it, so an
  /// edit calls the project API even if the exported JSON looks the same.
  int get editRevision => _editRevision;
  int _editRevision = 0;

  /// For edits kept outside this provider (brand frame).
  void markEdited() {
    _editRevision++;
    notifyListeners();
  }

  /// Call BEFORE changing anything. Records the current state as an undo step.
  void _saveState() {
    _editRevision++;
    final now = DateTime.now();

    // Sliders call this on every tick. Changes that follow each other within
    // 600 ms belong to the same user action, so they stay ONE undo step.
    final last = _lastSnapshotAt;
    if (last != null &&
        _undoStack.isNotEmpty &&
        _transformBaseline == null &&
        now.difference(last) < const Duration(milliseconds: 600)) {
      _lastSnapshotAt = now;
      _redoStack.clear();
      return;
    }

    _pushUndo(_transformBaseline ?? _takeSnapshot());
    _transformBaseline = null;
    _lastSnapshotAt = now;
  }

  double canvasWidth = 1080.0;
  double canvasHeight = 1080.0;

  void setCanvasSize(double width, double height) {
    final w = width.isFinite && width > 0 ? width : 1080.0;
    final h = height.isFinite && height > 0 ? height : 1080.0;
    canvasWidth = w;
    canvasHeight = h;
  }

  double _rotationExtentX(EditorItem item, double scale) {
    final w = math.max(1.0, item.width);
    final h = math.max(1.0, item.height);
    final angle = item.rotation.isFinite ? item.rotation : 0.0;
    final c = math.cos(angle).abs();
    final s = math.sin(angle).abs();
    return ((w * c) + (h * s)) * scale / 2.0;
  }

  double _rotationExtentY(EditorItem item, double scale) {
    final w = math.max(1.0, item.width);
    final h = math.max(1.0, item.height);
    final angle = item.rotation.isFinite ? item.rotation : 0.0;
    final c = math.cos(angle).abs();
    final s = math.sin(angle).abs();
    return ((w * s) + (h * c)) * scale / 2.0;
  }

  Offset _clampPositionForFrame(EditorItem item, Offset position) {
    if (_isBackgroundLayer(item)) return Offset.zero;

    final scale = (item.scale.isFinite ? item.scale : 1.0)
        .clamp(0.05, 10.0)
        .toDouble();

    final baseW = math.max(1.0, item.width);
    final baseH = math.max(1.0, item.height);

    final extentX = _rotationExtentX(item, scale);
    final extentY = _rotationExtentY(item, scale);

    final minCenterX = extentX;
    final maxCenterX = canvasWidth - extentX;
    final minCenterY = extentY;
    final maxCenterY = canvasHeight - extentY;

    final centerX = minCenterX >= maxCenterX
        ? canvasWidth / 2.0
        : (position.dx + baseW / 2.0).clamp(minCenterX, maxCenterX).toDouble();

    final centerY = minCenterY >= maxCenterY
        ? canvasHeight / 2.0
        : (position.dy + baseH / 2.0).clamp(minCenterY, maxCenterY).toDouble();

    return Offset(centerX - baseW / 2.0, centerY - baseH / 2.0);
  }

  double _maxScaleForFrame(EditorItem item, double requested) {
    if (_isBackgroundLayer(item)) {
      return requested.clamp(0.01, 10.0).toDouble();
    }

    final safeRequested = requested.isFinite
        ? requested.clamp(0.05, 10.0).toDouble()
        : 1.0;

    final baseW = math.max(1.0, item.width);
    final baseH = math.max(1.0, item.height);

    final centerX = item.position.dx + baseW / 2.0;
    final centerY = item.position.dy + baseH / 2.0;

    final angle = item.rotation.isFinite ? item.rotation : 0.0;
    final c = math.cos(angle).abs();
    final s = math.sin(angle).abs();

    final extentXAtOne = (baseW * c + baseH * s) / 2.0;
    final extentYAtOne = (baseW * s + baseH * c) / 2.0;

    final limitX = extentXAtOne <= 0
        ? 10.0
        : math.min(
      centerX / extentXAtOne,
      (canvasWidth - centerX) / extentXAtOne,
    );

    final limitY = extentYAtOne <= 0
        ? 10.0
        : math.min(
      centerY / extentYAtOne,
      (canvasHeight - centerY) / extentYAtOne,
    );

    final maxAllowed = math.max(0.05, math.min(10.0, math.min(limitX, limitY)));

    return math.min(safeRequested, maxAllowed).clamp(0.05, 10.0).toDouble();
  }

  String? selectedItemType;
  String? selectedItemId;
  String? selectedFrameUrl;

  List<String> freePikAssets = [];
  bool isFreePikLoading = false;
  List<String> freePikStickers = [];
  bool isStickersLoading = false;
  // Keep background search results completely separate from element results.
  List<String> backgroundAssets = [];
  bool isBackgroundLoading = false;
  String _backgroundQuery = '';
  final Map<String, int> _backgroundRequestIds = {};

  // Media -> Images (Pexels) keeps its own state so it never conflicts
  // with the Background panel results.
  List<String> mediaImageAssets = [];
  bool isMediaImagesLoading = false;
  String _mediaImagesQuery = '';
  String get mediaImagesQuery => _mediaImagesQuery;
  int _mediaImagesRequestId = 0;

  // Element categories keep their own results/loading state.
  final Map<String, List<String>> _elementCategoryAssets = {};
  final Set<String> _elementCategoryRequested = <String>{};
  final Map<String, List<AssetCategoryItem>> _assetCategoryItems = {};
  final Map<String, bool> _elementCategoryLoading = {};
  // Loading state for the backend Freepik sticker proxy categories.
  // Keys: stickers, social media, e-commerce
  final Map<String, bool> _isFreePikStickerCategoryLoading = {};
  final Map<String, int> _elementCategoryRequestIds = {};
  final Set<String> _elementCategoryAllInProgress = <String>{};

  /// Element categories loaded from the Freepik stickers proxy
  /// (the category name is used as the search term).
  static const List<String> stickerProxyElementCategories = <String>[
    'stickers',
    'social media',
    'e-commerce',
    'offers badges',
    'ribbons banners',
    'contact icons',
    'call to action',
    'arrows pointers',
    'frames borders',
    'festivals celebrations',
    'ratings trust',
    'speech bubbles',
    'doodles accents',
  ];

  static bool isStickerProxyElementCategory(String query) =>
      stickerProxyElementCategories.contains(query.trim().toLowerCase());

  List<String> elementCategoryAssets(String query) =>
      List.unmodifiable(_elementCategoryAssets[query] ?? const <String>[]);

  List<AssetCategoryItem> assetCategoryItems(String query) => List.unmodifiable(
    _assetCategoryItems[query] ?? const <AssetCategoryItem>[],
  );

  bool isElementCategoryLoading(String query) =>
      _elementCategoryLoading[query.trim().toLowerCase()] ?? false;

  // Public getter used by the Elements UI.
  Map<String, bool> get isFreePikStickerCategoryLoading =>
      Map.unmodifiable(_isFreePikStickerCategoryLoading);

  // Background category assets loaded from the existing Freepik API.
  List<String> freePikShapes = [];
  List<String> freePikSocialMedia = [];
  List<String> freePikEcommerce = [];

  bool isShapesLoading = false;
  bool isSocialMediaLoading = false;
  bool isEcommerceLoading = false;

  Future<List<String>> _fetchFreepikCategory(
      String query, {
        required void Function(bool) setLoading,
        required void Function(List<String>) setData,
      }) async {
    setLoading(true);
    notifyListeners();
    try {
      final result = await FreePikService.searchAssets(
        query,
        page: 1,
        limit: 30,
      ).timeout(const Duration(seconds: 20), onTimeout: () => <String>[]);
      setData(result);
      return result;
    } catch (e) {
      setData(<String>[]);
      return <String>[];
    } finally {
      setLoading(false);
      notifyListeners();
    }
  }

  /// Loads background assets into a dedicated state.
  /// A request token prevents a late response from an older search from
  /// replacing the currently selected category/search results.
  Future<void> fetchBackgroundAssets(String query) async {
    final normalized = query.trim().isEmpty
        ? 'abstract background'
        : query.trim();

    final requestId = (_backgroundRequestIds[normalized] ?? 0) + 1;
    _backgroundRequestIds[normalized] = requestId;

    _backgroundQuery = normalized;
    isBackgroundLoading = true;
    backgroundAssets = <String>[];
    notifyListeners();

    try {
      final result = await FreePikService.searchPexelsPhotos(
        normalized,
        page: 1,
        limit: 24,
      ).timeout(const Duration(seconds: 15), onTimeout: () => <String>[]);

      // Only apply the response if this is still the latest request for
      // this query and the user has not moved to another background query.
      if (_backgroundRequestIds[normalized] == requestId &&
          _backgroundQuery == normalized) {
        backgroundAssets = result.toSet().toList();
      }
    } catch (e) {
      if (_backgroundRequestIds[normalized] == requestId &&
          _backgroundQuery == normalized) {
        backgroundAssets = <String>[];
      }
    } finally {
      if (_backgroundRequestIds[normalized] == requestId &&
          _backgroundQuery == normalized) {
        isBackgroundLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> fetchMediaImages(String query) async {
    // Media > Images initial load must call the Pexels proxy WITHOUT a term.
    // Category/search clicks add their own term (e.g. Nature -> nature landscape).
    final normalized = query.trim();
    final requestId = ++_mediaImagesRequestId;

    _mediaImagesQuery = normalized;
    isMediaImagesLoading = true;
    mediaImageAssets = <String>[];
    notifyListeners();

    try {
      final result = await FreePikService.searchPexelsPhotos(
        normalized,
        page: 1,
        limit: 24,
      ).timeout(const Duration(seconds: 20), onTimeout: () => <String>[]);

      if (requestId == _mediaImagesRequestId &&
          _mediaImagesQuery == normalized) {
        mediaImageAssets = result
            .where((url) => url.trim().isNotEmpty)
            .toSet()
            .toList();
      }
    } catch (e) {
      if (requestId == _mediaImagesRequestId &&
          _mediaImagesQuery == normalized) {
        mediaImageAssets = <String>[];
      }
    } finally {
      if (requestId == _mediaImagesRequestId &&
          _mediaImagesQuery == normalized) {
        isMediaImagesLoading = false;
        notifyListeners();
      }
    }
  }

  /// Loads one element category without touching backgroundAssets or the
  /// generic freePikAssets list.
  Future<void> fetchElementCategory(
      String query, {
        int page = 1,
        int limit = 4,
        bool append = false,
      }) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return;

    // Prevent StatefulBuilder rebuilds from starting the same empty/error
    // request again and again.
    if (!append &&
        page == 1 &&
        _elementCategoryRequested.contains(normalized)) {
      return;
    }
    if (!append && page == 1) {
      _elementCategoryRequested.add(normalized);
    }

    final requestKey = '${normalized}__$page';
    final requestId = (_elementCategoryRequestIds[requestKey] ?? 0) + 1;
    _elementCategoryRequestIds[requestKey] = requestId;

    if (!append) {
      _elementCategoryLoading[normalized] = true;
      if (isStickerProxyElementCategory(normalized)) {
        _isFreePikStickerCategoryLoading[normalized] = true;
      }
      _elementCategoryAssets[normalized] = <String>[];
      _assetCategoryItems[normalized] = <AssetCategoryItem>[];
    }
    notifyListeners();

    try {
      if (normalized == 'shapes' ||
          normalized == 'masks' ||
          normalized == 'mask') {
        // Shapes, masks, social media and e-commerce all come from the
        // backend assets API. Keep records without an S3 source so the UI
        // can show LOCKED instead of incorrectly saying "No data found".
        final apiCategory = normalized;
        final result = await FreePikService.fetchAssetsByCategory(
          apiCategory,
          page: page,
          perPage: limit,
        );

        if (_elementCategoryRequestIds[requestKey] != requestId) return;

        final current =
            _assetCategoryItems[normalized] ?? <AssetCategoryItem>[];
        final merged = append ? [...current, ...result] : result;
        final unique = <String, AssetCategoryItem>{};

        for (final item in merged) {
          final key =
              item.id?.toString() ??
                  '${item.name}|${item.s3Key}|${item.s3Key ?? ''}';
          unique[key] = item;
        }

        final items = unique.values.toList();
        _assetCategoryItems[normalized] = items;

        // Only unlocked/source-backed assets are returned to legacy string
        // consumers. The UI uses assetCategoryItems for LOCKED rendering.
        _elementCategoryAssets[normalized] = items
            .map((e) => e.previewKey)
            .where(
              (e) =>
          e.trim().isNotEmpty &&
              !items.any((x) => x.previewKey == e && x.isLocked),
        )
            .toSet()
            .toList();
      } else {
        final result = await FreePikService.searchStickers(
          term: normalized == 'stickers' ? null : normalized,
          page: page,
          perPage: limit,
        ).timeout(const Duration(seconds: 15), onTimeout: () => <String>[]);

        if (_elementCategoryRequestIds[requestKey] != requestId) return;

        final current = _elementCategoryAssets[normalized] ?? <String>[];
        _elementCategoryAssets[normalized] = append
            ? [...current, ...result].toSet().toList()
            : result.toSet().toList();
      }
    } catch (e) {
      if (!append && _elementCategoryRequestIds[requestKey] == requestId) {
        _elementCategoryAssets[normalized] = <String>[];
        _assetCategoryItems[normalized] = <AssetCategoryItem>[];
      }
    } finally {
      if (_elementCategoryRequestIds[requestKey] == requestId) {
        // Keep View All's spinner active if its request is still running.
        if (!_elementCategoryAllInProgress.contains(normalized)) {
          _elementCategoryLoading[normalized] = false;
          if (isStickerProxyElementCategory(normalized)) {
            _isFreePikStickerCategoryLoading[normalized] = false;
          }
        }
        notifyListeners();
      }
    }
  }

  void resetElementCategoryRequest(String query) {
    _elementCategoryRequested.remove(query.trim().toLowerCase());
  }

  /// Calls the shapes API again (used after a successful payment).
  Future<void> reloadShapes() async {
    resetElementCategoryRequest('shapes');
    await fetchElementCategoryAll('shapes');
  }

  Future<void> fetchElementCategoryAll(String query) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return;

    final requestId =
        (_elementCategoryRequestIds['${normalized}__all'] ?? 0) + 1;
    _elementCategoryRequestIds['${normalized}__all'] = requestId;
    _elementCategoryAllInProgress.add(normalized);
    _elementCategoryLoading[normalized] = true;
    if (isStickerProxyElementCategory(normalized)) {
      _isFreePikStickerCategoryLoading[normalized] = true;
    }
    _elementCategoryAssets[normalized] = <String>[];
    _assetCategoryItems[normalized] = <AssetCategoryItem>[];
    notifyListeners();

    try {
      final all = <String>[];
      // Fetch several pages so View all is not limited to the first 4 results.
      // Shapes/masks are supplied by /api/assets as AssetCategoryItem objects.
      // The backend may cap per_page, so page-by-page loading is intentional.
      final allAssetItems = <AssetCategoryItem>[];

      for (var page = 1; page <= 10; page++) {
        if (_elementCategoryRequestIds['${normalized}__all'] != requestId)
          return;

        if (isStickerProxyElementCategory(normalized)) {
          final result = await FreePikService.searchStickers(
            term: normalized == 'stickers' ? null : normalized,
            page: page,
            perPage: 30,
          ).timeout(const Duration(seconds: 15), onTimeout: () => <String>[]);
          if (result.isEmpty) break;

          final before = all.length;
          all.addAll(result);
          final unique = all.toSet().toList();
          all
            ..clear()
            ..addAll(unique);
          _elementCategoryAssets[normalized] = List.unmodifiable(all);

          notifyListeners();
          if (all.length == before) break;
          if (result.length < 2) break;
        } else {
          final result = await FreePikService.fetchAssetsByCategory(
            normalized,
            page: page,
            perPage: 30,
          );
          if (result.isEmpty) break;

          final before = allAssetItems.length;
          allAssetItems.addAll(result);

          final unique = <String, AssetCategoryItem>{};
          for (final item in allAssetItems) {
            final key =
                item.id?.toString() ??
                    '${item.name}|${item.s3Key}|${item.thumbnailS3Key ?? ''}';
            unique[key] = item;
          }

          allAssetItems
            ..clear()
            ..addAll(unique.values);

          _assetCategoryItems[normalized] = List.unmodifiable(allAssetItems);

          // Keep only source-backed URLs for legacy consumers.
          all
            ..clear()
            ..addAll(
              allAssetItems
                  .where((e) => !e.isLocked && e.previewKey.isNotEmpty)
                  .map((e) => e.previewKey),
            );

          _elementCategoryAssets[normalized] = List.unmodifiable(
            all.toSet().toList(),
          );

          notifyListeners();
          if (allAssetItems.length == before) break;
          if (result.length < 2) break;
        }
      }
    } catch (e) {
    } finally {
      if (_elementCategoryRequestIds['${normalized}__all'] == requestId) {
        _elementCategoryAllInProgress.remove(normalized);
        _elementCategoryLoading[normalized] = false;
        if (isStickerProxyElementCategory(normalized)) {
          _isFreePikStickerCategoryLoading[normalized] = false;
        }
        notifyListeners();
      }
    }
  }

  Future<void> fetchFreePikBackgroundCategories() async {
    await Future.wait([
      fetchFreePikShapes(),
      fetchFreePikSocialMedia(),
      fetchFreePikEcommerce(),
      fetchFreePikStickers('stickers'),
    ]);
  }

  Future<void> fetchFreePikShapes() async {
    await _fetchFreepikCategory(
      'shapes vector icons elements',
      setLoading: (value) => isShapesLoading = value,
      setData: (value) => freePikShapes = value,
    );
  }

  Future<void> fetchFreePikSocialMedia() async {
    await _fetchFreepikCategory(
      'social media',
      setLoading: (value) => isSocialMediaLoading = value,
      setData: (value) => freePikSocialMedia = value,
    );
  }

  Future<void> fetchFreePikEcommerce() async {
    await _fetchFreepikCategory(
      'e-commerce',
      setLoading: (value) => isEcommerceLoading = value,
      setData: (value) => freePikEcommerce = value,
    );
  }

  TemplateEdit? _templateDetail;
  TemplateEdit? get templateDetail => _templateDetail;

  bool _isTemplateDetailLoading = false;
  bool get isTemplateDetailLoading => _isTemplateDetailLoading;

  String? _templateDetailError;
  String? get templateDetailError => _templateDetailError;

  /// Loads the template detail API and converts its Fabric JSON `content`
  /// into the editor's existing EditorItem list.
  Future<bool> loadTemplateByUid(
      String uid, {
        double? canvasWidth,
        double? canvasHeight,
      }) async {
    final safeUid = uid.trim();

    if (safeUid.isEmpty) {
      _templateDetailError = 'Template UID is empty';
      _isTemplateDetailLoading = false;
      isTemplateLoaded = false;
      notifyListeners();
      return false;
    }

    _isTemplateDetailLoading = true;
    _templateDetailError = null;
    isTemplateLoaded = false;
    notifyListeners();

    try {
      final result = await TemplateRepository.instance.getTemplateByUid(
        uid: safeUid,
      );

      final detail = result.data;

      if (detail == null) {
        _templateDetailError = 'Template not found';
        return false;
      }

      // Updated model: data.items
      if (detail.data.items.isEmpty) {
        _templateDetailError = 'Template items are empty';
        return false;
      }

      final template = detail.data.items.first;
      final content = template.content?.trim() ?? '';

      if (content.isEmpty) {
        _templateDetailError = 'Template content is empty';
        return false;
      }

      _templateDetail = detail;

      dynamic decoded;

      try {
        decoded = jsonDecode(content);
      } catch (e) {
        _templateDetailError = 'Invalid template content JSON';
        return false;
      }

      Map<String, dynamic>? root;

      if (decoded is Map) {
        root = Map<String, dynamic>.from(decoded);
      }

      // Background may be stored at the root (editor JSON) or inside the
      // first page / Fabric document (the template API's Fabric JSON).
      if (root != null) {
        dynamic backgroundValue =
            root['backgroundColor'] ??
                root['background'] ??
                root['background_color'];

        if (backgroundValue == null && root['pages'] is List) {
          final pages = root['pages'] as List;
          if (pages.isNotEmpty && pages.first is Map) {
            final firstPage = Map<String, dynamic>.from(pages.first as Map);
            final fabric = firstPage['fabric'];
            backgroundValue =
                firstPage['backgroundColor'] ??
                    firstPage['background_color'] ??
                    (fabric is Map ? fabric['background'] : null);
          }
        }

        final backgroundGradient = _parseGradient(backgroundValue);
        if (backgroundGradient != null) {
          _importedBackgroundGradient = backgroundGradient;
          _importedBackgroundGradientRaw = backgroundValue is Map
              ? Map<String, dynamic>.from(backgroundValue)
              : null;
          _backgroundColor = Colors.transparent;
          _hasImportedRootBackground = true;
        } else {
          _importedBackgroundGradientRaw = null;
          final background = _parseColor(backgroundValue);
          _hasImportedRootBackground =
              background != null && background.alpha > 0;
          if (_hasImportedRootBackground) {
            _backgroundColor = background!;
          }
        }
      }

      // Find objects
      List<dynamic> objects = [];
      final List<List<dynamic>> extraPageObjects = [];

      if (decoded is List) {
        objects = List<dynamic>.from(decoded);
      } else if (root != null && root['objects'] is List) {
        objects = List<dynamic>.from(root['objects']);
      } else if (root != null &&
          root['data'] is Map &&
          (root['data'] as Map)['objects'] is List) {
        objects = List<dynamic>.from((root['data'] as Map)['objects'] as List);
      } else if (root != null && root['data'] is List) {
        objects = List<dynamic>.from(root['data'] as List);
      } else if (root != null && root['pages'] is List) {
        final pages = root['pages'] as List;

        if (pages.isNotEmpty) {
          final firstPage = pages.first;

          if (firstPage is Map) {
            if (canvasWidth == null || canvasHeight == null) {
              final pageWidth = _toDouble(firstPage['width']);
              final pageHeight = _toDouble(firstPage['height']);

              if (pageWidth != null &&
                  pageHeight != null &&
                  pageWidth > 0 &&
                  pageHeight > 0) {
                setCanvasSize(pageWidth, pageHeight);
              }
            }

            final fabric = firstPage['fabric'];

            if (fabric is Map && fabric['objects'] is List) {
              objects = List<dynamic>.from(fabric['objects'] as List);
            } else if (firstPage['objects'] is List) {
              objects = List<dynamic>.from(firstPage['objects'] as List);
            }
          }

          for (final page in pages.skip(1)) {
            if (page is! Map) continue;

            final pageFabric = page['fabric'];

            if (pageFabric is Map && pageFabric['objects'] is List) {
              extraPageObjects.add(
                List<dynamic>.from(pageFabric['objects'] as List),
              );
            } else if (page['objects'] is List) {
              extraPageObjects.add(List<dynamic>.from(page['objects'] as List));
            }
          }
        }
      }

      // Canvas size
      if (canvasWidth != null &&
          canvasHeight != null &&
          canvasWidth > 0 &&
          canvasHeight > 0) {
        setCanvasSize(canvasWidth, canvasHeight);
      } else if (root != null) {
        final detected = _detectTemplateCanvasSize(root, objects);

        if (detected != null) {
          setCanvasSize(detected.width, detected.height);
        }
      }

      // Empty template
      if (objects.isEmpty) {
        _items.clear();

        if (canvasWidth != null &&
            canvasHeight != null &&
            canvasWidth > 0 &&
            canvasHeight > 0) {
          setCanvasSize(canvasWidth, canvasHeight);
        }

        isTemplateLoaded = true;
        _templateDetailError = null;

        return true;
      }

      // Filter valid objects
      final validObjects = objects
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where(
            (object) => object['type'] != null || object['objectType'] != null,
      )
          .toList();

      final extraPages = extraPageObjects
          .map(
            (page) => page
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where(
              (object) =>
          object['type'] != null || object['objectType'] != null,
        )
            .toList(),
      )
          .toList();

      // Load into editor
      loadItemsFromJson(
        validObjects,
        templateUid: safeUid,
        extraPages: extraPages,
      );

      isTemplateLoaded = true;
      _templateDetailError = null;

      return true;
    } catch (e, stackTrace) {
      _templateDetailError = e
          .toString()
          .replaceFirst('Exception: ', '')
          .trim();

      if (_templateDetailError!.isEmpty) {
        _templateDetailError = 'Template not found';
      }

      isTemplateLoaded = false;

      return false;
    } finally {
      _isTemplateDetailLoading = false;
      notifyListeners();
    }
  }

  Size? _detectTemplateCanvasSize(
      Map<String, dynamic> root,
      List<dynamic> objects,
      ) {
    // 1. Fabric root width / height
    final rootWidth = _toDouble(root['width']);
    final rootHeight = _toDouble(root['height']);

    if (rootWidth != null &&
        rootHeight != null &&
        rootWidth > 0 &&
        rootHeight > 0) {
      return Size(rootWidth, rootHeight);
    }

    // 2. Pages format
    final pages = root['pages'];

    if (pages is List && pages.isNotEmpty) {
      final firstPage = pages.first;

      if (firstPage is Map) {
        final pageWidth = _toDouble(firstPage['width']);
        final pageHeight = _toDouble(firstPage['height']);

        if (pageWidth != null &&
            pageHeight != null &&
            pageWidth > 0 &&
            pageHeight > 0) {
          return Size(pageWidth, pageHeight);
        }

        final fabric = firstPage['fabric'];

        if (fabric is Map) {
          final fabricWidth = _toDouble(fabric['width']);
          final fabricHeight = _toDouble(fabric['height']);

          if (fabricWidth != null &&
              fabricHeight != null &&
              fabricWidth > 0 &&
              fabricHeight > 0) {
            return Size(fabricWidth, fabricHeight);
          }
        }
      }
    }

    // 3. Fallback: clip/background object
    for (final raw in objects) {
      if (raw is! Map) continue;

      final object = Map<String, dynamic>.from(raw);

      final name = object['name']?.toString().toLowerCase();
      final type = object['type']?.toString().toLowerCase();

      if (name == 'clip' || type == 'rect') {
        final width = _toDouble(object['width']);
        final height = _toDouble(object['height']);

        if (width != null && height != null && width > 0 && height > 0) {
          return Size(width, height);
        }
      }
    }

    return null;
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  void setSelectedItem(String? type, String? id) {
    // Grouped items are selected together (use "Ungroup elements" to edit one).
    final grp = groupIdOf(id);
    if (grp != null && grp != _enteredGroupId) {
      setSelectedGroup(grp);
      return;
    }
    if (grp == null) _enteredGroupId = null;
    _selectedGroupId = null;
    // Selecting another layer ends EDIT MASK (keeps what the user did).
    if (_clipEditId != null && id != _clipEditId) _endClipEdit();
    if (_cropEditId != null && id != _cropEditId) _cropEditId = null;
    // Templates can come from different Fabric/API versions (`Text`,
    // `Textbox`, `IText`, etc.). Keep one canonical type inside the editor.
    final normalizedType = (type ?? '').trim().toLowerCase();
    selectedItemType =
    (normalizedType == 'textbox' ||
        normalizedType == 'i-text' ||
        normalizedType == 'itext' ||
        normalizedType == 'text')
        ? 'text'
        : type;
    selectedItemId = id;
    notifyListeners();
  }

  void setSelectedFrame(String frameUrl) {
    selectedFrameUrl = frameUrl;
    notifyListeners();
  }

  /// Removes the frame that is applied on the selected image.
  void clearSelectedFrame() {
    selectedFrameUrl = null;
    notifyListeners();
  }

  void clearSelection() {
    _endClipEdit();
    _pendingReplaceImageId = null;
    _selectedGroupId = null;
    _enteredGroupId = null;
    selectedItemType = null;
    selectedItemId = null;
    notifyListeners();
  }

  bool isTemplateLoaded = false;

  /// Convert Fabric origin-based coordinates into this editor's top-left
  /// coordinate system. This keeps center/right/bottom-origin objects aligned.
  Offset _fabricTopLeft({
    required Map<String, dynamic> json,
    required double left,
    required double top,
    required double width,
    required double height,
    required double scaleX,
    required double scaleY,
  }) {
    final visualWidth = width * scaleX;
    final visualHeight = height * scaleY;
    var x = left;
    var y = top;

    final originX = (json['originX']?.toString() ?? 'left').toLowerCase();
    final originY = (json['originY']?.toString() ?? 'top').toLowerCase();

    if (originX == 'center') {
      x -= visualWidth / 2.0;
    } else if (originX == 'right') {
      x -= visualWidth;
    }

    if (originY == 'center') {
      y -= visualHeight / 2.0;
    } else if (originY == 'bottom') {
      y -= visualHeight;
    }

    return Offset(x, y);
  }

  void loadItemsFromJson(
      List<Map<String, dynamic>> jsonList, {
        String? templateUid,
        List<List<Map<String, dynamic>>> extraPages = const [],
        bool appendAsPage = false,
      }) {
    try {
      jsonList = _flattenFabricObjects(jsonList);

      _items.clear();
      if (!appendAsPage) {
        _clipWindows.clear();
        _maskPlaceholders.clear();
        _endClipEdit();
        _templateRawObjects.clear();
        _templateBackgroundIds.clear();
        _detachedBackgroundIds.clear();
        _templateFlipX.clear();
        _templateFlipY.clear();
        _outlineStyles.clear();
        _outlineJoins.clear();
        _itemAnimations.clear();
        _groups.clear();
        _selectedGroupId = null;
        _animationPreviewTicks.clear();
        _lockedItems.clear();
        _textEffects.clear();
        _textLetterSpacing.clear();
        _textLineSpacing.clear();
        _textAlignment.clear();
        _textWeight.clear();
        _textStyle.clear();
        _textUnderline.clear();
        _textStrike.clear();
        _textWrap.clear();
      }

      var idIndex = 0;
      for (final json in jsonList) {
        final rawType = (json['type']?.toString() ?? '').trim();
        final type = rawType.toLowerCase();
        final objectName = (json['name']?.toString() ?? '')
            .trim()
            .toLowerCase();

        if (objectName == 'clip') {
          final fill = _parseColor(json['fill']);
          if ((_backgroundColor == Colors.white ||
              _backgroundColor.alpha == 0) &&
              fill != null &&
              fill.alpha > 0) {
            _backgroundColor = fill;
          }
          continue;
        }

        final rawLeft = _toDouble(json['left']) ?? 0.0;
        final rawTop = _toDouble(json['top']) ?? 0.0;
        final width = math.max(1.0, _toDouble(json['width']) ?? 100.0);
        final height = math.max(1.0, _toDouble(json['height']) ?? 100.0);
        final scaleX = _toDouble(json['scaleX']) ?? 1.0;
        final scaleY = _toDouble(json['scaleY']) ?? 1.0;

        final importedPosition = _fabricTopLeft(
          json: json,
          left: rawLeft,
          top: rawTop,
          width: width,
          height: height,
          scaleX: scaleX,
          scaleY: scaleY,
        );

        final safeScale = scaleX.abs().clamp(0.01, 10.0);
        final importedHeight = height * (scaleY.abs() / safeScale);
        final angleDegrees = _toDouble(json['angle']) ?? 0.0;
        final rotation = angleDegrees * math.pi / 180.0;
        final opacity = (_toDouble(json['opacity']) ?? 1.0).clamp(0.0, 1.0);
        final id =
            'template_${DateTime.now().microsecondsSinceEpoch}_${idIndex++}';

        final hasTextValue = json['text'] != null;
        final isTextObject =
            type == 'textbox' ||
                type == 'i-text' ||
                type == 'itext' ||
                type == 'text' ||
                hasTextValue;

        if (isTextObject) {
          final fontSize = _toDouble(json['fontSize']) ?? 36.0;
          // Fabric can leave NUL chars ("Marks\u0000"); Flutter draws a box.
          final text = (json['text']?.toString() ?? '').replaceAll(
            '\u0000',
            '',
          );

          final item = EditorItem(
            id: id,
            type: 'text',
            text: text,
            position: importedPosition,
            width: width,
            height: importedHeight,
            scale: safeScale,
            rotation: rotation,
            opacity: opacity,
            fontSize: fontSize,
            color: _parseColor(json['fill']) ?? Colors.black,
            fontFamily: _cleanFontFamily(json['fontFamily']),
          );
          _items.add(item);
          _templateRawObjects[id] = Map<String, dynamic>.from(json);
          _templateFlipX[id] = json['flipX'] == true || scaleX < 0;
          _templateFlipY[id] = json['flipY'] == true || scaleY < 0;

          final charSpacing = _toDouble(json['charSpacing']) ?? 0.0;
          _textLetterSpacing[id] = (fontSize * charSpacing / 1000.0)
              .clamp(-20.0, 50.0)
              .toDouble();
          _textLineSpacing[id] = _effectiveTextLineHeight(
            rawLineHeight: _toDouble(json['lineHeight']) ?? 1.0,
            fontSize: fontSize,
            objectHeight: height,
            text: text,
          );
          _textAlignment[id] = _parseTextAlign(json['textAlign']);
          _textWeight[id] = _parseFontWeight(json['fontWeight']);
          _textStyle[id] = (json['fontStyle']?.toString() == 'italic')
              ? FontStyle.italic
              : FontStyle.normal;
          _textUnderline[id] = json['underline'] == true;
          _textStrike[id] = json['linethrough'] == true;
        } else if (type == 'image') {
          // The web editor saves a VIDEO as a Fabric `Image` (its poster)
          // with `data.kind == 'video'` and the clip in `data.videoUrl`.
          final data = json['data'] is Map ? json['data'] as Map : const {};
          final rawVideo = data['videoUrl']?.toString().trim() ?? '';
          final isVideo =
              data['kind']?.toString().toLowerCase() == 'video' &&
                  rawVideo.isNotEmpty;
          final imageUrl = templateAssetUrl(
            isVideo ? rawVideo : json['src']?.toString() ?? '',
            templateUid,
          );
          if (imageUrl.isNotEmpty) {
            // Only the FIRST (lowest) page-filling image is the background,
            // so the toolbar offers DETACH BG for it. Later full-page images
            // are overlays (rings, frames, textures) and stay normal layers.
            final isTemplateBackground =
                !isVideo &&
                    _items.every(isPageGradientRect) &&
                    _fillsPage(
                      EditorItem(
                        id: id,
                        type: 'image',
                        position: importedPosition,
                        width: width,
                        height: importedHeight,
                        scale: safeScale,
                        rotation: rotation,
                      ),
                    );

            final imageItem = EditorItem(
              id: id,
              type: isVideo ? 'video' : 'image',
              contentUrl: imageUrl,
              position: isTemplateBackground ? Offset.zero : importedPosition,
              width: isTemplateBackground ? canvasWidth : width,
              height: isTemplateBackground ? canvasHeight : importedHeight,
              scale: isTemplateBackground ? 1.0 : safeScale,
              rotation: isTemplateBackground ? 0.0 : rotation,
              opacity: opacity,
              isLocal: false,
            );
            _items.add(imageItem);

            if (isTemplateBackground) {
              _templateBackgroundIds.add(id);
            }

            _templateRawObjects[id] = Map<String, dynamic>.from(json);
            _templateFlipX[id] = json['flipX'] == true || scaleX < 0;
            _templateFlipY[id] = json['flipY'] == true || scaleY < 0;
          }
        } else {
          // Shapes, Rect, Path, etc.
          final rawStroke = _parseColor(json['stroke']);
          final rawStrokeWidth = _toDouble(json['strokeWidth']) ?? 0.0;

          final shapeItem = EditorItem(
            id: id,
            type: 'shape',
            text: type,
            position: importedPosition,
            width: width,
            height: importedHeight,
            scale: safeScale,
            rotation: rotation,
            opacity: opacity,
            color: _parseColor(json['fill']),
            outlineColor: rawStroke ?? const Color(0xFFD9D9D9),
            outlineWidth: rawStrokeWidth,
            borderRadius:
            _toDouble(json['rx']) ?? _toDouble(json['ry']) ?? 16.0,
          );
          _items.add(shapeItem);
          _templateRawObjects[id] = Map<String, dynamic>.from(json);
          _templateFlipX[id] = json['flipX'] == true || scaleX < 0;
          _templateFlipY[id] = json['flipY'] == true || scaleY < 0;
        }
      }

      isTemplateLoaded = true;
      if (appendAsPage) {
        _pages.add(_items.map((e) => e.copyWith()).toList());
        return;
      }

      _pages
        ..clear()
        ..add(_items.map((e) => e.copyWith()).toList());
      _pageIds.clear();
      _pageNames.clear();
      _hiddenPageIds.clear();
      _currentPageIndex = 0;
      notifyListeners();
    } catch (e, stackTrace) {
      isTemplateLoaded = false;
      notifyListeners();
    }
  }

  String _cleanFontFamily(dynamic value) {
    final raw = value?.toString().trim() ?? '';
    if (raw.isEmpty) return 'Roboto';
    final first = raw.split(',').first.trim();
    final cleaned = first.replaceAll(RegExp(r'''^["']|["']$'''), '').trim();
    if (cleaned.isEmpty) return 'Roboto';
    if (cleaned.toLowerCase() == 'garamond') return 'EB Garamond';
    return cleaned;
  }

  /// Fabric.js lays every text line out at `fontSize * lineHeight * 1.13`
  /// (its internal _fontSizeMult). That is the height the web editor really
  /// draws, so it is also what Flutter's `height` multiplier must be.
  ///
  /// The old code used `objectHeight / fontSize` instead. The saved object
  /// height is NOT the drawn line height (e.g. 150.8 for an 80 px single line
  /// = 1.885), which pushed the glyphs down and made text overlap the shapes
  /// under it.
  double _effectiveTextLineHeight({
    required double rawLineHeight,
    required double fontSize,
    required double objectHeight,
    required String text,
  }) {
    const fabricFontSizeMult = 1.13;
    final lineCount = math.max(1, '\n'.allMatches(text).length + 1);

    // Single line: Fabric's saved object height is the real drawn height, and
    // lineHeight only spaces *between* lines. Trusting rawLineHeight here
    // (e.g. 1.775 * 1.13 = 2.0) pushes the glyphs down and overlaps the text
    // below, so use the natural height from the object instead.
    if (lineCount == 1 && fontSize > 0 && objectHeight > 0) {
      final natural = objectHeight / fontSize;
      if (natural.isFinite && natural >= 0.7 && natural <= 1.6) {
        return natural;
      }
    }

    if (rawLineHeight.isFinite && rawLineHeight > 0) {
      final fabricLine = rawLineHeight * fabricFontSizeMult;
      // A sane Fabric line height: use it as is.
      if (fabricLine >= 0.7 && fabricLine <= 2.2) {
        return fabricLine.clamp(0.7, 2.5).toDouble();
      }
    }

    // Inflated / missing lineHeight: fall back to the object height.
    final measured = fontSize > 0 && objectHeight > 0
        ? objectHeight / (fontSize * lineCount)
        : 1.0;
    return measured.isFinite ? measured.clamp(0.7, 2.5).toDouble() : 1.0;
  }

  /// Template asset URL on the ACTIVE CDN (live build = live bucket,
  /// staging build = staging bucket).
  static String templateAssetUrl(String rawSrc, String? templateUid) {
    final src = rawSrc.trim();
    if (src.isEmpty || src.startsWith('data:') || src.startsWith('blob:')) {
      return src;
    }

    final uri = Uri.tryParse(src);
    if (uri == null) return src;

    // Other hosts (stickers, stock photos) stay as they are.
    final isOurBucket =
        uri.host.startsWith('temp-m2b-assets.s3.') ||
            uri.host.startsWith('mmb-app.s3.');
    if (uri.hasScheme && !isOurBucket) return src;

    final segments = uri.pathSegments.where((e) => e.isNotEmpty).toList();
    if (segments.isEmpty) return '';

    final uid = (templateUid ?? '').trim();
    // File name only (bare or at the bucket root) = a template asset.
    // A path that already has folders (uploads/..., templates/...) is kept.
    final path = segments.length == 1 && uid.isNotEmpty
        ? 'templates/$uid/${segments.first}'
        : segments.join('/');

    return Uri.parse(ApiEndpoints.cdnImageUrl)
        .replace(pathSegments: path.split('/'))
        .toString();
  }

  // FABRIC GROUP FLATTENING
  // A Fabric `group` (Canva-style grouped layers) used to fall into the
  // "unknown type" branch and became ONE grey rectangle, so none of the
  // text / images / shapes inside it were editable. We now expand every
  // group (recursively) into independent layers, applying the group's
  // translate / scale / rotate / flip / opacity to each child.
  List<Map<String, dynamic>> _flattenFabricObjects(
      List<Map<String, dynamic>> input,
      ) {
    final out = <Map<String, dynamic>>[];
    for (final json in input) {
      if (json['visible'] == false) continue; // hidden layers stay hidden

      final type = (json['type']?.toString() ?? '').toLowerCase();
      final children = json['objects'];
      final isContainer =
          (type == 'group' || type == 'activeselection') && children is List;
      if (!isContainer) {
        out.add(json);
        continue;
      }

      final gw = math.max(0.0, _toDouble(json['width']) ?? 0.0);
      final gh = math.max(0.0, _toDouble(json['height']) ?? 0.0);
      final gsx = _toDouble(json['scaleX']) ?? 1.0;
      final gsy = _toDouble(json['scaleY']) ?? 1.0;
      final gAngle = (_toDouble(json['angle']) ?? 0.0) * math.pi / 180.0;
      final gOpacity = (_toDouble(json['opacity']) ?? 1.0).clamp(0.0, 1.0);
      final cosA = math.cos(gAngle);
      final sinA = math.sin(gAngle);
      final gFlipX = json['flipX'] == true ? -1.0 : 1.0;
      final gFlipY = json['flipY'] == true ? -1.0 : 1.0;
      final sx = gsx * gFlipX;
      final sy = gsy * gFlipY;

      Offset rotate(double x, double y) =>
          Offset(x * cosA - y * sinA, x * sinA + y * cosA);

      final originXName = (json['originX']?.toString() ?? 'left').toLowerCase();
      final originYName = (json['originY']?.toString() ?? 'top').toLowerCase();
      final ox = originXName == 'center'
          ? 0.5
          : (originXName == 'right' ? 1.0 : 0.0);
      final oy = originYName == 'center'
          ? 0.5
          : (originYName == 'bottom' ? 1.0 : 0.0);
      final fromOrigin = rotate(
        (0.5 - ox) * gw * gsx.abs(),
        (0.5 - oy) * gh * gsy.abs(),
      );
      final centre = Offset(
        (_toDouble(json['left']) ?? 0.0) + fromOrigin.dx,
        (_toDouble(json['top']) ?? 0.0) + fromOrigin.dy,
      );

      final flatChildren = <Map<String, dynamic>>[];
      for (final raw in children) {
        if (raw is! Map) continue;
        final child = Map<String, dynamic>.from(raw);
        if (child['visible'] == false) continue;

        final cl = _toDouble(child['left']) ?? 0.0;
        final ct = _toDouble(child['top']) ?? 0.0;
        final p = rotate(cl * sx, ct * sy);

        child['left'] = centre.dx + p.dx;
        child['top'] = centre.dy + p.dy;
        child['scaleX'] = (_toDouble(child['scaleX']) ?? 1.0) * sx;
        child['scaleY'] = (_toDouble(child['scaleY']) ?? 1.0) * sy;
        child['angle'] =
            (_toDouble(child['angle']) ?? 0.0) + (gAngle * 180.0 / math.pi);
        child['opacity'] = ((_toDouble(child['opacity']) ?? 1.0) * gOpacity)
            .clamp(0.0, 1.0);
        flatChildren.add(child);
      }
      out.addAll(_flattenFabricObjects(flatChildren));
    }
    return out;
  }

  TextAlign _parseTextAlign(dynamic value) {
    switch (value?.toString()) {
      case 'center':
        return TextAlign.center;
      case 'right':
        return TextAlign.right;
      case 'justify':
        return TextAlign.justify;
      default:
        return TextAlign.left;
    }
  }

  FontWeight _parseFontWeight(dynamic value) {
    final raw = value?.toString().trim().toLowerCase() ?? '';
    // Fabric's default weight is "normal".
    if (raw.isEmpty || raw == 'normal' || raw == 'lighter') {
      return FontWeight.normal;
    }
    if (raw == 'bold' || raw == 'bolder') return FontWeight.bold;

    final weight = int.tryParse(raw) ?? 400;
    if (weight < 600) return FontWeight.normal;
    if (weight >= 900) return FontWeight.w900;
    if (weight >= 800) return FontWeight.w800;
    return FontWeight.bold;
  }

  Gradient? _parseGradient(dynamic fill) {
    if (fill is! Map) return null;

    final type = fill['type']?.toString().toLowerCase();
    final stopsRaw = fill['colorStops'];
    if (stopsRaw is! List || stopsRaw.isEmpty) return null;

    final colors = <Color>[];
    final stops = <double>[];
    for (final raw in stopsRaw) {
      if (raw is! Map) continue;
      final color = _parseColor(raw['color']);
      final offset = _toDouble(raw['offset']);
      if (color != null && offset != null) {
        colors.add(color);
        stops.add(offset.clamp(0.0, 1.0).toDouble());
      }
    }
    if (colors.length < 2) return null;

    if (type == 'linear') {
      // Only gradients made in this editor carry 'angle'. Admin templates do
      // not, so they keep the old left-to-right look.
      final angle = _toDouble(fill['angle']);
      return LinearGradient(
        begin: angle == null ? Alignment.centerLeft : -_angleAlignment(angle),
        end: angle == null ? Alignment.centerRight : _angleAlignment(angle),
        colors: colors,
        stops: stops,
      );
    }

    // Fabric radial gradients used by the admin templates are centered on
    // the page. Radius 1.0 maps the outer stop to the canvas edge.
    return RadialGradient(
      center: Alignment.center,
      radius: 1.0,
      colors: colors,
      stops: stops,
    );
  }

  /// CSS style angle: 0 = to top, 90 = to right, 180 = to bottom.
  Alignment _angleAlignment(double degrees) {
    final rad = degrees * math.pi / 180;
    final x = math.sin(rad);
    final y = -math.cos(rad);
    // Stretch so diagonal angles reach the corners.
    final k = 1 / math.max(x.abs(), y.abs());
    return Alignment(x * k, y * k);
  }

  Color? _parseColor(dynamic fillColor) {
    if (fillColor == null) return null;

    if (fillColor is Color) return fillColor;

    if (fillColor is num) {
      // Fabric can serialize colors as packed ARGB integers.
      final value = fillColor.toInt();
      return Color(value);
    }

    if (fillColor is Map) {
      final value =
          fillColor['color'] ?? fillColor['value'] ?? fillColor['fill'];
      final parsed = _parseColor(value);
      if (parsed != null) return parsed;
    }

    final raw = fillColor.toString().trim();
    if (raw.isEmpty ||
        raw.toLowerCase() == 'transparent' ||
        raw.toLowerCase() == 'none') {
      return Colors.transparent;
    }

    final value = raw.toLowerCase();
    const named = <String, Color>{
      'white': Colors.white,
      'black': Colors.black,
      'red': Colors.red,
      'green': Colors.green,
      'blue': Colors.blue,
      'yellow': Colors.yellow,
      'orange': Colors.orange,
      'grey': Colors.grey,
      'gray': Colors.grey,
    };
    final namedColor = named[value];
    if (namedColor != null) return namedColor;

    // CSS/Fabric colour variants. Accept 0x-prefixed packed values too.
    var hex = value;
    if (hex.startsWith('0x')) hex = hex.substring(2);
    if (hex.startsWith('#')) hex = hex.substring(1);
    if (RegExp(r'^[0-9a-f]{3}$').hasMatch(hex)) {
      hex = hex.split('').map((c) => '$c$c').join();
    }
    if (RegExp(r'^[0-9a-f]{6}$').hasMatch(hex)) {
      return Color(int.parse('FF$hex', radix: 16));
    }
    if (RegExp(r'^[0-9a-f]{8}$').hasMatch(hex)) {
      return Color(int.parse(hex, radix: 16));
    }

    // rgb(...) / rgba(...), including percentage RGB values.
    final rgb = RegExp(
      r'^rgba?\s*\(([^)]+)\)$',
      caseSensitive: false,
    ).firstMatch(value);
    if (rgb != null) {
      try {
        final parts = rgb.group(1)!.split(',').map((e) => e.trim()).toList();
        if (parts.length >= 3) {
          double channel(String s) {
            if (s.endsWith('%')) {
              return (double.parse(s.substring(0, s.length - 1)) * 2.55);
            }
            return double.parse(s);
          }

          final r = channel(parts[0]).round().clamp(0, 255);
          final g = channel(parts[1]).round().clamp(0, 255);
          final b = channel(parts[2]).round().clamp(0, 255);
          var a = 1.0;
          if (parts.length >= 4) {
            a = parts[3].endsWith('%')
                ? double.parse(parts[3].substring(0, parts[3].length - 1)) / 100
                : double.parse(parts[3]);
          }
          return Color.fromRGBO(r, g, b, a.clamp(0.0, 1.0));
        }
      } catch (_) {}
    }

    // Never silently turn an unknown/missing template color into black.
    return null;
  }

  void addText({String initialText = "New Text"}) {
    _saveState();
    final textId = DateTime.now().millisecondsSinceEpoch.toString();
    _items.add(
      EditorItem(
        id: textId,
        type: 'text',
        text: initialText,
        position: const Offset(120, 200),
        // Manual text starts at 100, matching the editor's default text size.
        fontSize: 100.0,
        width: 600,
        height: 180,
        color: Colors.black87,
      ),
    );
    // New text must use exactly the same selection/transform system as
    // template text, images, shapes and stickers.
    selectedItemType = 'text';
    selectedItemId = textId;
    notifyListeners();
  }

  void addEmoji(String emojiText) {
    addText(initialText: emojiText);
  }

  /// Add a Freepik asset as a selectable group.
  ///
  /// The API currently returns PNG thumbnails for many assets (`free_svg:
  /// false`). We still create a `svg_group`/group-like item so the same
  /// toolbar is shown. If an SVG payload is available it is used directly;
  /// otherwise the PNG is kept as the group's source and can be split into
  /// raster child elements when the user presses UNGROUP ELEMENTS.
  void addFreePikElement(String thumbnailUrl) {
    final uri = Uri.tryParse(thumbnailUrl);
    final path = uri?.path.toLowerCase() ?? '';

    final isRasterImage =
        path.endsWith('.png') ||
            path.endsWith('.jpg') ||
            path.endsWith('.jpeg') ||
            path.endsWith('.webp');

    final svg = isRasterImage
        ? null
        : FreePikService.svgForThumbnail(thumbnailUrl);

    _saveState();

    final id = 'element_${DateTime.now().microsecondsSinceEpoch}';

    _items.add(
      EditorItem(
        id: id,
        type: isRasterImage ? 'image' : 'svg_group',
        contentUrl: isRasterImage
            ? thumbnailUrl
            : (svg != null && svg.trim().isNotEmpty ? svg : thumbnailUrl),
        position: const Offset(100, 150),
        width: 220,
        height: 220,
        isLocal: false,
        text: isRasterImage
            ? 'image'
            : (svg != null && svg.trim().isNotEmpty
            ? 'svg_group'
            : 'raster_group'),
      ),
    );

    selectedItemType = isRasterImage ? 'image' : 'svg_group';
    selectedItemId = id;

    notifyListeners();
  }

  /// Ungroups the SVG into individual drawable SVG elements. Every fragment
  /// keeps the original viewBox and group transforms, so all pieces retain
  /// their original positions when they become separate editor items.
  Future<void> ungroupSvgElement(String groupId) async {
    final index = _items.indexWhere((e) => e.id == groupId);
    if (index == -1) return;
    final group = _items[index];
    if (group.type != 'svg_group') return;

    final source = group.contentUrl ?? '';
    final isSvg = source.trimLeft().startsWith('<svg');

    if (isSvg) {
      final fragments = _extractSvgLeafFragments(source);
      if (fragments.isEmpty) return;

      _saveState();
      _items.removeAt(index);

      final created = <EditorItem>[];
      for (var i = 0; i < fragments.length; i++) {
        created.add(
          EditorItem(
            id: 'svg_${DateTime.now().microsecondsSinceEpoch}_$i',
            type: 'svg_element',
            contentUrl: fragments[i],
            position: group.position,
            width: group.width,
            height: group.height,
            scale: group.scale,
            rotation: group.rotation,
            opacity: group.opacity,
            isLocal: false,
          ),
        );
      }

      _items.insertAll(index, created);
      selectedItemId = created.first.id;
      selectedItemType = 'svg_element';
      notifyListeners();
      return;
    }

    await _ungroupRasterGroup(index, group);
  }

  Future<void> _ungroupRasterGroup(int index, EditorItem group) async {
    final source = group.contentUrl ?? '';
    if (source.isEmpty) return;

    try {
      final bytes = await _readImageBytes(source, group.isLocal);
      if (bytes == null || bytes.isEmpty) return;

      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final width = image.width;
      final height = image.height;
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (raw == null) return;

      final rgba = raw.buffer.asUint8List();
      final boxes = _findAlphaComponents(rgba, width, height);
      image.dispose();
      codec.dispose();

      if (boxes.isEmpty) return;

      _saveState();
      _items.removeAt(index);

      final tempDir = await getTemporaryDirectory();
      final created = <EditorItem>[];
      var componentIndex = 0;

      for (final box in boxes) {
        final cropBytes = await _cropImageToPng(bytes, box);
        if (cropBytes == null || cropBytes.isEmpty) continue;

        final file = File(
          '${tempDir.path}/ungroup_${DateTime.now().microsecondsSinceEpoch}_${componentIndex++}.png',
        );
        await file.writeAsBytes(cropBytes, flush: true);

        final relX = box.left / width;
        final relY = box.top / height;
        final relW = box.width / width;
        final relH = box.height / height;

        created.add(
          EditorItem(
            id: 'raster_${DateTime.now().microsecondsSinceEpoch}_${created.length}',
            type: 'image',
            contentUrl: file.path,
            position: Offset(
              group.position.dx + group.width * relX,
              group.position.dy + group.height * relY,
            ),
            width: group.width * relW,
            height: group.height * relH,
            scale: group.scale,
            rotation: group.rotation,
            opacity: group.opacity,
            isLocal: true,
            text: 'rounded',
          ),
        );
      }

      if (created.isEmpty) {
        _items.insert(index, group);
        return;
      }

      _items.insertAll(index, created);
      selectedItemId = created.first.id;
      selectedItemType = 'image';
      notifyListeners();
    } catch (e) {}
  }

  Future<Uint8List?> _readImageBytes(String source, bool isLocal) async {
    try {
      if (isLocal || source.startsWith('/') || source.startsWith('file://')) {
        return await File(source.replaceFirst('file://', '')).readAsBytes();
      }
      final response = await HttpClient()
          .getUrl(Uri.parse(source))
          .then((r) => r.close());
      if (response.statusCode != 200) return null;
      final chunks = <int>[];
      await for (final chunk in response) {
        chunks.addAll(chunk);
      }
      return Uint8List.fromList(chunks);
    } catch (e) {
      return null;
    }
  }

  List<ui.Rect> _findAlphaComponents(Uint8List rgba, int width, int height) {
    final pixelCount = width * height;
    final visited = Uint8List(pixelCount);
    final boxes = <ui.Rect>[];
    const alphaThreshold = 12;
    const minPixels = 8;

    final queue = List<int>.filled(pixelCount, 0);

    for (var start = 0; start < pixelCount; start++) {
      if (visited[start] != 0) continue;
      final alpha = rgba[start * 4 + 3];
      if (alpha < alphaThreshold) {
        visited[start] = 1;
        continue;
      }

      var head = 0;
      var tail = 0;
      queue[tail++] = start;
      visited[start] = 1;

      var minX = start % width;
      var maxX = minX;
      var minY = start ~/ width;
      var maxY = minY;
      var count = 0;

      while (head < tail) {
        final p = queue[head++];
        final x = p % width;
        final y = p ~/ width;
        count++;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;

        void visit(int nx, int ny) {
          if (nx < 0 || nx >= width || ny < 0 || ny >= height) return;
          final n = ny * width + nx;
          if (visited[n] != 0) return;
          visited[n] = 1;
          if (rgba[n * 4 + 3] >= alphaThreshold) queue[tail++] = n;
        }

        visit(x - 1, y);
        visit(x + 1, y);
        visit(x, y - 1);
        visit(x, y + 1);
      }

      if (count >= minPixels) {
        boxes.add(
          ui.Rect.fromLTRB(
            minX.toDouble(),
            minY.toDouble(),
            (maxX + 1).toDouble(),
            (maxY + 1).toDouble(),
          ),
        );
      }
    }

    boxes.sort((a, b) => (a.top + a.left).compareTo(b.top + b.left));
    return boxes;
  }

  Future<Uint8List?> _cropImageToPng(Uint8List source, ui.Rect box) async {
    try {
      final codec = await ui.instantiateImageCodec(source);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final dst = ui.Rect.fromLTWH(0, 0, box.width, box.height);
      canvas.drawImageRect(image, box, dst, Paint());
      final picture = recorder.endRecording();
      final cropped = await picture.toImage(
        box.width.ceil(),
        box.height.ceil(),
      );
      final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      cropped.dispose();
      codec.dispose();
      return data?.buffer.asUint8List();
    } catch (e) {
      return null;
    }
  }

  List<String> _extractSvgLeafFragments(String source) {
    final svgMatch = RegExp(
      r'''<svg\b([^>]*)>''',
      caseSensitive: false,
    ).firstMatch(source);
    final attrs = svgMatch?.group(1) ?? '';
    final viewBox =
        RegExp(
          r'''\bviewBox\s*=\s*["']([^"']+)["']''',
          caseSensitive: false,
        ).firstMatch(attrs)?.group(1) ??
            '0 0 512 512';

    final root = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="$viewBox">';
    final tokens = RegExp(
      r'<[^>]+>',
      multiLine: true,
    ).allMatches(source).toList();
    final groups = <String>[];
    final fragments = <String>[];
    const drawable = <String>{
      'path',
      'rect',
      'circle',
      'ellipse',
      'polygon',
      'polyline',
      'line',
      'text',
      'image',
      'use',
    };

    for (final token in tokens) {
      final tag = token.group(0) ?? '';
      final closing = RegExp(r'</\s*([A-Za-z0-9:_-]+)\s*>').firstMatch(tag);
      if (closing != null) {
        if (closing.group(1)!.toLowerCase() == 'g' && groups.isNotEmpty) {
          groups.removeLast();
        }
        continue;
      }

      final opening = RegExp(r'<\s*([A-Za-z0-9:_-]+)\b').firstMatch(tag);
      if (opening == null) continue;
      final name = opening.group(1)!.toLowerCase();

      if (name == 'g') {
        if (!tag.trimRight().endsWith('/>')) groups.add(tag);
        continue;
      }

      if (!drawable.contains(name)) continue;

      final out = StringBuffer(root);
      for (final parent in groups) out.write(parent);
      out.write(tag);
      if (!tag.trimRight().endsWith('/>')) {
        final endTag = '</$name>';
        final after = source.substring(token.end);
        final end = after.toLowerCase().indexOf(endTag.toLowerCase());
        if (end >= 0) out.write(after.substring(0, end + endTag.length));
      }
      out.write('</svg>');
      fragments.add(out.toString());
    }
    return fragments;
  }

  /// Shapes picked from the Shapes panel are flat PNG images; remember that
  /// so they get the shape tools (FILL / OUTLINE) first.
  final Set<String> _shapeImageIds = {};

  bool isShapeImage(String id) {
    if (_shapeImageIds.contains(id)) return true;
    final i = _items.indexWhere((e) => e.id == id);
    if (i < 0) return false;
    final it = _items[i];
    // Shapes added before this flag existed are saved as shape_<time>.png.
    return it.type == 'image' && (it.contentUrl ?? '').contains('/shape_');
  }

  void addShape(String url, {bool isLocal = false}) {
    final before = _items.length;
    addImage(url, isLocal: isLocal);
    if (_items.length > before) {
      final id = _items.last.id;
      if (id != null) _shapeImageIds.add(id);
    }
  }

  void addImage(String url, {bool isLocal = false}) {
    final value = url.trim();
    if (value.isEmpty) return;

    // REPLACE mode: swap the picture of the selected layer only.
    final replaceId = _pendingReplaceImageId;
    if (replaceId != null) {
      _pendingReplaceImageId = null;
      if (_items.any((e) => e.id == replaceId)) {
        replaceImageContent(replaceId, value, isLocal: isLocal);
        return;
      }
    }

    _saveState();

    final imageId = 'image_${DateTime.now().microsecondsSinceEpoch}';

    _items.add(
      EditorItem(
        id: imageId,
        type: 'image',
        contentUrl: value,
        position: const Offset(100, 150),
        width: 220,
        height: 220,
        isLocal: isLocal,
      ),
    );

    selectedItemType = 'image';
    selectedItemId = imageId;

    notifyListeners();

    // The 220x220 box is only a placeholder: once the real picture size is
    // known the layer is re-fitted INSIDE it with the original proportion
    // (portrait / landscape photos are no longer squeezed into a square).
    _fitItemToImageAspect(
      imageId,
      value,
      isLocal,
      boxW: 220,
      boxH: 220,
      center: const Offset(100 + 110, 150 + 110),
    );
  }

  void addVideo(
      String videoUrl, {
        bool isLocal = false,
        double width = 600,
        double height = 400,
      }) {
    if (videoUrl.trim().isEmpty) return;

    // REPLACE mode: swap the media of the selected layer only (keeps its
    // animation, mask, position ...).
    final replaceId = _pendingReplaceImageId;
    if (replaceId != null) {
      _pendingReplaceImageId = null;
      if (_items.any((e) => e.id == replaceId)) {
        replaceVideoContent(
          replaceId,
          videoUrl,
          isLocal: isLocal,
          width: width,
          height: height,
        );
        return;
      }
    }

    _saveState();

    final videoItem = EditorItem(
      id: "video_${DateTime.now().millisecondsSinceEpoch}",
      type: "video",
      contentUrl: videoUrl,
      position: const Offset(100, 100),
      width: width,
      height: height,
      isLocal: isLocal,
    );

    _items.add(videoItem);

    selectedItemType = "video";
    selectedItemId = videoItem.id;

    notifyListeners();
  }

  void updatePosition(String id, Offset newPos) {
    if (_lockedItems.contains(id)) return;
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _saveState();

    final item = _items[index];

    // Position is intentionally not hard-clamped here. The interactive
    // canvas calculates the valid drag range in canvas coordinates. A second
    // provider-level clamp caused the element to fight the finger, especially
    // after scaling/rotation.
    final safePosition = newPos;

    _items[index] = item.copyWith(
      position: _isBackgroundLayer(item) ? Offset.zero : safePosition,
    );
    notifyListeners();
  }

  void updateRotation(String id, double rot) {
    if (_lockedItems.contains(id)) return;
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1 || !rot.isFinite) return;

    // Rotation must update only the angle. Re-fitting the rotated bounding
    // box on every pointer move changes scale and clamps position, which makes
    // image layers shrink and jump away from where the user placed them.
    _saveState();
    final current = _items[index];
    _items[index] = current.copyWith(
      rotation: rot,
      position: _isBackgroundLayer(current) ? Offset.zero : current.position,
      scale: current.scale,
      width: current.width,
      height: current.height,
    );
    notifyListeners();
  }

  void updateScale(String id, double scl) {
    if (_lockedItems.contains(id)) return;
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;

    _saveState();

    final current = _items[index];
    final requested = scl.isFinite ? scl : current.scale;
    final safeScale = _maxScaleForFrame(current, requested);

    final scaled = current.copyWith(scale: safeScale);
    _items[index] = scaled.copyWith(
      position: _clampPositionForFrame(scaled, scaled.position),
    );
    notifyListeners();
  }

  /// Updates the selected text's font size.
  /// Keeps the value finite and within a practical editor range.
  void updateFontSize(String id, double newSize) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;

    final safeSize = newSize.isFinite
        ? newSize.clamp(8.0, 300.0).toDouble()
        : _items[index].fontSize;

    if ((_items[index].fontSize - safeSize).abs() < 0.01) return;

    _saveState();
    _items[index] = _items[index].copyWith(fontSize: safeSize);
    notifyListeners();
  }

  void updateOpacity(String id, double op) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(opacity: op);
      notifyListeners();
    }
  }

  void updateTextContent(String id, String newText) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(text: newText);
      _syncCurrentPage();
      notifyListeners();
    }
  }

  void setImageFilter(String id, String filterName) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(filterType: filterName);
      _syncCurrentPage();
      notifyListeners();
    }
  }

  void updateImageColorAdjustments(
      String id, {
        double? brightness,
        double? contrast,
        double? saturation,
      }) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(
        brightness: brightness ?? _items[index].brightness,
        contrast: contrast ?? _items[index].contrast,
        saturation: saturation ?? _items[index].saturation,
      );
      notifyListeners();
    }
  }

  void regenerateImageWithAi(String id, String prompt) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      String encodedPrompt = Uri.encodeComponent(prompt);
      int seed = DateTime.now().millisecondsSinceEpoch % 10000;
      String aiImageUrl =
          "https://image.pollinations.ai/prompt/$encodedPrompt?seed=$seed&nologo=true";

      _items[index] = _items[index].copyWith(
        contentUrl: aiImageUrl,
        isLocal: false,
      );
      notifyListeners();
    }
  }

  Color textColor(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return Colors.white;
    return _items[index].color ?? Colors.white;
  }

  void updateTextColor(String id, Color newColor) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(color: newColor);
      final raw = _templateRawObjects[id];
      if (raw != null) raw['fill'] = colorToHex(newColor);
      notifyListeners();
    }
  }

  void setImageShape(String id, String shape, {double radius = 16.0}) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(text: shape, borderRadius: radius);
      notifyListeners();
    }
  }

  void updateShapeFill(String id, Color color) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _saveState();
    final item = _items[index];
    _items[index] = item.copyWith(color: color);
    final raw = _templateRawObjects[id];
    if (raw != null) {
      raw['fill'] = colorToHex(color);
    }
    notifyListeners();
  }

  void updateOutline(String id, double width, Color color) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(
        outlineWidth: width,
        outlineColor: color,
      );
      final raw = _templateRawObjects[id];
      if (raw != null) {
        raw['stroke'] = colorToHex(color);
        raw['strokeWidth'] = width;
      }
      notifyListeners();
    }
  }

  // ---- Corner radius (rect shapes) --------------------------------------
  /// True when the selected shape is a rectangle, i.e. it has corners.
  bool supportsCornerRadius(String id) {
    final raw = _templateRawObjects[id];
    if (raw == null) return false;
    final t = (raw['type'] ?? '').toString().toLowerCase();
    return t == 'rect' || t == 'rectangle';
  }

  /// Current corner radius of the shape (what is applied right now).
  double shapeCornerRadius(String id) {
    final raw = _templateRawObjects[id];
    final fromRaw = raw == null
        ? null
        : (_toDouble(raw['rx']) ?? _toDouble(raw['ry']));
    if (fromRaw != null) return fromRaw;
    final index = _items.indexWhere((e) => e.id == id);
    return index == -1 ? 0.0 : _items[index].borderRadius;
  }

  /// Largest useful radius: half of the shorter side (fully rounded).
  double shapeMaxCornerRadius(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return 100.0;
    final raw = _templateRawObjects[id];
    final w =
        (raw == null ? null : _toDouble(raw['width'])) ?? _items[index].width;
    final h =
        (raw == null ? null : _toDouble(raw['height'])) ?? _items[index].height;
    final m = (w < h ? w : h) / 2.0;
    return m.isFinite && m >= 1.0 ? m : 1.0;
  }

  void updateShapeCornerRadius(String id, double radius) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _saveState();
    final r = radius.clamp(0.0, shapeMaxCornerRadius(id)).toDouble();
    _items[index] = _items[index].copyWith(borderRadius: r);
    final raw = _templateRawObjects[id];
    if (raw != null) {
      raw['rx'] = r;
      raw['ry'] = r;
    }
    notifyListeners();
  }

  // ---------------- Layer order ----------------
  // List order = paint order: first item is at the bottom, last is on top.

  /// TO FRONT: above every other layer.
  void bringToFront(String id) => _moveLayer(id, up: true, allTheWay: true);

  /// TO BACK: below every other layer, but still above the page background.
  void sendToBack(String id) => _moveLayer(id, up: false, allTheWay: true);

  /// FORWARD: one step up.
  void bringForward(String id) => _moveLayer(id, up: true, allTheWay: false);

  /// BACKWARD: one step down.
  void sendBackward(String id) => _moveLayer(id, up: false, allTheWay: false);

  void _moveLayer(String id, {required bool up, required bool allTheWay}) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1 || _isBackgroundLayer(_items[index])) return;

    // A group moves as one block (unless the user stepped into it).
    final gid = groupIdOf(id);
    final ids = (gid != null && gid != _enteredGroupId)
        ? _groups[gid]!.toSet()
        : <String>{id};
    bool moving(EditorItem e) => ids.contains(e.id);

    final block = _items.where(moving).toList();
    final rest = _items.where((e) => !moving(e)).toList();

    // Background / page gradient at the bottom: nothing may go below these.
    var floor = 0;
    while (floor < rest.length &&
        (_isBackgroundLayer(rest[floor]) || isPageGradientRect(rest[floor]))) {
      floor++;
    }

    // One step = past the next layer that overlaps this one, so every tap
    // makes a visible change.
    final boxes = block.map((e) => _snapBox(e, e.position)).toList();
    bool overlaps(EditorItem other) {
      final r = _snapBox(other, other.position);
      return boxes.any(r.overlaps);
    }

    // True when [e] belongs to a different group (never split a group).
    bool inGroup(EditorItem e, String? g) =>
        g != null && g != gid && groupIdOf(e.id) == g;

    int target;
    if (allTheWay) {
      target = up ? rest.length : floor;
    } else if (up) {
      final top = _items.lastIndexWhere(moving);
      final from = _items.take(top).where((e) => !moving(e)).length;
      if (from >= rest.length) return; // already on top
      var j = from;
      while (j < rest.length && !overlaps(rest[j])) {
        j++;
      }
      if (j >= rest.length) j = from; // nothing overlaps: plain one step
      target = j + 1;
      final g = groupIdOf(rest[j].id);
      while (target < rest.length && inGroup(rest[target], g)) {
        target++;
      }
    } else {
      final bottom = _items.indexWhere(moving);
      final from = _items.take(bottom).where((e) => !moving(e)).length;
      if (from <= floor) return; // already at the bottom
      var j = from - 1;
      while (j >= floor && !overlaps(rest[j])) {
        j--;
      }
      if (j < floor) j = from - 1;
      target = j;
      final g = groupIdOf(rest[j].id);
      while (target > floor && inGroup(rest[target - 1], g)) {
        target--;
      }
    }

    final next = <EditorItem>[
      ...rest.take(target),
      ...block,
      ...rest.skip(target),
    ];
    var changed = false;
    for (var i = 0; i < next.length; i++) {
      if (next[i].id != _items[i].id) {
        changed = true;
        break;
      }
    }
    if (!changed) return;

    _lastSnapshotAt = null; // every tap is its own undo step
    _saveState();
    _items
      ..clear()
      ..addAll(next);
    _syncCurrentPage();
    notifyListeners();
  }

  void duplicateItem(String id) {
    _saveState();
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      final sourceId = _items[index].id ?? '';
      final newId = DateTime.now().millisecondsSinceEpoch.toString();
      EditorItem newItem = _items[index].copyWith(
        id: newId,
        position: _items[index].position + const Offset(20, 20),
      );
      _items.add(newItem);
      // Keep the duplicate looking identical: raw template data (text box
      // wrapping, mask / clip, shape paths) + per-item formatting, with the
      // mask window moved by the same offset as the copy.
      final rawCopy = _templateRawObjects[sourceId];
      if (rawCopy != null) {
        _templateRawObjects[newId] = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(rawCopy)) as Map,
        );
      }
      final clipCopy = _clipWindows[sourceId];
      if (clipCopy != null) {
        _clipWindows[newId] = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(clipCopy)) as Map,
        );
        _shiftClipWindow(newId, const Offset(20, 20));
      }
      void copyTo<T>(Map<String, T> m) {
        final v = m[sourceId];
        if (v != null) m[newId] = v;
      }

      copyTo(_textAlignment);
      copyTo(_textLetterSpacing);
      copyTo(_textLineSpacing);
      copyTo(_textWeight);
      copyTo(_textStyle);
      copyTo(_textUnderline);
      copyTo(_textStrike);
      if (_textWrap.contains(sourceId)) _textWrap.add(newId);
      copyTo(_templateFlipX);
      copyTo(_templateFlipY);
      copyTo(_imageFilterIntensity);
      copyTo(_imageTint);
      copyTo(_imageBlur);
      copyTo(_imageMaskUrls);
      copyTo(_imageMaskNames);
      copyTo(_imageMaskOffsets);
      copyTo(_imageMaskScales);
      copyTo(_maskPlaceholders);
      final outline = _outlineStyles[sourceId];
      if (outline != null) _outlineStyles[newId] = outline;
      final join = _outlineJoins[sourceId];
      if (join != null) _outlineJoins[newId] = join;
      final anim = _itemAnimations[sourceId];
      if (anim != null) _itemAnimations[newId] = anim;
      final fx = _textEffects[sourceId];
      if (fx != null) _textEffects[newId] = fx;
      final imgFill = _imageFill[sourceId];
      if (imgFill != null) _imageFill[newId] = imgFill;
      if (_shapeImageIds.contains(sourceId)) _shapeImageIds.add(newId);
      notifyListeners();
    }
  }

  void removeItem(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;

    _saveState();
    _items.removeAt(index);
    _dropFromGroups(id);

    if (selectedItemId == id) {
      selectedItemId = null;
      selectedItemType = null;
    }

    notifyListeners();
  }

  /// Exportable JSON for the current editor page.
  /// This intentionally keeps the existing EditorItem model untouched.
  Map<String, dynamic> exportCurrentPageJson() {
    String colorToHex(Color? color) {
      if (color == null) return '#FFFFFFFF';
      return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
    }

    Map<String, dynamic> itemJson(EditorItem item) {
      final id = item.id ?? '';
      return {
        'id': id,
        'type': item.type,
        'text': item.text,
        'contentUrl': item.contentUrl,
        'isLocal': item.isLocal,
        'left': item.position.dx,
        'top': item.position.dy,
        'width': item.width,
        'height': item.height,
        'scale': item.scale,
        'rotation': item.rotation,
        'opacity': item.opacity,
        'fontSize': item.fontSize,
        'fontFamily': item.fontFamily,
        // null stays null: writing white here turned every colour-less
        // shape / image white when the project was re-opened.
        'color': item.color == null ? null : colorToHex(item.color),
        'filterType': item.filterType,
        'brightness': item.brightness,
        'contrast': item.contrast,
        'saturation': item.saturation,
        'borderRadius': item.borderRadius,
        'outlineWidth': item.outlineWidth,
        'outlineColor': colorToHex(item.outlineColor),
        'outlineStyle': outlineStyle(id),
        'outlineJoin': outlineJoin(id),
        'animation': itemAnimation(id).toJson(),
        'textEffect': textEffect(id).toJson(),
        'locked': isItemLocked(id),
        if (groupIdOf(id) != null) 'groupId': groupIdOf(id),
        // Needed to re-open the project later (shapes / clip paths / flips).
        if (_templateRawObjects[id] != null) 'raw': _templateRawObjects[id],
        // Mask window pinned on the canvas (EDIT MASK / replaced image).
        if (_clipWindows[id] != null) 'clipWindow': _clipWindows[id],
        // Released mask = stand-alone MASK layer.
        if (_maskPlaceholders[id] != null)
          'maskPlaceholder': _maskPlaceholders[id],
        'flipX': templateFlipX(id),
        'flipY': templateFlipY(id),
        'isBackground': _templateBackgroundIds.contains(id),
        // Image colour tools + mask. A VIDEO can be masked too: without this
        // its mask was never in the JSON (no API call, lost on re-open).
        if (item.type == 'image' || item.type == 'video')
          'imageAdjust': {
            'filterIntensity': imageFilterIntensity(id),
            'tint': imageTint(id),
            'blur': imageBlur(id),
            if (_shapeImageIds.contains(id)) 'shapeImage': true,
            if (_imageFill[id] != null) 'fill': colorToHex(_imageFill[id]),
            if (_imageMaskUrls[id] != null) 'maskUrl': _imageMaskUrls[id],
            if (_imageMaskNames[id] != null) 'maskName': _imageMaskNames[id],
            if (_imageMaskOffsets[id] != null) ...{
              'maskOffsetX': _imageMaskOffsets[id]!.dx,
              'maskOffsetY': _imageMaskOffsets[id]!.dy,
            },
            if (_imageMaskScales[id] != null) 'maskScale': _imageMaskScales[id],
            if (_detachedBackgroundIds.contains(id)) 'detachedBackground': true,
          },
        'textFormatting': {
          'letterSpacing': textLetterSpacing(id),
          'lineSpacing': textLineSpacing(id),
          'alignment': textAlignment(id).name,
          'fontWeight': textWeight(id).value,
          'wrap': isTextWrapped(id),
          'fontStyle': textStyle(id).name,
          'underline': textUnderline(id),
          'linethrough': textStrike(id),
        },
      };
    }

    // All pages (the open page uses the live _items list).
    final allPages = <List<EditorItem>>[];
    if (_pages.length > 1) {
      for (var i = 0; i < _pages.length; i++) {
        allPages.add(i == _currentPageIndex ? _items : _pages[i]);
      }
    }

    return {
      'version': 1,
      'page': currentPageIndex + 1,
      'backgroundColor': colorToHex(_backgroundColor),
      if (_importedBackgroundGradientRaw != null)
        'backgroundGradient': _importedBackgroundGradientRaw,
      'canvasWidth': canvasWidth,
      'canvasHeight': canvasHeight,
      'music': _selectedMusicPath == null
          ? null
          : {'title': _selectedMusicTitle, 'localPath': _selectedMusicPath},
      'items': _items.map(itemJson).toList(),
      // Single-page project whose only page is hidden.
      if (allPages.length <= 1 && isPageHidden(pageIdAt(0))) 'hidden': true,
      // Multi-page projects: every page is saved (not only the open one).
      if (allPages.length > 1) ...{
        'pageCount': allPages.length,
        'currentPage': _currentPageIndex,
        'editorPages': [
          for (var i = 0; i < allPages.length; i++)
            {
              'name': pageNameAt(i),
              if (isPageHidden(pageIdAt(i))) 'hidden': true,
              'items': allPages[i].map(itemJson).toList(),
            },
        ],
      },
    };
  }

  /// Re-opens a saved project (the JSON that [exportCurrentPageJson] produced,
  /// or the `pages / fabric` JSON of a blank project) in the editor.
  bool loadProjectContent(
      String content, {
        double? canvasWidth,
        double? canvasHeight,
      }) {
    try {
      final decoded = jsonDecode(content);
      if (decoded is! Map) return false;
      final root = Map<String, dynamic>.from(decoded);

      Color? hexArgb(dynamic v) {
        var h = (v?.toString() ?? '').trim().replaceFirst('#', '');
        if (h.length == 6) h = 'FF$h';
        if (h.length != 8) return null;
        final n = int.tryParse(h, radix: 16);
        return n == null ? null : Color(n);
      }

      // ---- blank project / fabric pages format -> existing importer ----
      if (root['items'] is! List) {
        List<dynamic> objects = const [];
        dynamic bg = root['backgroundColor'] ?? root['background'];
        final pages = root['pages'];
        if (pages is List && pages.isNotEmpty && pages.first is Map) {
          final first = Map<String, dynamic>.from(pages.first as Map);
          final fabric = first['fabric'];
          if (fabric is Map && fabric['objects'] is List) {
            objects = List<dynamic>.from(fabric['objects'] as List);
            bg = fabric['background'] ?? bg;
          } else if (first['objects'] is List) {
            objects = List<dynamic>.from(first['objects'] as List);
          }
          final pw = _toDouble(first['width']);
          final ph = _toDouble(first['height']);
          if (pw != null && ph != null && pw > 0 && ph > 0) {
            setCanvasSize(pw, ph);
          }
        } else if (root['objects'] is List) {
          objects = List<dynamic>.from(root['objects'] as List);
        }
        _backgroundColor = _parseColor(bg) ?? Colors.white;
        _hasImportedRootBackground = false;
        // Needed to resolve bare asset file names of a template project.
        final meta = root['metadata'];
        final template = meta is Map ? meta['template'] : null;
        loadItemsFromJson(
          templateUid: template is Map ? template['uid']?.toString() : null,
          objects
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((o) => o['type'] != null || o['objectType'] != null)
              .toList(),
        );
        isTemplateLoaded = true;
        _resetHistory();
        notifyListeners();
        return true;
      }

      // ---- editor JSON (exportCurrentPageJson) ----
      _items.clear();
      _clipWindows.clear();
      _maskPlaceholders.clear();
      _endClipEdit();
      _templateRawObjects.clear();
      _templateBackgroundIds.clear();
      _templateFlipX.clear();
      _templateFlipY.clear();
      _outlineStyles.clear();
      _outlineJoins.clear();
      _itemAnimations.clear();
      _groups.clear();
      _selectedGroupId = null;
      _animationPreviewTicks.clear();
      _lockedItems.clear();
      _textEffects.clear();
      _textLetterSpacing.clear();
      _textLineSpacing.clear();
      _textAlignment.clear();
      _textWeight.clear();
      _textStyle.clear();
      _textUnderline.clear();
      _textStrike.clear();
      _textWrap.clear();

      _backgroundColor = hexArgb(root['backgroundColor']) ?? Colors.white;
      _importedBackgroundGradient = null;
      _importedBackgroundGradientRaw = null;
      _hasImportedRootBackground = true;
      final savedGradient = root['backgroundGradient'];
      if (savedGradient is Map) {
        final g = _parseGradient(savedGradient);
        if (g != null) {
          _importedBackgroundGradient = g;
          _importedBackgroundGradientRaw = Map<String, dynamic>.from(
            savedGradient,
          );
          _backgroundColor = Colors.transparent;
        }
      }
      _imageFilterIntensity.clear();
      _imageTint.clear();
      _imageBlur.clear();
      _imageFill.clear();
      _shapeImageIds.clear();
      _imageMaskUrls.clear();
      _imageMaskNames.clear();
      _imageMaskOffsets.clear();
      _imageMaskScales.clear();
      _detachedBackgroundIds.clear();

      final savedW = _toDouble(root['canvasWidth']);
      final savedH = _toDouble(root['canvasHeight']);
      if (savedW != null && savedH != null && savedW > 0 && savedH > 0) {
        setCanvasSize(savedW, savedH);
      } else if (canvasWidth != null && canvasHeight != null) {
        setCanvasSize(canvasWidth, canvasHeight);
      }

      var index = 0;
      List<EditorItem> parsePageItems(List rawItems) {
        final parsed = <EditorItem>[];
        for (final raw in rawItems) {
          index++;
          if (raw is! Map) continue;
          final m = Map<String, dynamic>.from(raw);
          final id = (m['id']?.toString().trim().isNotEmpty ?? false)
              ? m['id'].toString()
              : 'project_item_$index';

          var item = EditorItem(
            id: id,
            type: m['type']?.toString() ?? 'image',
            text: m['text']?.toString(),
            contentUrl: m['contentUrl']?.toString(),
            isLocal: m['isLocal'] == true,
            position: Offset(
              _toDouble(m['left']) ?? 0.0,
              _toDouble(m['top']) ?? 0.0,
            ),
            width: math.max(1.0, _toDouble(m['width']) ?? 100.0),
            height: math.max(1.0, _toDouble(m['height']) ?? 100.0),
            scale: _toDouble(m['scale']) ?? 1.0,
            rotation: _toDouble(m['rotation']) ?? 0.0,
            opacity: _toDouble(m['opacity']) ?? 1.0,
            fontSize: _toDouble(m['fontSize']) ?? 36.0,
            fontFamily: _cleanFontFamily(m['fontFamily']),
            color: hexArgb(m['color']),
            outlineColor: hexArgb(m['outlineColor']) ?? const Color(0xFFD9D9D9),
            outlineWidth: _toDouble(m['outlineWidth']) ?? 0.0,
            borderRadius: _toDouble(m['borderRadius']) ?? 0.0,
          );
          item = item.copyWith(
            filterType: m['filterType']?.toString() ?? 'normal',
            brightness: _toDouble(m['brightness']) ?? item.brightness,
            contrast: _toDouble(m['contrast']) ?? item.contrast,
            saturation: _toDouble(m['saturation']) ?? item.saturation,
          );
          parsed.add(item);

          _outlineStyles[id] = m['outlineStyle']?.toString() ?? 'none';
          _outlineJoins[id] = m['outlineJoin']?.toString() ?? 'round';
          if (m['animation'] != null) {
            final loadedAnim = ItemAnimation.fromJson(m['animation']);
            if (!loadedAnim.isNone) _itemAnimations[id] = loadedAnim;
          }
          if (m['locked'] == true) _lockedItems.add(id);
          final loadedGroupId = m['groupId']?.toString() ?? '';
          if (loadedGroupId.isNotEmpty) {
            _groups[loadedGroupId] = [
              ...(_groups[loadedGroupId] ?? const <String>[]),
              id,
            ];
          }
          if (m['textEffect'] != null) {
            final fx = TextEffect.fromJson(m['textEffect']);
            if (!fx.isNone) _textEffects[id] = fx;
          }

          final tf = m['textFormatting'];
          if (tf is Map) {
            _textLetterSpacing[id] = _toDouble(tf['letterSpacing']) ?? 0.0;
            _textLineSpacing[id] = _toDouble(tf['lineSpacing']) ?? 1.0;
            final alignName = tf['alignment']?.toString();
            _textAlignment[id] = TextAlign.values.firstWhere(
                  (a) => a.name == alignName,
              orElse: () => TextAlign.left,
            );
            final weight = (_toDouble(tf['fontWeight']) ?? 400).round();
            _textWeight[id] = FontWeight.values.firstWhere(
                  (w) => w.value == weight,
              orElse: () => FontWeight.normal,
            );
            _textStyle[id] = tf['fontStyle']?.toString() == 'italic'
                ? FontStyle.italic
                : FontStyle.normal;
            _textUnderline[id] = tf['underline'] == true;
            _textStrike[id] = tf['linethrough'] == true;
            if (tf['wrap'] == true) _textWrap.add(id);

            // Projects saved before the line-height fix stored
            // height / fontSize (e.g. 1.885). If the stored value is exactly
            // that legacy number the user never edited it, so recompute it
            // from the Fabric lineHeight kept in `raw`.
            final rawObj = m['raw'];
            if (rawObj is Map) {
              final rawLh = _toDouble(rawObj['lineHeight']);
              final rawH = _toDouble(rawObj['height']);
              final fs =
                  _toDouble(rawObj['fontSize']) ??
                      _toDouble(m['fontSize']) ??
                      0;
              final txt = (m['text'] ?? rawObj['text'] ?? '').toString();
              if (rawLh != null && rawH != null && fs > 0) {
                final lines = math.max(1, '\n'.allMatches(txt).length + 1);
                final legacy = rawH / (fs * lines);
                if (((_textLineSpacing[id] ?? 0) - legacy).abs() < 0.02) {
                  _textLineSpacing[id] = _effectiveTextLineHeight(
                    rawLineHeight: rawLh,
                    fontSize: fs,
                    objectHeight: rawH,
                    text: txt,
                  );
                }
              }
            }
          }

          if (m['maskPlaceholder'] is Map) {
            _maskPlaceholders[id] = Map<String, dynamic>.from(
              jsonDecode(jsonEncode(m['maskPlaceholder'])) as Map,
            );
          }
          if (m['clipWindow'] is Map) {
            _clipWindows[id] = Map<String, dynamic>.from(
              jsonDecode(jsonEncode(m['clipWindow'])) as Map,
            );
          }
          if (m['raw'] is Map) {
            _templateRawObjects[id] = Map<String, dynamic>.from(
              m['raw'] as Map,
            );
          } else if (item.type == 'shape') {
            // Projects saved before `raw` was exported: rebuild the shape from
            // the saved fields so rect / circle shapes are not blank.
            final shapeType = (item.text ?? 'rect').toLowerCase();
            if (shapeType == 'rect' ||
                shapeType == 'rectangle' ||
                shapeType == 'circle' ||
                shapeType == 'ellipse') {
              String hex(Color? c) => c == null
                  ? 'transparent'
                  : '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
              _templateRawObjects[id] = {
                'type': shapeType,
                'width': item.width,
                'height': item.height,
                'fill': hex(item.color),
                'stroke': item.outlineWidth > 0 ? hex(item.outlineColor) : null,
                'strokeWidth': item.outlineWidth,
                'rx': item.borderRadius,
                'ry': item.borderRadius,
              };
            } else {}
          }
          final adj = m['imageAdjust'];
          if (adj is Map) {
            final fi = _toDouble(adj['filterIntensity']);
            final ti = _toDouble(adj['tint']);
            final bl = _toDouble(adj['blur']);
            if (fi != null) _imageFilterIntensity[id] = fi.clamp(0.0, 1.0);
            if (ti != null) _imageTint[id] = ti.clamp(-100.0, 100.0);
            if (bl != null) _imageBlur[id] = bl.clamp(0.0, 20.0);
            if (adj['shapeImage'] == true) _shapeImageIds.add(id);
            final fillHex = adj['fill']?.toString();
            if (fillHex != null && fillHex.isNotEmpty) {
              final fc = hexArgb(fillHex);
              if (fc != null) _imageFill[id] = fc;
            }
            final mu = adj['maskUrl']?.toString() ?? '';
            if (mu.isNotEmpty) {
              _imageMaskUrls[id] = mu;
              final mn = adj['maskName']?.toString() ?? '';
              if (mn.isNotEmpty) _imageMaskNames[id] = mn;
              final mx = _toDouble(adj['maskOffsetX']);
              final my = _toDouble(adj['maskOffsetY']);
              if (mx != null && my != null) {
                _imageMaskOffsets[id] = Offset(mx, my);
              }
              final ms = _toDouble(adj['maskScale']);
              if (ms != null) _imageMaskScales[id] = ms.clamp(0.02, 30.0);
            }
            if (adj['detachedBackground'] == true) {
              _detachedBackgroundIds.add(id);
            }
          }
          _templateFlipX[id] = m['flipX'] == true;
          _templateFlipY[id] = m['flipY'] == true;
          // The saved `isBackground` flag is not trusted (older projects set it
          // on several layers, or never). Only the lowest page-filling image is
          // the background; a detached one is skipped by _isBackgroundLayer.
          if (parsed.take(parsed.length - 1).every(isPageGradientRect) &&
              _fillsPage(item)) {
            _templateBackgroundIds.add(id);
          }
        }
        return parsed;
      }

      // Multi-page project (`editorPages`) or the old single-page format.
      final pagesRaw = root['editorPages'];
      final loadedPages = <List<EditorItem>>[];
      final loadedNames = <String?>[];
      final loadedHidden = <bool>[];
      if (pagesRaw is List && pagesRaw.length > 1) {
        for (final pg in pagesRaw) {
          loadedNames.add(pg is Map ? pg['name']?.toString() : null);
          loadedHidden.add(pg is Map && pg['hidden'] == true);
          final list = (pg is Map && pg['items'] is List)
              ? pg['items'] as List
              : const [];
          loadedPages.add(parsePageItems(list));
        }
      } else {
        loadedPages.add(parsePageItems(root['items'] as List));
        loadedHidden.add(root['hidden'] == true);
      }
      final savedPage = (_toDouble(root['currentPage']) ?? 0).round();
      final openPage = savedPage.clamp(0, loadedPages.length - 1).toInt();

      _groups.removeWhere((k, v) => v.length < 2);
      isTemplateLoaded = true;
      _pages
        ..clear()
        ..addAll(loadedPages.map((l) => l.map((e) => e.copyWith()).toList()));
      _currentPageIndex = openPage;
      _pageIds.clear();
      _pageNames.clear();
      _ensurePageMeta();
      for (var i = 0; i < loadedNames.length && i < _pageNames.length; i++) {
        final n = loadedNames[i]?.trim() ?? '';
        if (n.isNotEmpty) _pageNames[i] = n;
      }
      _hiddenPageIds.clear();
      for (var i = 0; i < loadedHidden.length && i < _pageIds.length; i++) {
        if (loadedHidden[i]) _hiddenPageIds.add(_pageIds[i]);
      }
      _items
        ..clear()
        ..addAll(loadedPages[openPage].map((e) => e.copyWith()));
      _resetHistory();
      notifyListeners();
      return true;
    } catch (e, st) {
      return false;
    }
  }

  void undo() {
    // A drag that was never committed counts as the latest step.
    final pending = _transformBaseline;
    if (pending != null) {
      _transformBaseline = null;
      _pushUndo(pending);
    }
    if (_undoStack.isEmpty) return;

    _editRevision++;
    _redoStack.add(_takeSnapshot());
    _applySnapshot(_undoStack.removeLast());
    _lastSnapshotAt = null;
    notifyListeners();
  }

  void redo() {
    if (_redoStack.isEmpty) return;

    _editRevision++;
    _undoStack.add(_takeSnapshot());
    _applySnapshot(_redoStack.removeLast());
    _lastSnapshotAt = null;
    notifyListeners();
  }

  bool _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    SubscriptionRefresh.instance.removeListener(_onSubscriptionChanged);
    musicPositionNotifier.dispose();
    musicDurationNotifier.dispose();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  Future<void> fetchFreePikAssets(String query) async {
    final normalized = query.trim();

    if (normalized.isEmpty || _isDisposed) {
      return;
    }

    final requestId = (_elementCategoryRequestIds['__generic__'] ?? 0) + 1;

    _elementCategoryRequestIds['__generic__'] = requestId;

    if (_isDisposed) return;

    isFreePikLoading = true;
    freePikAssets = <String>[];

    if (!_isDisposed) {
      notifyListeners();
    }

    try {
      final result = await FreePikService.searchAssets(
        normalized,
        page: 1,
        limit: 30,
      ).timeout(const Duration(seconds: 20), onTimeout: () => <String>[]);
      if (_isDisposed ||
          _elementCategoryRequestIds['__generic__'] != requestId) {
        return;
      }

      freePikAssets = result.toSet().toList();
    } catch (e) {
      if (_isDisposed ||
          _elementCategoryRequestIds['__generic__'] != requestId) {
        return;
      }

      freePikAssets = <String>[];
    } finally {
      if (_isDisposed ||
          _elementCategoryRequestIds['__generic__'] != requestId) {
        return;
      }

      isFreePikLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchFreePikStickers(String query) async {
    final normalized = query.trim();

    final requestId = (_elementCategoryRequestIds['__stickers__'] ?? 0) + 1;
    _elementCategoryRequestIds['__stickers__'] = requestId;

    isStickersLoading = true;
    freePikStickers = <String>[];
    notifyListeners();

    try {
      // IMPORTANT:
      // Use the dedicated /api/freepik/stickers endpoint.
      // Do NOT append "stickers" to the search term; that was causing
      // requests such as "stickers stickers".
      final result = await FreePikService.searchStickers(
        term: normalized.isEmpty || normalized == 'stickers'
            ? null
            : normalized,
        page: 1,
        perPage: 30,
      ).timeout(const Duration(seconds: 20), onTimeout: () => <String>[]);

      if (_elementCategoryRequestIds['__stickers__'] == requestId) {
        freePikStickers = result.toSet().toList();
      }
    } catch (e) {
      if (_elementCategoryRequestIds['__stickers__'] == requestId) {
        freePikStickers = <String>[];
      }
    } finally {
      if (_elementCategoryRequestIds['__stickers__'] == requestId) {
        isStickersLoading = false;
        notifyListeners();
      }
    }
  }

  void updateImageContent(String id, String newUrl) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(
        contentUrl: newUrl,
        isLocal: !newUrl.startsWith('http'),
      );
      notifyListeners();
    }
  }

  void updateFontFamily(String itemId, String fontFamily) {
    final index = _items.indexWhere((e) => e.id == itemId);
    if (index == -1) return;

    final safeFont = fontFamily.trim();
    if (safeFont.isEmpty) return;

    if ((_items[index].fontFamily ?? '').trim() == safeFont) {
      return;
    }

    _saveState();

    // Use copyWith so the whole editor item is replaced. This guarantees
    // EditableItemWidget rebuilds immediately and the selected font is also
    // preserved by page/history/export state.
    _items[index] = _items[index].copyWith(fontFamily: safeFont);

    _syncCurrentPage();
    notifyListeners();
  }

  void updateFilter(String itemId, String filterType) {
    final index = items.indexWhere((e) => e.id == itemId);
    if (index != -1) {
      items[index] = items[index].copyWith(filterType: filterType);
      notifyListeners();
    }
  }

  void updateBrightness(String itemId, double value) {
    final index = items.indexWhere((e) => e.id == itemId);
    if (index != -1) {
      items[index] = items[index].copyWith(brightness: value);
      notifyListeners();
    }
  }

  void updateBorderRadius(String itemId, double radius) {
    final index = items.indexWhere((e) => e.id == itemId);
    if (index == -1) return;

    _saveState();
    items[index] = items[index].copyWith(
      borderRadius: radius.clamp(0.0, 500.0),
    );
    notifyListeners();
  }

  void updateImageShape(String id, String shape) {
    final index = items.indexWhere((e) => e.id == id);
    if (index == -1) return;

    _saveState();
    final radius = items[index].borderRadius;
    items[index] = items[index].copyWith(text: shape, borderRadius: radius);
    _syncCurrentPage();
    notifyListeners();
  }

  void updateSize(String id, double width, double height) {
    if (_lockedItems.contains(id)) return;
    final index = items.indexWhere((e) => e.id == id);
    if (index == -1) return;

    _saveState();
    final current = items[index];
    items[index] = current.copyWith(
      width: width.isFinite
          ? width.clamp(20.0, 10000.0).toDouble()
          : current.width,
      height: height.isFinite
          ? height.clamp(20.0, 10000.0).toDouble()
          : current.height,
    );
    notifyListeners();
  }

  /// Updates the editor object's layout dimensions without changing its
  /// scale. This is the resize model used by the interactive selection box:
  /// each handle changes the corresponding width/height and the opposite
  /// edge/corner stays anchored.
  void updateItemSize(
      String id, {
        required double width,
        required double height,
        Offset? position,
      }) {
    if (_lockedItems.contains(id)) return;
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;

    final current = _items[index];
    final safeWidth = width.isFinite
        ? width.clamp(20.0, 10000.0).toDouble()
        : current.width;
    final safeHeight = height.isFinite
        ? height.clamp(20.0, 10000.0).toDouble()
        : current.height;

    _items[index] = current.copyWith(
      width: safeWidth,
      height: safeHeight,
      position: position ?? current.position,
    );
    notifyListeners();
  }

  // ---------------- in-canvas crop (Canva style) ----------------
  String? _cropEditId;
  String? get cropEditItemId => _cropEditId;

  bool beginCropEdit(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1 || _lockedItems.contains(id)) return false;
    if (_clipEditId != null) commitClipEdit();
    _cropEditId = id;
    selectedItemType = 'image';
    selectedItemId = id;
    notifyListeners();
    return true;
  }

  void endCropEdit() {
    if (_cropEditId == null) return;
    _cropEditId = null;
    notifyListeners();
  }

  /// Crop result: new picture + new box (the visible crop keeps its size and
  /// place on the canvas, nothing jumps or stretches).
  void applyImageCrop(
      String id,
      String newImagePath, {
        required Size newSize,
        required Offset newPosition,
      }) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) return;
    _saveState();
    _cropEditId = null;
    _items[index] = _items[index].copyWith(
      contentUrl: newImagePath,
      isLocal: true,
      width: math.max(1.0, newSize.width),
      height: math.max(1.0, newSize.height),
      position: newPosition,
    );
    _syncCurrentPage();
    notifyListeners();
  }

  void updateCroppedImage(String id, String newImagePath) {
    int index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _saveState();
      _items[index] = _items[index].copyWith(
        contentUrl: newImagePath,
        isLocal: true,
      );
      notifyListeners();
    }
  }

  List<PexelsVideoAsset> _pexelsVideoAssets = [];
  List<PexelsVideoAsset> get pexelsVideoAssets => _pexelsVideoAssets;

  // Kept for existing callers.
  List<String> get freePikVideos =>
      _pexelsVideoAssets.map((e) => e.videoUrl).toList();

  final bool _isVideoLoading = false;
  bool get isVideoLoading => _isVideoLoading;

  bool _isVideosLoading = false;
  bool get isVideosLoading => _isVideosLoading;

  // Media -> Videos keeps its own state so it never conflicts with the
  // Background -> Videos results.
  List<PexelsVideoAsset> mediaVideoAssets = [];
  bool isMediaVideosLoading = false;
  String _mediaVideosQuery = '';
  String get mediaVideosQuery => _mediaVideosQuery;
  int _mediaVideosRequestId = 0;

  Future<void> fetchMediaVideos(String query) async {
    final normalized = query.trim();
    final requestId = ++_mediaVideosRequestId;

    _mediaVideosQuery = normalized;
    isMediaVideosLoading = true;
    mediaVideoAssets = <PexelsVideoAsset>[];
    notifyListeners();

    try {
      final result =
      await FreePikService.searchPexelsVideoAssets(
        normalized,
        page: 1,
        limit: 24,
      ).timeout(
        const Duration(seconds: 20),
        onTimeout: () => <PexelsVideoAsset>[],
      );

      if (requestId == _mediaVideosRequestId) {
        final seen = <String>{};
        mediaVideoAssets = result
            .where((a) => a.videoUrl.trim().isNotEmpty && seen.add(a.videoUrl))
            .toList();
      }
    } catch (e) {
      if (requestId == _mediaVideosRequestId) {
        mediaVideoAssets = <PexelsVideoAsset>[];
      }
    } finally {
      if (requestId == _mediaVideosRequestId) {
        isMediaVideosLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> fetchFreePikVideos(String query) async {
    if (_isVideosLoading) return;

    _isVideosLoading = true;
    notifyListeners();

    try {
      final searchQuery = query.trim().isEmpty ? "background" : query.trim();

      _pexelsVideoAssets =
      await FreePikService.searchPexelsVideoAssets(
        searchQuery,
        page: 1,
        limit: 24,
      ).timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          return <PexelsVideoAsset>[];
        },
      );
    } catch (e, stackTrace) {
      _pexelsVideoAssets = [];
    } finally {
      _isVideosLoading = false;
      notifyListeners();
    }
  }

  void setBackgroundImage(
      String imageUrl, {
        double canvasWidth = 1080.0,
        double canvasHeight = 1080.0,
        double? sourceWidth,
        double? sourceHeight,
      }) {
    _saveState();
    _removeBackgroundLayers();
    _backgroundColor = Colors.transparent;
    // A newly selected background must replace the template's original root paint too.
    _importedBackgroundGradient = null;
    _importedBackgroundGradientRaw = null;
    _hasImportedRootBackground = false;

    final bgId = 'bg_${DateTime.now().millisecondsSinceEpoch}';
    // Backgrounds are always anchored to the CURRENT editor canvas.
    // The source bitmap is rendered with BoxFit.cover, so every background
    // fills the full 1080x1350 default canvas (or the API template size).
    _items.insert(
      0,
      EditorItem(
        id: bgId,
        type: 'image',
        position: Offset.zero,
        width: canvasWidth,
        height: canvasHeight,
        scale: 1.0,
        contentUrl: imageUrl,
        isLocal: !imageUrl.startsWith('http'),
      ),
    );

    selectedItemType = 'image';
    selectedItemId = bgId;
    _syncCurrentPage();
    notifyListeners();
  }

  void setBackgroundVideo(
      String videoUrl, {
        double canvasWidth = 1080.0,
        double canvasHeight = 1080.0,
        double? sourceWidth,
        double? sourceHeight,
      }) {
    _saveState();
    _removeBackgroundLayers();
    _backgroundColor = Colors.transparent;
    // A newly selected background must replace the template's original root paint too.
    _importedBackgroundGradient = null;
    _importedBackgroundGradientRaw = null;
    _hasImportedRootBackground = false;

    final bgId = 'bg_video_${DateTime.now().millisecondsSinceEpoch}';
    final sw = (sourceWidth != null && sourceWidth.isFinite && sourceWidth > 0)
        ? sourceWidth
        : canvasWidth;
    final sh =
    (sourceHeight != null && sourceHeight.isFinite && sourceHeight > 0)
        ? sourceHeight
        : canvasHeight;

    final coverScale = math.max(canvasWidth / sw, canvasHeight / sh);
    final safeScale = coverScale.isFinite && coverScale > 0 ? coverScale : 1.0;
    final renderedWidth = sw * safeScale;
    final renderedHeight = sh * safeScale;
    final left = (canvasWidth - renderedWidth) / 2.0;
    final top = (canvasHeight - renderedHeight) / 2.0;

    _items.insert(
      0,
      EditorItem(
        id: bgId,
        type: 'video',
        position: Offset(left, top),
        width: sw,
        height: sh,
        scale: safeScale,
        contentUrl: videoUrl,
        isLocal: !videoUrl.startsWith('http'),
      ),
    );

    selectedItemType = 'video';
    selectedItemId = bgId;
    _syncCurrentPage();
    notifyListeners();
  }

  Color get backgroundColor => _backgroundColor;

  String? get backgroundImageUrl {
    final bgItem = _items.firstWhere(
          (item) =>
      item.position.dx == 0 &&
          item.position.dy == 0 &&
          item.type == 'image',
      orElse: () => EditorItem(id: '', type: '', position: Offset.zero),
    );
    return bgItem.contentUrl;
  }

  String? get backgroundVideoUrl {
    final bgItem = _items.firstWhere(
          (item) =>
      item.position.dx == 0 &&
          item.position.dy == 0 &&
          item.type == 'video',
      orElse: () => EditorItem(id: '', type: '', position: Offset.zero),
    );
    return bgItem.contentUrl;
  }

  void replaceBackgroundImage(
      String imageUrl,
      String selectedItemIdToRemove, {
        double canvasWidth = 1080.0,
        double canvasHeight = 1350.0,
        double? sourceWidth,
        double? sourceHeight,
      }) {
    _saveState();
    _removeBackgroundLayers();
    _items.removeWhere((item) => item.id == selectedItemIdToRemove);
    _backgroundColor = Colors.transparent;
    // A newly selected background must replace the template's original root paint too.
    _importedBackgroundGradient = null;
    _importedBackgroundGradientRaw = null;
    _hasImportedRootBackground = false;

    final bgId = 'bg_${DateTime.now().millisecondsSinceEpoch}';
    // Keep the background layer exactly the current canvas size.
    // The renderer uses BoxFit.cover, so sourceWidth/sourceHeight never
    // shrink the background layer itself.
    _items.insert(
      0,
      EditorItem(
        id: bgId,
        type: 'image',
        position: Offset.zero,
        width: canvasWidth,
        height: canvasHeight,
        scale: 1.0,
        rotation: 0.0,
        contentUrl: imageUrl,
        isLocal: !imageUrl.startsWith('http'),
      ),
    );

    selectedItemType = 'image';
    selectedItemId = bgId;
    _syncCurrentPage();
    notifyListeners();
  }

  final Map<String, double> _imageFilterIntensity = {};
  final Map<String, double> _imageTint = {};
  final Map<String, double> _imageBlur = {};

  // Solid recolour of an image (used by shapes added from the Shapes panel,
  // which are flat single-colour PNGs). null = original colours.
  final Map<String, Color> _imageFill = {};
  Color? imageFill(String id) => _imageFill[id];

  void updateImageFill(String id, Color? color) {
    if (!_items.any((e) => e.id == id)) return;
    _saveState();
    if (color == null) {
      _imageFill.remove(id);
    } else {
      _imageFill[id] = color;
    }
    _syncCurrentPage();
    notifyListeners();
  }

  double imageFilterIntensity(String id) => _imageFilterIntensity[id] ?? 1.0;
  double imageTint(String id) => _imageTint[id] ?? 0.0;
  double imageBlur(String id) => _imageBlur[id] ?? 0.0;

  void updateImageFilterIntensity(String id, double value) {
    _saveState();
    _imageFilterIntensity[id] = value.clamp(0.0, 1.0);
    _syncCurrentPage();
    notifyListeners();
  }

  void updateImageTint(String id, double value) {
    _saveState();
    _imageTint[id] = value.clamp(-100.0, 100.0);
    _syncCurrentPage();
    notifyListeners();
  }

  void updateImageBlur(String id, double value) {
    _saveState();
    _imageBlur[id] = value.clamp(0.0, 20.0);
    _syncCurrentPage();
    notifyListeners();
  }

  final Map<String, bool> _imageFlipX = {};
  final Map<String, bool> _imageFlipY = {};

  bool isImageFlippedX(String id) => _imageFlipX[id] ?? false;
  bool isImageFlippedY(String id) => _imageFlipY[id] ?? false;

  void flipImageHorizontal(String id) {
    if (id.isEmpty) return;
    _saveState();
    // The renderer uses templateFlipX/FlipY for both API and user-added
    // images. Toggle the same state used by the actual paint layer.
    _templateFlipX[id] = !(_templateFlipX[id] ?? false);
    _imageFlipX[id] = _templateFlipX[id]!;
    _syncCurrentPage();
    notifyListeners();
  }

  void flipImageVertical(String id) {
    if (id.isEmpty) return;
    _saveState();
    // Keep vertical flip in the same state consumed by the renderer.
    _templateFlipY[id] = !(_templateFlipY[id] ?? false);
    _imageFlipY[id] = _templateFlipY[id]!;
    _syncCurrentPage();
    notifyListeners();
  }

  bool _isTemplateBackgroundObject(
      Map<String, dynamic> json, {
        double? canvasWidth,
        double? canvasHeight,
        bool tolerant = false,
      }) {
    final type = json['type']?.toString().toLowerCase().trim();
    if (type != 'image') return false;

    final left = _toDouble(json['left']) ?? 0.0;
    final top = _toDouble(json['top']) ?? 0.0;
    final width = _toDouble(json['width']) ?? 0.0;
    final height = _toDouble(json['height']) ?? 0.0;
    final scaleX = (_toDouble(json['scaleX']) ?? 1.0).abs();
    final scaleY = (_toDouble(json['scaleY']) ?? 1.0).abs();

    if (width <= 0 || height <= 0) return false;

    final cw = (canvasWidth != null && canvasWidth > 0)
        ? canvasWidth
        : this.canvasWidth;
    final ch = (canvasHeight != null && canvasHeight > 0)
        ? canvasHeight
        : this.canvasHeight;

    final renderedWidth = width * scaleX;
    final renderedHeight = height * scaleY;

    final originTolerance = tolerant ? 12.0 : 2.0;
    final coverageRatio = tolerant ? 0.82 : 0.995;

    final atOrigin =
        left.abs() <= originTolerance && top.abs() <= originTolerance;

    final coversCanvas =
        renderedWidth >= cw * coverageRatio &&
            renderedHeight >= ch * coverageRatio;

    return atOrigin && coversCanvas;
  }
  /// True when [item] is an unrotated picture that fills the whole page
  /// (it may overflow the edges equally, like a "cover" fit).
  bool _fillsPage(EditorItem item) {
    if (item.type != 'image' || item.rotation.abs() > 0.01) return false;
    const slack = 12.0;
    final w = item.width * item.scale;
    final h = item.height * item.scale;
    final left = item.position.dx;
    final top = item.position.dy;
    final right = left + w - canvasWidth;
    final bottom = top + h - canvasHeight;

    final covers =
        left <= slack && top <= slack && right >= -slack && bottom >= -slack;
    // Off-centre pictures are a design choice, not a page background.
    final centred =
        (left + right).abs() <= slack * 2 && (top + bottom).abs() <= slack * 2;
    return covers && centred;
  }

  bool isCanvasBackgroundItem(EditorItem item) {
    return _isBackgroundLayer(item);
  }

  /// Fabric colour string -> Color (used by the gradient painter).
  Color? parseColor(dynamic value) => _parseColor(value);

  /// Full-page Rect with a gradient fill (web template background).
  bool isPageGradientRect(EditorItem item) {
    if (item.type != 'shape' || item.id == null) return false;
    final raw = _templateRawObjects[item.id];
    if (raw == null || raw['fill'] is! Map) return false;
    if ((raw['type'] ?? '').toString().toLowerCase() != 'rect') return false;

    return item.rotation.abs() < 0.01 &&
        item.position.dx.abs() <= 12 &&
        item.position.dy.abs() <= 12 &&
        item.width * item.scale >= canvasWidth * 0.95 &&
        item.height * item.scale >= canvasHeight * 0.95;
  }

  bool _isBackgroundLayer(EditorItem item) {
    final isBackgroundType =
        item.type == 'image' || item.type == 'video' || item.type == 'shape';

    if (!isBackgroundType) return false;

    // The user detached this picture from the canvas background.
    if (item.id != null && _detachedBackgroundIds.contains(item.id)) {
      return false;
    }

    // API/Fabric background IDs are explicitly tracked while importing the
    // template. This is the important path for replacing API backgrounds.
    // Old autosaved projects may carry the flag on SEVERAL big layers (older
    // import marked every canvas-sized image). Only the lowest tracked layer is
    // the real background; the rest are normal selectable items.
    if (item.id != null && _templateBackgroundIds.contains(item.id)) {
      for (final e in _items) {
        if (e.id != null &&
            _templateBackgroundIds.contains(e.id) &&
            (e.type == 'image' || e.type == 'video' || e.type == 'shape')) {
          return e.id == item.id;
        }
      }
      return true;
    }

    // bg_ IDs are stable for backgrounds created by the editor.
    if (item.id?.startsWith('bg_') == true) {
      return true;
    }

    // Anything else (including canvas-sized template images) is a normal,
    // selectable layer.
    return false;
  }

  void _removeBackgroundLayers() {
    final removedIds = _items
        .where((e) => _isBackgroundLayer(e) || isPageGradientRect(e))
        .map((e) => e.id)
        .whereType<String>()
        .toList();
    _items.removeWhere((e) => removedIds.contains(e.id));
    _items.removeWhere(_isBackgroundLayer);
    // Forget stale template-background ids so they can never match again.
    _templateBackgroundIds.removeAll(removedIds);
  }

  void setBackgroundColor(Color color) {
    _saveState();

    // A color background replaces any image/video background.
    _removeBackgroundLayers();
    // The selected solid color replaces any imported template background/gradient.
    _importedBackgroundGradient = null;
    _importedBackgroundGradientRaw = null;
    _hasImportedRootBackground = false;
    _backgroundColor = color;
    selectedItemId = null;
    selectedItemType = null;
    selectedFrameUrl = null;

    // Keep the current page state in sync immediately.
    _syncCurrentPage();
    notifyListeners();
  }

  /// Gradient page background (Background sheet -> GRADIENTS).
  void setBackgroundGradient({
    required List<Color> colors,
    List<double>? stops,
    bool radial = false,
    double angle = 90,
  }) {
    if (colors.length < 2) return;

    final offsets = stops != null && stops.length == colors.length
        ? stops
        : List<double>.generate(colors.length, (i) => i / (colors.length - 1));
    final end = _angleAlignment(angle);

    // Fabric style map, so export / project save / reload keep working.
    final raw = <String, dynamic>{
      'type': radial ? 'radial' : 'linear',
      'gradientUnits': 'percentage',
      'angle': angle,
      'coords': radial
          ? {'x1': 0.5, 'y1': 0.5, 'r1': 0, 'x2': 0.5, 'y2': 0.5, 'r2': 0.5}
          : {
        'x1': (1 - end.x) / 2,
        'y1': (1 - end.y) / 2,
        'x2': (1 + end.x) / 2,
        'y2': (1 + end.y) / 2,
      },
      'colorStops': [
        for (var i = 0; i < colors.length; i++)
          {
            'offset': offsets[i],
            'color':
            'rgba(${(colors[i].r * 255).round()},'
                '${(colors[i].g * 255).round()},'
                '${(colors[i].b * 255).round()},'
                '${colors[i].a.toStringAsFixed(3)})',
          },
      ],
    };
    final gradient = _parseGradient(raw);
    if (gradient == null) return;

    _saveState();
    _removeBackgroundLayers();
    _importedBackgroundGradient = gradient;
    _importedBackgroundGradientRaw = raw;
    _hasImportedRootBackground = true;
    _backgroundColor = Colors.transparent;
    selectedItemId = null;
    selectedItemType = null;
    selectedFrameUrl = null;

    _syncCurrentPage();
    notifyListeners();
  }

  // ========================= PAGE MANAGEMENT =========================
  final List<List<EditorItem>> _pages = [];
  int _currentPageIndex = 0;

  int get pageCount => _pages.isEmpty ? 1 : _pages.length;

  /// Items of EVERY page (the open page uses the live list). Used to
  /// preload all pictures before the editor is shown.
  List<EditorItem> get allPageItems {
    if (_pages.isEmpty) return List<EditorItem>.of(_items);
    final out = <EditorItem>[];
    for (var i = 0; i < _pages.length; i++) {
      out.addAll(i == _currentPageIndex ? _items : _pages[i]);
    }
    return out;
  }
  int get currentPageIndex => _currentPageIndex;

  // ============================================================
  // EDITOR -> FRAMES SHEET
  // Same static / animated frames API flow as BusinessProfileProvider
  // (loadFrames / updateFrameTab / selectedFrames), kept here so the editor
  // reads the very same frames as the profile screen.
  // ============================================================

  final BusinessProfileRepository _framesRepository =
      BusinessProfileRepository.instance;

  List<FramesList> _staticFrames = [];
  List<FramesList> _animatedFrames = [];

  bool _isFramesLoading = false;
  String? _framesError;
  int _selectedFrameTab = 0;

  bool get isFramesLoading => _isFramesLoading;
  String? get framesError => _framesError;
  int get selectedFrameTab => _selectedFrameTab;

  List<FramesList> get staticFrames => _staticFrames;
  List<FramesList> get animatedFrames => _animatedFrames;

  List<FramesList> get selectedFrames =>
      _selectedFrameTab == 0 ? _staticFrames : _animatedFrames;

  Future<void> loadFrames(String type) async {
    _isFramesLoading = true;
    _framesError = null;
    notifyListeners();

    try {
      final result = await _framesRepository.frames(type);

      final framesData = result.data;

      if (framesData != null && framesData.success == true) {
        if (type == 'static') {
          _staticFrames = framesData.data;
        } else if (type == 'animated') {
          _animatedFrames = framesData.data;
        }
      } else {
        _framesError = 'Unable to load $type frames';
      }
    } catch (e, stackTrace) {
      _framesError = 'Failed to load frames';
      debugPrint('Frames API error: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isFramesLoading = false;
      notifyListeners();
    }
  }

  void updateFrameTab(int index) {
    _selectedFrameTab = index;
    notifyListeners();

    if (index == 0) {
      if (_staticFrames.isEmpty) {
        loadFrames('static');
      }
    } else {
      if (_animatedFrames.isEmpty) {
        loadFrames('animated');
      }
    }
  }

  // ============================================================
  // EDITOR -> TEMPLATES SHEET
  // Same API flow as HomeScreenProvider (categories -> templates by
  // category), kept here so the editor does not have to create a whole
  // HomeScreenProvider just to list templates.
  // ============================================================

  List<TemplateCategories> _editorTemplateCategories = [];
  bool _isLoadingEditorTemplateCategories = false;
  String? _editorTemplateCategoryError;
  int selectedEditorTemplateCategoryIndex = 0;

  /// Key = category slug. Value = GET /templates?category=<slug>
  final Map<String, List<TemplateModel>> _editorTemplatesByCategory = {};
  final Map<String, bool> _editorTemplateLoadingByCategory = {};
  final Map<String, String?> _editorTemplateErrorByCategory = {};

  List<TemplateCategories> get editorTemplateCategories =>
      _editorTemplateCategories;
  bool get isLoadingEditorTemplateCategories =>
      _isLoadingEditorTemplateCategories;
  String? get editorTemplateCategoryError => _editorTemplateCategoryError;

  bool isEditorTemplateLoading(String slug) =>
      _editorTemplateLoadingByCategory[slug] ?? false;

  String? editorTemplateError(String slug) =>
      _editorTemplateErrorByCategory[slug];

  List<TemplateModel> editorTemplatesForCategory(String slug) =>
      _editorTemplatesByCategory[slug] ?? const <TemplateModel>[];

  /// Flat chip row: every top-level category first, then every child
  /// category (Birthday, Wedding, Bible Verses ...), all from the API.
  List<EditorTemplateChip> _editorTemplateChips = [];
  List<EditorTemplateChip> get editorTemplateChips => _editorTemplateChips;

  void _rebuildEditorTemplateChips() {
    final chips = <EditorTemplateChip>[];
    final seen = <String>{};

    for (final category in _editorTemplateCategories) {
      final slug = category.slug?.trim() ?? '';
      final name = category.name?.trim() ?? '';
      if (slug.isEmpty || name.isEmpty || !seen.add(slug)) {
        debugPrint('[EditorTemplates] chip skipped: "$name" slug="$slug"');
        continue;
      }
      chips.add(
        EditorTemplateChip(
          name: name,
          slug: slug,
          childSlugs: category.children
              .map((c) => c.slug?.trim() ?? '')
              .where((e) => e.isNotEmpty)
              .toList(),
        ),
      );
    }

    for (final category in _editorTemplateCategories) {
      for (final child in category.children) {
        final slug = child.slug?.trim() ?? '';
        final name = child.name?.trim() ?? '';
        if (slug.isEmpty || name.isEmpty || !seen.add(slug)) continue;
        chips.add(EditorTemplateChip(name: name, slug: slug));
      }
    }

    _editorTemplateChips = chips;
  }

  EditorTemplateChip? get _selectedEditorChip {
    if (_editorTemplateChips.isEmpty) return null;
    final i = selectedEditorTemplateCategoryIndex
        .clamp(0, _editorTemplateChips.length - 1)
        .toInt();
    return _editorTemplateChips[i];
  }

  /// Templates of the selected chip. A parent chip with no templates of its
  /// own falls back to its children's templates.
  List<TemplateModel> get editorSelectedCategoryTemplates {
    final chip = _selectedEditorChip;
    if (chip == null) return const <TemplateModel>[];
    final own = editorTemplatesForCategory(chip.slug);
    if (own.isNotEmpty || chip.childSlugs.isEmpty) return own;
    return <TemplateModel>[
      for (final slug in chip.childSlugs) ...editorTemplatesForCategory(slug),
    ];
  }

  /// First error of the selected chip (or of its children), for the UI.
  String? get editorSelectedCategoryError {
    final chip = _selectedEditorChip;
    if (chip == null) return null;
    final own = editorTemplateError(chip.slug);
    if (own != null) return own;
    for (final s in chip.childSlugs) {
      final e = editorTemplateError(s);
      if (e != null) return e;
    }
    return null;
  }

  Future<void> retrySelectedEditorCategory() async {
    final chip = _selectedEditorChip;
    if (chip == null) return;
    await fetchEditorTemplatesByCategory(chip.slug, force: true);
    if (editorTemplatesForCategory(chip.slug).isEmpty &&
        chip.childSlugs.isNotEmpty) {
      await Future.wait(
        chip.childSlugs
            .map((s) => fetchEditorTemplatesByCategory(s, force: true)),
      );
    }
  }

  bool get isEditorSelectedCategoryLoading {
    final chip = _selectedEditorChip;
    if (chip == null) return false;
    if (isEditorTemplateLoading(chip.slug)) return true;
    return editorTemplatesForCategory(chip.slug).isEmpty &&
        chip.childSlugs.any(isEditorTemplateLoading);
  }

  Future<void> fetchEditorTemplateCategories({bool force = false}) async {
    if (_isLoadingEditorTemplateCategories) return;
    if (_editorTemplateCategories.isNotEmpty && !force) return;

    _isLoadingEditorTemplateCategories = true;
    _editorTemplateCategoryError = null;
    notifyListeners();

    try {
      final result = await HomeRepository.instance.templateCategory();

      if (result.isSuccess && result.data != null) {
        final response = result.data!;

        if (response.success == true) {
          final homepageCategories = response.data ?? [];

          final treeResult = await HomeRepository.instance
              .templateCategoryTree();

          if (treeResult.isSuccess && treeResult.data?.success == true) {
            final treeCategories = treeResult.data?.data ?? [];

            final treeBySlug = <String, dynamic>{};
            final treeByName = <String, dynamic>{};

            for (final treeCategory in treeCategories) {
              final slug = treeCategory.slug?.trim().toLowerCase() ?? '';
              final name = treeCategory.name?.trim().toLowerCase() ?? '';

              if (slug.isNotEmpty) treeBySlug[slug] = treeCategory;
              if (name.isNotEmpty) treeByName[name] = treeCategory;
            }

            final enrichedHomepage = homepageCategories.map((category) {
              final slug = category.slug?.trim().toLowerCase() ?? '';
              final name = category.name?.trim().toLowerCase() ?? '';

              final treeCategory =
                  (slug.isNotEmpty ? treeBySlug[slug] : null) ??
                      (name.isNotEmpty ? treeByName[name] : null);

              if (treeCategory != null && treeCategory.children.isNotEmpty) {
                return category.copyWith(children: treeCategory.children);
              }
              return category;
            }).toList();

            // The homepage list does not contain every category (Festival,
            // Templates ... are missing), but the web shows them. Use the
            // category TREE order as the base (like web) and keep the
            // homepage version of a category when it exists; any
            // homepage-only category goes at the end.
            final homeBySlug = <String, TemplateCategories>{
              for (final c in enrichedHomepage)
                if ((c.slug?.trim().toLowerCase() ?? '').isNotEmpty)
                  c.slug!.trim().toLowerCase(): c,
            };
            final merged = <TemplateCategories>[];
            final used = <String>{};
            for (final t in treeCategories) {
              final s = t.slug?.trim().toLowerCase() ?? '';
              if (s.isEmpty || !used.add(s)) continue;
              final fromHome = homeBySlug[s];
              if (fromHome != null) {
                merged.add(fromHome);
              } else if (t is TemplateCategories) {
                merged.add(t);
              }
            }
            for (final c in enrichedHomepage) {
              final s = c.slug?.trim().toLowerCase() ?? '';
              if (s.isNotEmpty && used.add(s)) merged.add(c);
            }
            _editorTemplateCategories = merged;
            debugPrint(
              '[EditorTemplates] homepage=${homepageCategories.map((c) => "${c.name}|${c.slug}").toList()}',
            );
            debugPrint(
              '[EditorTemplates] tree=${treeCategories.map((c) => "${c.name}|${c.slug}").toList()}',
            );
          } else {
            // Keep the homepage categories even if the tree request fails.
            _editorTemplateCategories = homepageCategories;
          }

          _editorTemplateCategoryError = null;
        } else {
          _editorTemplateCategoryError = 'Failed to load categories';
        }
      } else {
        _editorTemplateCategoryError =
            result.error?.message ?? 'Network Error Occurred';
      }
    } catch (e) {
      _editorTemplateCategoryError = e.toString();
    } finally {
      _rebuildEditorTemplateChips();
      _isLoadingEditorTemplateCategories = false;
      notifyListeners();
    }

    // First chip is selected by default -> load its templates.
    if (_editorTemplateChips.isNotEmpty) {
      await selectEditorTemplateCategory(
        selectedEditorTemplateCategoryIndex
            .clamp(0, _editorTemplateChips.length - 1)
            .toInt(),
      );
    }
  }

  Future<void> selectEditorTemplateCategory(int index) async {
    if (index < 0 || index >= _editorTemplateChips.length) return;

    selectedEditorTemplateCategoryIndex = index;
    notifyListeners();

    final chip = _editorTemplateChips[index];
    await fetchEditorTemplatesByCategory(chip.slug);

    // Parent chip with nothing of its own -> load its children instead.
    if (editorTemplatesForCategory(chip.slug).isEmpty &&
        chip.childSlugs.isNotEmpty) {
      await Future.wait(chip.childSlugs.map(fetchEditorTemplatesByCategory));
    }
  }

  /// Only the "Business Templates" category needs the industry.
  /// Every other category is loaded with the category alone.
  bool _isBusinessTemplatesCategory(String slug) {
    final s = slug.trim().toLowerCase();

    for (final chip in _editorTemplateChips) {
      if (chip.slug.trim().toLowerCase() != s) continue;
      final n = chip.name.trim().toLowerCase();
      return n == 'business templates' || s == 'business-templates';
    }
    return s == 'business-templates';
  }

  Future<void> fetchEditorTemplatesByCategory(
      String slug, {
        bool force = false,
      }) async {
    final categorySlug = slug.trim();
    if (categorySlug.isEmpty) return;
    if (_editorTemplateLoadingByCategory[categorySlug] == true) return;
    if (!force && _editorTemplatesByCategory.containsKey(categorySlug)) return;

    _editorTemplateLoadingByCategory[categorySlug] = true;
    _editorTemplateErrorByCategory[categorySlug] = null;
    notifyListeners();

    try {
      // Industry only for "Business Templates"; others: category only.
      final industry = _isBusinessTemplatesCategory(categorySlug)
          ? (provider.business?.businessCategory?.parent?.slug?.trim() ?? '')
          : '';

      final result = await HomeRepository.instance.templatesByCategory(
        categorySlug,
        industry,
      );

      if (result.isSuccess && result.data != null) {
        final response = result.data!;

        if (response.success == true) {
          _editorTemplatesByCategory[categorySlug] = response.data;
          debugPrint(
            '[EditorTemplates] "$categorySlug" (industry="$industry") -> '
                '${response.data.length} templates',
          );
        } else {
          // Do NOT cache a failure as an empty list (it was never retried).
          _editorTemplatesByCategory.remove(categorySlug);
          _editorTemplateErrorByCategory[categorySlug] =
          'Failed to load templates';
          debugPrint('[EditorTemplates] "$categorySlug" success=false');
        }
      } else {
        _editorTemplatesByCategory.remove(categorySlug);
        _editorTemplateErrorByCategory[categorySlug] =
            result.error?.message ?? 'Network Error Occurred';
        debugPrint(
          '[EditorTemplates] "$categorySlug" failed: '
              '${_editorTemplateErrorByCategory[categorySlug]}',
        );
      }
    } catch (e, st) {
      _editorTemplatesByCategory.remove(categorySlug);
      _editorTemplateErrorByCategory[categorySlug] = e.toString();
      debugPrint('[EditorTemplates] "$categorySlug" exception: $e\n$st');
    } finally {
      _editorTemplateLoadingByCategory[categorySlug] = false;
      notifyListeners();
    }
  }

  // ---- per-page meta (stable id + name), kept parallel to _pages ----
  final List<String> _pageIds = [];
  final List<String> _pageNames = [];
  int _pageIdSeq = 0;

  String _nextPageName() {
    var k = _pageNames.length + 1;
    while (_pageNames.contains('Page $k')) {
      k++;
    }
    return 'Page $k';
  }

  void _ensurePageMeta() {
    final n = _pages.isEmpty ? 1 : _pages.length;
    while (_pageIds.length < n) {
      _pageIds.add(
        'pg_${DateTime.now().microsecondsSinceEpoch}_${_pageIdSeq++}',
      );
    }
    while (_pageNames.length < n) {
      _pageNames.add(_nextPageName());
    }
    if (_pageIds.length > n) _pageIds.removeRange(n, _pageIds.length);
    if (_pageNames.length > n) _pageNames.removeRange(n, _pageNames.length);
  }

  // ---- hidden pages (saved with the project) ----
  final Set<String> _hiddenPageIds = <String>{};

  bool isPageHidden(String pageId) => _hiddenPageIds.contains(pageId);

  void togglePageHidden(String pageId) {
    if (!_hiddenPageIds.remove(pageId)) _hiddenPageIds.add(pageId);
    _editRevision++;
    notifyListeners();
  }

  /// Stable id of a page (survives reordering). Used to cache thumbnails.
  String pageIdAt(int index) {
    _ensurePageMeta();
    return _pageIds[index.clamp(0, _pageIds.length - 1).toInt()];
  }

  String pageNameAt(int index) {
    _ensurePageMeta();
    return _pageNames[index.clamp(0, _pageNames.length - 1).toInt()];
  }

  /// Drag & drop ordering (ReorderableListView semantics for [newIndex]).
  void reorderPage(int oldIndex, int newIndex) {
    if (pageCount < 2) return;
    _syncCurrentPage();
    _ensurePageMeta();
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex < 0 ||
        oldIndex >= _pages.length ||
        newIndex < 0 ||
        newIndex >= _pages.length ||
        oldIndex == newIndex) {
      return;
    }
    final openId = _pageIds[_currentPageIndex];
    final page = _pages.removeAt(oldIndex);
    _pages.insert(newIndex, page);
    final id = _pageIds.removeAt(oldIndex);
    _pageIds.insert(newIndex, id);
    final name = _pageNames.removeAt(oldIndex);
    _pageNames.insert(newIndex, name);
    // The open page stays open, only its position in the list changes.
    _currentPageIndex = _pageIds.indexOf(openId);
    _editRevision++;
    notifyListeners();
  }

  void _syncCurrentPage() {
    if (_pages.isEmpty) {
      _pages.add(_items.map((e) => e.copyWith()).toList());
      _currentPageIndex = 0;
      return;
    }
    _pages[_currentPageIndex] = _items.map((e) => e.copyWith()).toList();
  }

  void addPage({bool duplicateCurrent = false}) {
    _syncCurrentPage();
    _resetHistory(); // the new page starts with a clean undo history
    _ensurePageMeta();
    final sourceName = _pageNames[_currentPageIndex];
    final source = duplicateCurrent
        ? _items
        .map(
          (e) => e.copyWith(
        id: '${DateTime.now().microsecondsSinceEpoch}_${e.id}',
      ),
    )
        .toList()
        : <EditorItem>[];
    _pages.add(source);
    _currentPageIndex = _pages.length - 1;
    _ensurePageMeta();
    if (duplicateCurrent) {
      _pageNames[_currentPageIndex] = '$sourceName copy';
    }
    _items
      ..clear()
      ..addAll(source.map((e) => e.copyWith()));
    clearSelection();
    notifyListeners();
  }

  void duplicateCurrentPage() => addPage(duplicateCurrent: true);

  /// Copies everything that is stored per item id (text spacing, fills,
  /// outline, raw template shape data ...) from [oldId] to [newId], so a
  /// duplicated page looks exactly like the source page.
  void _cloneItemMeta(String oldId, String newId) {
    void c<T>(Map<String, T> m) {
      final v = m[oldId];
      if (v != null) m[newId] = v;
    }

    void cs(Set<String> set) {
      if (set.contains(oldId)) set.add(newId);
    }

    c(_imageMaskUrls);
    c(_imageMaskNames);
    c(_imageMaskOffsets);
    c(_imageMaskScales);
    c(_maskPlaceholders);
    c(_outlineStyles);
    c(_outlineJoins);
    c(_itemAnimations);
    c(_textEffects);
    c(_templateFlipX);
    c(_templateFlipY);
    c(_textLetterSpacing);
    c(_textLineSpacing);
    c(_textAlignment);
    c(_textWeight);
    c(_textStyle);
    c(_textUnderline);
    c(_textStrike);
    c(_imageFilterIntensity);
    c(_imageTint);
    c(_imageBlur);
    c(_imageFill);
    c(_imageFlipX);
    c(_imageFlipY);
    cs(_lockedItems);
    cs(_templateBackgroundIds);
    cs(_shapeImageIds);
    cs(_textWrap);
    final raw = _templateRawObjects[oldId];
    if (raw != null) {
      _templateRawObjects[newId] = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(raw)) as Map,
      );
    }
    final clipWindow = _clipWindows[oldId];
    if (clipWindow != null) {
      _clipWindows[newId] = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(clipWindow)) as Map,
      );
    }
  }

  /// Duplicates the page at [index] (any page, not only the open one).
  /// The copy is placed right after the source and becomes the open page.
  void duplicatePageAt(int index) {
    _syncCurrentPage();
    _ensurePageMeta();
    if (index < 0 || index >= _pages.length) return;
    _resetHistory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final sourceName = _pageNames[index];
    final source = _pages[index];
    final copied = <EditorItem>[];
    for (var i = 0; i < source.length; i++) {
      final e = source[i];
      final oldId = e.id;
      final newId = '${stamp}_${i}_${oldId ?? ''}';
      copied.add(e.copyWith(id: newId));
      if (oldId != null) _cloneItemMeta(oldId, newId);
    }
    final at = index + 1;
    _pages.insert(at, copied);
    final newPageId = 'pg_${stamp}_${_pageIdSeq++}';
    if (_hiddenPageIds.contains(_pageIds[index])) {
      _hiddenPageIds.add(newPageId);
    }
    _pageIds.insert(at, newPageId);
    _pageNames.insert(at, '$sourceName copy');
    _currentPageIndex = at;
    _items
      ..clear()
      ..addAll(copied.map((e) => e.copyWith()));
    clearSelection();
    notifyListeners();
  }

  /// Deletes the page at [index] (any page, not only the open one).
  void deletePageAt(int index) {
    _syncCurrentPage();
    _ensurePageMeta();
    if (index < 0 || index >= _pages.length) return;
    if (_pages.length <= 1) {
      deleteCurrentPage();
      return;
    }
    _resetHistory();
    final wasOpen = index == _currentPageIndex;
    _hiddenPageIds.remove(_pageIds.removeAt(index));
    _pageNames.removeAt(index);
    _pages.removeAt(index);
    if (index < _currentPageIndex) {
      _currentPageIndex -= 1; // the open page just moved one slot up
    } else if (wasOpen) {
      if (_currentPageIndex >= _pages.length) {
        _currentPageIndex = _pages.length - 1;
      }
      _items
        ..clear()
        ..addAll(_pages[_currentPageIndex].map((e) => e.copyWith()));
    }
    clearSelection();
    notifyListeners();
  }

  void switchPage(int index) {
    if (index < 0 || index >= pageCount || index == _currentPageIndex) return;
    _syncCurrentPage();
    _resetHistory(); // undo steps belong to the page they were made on
    _currentPageIndex = index;
    final page = _pages[index];
    _items
      ..clear()
      ..addAll(page.map((e) => e.copyWith()));
    clearSelection();
    notifyListeners();
  }

  void deleteCurrentPage() {
    if (pageCount <= 1) {
      _saveState(); // clearing the only page can be undone
      _items.clear();
      clearSelection();
      notifyListeners();
      return;
    }
    _resetHistory();
    _ensurePageMeta();
    _hiddenPageIds.remove(_pageIds.removeAt(_currentPageIndex));
    _pageNames.removeAt(_currentPageIndex);
    _pages.removeAt(_currentPageIndex);
    if (_currentPageIndex >= _pages.length) {
      _currentPageIndex = _pages.length - 1;
    }
    _items
      ..clear()
      ..addAll(_pages[_currentPageIndex].map((e) => e.copyWith()));
    clearSelection();
    notifyListeners();
  }

  // COPY ENTIRE CURRENT PAGE
  void copyCurrentPage() {
    _syncCurrentPage();

    if (_items.isEmpty) {
      return;
    }

    _copiedPageItems = _items.map((item) => item.copyWith()).toList();
    _copiedPageIndex = _currentPageIndex;
    _copiedPageBackgroundColor = _backgroundColor;

    _copiedLetterSpacing.clear();
    _copiedLineSpacing.clear();
    _copiedAlignment.clear();
    _copiedWeight.clear();
    _copiedWrap.clear();
    _copiedStyle.clear();
    _copiedUnderline.clear();
    _copiedStrike.clear();
    _copiedFilterIntensity.clear();

    for (final item in _items) {
      final id = item.id;
      if (id == null) continue;

      _copiedLetterSpacing[id] = textLetterSpacing(id);
      _copiedLineSpacing[id] = textLineSpacing(id);
      _copiedAlignment[id] = textAlignment(id);
      _copiedWeight[id] = textWeight(id);
      if (isTextWrapped(id)) _copiedWrap.add(id);
      _copiedStyle[id] = textStyle(id);
      _copiedUnderline[id] = textUnderline(id);
      _copiedStrike[id] = textStrike(id);
      _copiedFilterIntensity[id] = imageFilterIntensity(id);
    }

    notifyListeners();
  }

  bool pasteCopiedPage() {
    if (!hasCopiedPage) {
      return false;
    }

    _saveState();

    final pastedItems = <EditorItem>[];

    for (var i = 0; i < _copiedPageItems!.length; i++) {
      final source = _copiedPageItems![i];
      final oldId = source.id ?? 'item_$i';
      final newId =
          'page_${_currentPageIndex}_${DateTime.now().microsecondsSinceEpoch}_$i';

      pastedItems.add(source.copyWith(id: newId));

      _textLetterSpacing[newId] = _copiedLetterSpacing[oldId] ?? 0.0;
      _textLineSpacing[newId] = _copiedLineSpacing[oldId] ?? 1.0;
      _textAlignment[newId] = _copiedAlignment[oldId] ?? TextAlign.left;
      _textWeight[newId] = _copiedWeight[oldId] ?? FontWeight.bold;
      if (_copiedWrap.contains(oldId)) _textWrap.add(newId);
      _textStyle[newId] = _copiedStyle[oldId] ?? FontStyle.normal;
      _textUnderline[newId] = _copiedUnderline[oldId] ?? false;
      _textStrike[newId] = _copiedStrike[oldId] ?? false;
      _imageFilterIntensity[newId] = _copiedFilterIntensity[oldId] ?? 1.0;
      _imageTint[newId] = _imageTint[oldId] ?? 0.0;
      _imageBlur[newId] = _imageBlur[oldId] ?? 0.0;
      final pastedFill = _imageFill[oldId];
      if (pastedFill != null) _imageFill[newId] = pastedFill;
      if (_shapeImageIds.contains(oldId)) _shapeImageIds.add(newId);
    }

    // Paste means duplicate into the current page. Do not wipe existing
    // content; this also works when copying and pasting on the same page.
    _items.addAll(pastedItems);

    // Restore the copied page background.
    if (_copiedPageBackgroundColor != null) {
      _backgroundColor = _copiedPageBackgroundColor!;
    }

    selectedItemId = pastedItems.isNotEmpty ? pastedItems.first.id : null;
    selectedItemType = pastedItems.isNotEmpty ? pastedItems.first.type : null;

    _syncCurrentPage();
    notifyListeners();

    return true;
  }

  void copySelectedItem() {
    final id = selectedItemId;

    if (id == null) return;

    final index = _items.indexWhere((e) => e.id == id);

    if (index == -1) return;

    // Store a copy, don't duplicate on current page.
    _copiedItem = _items[index].copyWith();

    // Remember which page copied from.
    _copiedFromPageIndex = _currentPageIndex;

    notifyListeners();
  }

  bool pasteCopiedItem() {
    if (_copiedItem == null) return false;

    _saveState();

    final source = _copiedItem!;

    final newItem = source.copyWith(
      id: 'item_${DateTime.now().microsecondsSinceEpoch}',
      position: source.position + const Offset(30, 30),
    );

    _items.add(newItem);

    selectedItemId = newItem.id;
    selectedItemType = newItem.type;

    _syncCurrentPage();

    notifyListeners();

    return true;
  }

  /// Updates position, scale and rotation in a single provider notification.
  /// Used by interactive canvas/background gestures.
  // ---------------- Alignment guide lines ----------------
  double? guideX;
  double? guideY;

  Rect _snapBox(EditorItem item, Offset pos) {
    final size = EditableItemWidget.isTextType(item.type)
        ? EditableItemWidget.measureTextBox(item, this)
        : Size(item.width, item.height);
    final w = size.width * item.scale;
    final h = size.height * item.scale;
    final c = math.cos(item.rotation).abs();
    final s = math.sin(item.rotation).abs();
    return Rect.fromCenter(
      center: pos + Offset(w / 2, h / 2),
      width: w * c + h * s,
      height: w * s + h * c,
    );
  }

  Offset _snapToGuides(EditorItem item, Offset pos) {
    final box = _snapBox(item, pos);
    final xs = <double>[0, canvasWidth / 2, canvasWidth];
    final ys = <double>[0, canvasHeight / 2, canvasHeight];

    for (final other in _items) {
      if (other.id == item.id || _isBackgroundLayer(other)) continue;
      final r = _snapBox(other, other.position);
      if (r.width >= canvasWidth * 0.95 || r.height >= canvasHeight * 0.95) {
        continue;
      }
      xs.addAll([r.left, r.center.dx, r.right]);
      ys.addAll([r.top, r.center.dy, r.bottom]);
    }

    (double, double?) snap(List<double> mine, List<double> targets) {
      var best = canvasWidth * 0.008; // snap distance
      var shift = 0.0;
      double? line;
      for (final t in targets) {
        for (final m in mine) {
          if ((t - m).abs() < best) {
            best = (t - m).abs();
            shift = t - m;
            line = t;
          }
        }
      }
      return (shift, line);
    }

    final (dx, lineX) = snap([box.left, box.center.dx, box.right], xs);
    final (dy, lineY) = snap([box.top, box.center.dy, box.bottom], ys);
    guideX = lineX;
    guideY = lineY;
    return pos + Offset(dx, dy);
  }

  /// Updates position, scale and rotation in a single notification.
  void updateItemTransform(
      String id, {
        Offset? position,
        double? scale,
        double? rotation,
        double? width,
        double? height,
        bool clampToFrame = true,
        bool wrapText = false,
      }) {
    if (_lockedItems.contains(id)) return;
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) return;

    // A grouped item never moves alone: dragging it drags the whole group.
    final dragGroup = groupIdOf(id);
    if (dragGroup != null && dragGroup != _enteredGroupId) {
      if (position != null &&
          scale == null &&
          rotation == null &&
          width == null &&
          height == null) {
        final d = position - _items[index].position;
        transformGroup(dragGroup, delta: d);
      }
      return;
    }

    // State BEFORE the first frame of this drag / pinch / rotate.
    _transformBaseline ??= _takeSnapshot();
    if (wrapText) _textWrap.add(id);

    // Move only (no resize / rotate).
    final pureMove =
        position != null &&
            scale == null &&
            rotation == null &&
            width == null &&
            height == null;
    _lastMovedId = pureMove ? id : null;
    guideX = null;
    guideY = null;

    final current = _items[index];

    if (_isBackgroundLayer(current)) {
      _items[index] = current.copyWith(
        position: position ?? current.position,
        scale: scale ?? current.scale,
        rotation: rotation ?? current.rotation,
        width: width ?? current.width,
        height: height ?? current.height,
      );
      notifyListeners();
      return;
    }

    final nextRotation = (rotation ?? current.rotation).isFinite
        ? (rotation ?? current.rotation)
        : current.rotation;

    // Rotation gesture: no frame-fit scaling or clamping.
    final rotationOnly =
        rotation != null && scale == null && width == null && height == null;
    if (rotationOnly) {
      _items[index] = current.copyWith(
        rotation: nextRotation,
        position: position ?? current.position,
      );
      notifyListeners();
      return;
    }

    final rotated = current.copyWith(rotation: nextRotation);
    final requestedScale = scale ?? current.scale;
    final safeScale = !requestedScale.isFinite
        ? current.scale
        : clampToFrame
        ? _maxScaleForFrame(rotated, requestedScale)
        : requestedScale.clamp(0.02, 10.0).toDouble();

    final transformed = rotated.copyWith(
      scale: safeScale,
      width: (width ?? current.width).clamp(12.0, 4000.0).toDouble(),
      height: (height ?? current.height).clamp(12.0, 4000.0).toDouble(),
    );

    final requestedPosition = position ?? current.position;
    var nextPosition = clampToFrame
        ? _clampPositionForFrame(transformed, requestedPosition)
        : requestedPosition;
    if (pureMove) {
      nextPosition = _snapToGuides(transformed, nextPosition);
    }

    _items[index] = transformed.copyWith(position: nextPosition);

    // Normal drag: a canvas-pinned mask window travels with its picture.
    if (pureMove && _clipEditId != id) {
      final delta = nextPosition - current.position;
      if (delta != Offset.zero) {
        if (_clipWindows[id] == null) {
          final c = imageClipPath(id);
          if (c != null && c['absolutePositioned'] == true) {
            _clipWindows[id] = Map<String, dynamic>.from(
              jsonDecode(jsonEncode(c)) as Map,
            );
          }
        }
        final win = _clipWindows[id];
        if (win != null &&
            win['released'] != true &&
            win['absolutePositioned'] == true) {
          _shiftClipWindow(id, delta);
        }
      }
    }

    // EDIT MASK: the mask stays fixed while the picture moves behind it.
    if (_clipEditId == id && _maskEditRect != null) {
      _applyMaskRect(id, _maskEditRect!);
    }

    notifyListeners();
  }

  String? _lastMovedId;

  void commitTransform() {
    final base = _transformBaseline;
    _transformBaseline = null;
    if (base == null) return; // the gesture never changed anything
    _editRevision++;
    _pushUndo(base);
    _lastSnapshotAt = null;
    final moved = _lastMovedId;
    _lastMovedId = null;
    // Picture dropped on a released mask -> fills it.
    _tryDropFillMask(moved);
    notifyListeners();
  }
}