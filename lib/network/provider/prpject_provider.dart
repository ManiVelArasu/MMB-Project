import 'package:flutter/foundation.dart' hide Uint8List;
import '../../Api Model/project_list.dart';
import '../../Repository/project.dart';

import '../../core/api/api_endpoints.dart';

/// One file of the GET uploads response.
class UploadFile {
  final String id;
  final String url;
  final bool isVideo;

  const UploadFile({
    required this.id,
    required this.url,
    required this.isVideo,
  });

  factory UploadFile.fromJson(Map json) {
    String first(List<String> keys) {
      for (final key in keys) {
        final value = json[key]?.toString().trim() ?? '';
        if (value.isNotEmpty && value != 'null') return value;
      }
      return '';
    }

    var url = first(['url', 'file_url', 's3_key', 'file_key', 'key', 'path']);
    if (url.isNotEmpty && !url.startsWith('http')) {
      url =
      '${ApiEndpoints.cdnImageUrl}/${url.replaceFirst(RegExp(r'^/'), '')}';
    }
    final type = first(['mime_type', 'file_type', 'type']).toLowerCase();
    final path = url.split('?').first.toLowerCase();

    return UploadFile(
      id: first(['uid', 'id']),
      url: url,
      isVideo:
      type.startsWith('video') ||
          RegExp(r'\.(mp4|mov|webm)$').hasMatch(path),
    );
  }
}

class ProjectProvider extends ChangeNotifier {
  final ProjectRepository repository = ProjectRepository.instance;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isSaving = false;
  bool get isSaving => _isSaving;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  int? _projectId;
  int? get projectId => _projectId;

  int? _templateId;
  int? get templateId => _templateId;

  String? _projectUid;
  String? get projectUid => _projectUid;

  String? _projectName;
  String? get projectName => _projectName;

  /// "image" or "video" (from the project's `project_type`).
  String? _projectType;
  String? get projectType => _projectType;
  bool get isVideoProject => _projectType?.toLowerCase() == 'video';

  String? _lastSavedContent;
  String? get lastSavedContent => _lastSavedContent;
  bool _isExporting = false;
  String? _exportError;
  String? _exportUrl;
  String? _exportS3Key;

  bool get isExporting => _isExporting;

  String? get exportError => _exportError;

  String? get exportUrl => _exportUrl;

  String? get exportS3Key => _exportS3Key;

  bool _isLoadingPlans = false;
  bool get isLoadingPlans => _isLoadingPlans;

  ProjectList? _plansData;
  ProjectList? get plansData => _plansData;

  String? _thumbnailS3Key;
  String? get thumbnailS3Key => _thumbnailS3Key;

  /// Opens an already-saved project (Download screen -> Edit).
  void setExistingProject({
    required String uid,
    String? name,
    int? templateId,
    String? projectType,
  }) {
    _projectUid = uid;
    if (name != null && name.trim().isNotEmpty) _projectName = name.trim();
    if (templateId != null) _templateId = templateId;
    if (projectType != null && projectType.trim().isNotEmpty) {
      _projectType = projectType.trim();
    }
    notifyListeners();
  }

  void setTemplateId(int? value) {
    _templateId = value;
    notifyListeners();
  }

  // ================= MY UPLOADS =================

  List<UploadFile> _myUploads = [];
  List<UploadFile> get myUploads => _myUploads;

  bool _isLoadingUploads = false;
  bool get isLoadingUploads => _isLoadingUploads;

  String? _uploadsError;
  String? get uploadsError => _uploadsError;

