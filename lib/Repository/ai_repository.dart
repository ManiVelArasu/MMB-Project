import 'dart:math';

import '../core/api/api_endpoints.dart';
import '../core/api/api_repository.dart';
import '../core/api/enums/api_method.dart';
import '../core/api/models/api_request_config.dart';
import '../core/api/models/api_result.dart';

class AiRepository {
  AiRepository._();

  static final AiRepository instance = AiRepository._();

  /// GET ai/operations (list of AI tools and their credit cost)
  Future<ApiResult<dynamic>> operations() => _get(ApiEndpoints.aiOperations);

  /// GET uploads?slot=media_library&limit=20
  Future<ApiResult<dynamic>> mediaLibrary() => _get(
    ApiEndpoints.upload,
    query: {"slot": ApiEndpoints.mediaLibrarySlot, "limit": 20},
  );

  /// POST ai/operations/ai_bg_remover  -> 202 + job id
  Future<ApiResult<dynamic>> removeBackground(String uploadUid) => _operation(
    ApiEndpoints.aiOpBgRemover,
    {"image": uploadUid}, // GUID of the upload
  );

  /// POST ai/operations/image.product_background -> job id
  /// Body: {"product_image": "<upload GUID>", "prompt": "..."}
  Future<ApiResult<dynamic>> changeBackground({
    required String productImage,
    required String prompt,
    required String aspectRatio,
  }) => _operation('image.product_background', {
    "product_image": productImage,
    "prompt": prompt,
    "aspect_ratio": aspectRatio,
  });

  /// POST ai/operations/image.standard  -> job id
  /// Body: {"aspect_ratio": "9:16", "prompt": "..."}
  Future<ApiResult<dynamic>> generateImage({
    required String prompt,
    required String aspectRatio,
  }) => _operation(ApiEndpoints.aiOpImageStandard, {
    "aspect_ratio": aspectRatio,
    "prompt": prompt,
  });

  /// POST ai/operations/text.content -> job id
  /// Body: {"prompt": "...", "tone": "friendly", "language": "en"}
  Future<ApiResult<dynamic>> generateText({
    required String prompt,
    required String tone,
    required String language,
  }) => _operation('text.content', {
    "prompt": prompt,
    "tone": tone,
    "language": language,
  });

  /// GET ai/jobs/{jobId}
  Future<ApiResult<dynamic>> job(String jobId) =>
      _get(ApiEndpoints.aiJob(jobId));

  /// GET ai/jobs?status=done  (finished AI jobs, eg. generated images).
  /// Used by the "AI Generated" tab of My Uploads.
  Future<ApiResult<dynamic>> doneJobs() =>
      _get(ApiEndpoints.aiJobs, query: {"status": "done"});

  /// The API requires an `Idempotency-Key` header (unique per request).
  Future<ApiResult<dynamic>> _operation(
      String name,
      Map<String, dynamic> body,
      ) {
    return ApiRepository.instance.request<dynamic>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.aiOperation(name),
        method: ApiMethod.post,
        extraHeaders: {"Idempotency-Key": _uuidV4()},
        body: body,
      ),
      fromJson: (json) => json,
    );
  }

  /// Random UUID v4, eg. "3f2b8c1e-9a4d-4e7b-b1c2-5d6e7f8a9b0c".
  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<ApiResult<dynamic>> _get(
      String endpoint, {
        Map<String, dynamic>? query,
      }) {
    return ApiRepository.instance.request<dynamic>(
      config: ApiRequestConfig(
        endpoint: endpoint,
        method: ApiMethod.get,
        queryParams: query,
      ),
      fromJson: (json) => json,
    );
  }
}