  Future<void> fetchUploads({bool silent = false}) async {
    if (!silent) {
      _isLoadingUploads = true;
      notifyListeners();
    }
    _uploadsError = null;

    try {
      final result = await repository.uploadList();

      if (result.isFailure) {
        _uploadsError = result.error?.message ?? 'Unable to load uploads';
        return;
      }

      // The list can be: [..], {data: [..]} or {data: {uploads: [..]}}.
      dynamic node = result.data;
      if (node is Map) node = node['data'] ?? node;
      if (node is Map) {
        node = node['uploads'] ?? node['items'] ?? node['rows'] ?? node['data'];
      }
      if (node is! List) {
        _uploadsError = 'Invalid uploads response';
        return;
      }

      _myUploads = node
          .whereType<Map>()
          .map(UploadFile.fromJson)
          .where((file) => file.url.isNotEmpty)
          .toList();
      debugPrint('✅ UPLOADS: ${_myUploads.length} of ${node.length}');
    } catch (e, stackTrace) {
      _uploadsError = e.toString();
      debugPrint('❌ GET UPLOADS EXCEPTION: $e');
      debugPrint(stackTrace.toString());
    } finally {
      _isLoadingUploads = false;
      notifyListeners();
    }
  }

  Future<bool> deleteUploadFile(String id) async {
    if (id.isEmpty) return false;

    try {
      final result = await repository.deleteUpload(uploadId: id);
      if (result.isFailure) {
        debugPrint('❌ DELETE UPLOAD FAILED: ${result.error?.message}');
        return false;
      }
      _myUploads.removeWhere((file) => file.id == id);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('❌ DELETE UPLOAD EXCEPTION: $e');
      return false;
    }
  }

  Future<void> fetchProject({bool silent = false}) async {
    if (!silent) {
      _isLoadingPlans = true;
      notifyListeners();
    }
    _errorMessage = null;
    try {
      debugPrint('========================================');
      debugPrint('📂 GET PROJECT LIST');
      debugPrint('Endpoint: ${ApiEndpoints.project}');
      debugPrint('========================================');

      final result = await repository.getProject();

      if (result.isSuccess && result.data != null) {
        _plansData = result.data;

        debugPrint('✅ PROJECT LIST SUCCESS');
        debugPrint('Project count: ${_plansData!.data.length}');

        for (final project in _plansData!.data) {
          try {
            debugPrint('RAW PROJECT: ${(project as dynamic).toJson()}');
          } catch (_) {
            debugPrint('RAW PROJECT: toJson illa -> $project');
          }
          debugPrint(
            'Project: uid=${project.uid}, '
                'name=${project.name}, '
                'thumbnail=${project.thumbnailS3Key}',
          );
        }
      } else {
        _errorMessage = result.error?.message ?? 'Unable to load projects';

        debugPrint('❌ PROJECT LIST FAILED');
        debugPrint(_errorMessage);
      }
    } catch (e, stackTrace) {
      _errorMessage = e.toString();

      debugPrint('❌ PROJECT LIST EXCEPTION: $e');
      debugPrint(stackTrace.toString());
    } finally {
      if (!silent) _isLoadingPlans = false;

      notifyListeners();
    }
  }

  /// GET /project/{uid}. Returns the project's `data` map (contains
  /// `content`, `name`, `template_id`...) or null on failure.
  Future<Map<String, dynamic>?> fetchProjectById(String projectUid) async {
    final uid = projectUid.trim();
    if (uid.isEmpty) {
      _errorMessage = 'Project UID not available';
      notifyListeners();
      return null;
    }

    try {
      final result = await repository.getProjectById(projectUid: uid);

      if (result.isFailure) {
        _errorMessage = result.error?.message ?? 'Unable to load project';
        notifyListeners();
        return null;
      }

      final response = result.data;
      if (response is! Map) return null;

      final raw = response['data'];
      final data = Map<String, dynamic>.from(
        (raw is Map ? raw : response) as Map,
      );

      _readProjectData(response);
      notifyListeners();
      return data;
    } catch (e, stackTrace) {
      _errorMessage = e.toString();
      debugPrint('❌ GET PROJECT EXCEPTION: $e');
      debugPrint(stackTrace.toString());
      notifyListeners();
      return null;
    }
  }

  Future<bool> deleteProject(String? projectUid) async {
    final uid = projectUid?.trim() ?? '';

    if (uid.isEmpty) {
      _errorMessage = 'Project UID not available';
      notifyListeners();
      return false;
    }

    try {
      debugPrint('🗑️ DELETE PROJECT: $uid');

      final result = await repository.deleteProject(projectUid: uid);

      if (result.isSuccess) {
        _plansData?.data.removeWhere((p) => p.uid == uid);
        notifyListeners();
        return true;
      }

      _errorMessage = result.error?.message ?? 'Unable to delete project';
      notifyListeners();
      return false;
    } catch (e, stackTrace) {
      _errorMessage = e.toString();
      debugPrint('❌ DELETE PROJECT EXCEPTION: $e');
      debugPrint(stackTrace.toString());
      notifyListeners();
      return false;
    }
  }

  // ================= EXPORT =================

  static final RegExp _videoExt = RegExp(
    r'\.(mp4|mov|webm)$',
    caseSensitive: false,
  );

  String _cdnUrl(String key) =>
      '${ApiEndpoints.cdnImageUrl}/${key.replaceFirst(RegExp(r'^/'), '')}';

  /// Video export is async on the backend: wait until the project's
  /// `thumbnail_s3_key` points to a video file, then return its URL.
  Future<String?> waitForExportedVideo(
      String projectUid, {
        int tries = 20,
        Duration gap = const Duration(seconds: 3),
      }) async {
    for (var i = 0; i < tries; i++) {
      final data = await fetchProjectById(projectUid);
      final key = data?['thumbnail_s3_key']?.toString().trim() ?? '';

      if (key.isNotEmpty &&
          key != 'null' &&
          _videoExt.hasMatch(key.split('?').first)) {
        _thumbnailS3Key = key;
        debugPrint('✅ VIDEO READY: $key (try ${i + 1}/$tries)');
        return _cdnUrl(key);
      }

      debugPrint('⏳ Video not ready yet (${i + 1}/$tries)');
      await Future.delayed(gap);
    }

    _exportError = 'Video is still processing. Please try again in a moment.';
    return null;
  }

  Future<String?> exportProject({required String projectUid}) async {
    if (projectUid.trim().isEmpty) {
      _exportError = 'Project UID not available';
      notifyListeners();
      return null;
    }

    _isExporting = true;
    _exportError = null;
    notifyListeners();

    try {
      debugPrint('================================');
      debugPrint('📥 PROJECT EXPORT');
      debugPrint('Project UID: $projectUid');
      debugPrint('Project type: $_projectType');
      debugPrint('Thumbnail S3 Key: $_thumbnailS3Key');
      debugPrint('================================');

      final result = await repository.exportProject(
        projectUid: projectUid,
        s3Key: _thumbnailS3Key ?? '',
      );

      if (result.isFailure) {
        _exportError = result.error?.message ?? 'Export failed';
        return null;
      }

      final response = result.data;

      debugPrint('📦 EXPORT RESPONSE: $response');

      if (response == null) {
        _exportError = 'Empty export response';
        return null;
      }

      final data = response['data'];

      if (data is! Map) {
        _exportError = 'Invalid export response';
        return null;
      }

      final returnedS3Key = data['s3_key']?.toString().trim();

      // Backend generated key
      if (returnedS3Key != null &&
          returnedS3Key.isNotEmpty &&
          returnedS3Key != 'null') {
        _thumbnailS3Key = returnedS3Key;

        final fileUrl = _cdnUrl(returnedS3Key);

        debugPrint('✅ EXPORT S3 KEY: $returnedS3Key');
        debugPrint('✅ EXPORT URL: $fileUrl');

        return fileUrl;
      }

      // Backend says success but doesn't return s3_key.
      if (data['status']?.toString() == 'success') {
        // Video: the file is rendered later -> poll until the .mp4 key
        // is on the project.
        if (isVideoProject) {
          debugPrint('⏳ Video export queued -> waiting for the video key');
          return await waitForExportedVideo(projectUid);
        }

        debugPrint(
          '✅ Export request succeeded, but backend did not return s3_key.',
        );
        return null;
      }

      _exportError = 'Export failed';
      return null;
    } catch (e, stackTrace) {
      _exportError = e.toString();

      debugPrint('❌ Export exception: $e');
      debugPrint(stackTrace.toString());

      return null;
    } finally {
      _isExporting = false;
      notifyListeners();
    }
  }

  bool isQuotaExceeded = false;

  Future<bool> createProject({
    required String name,
    required String content,
    int? id,
  }) async {
    isQuotaExceeded = false;
    _errorMessage = null;
    _isLoading = true;
    notifyListeners();

    try {
      final result = await repository.createProject(
        name: name,
        content: content,
        templateId: id,
      );

      var success = false;

      result.when(
        success: (data) {
          success = true;
          _readProjectData(data, fallbackName: name);
        },
        failure: (error) {
          _errorMessage = error.message;
          if (error.statusCode == 402 ||
              error.message.contains('QUOTA_EXCEEDED') ||
              error.message.contains(
                'Business Posts Templates limit reached',
              )) {
            isQuotaExceeded = true;
          }

          debugPrint('❌ CREATE PROJECT FAILED: ${error.message}');
          debugPrint('📌 QUOTA EXCEEDED: $isQuotaExceeded');
        },
      );

      return success;
    } catch (e) {
      _errorMessage = e.toString();

      if (_errorMessage!.contains('QUOTA_EXCEEDED') ||
          _errorMessage!.contains('Business Posts Templates limit reached')) {
        isQuotaExceeded = true;
      }

      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> updateProject({required String content, String? name}) async {
    final uid = _projectUid?.trim() ?? '';

    if (uid.isEmpty) {
      _errorMessage = 'Project UID not available';
      notifyListeners();
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await repository.updateProject(
        projectUid: uid,
        name: (name ?? _projectName ?? 'Untitled design').trim(),
        content: content,
        thumbnailS3Key: _thumbnailS3Key,
      );

      var success = false;

      result.when(
        success: (data) {
          success = true;

          debugPrint('================================');
          debugPrint('✅ PROJECT PATCH SUCCESS');
          debugPrint('PATCH RESPONSE: $data');
          debugPrint('================================');

          _lastSavedContent = content;

          // IMPORTANT
          _readProjectData(data, fallbackName: name);

          debugPrint('🖼️ SAVED THUMBNAIL KEY: $_thumbnailS3Key');
        },
        failure: (error) {
          _errorMessage = error.message;

          debugPrint('❌ PROJECT PATCH FAILED: ${error.message}');
        },
      );

      return success;
    } catch (e, stackTrace) {
      _errorMessage = e.toString();

      debugPrint('❌ PATCH EXCEPTION: $e');
      debugPrint(stackTrace.toString());

      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  void _readProjectData(dynamic response, {String? fallbackName}) {
    try {
      if (response is! Map) {
        return;
      }

      final rawData = response['data'];

      final Map data;
      if (rawData is Map) {
        data = rawData;
      } else {
        data = response;
      }

      _projectUid = data['uid']?.toString() ?? _projectUid;

      _projectName = data['name']?.toString() ?? fallbackName ?? _projectName;

      final type = data['project_type']?.toString().trim();
      if (type != null && type.isNotEmpty && type != 'null') {
        _projectType = type;
      }

      final thumbnailKey = data['thumbnail_s3_key']?.toString().trim();

      if (thumbnailKey != null &&
          thumbnailKey.isNotEmpty &&
          thumbnailKey != 'null') {
        _thumbnailS3Key = thumbnailKey;
        debugPrint('✅ THUMBNAIL S3 KEY UPDATED: $_thumbnailS3Key');
      } else {
        debugPrint('⚠️ Response has no thumbnail_s3_key');
      }

      final rawId = data['id'];
      _projectId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');

      // template_id may arrive as int or String.
      final rawTemplateId = data['template_id'];

      final int? parsedTemplateId = rawTemplateId is int
          ? rawTemplateId
          : int.tryParse(rawTemplateId?.toString() ?? '');

      if (parsedTemplateId != null) {
        _templateId = parsedTemplateId;
      }

      debugPrint('📌 PROJECT ID: $_projectId');
      debugPrint('📌 PROJECT TYPE: ${_projectType ?? 'null'}');
      debugPrint('📌 PROJECT TEMPLATE ID: ${_templateId ?? 'null'}');
    } catch (e) {
      debugPrint('❌ _readProjectData error: $e');
      _projectName ??= fallbackName;
    }
  }
}