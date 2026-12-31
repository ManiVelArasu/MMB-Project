import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mmb_app/component/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_interceptor.dart';
import 'enums/api_content_type.dart';
import 'enums/api_error_type.dart';
import 'enums/api_header_key.dart';
import 'enums/api_header_value.dart';
import 'enums/api_method.dart';
import 'enums/toast_position.dart';
import 'models/api_error.dart';
import 'models/api_request_config.dart';
import 'models/api_result.dart';
import 'models/multipart_file_entry.dart';

/// Singleton HTTP handler.
///
/// Token expire aagirundha request anuppurathukku munnadiye refresh pannum.
/// Refresh mudiyura varai request future mudiyadhu, so screen loader thodarum.
class ApiHandler {
  ApiHandler._();

  static ApiHandler? _instance;

  static ApiHandler get instance {
    assert(
    _instance != null,
    'ApiHandler.init() must be called before accessing ApiHandler.instance.',
    );
    return _instance!;
  }

  late Dio _dio;
  String? _token;
  String? _refreshToken;

  /// Token refresh panna main.dart la irundhu pass pannura callback.
  Future<void> Function()? _tokenRefresher;

  late ApiContentType _defaultContentType;
  late int _defaultConnectTimeoutMs;
  late int _defaultReceiveTimeoutMs;

  late bool rethrowExceptions;
  late bool showToastOnError;

  /// true na network error toast varaadhu (splash screen use pannum).
  bool muteNetworkToasts = false;
  late ApiToastPosition defaultToastPosition;

  /// GET request fail aana (silent network error) max evlo thadavai try pannum.
  static const int _maxGetAttempts = 3;

  /// Network illa na (app resume) max evlo thadavai try pannum.
  /// Wait: 1s + 2s + 3s
  static const int _maxNetworkAttempts = 4;

  static void init({
    required String baseUrl,
    ApiContentType defaultContentType = ApiContentType.json,
    int connectTimeoutMs = 30000,
    int receiveTimeoutMs = 30000,
    bool rethrowExceptions = false,
    bool showToastOnError = true,
    ApiToastPosition defaultToastPosition = ApiToastPosition.bottom,
    Map<String, String> extraDefaultHeaders = const {},
    Interceptor? interceptor,
    Future<void> Function()? tokenRefresher,
  }) {
    _instance = ApiHandler._();

    _instance!._tokenRefresher = tokenRefresher;
    _instance!._defaultContentType = defaultContentType;
    _instance!._defaultConnectTimeoutMs = connectTimeoutMs;
    _instance!._defaultReceiveTimeoutMs = receiveTimeoutMs;
    _instance!.rethrowExceptions = rethrowExceptions;
    _instance!.showToastOnError = showToastOnError;
    _instance!.defaultToastPosition = defaultToastPosition;

    _instance!._dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: Duration(milliseconds: connectTimeoutMs),
        receiveTimeout: Duration(milliseconds: receiveTimeoutMs),
        headers: {
          ApiHeaderKey.accept.value: ApiHeaderValue.applicationJson.value,
          ...extraDefaultHeaders,
        },
      ),
    );

    if (kDebugMode) {
      _instance!._dio.interceptors.add(
        LogInterceptor(
          requestBody: true,
          responseBody: true,
          logPrint: (o) => debugPrint(o.toString()),
        ),
      );
    }

    if (interceptor != null) {
      _instance!._dio.interceptors.add(interceptor);
    }
  }

  String get baseUrl => _dio.options.baseUrl;

  Dio get dio => _dio;

  void updateBaseUrl(String newBaseUrl) {
    _dio.options.baseUrl = newBaseUrl;
  }

  Future<void> setTokens({required String token, String? refreshToken}) async {
    _token = token;

    if (refreshToken != null && refreshToken.isNotEmpty) {
      _refreshToken = refreshToken;
    }

    final prefs = await SharedPreferences.getInstance();

    if (token.isNotEmpty) {
      await prefs.setString('auth_token', token);
    }

    if (refreshToken != null && refreshToken.isNotEmpty) {
      await prefs.setString('refresh_token', refreshToken);
    }

    debugPrint('✅ Access token stored');
    if (refreshToken != null && refreshToken.isNotEmpty) {
      debugPrint('✅ Refresh token stored');
    }
  }

  Future<void> clearTokens() async {
    _token = null;
    _refreshToken = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('refresh_token');
  }

  String? get token => _token;
  String? get refreshToken => _refreshToken;

  // ───────────────────────────────────────────────────────────────
  // TOKEN PRE-CHECK
  // ───────────────────────────────────────────────────────────────

  /// Plan bought / changed: get a fresh access token from the backend so the
  /// server stops treating this user as "free" (templates `is_locked`).
  /// Logs the JWT payload before and after (debug only) so you can see
  /// whether the plan claims really changed.
  Future<void> forceRefreshToken() async {
    final refresher = _tokenRefresher;
    if (refresher == null) {
      debugPrint('⚠️ forceRefreshToken: tokenRefresher is null');
      return;
    }
    _logTokenClaims('BEFORE refresh');
    try {
      await refresher();
    } catch (e) {
      debugPrint('❌ forceRefreshToken error: $e');
    }
    _logTokenClaims('AFTER refresh');
  }

  void _logTokenClaims(String label) {
    if (!kDebugMode) return;
    try {
      final parts = (_token ?? '').split('.');
      if (parts.length != 3) {
        debugPrint('🔑 JWT $label: token is not a JWT');
        return;
      }
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      debugPrint('🔑 JWT $label: $payload');
    } catch (e) {
      debugPrint('🔑 JWT $label: cannot decode ($e)');
    }
  }

  /// Token expire aagirundha (or 30s la expire aagum na) refresh mudiyura
  /// varai wait pannum. Refresh mudinjathum _token update aagidum.
  Future<void> _ensureFreshToken() async {
    final current = _token;
    if (current == null || current.isEmpty) return;
    if (!_isJwtExpired(current)) return;

    final refresher = _tokenRefresher;
    if (refresher == null) return;

    try {
      debugPrint('⏳ Access token expired → refreshing before request');
      await refresher();
    } catch (e) {
      debugPrint('❌ Pre-request refresh error: $e');
    }
  }

  bool _isJwtExpired(String token, {int skewSeconds = 30}) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false; // JWT illa -> 401 fallback
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final exp = (jsonDecode(payload) as Map)['exp'];
      if (exp is! num) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
      return DateTime.now().isAfter(
        expiry.subtract(Duration(seconds: skewSeconds)),
      );
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────────────────────────────────────────────
  // SILENT NETWORK ERRORS
  // ───────────────────────────────────────────────────────────────

  /// Server connection reset / timeout / 429 mathiri thaanaa seriyaagura
  /// errors-ku user-ku toast kaatta vendaam. Log mattum.
  ///
  /// "No internet connection" (connectionError + SocketException) idhula
  /// varaadhu, adhu user-ku useful so toast kaattum.
  bool _isSilentNetworkError(DioException e) {
    final msg = '${e.error} ${e.message}'.toLowerCase();

    if (e.type == DioExceptionType.unknown &&
        (msg.contains('connection reset') ||
            msg.contains('connection closed') ||
            msg.contains('connection terminated') ||
            msg.contains('broken pipe'))) {
      return true;
    }

    if (e.response?.statusCode == 429) return true;

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return true;
    }

    return false;
  }

  /// Net connect aagala (app resume appo idhu dhaan varum).
  bool _isConnectionError(DioException e) =>
      e.type == DioExceptionType.connectionError ||
          (e.type == DioExceptionType.unknown && e.error is SocketException);

  /// App minimize aagi irukka? (null = startup, foreground thaan)
  bool get _inBackground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden;
  }

  /// App thirumbi open aagura varai wait pannum.
  Future<void> _waitForForeground() async {
    while (_inBackground) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  /// "No internet" toast-ku munnadi nijamaave net illaiya nu check pannum.
  /// Resume aana udane network vara konjam neram aagum, so 3 thadavai try.
  Future<bool> _hasInternet() async {
    for (var i = 0; i < 3; i++) {
      try {
        final result = await InternetAddress.lookup('google.com')
            .timeout(const Duration(seconds: 4));
        if (result.isNotEmpty) return true;
      } catch (_) {
        // innum network varala
      }
      if (i < 2) await Future.delayed(const Duration(seconds: 2));
    }
    return false;
  }

  // ───────────────────────────────────────────────────────────────
  // REQUEST
  // ───────────────────────────────────────────────────────────────

  Future<ApiResult<T>> request<T>({
    required ApiRequestConfig config,
    T Function(dynamic json)? fromJson,
  }) async {
    final shouldRethrow = config.rethrowException ?? rethrowExceptions;
    final shouldToast = config.showToastOnError ?? showToastOnError;

    final isGet = config.method == ApiMethod.get;

    // Request start aagumbodhe eduthu vechukkurom. Splash close aana
    // apparam fail aanaalum toast varaadhu.
    final muted = muteNetworkToasts;

    for (var attempt = 1; attempt <= _maxNetworkAttempts; attempt++) {
      try {
        await _ensureFreshToken();
        final response = await _executeRequest(config);
        return _parseResponse<T>(response, fromJson);
      } on DioException catch (e) {
        final silent = _isSilentNetworkError(e);

        // Host lookup fail = request server-ku pogave illa,
        // so POST-um safe-a retry pannalaam (FormData thavira).
        final notSent =
            '${e.error}'.toLowerCase().contains('failed host lookup') &&
                config.body is! FormData;

        var canRetry = false;
        if (_isConnectionError(e)) {
          canRetry = (isGet || notSent) && attempt < _maxNetworkAttempts;
        } else if (silent && e.response?.statusCode != 429) {
          // 429 na retry panna innum worse aagum
          canRetry = isGet && attempt < _maxGetAttempts;
        }

        if (canRetry) {
          debugPrint('🔁 Retry $attempt: ${e.error}');
          await Future.delayed(Duration(seconds: attempt));
          // Background-la retry panni attempts waste aagakoodadhu
          await _waitForForeground();
          continue;
        }

        final apiError = _mapDioError(e);
        final mutedNetworkError = muted && e.response == null;
        var showToast = shouldToast && !silent && !mutedNetworkError;
        if (showToast && _isConnectionError(e)) {
          // Background-la fail aanaalo, net thirumbi vandhutaalo toast vendaam
          showToast =
              !_inBackground && !await _hasInternet() && !_inBackground;
        }
        if (showToast) _showToast(apiError.message);
        if (shouldRethrow) rethrow;
        return ApiResult.failure(apiError);
      } catch (e) {
        final apiError = ApiError(
          type: ApiErrorType.unknown,
          message: e.toString(),
        );
        if (shouldToast) _showToast(apiError.message);
        if (shouldRethrow) rethrow;
        return ApiResult.failure(apiError);
      }
    }

    // Inge varaadhu, compiler-kaaga mattum
    return ApiResult.failure(
      ApiError(type: ApiErrorType.unknown, message: 'Request failed'),
    );
  }

  Future<Response<dynamic>> _executeRequest(ApiRequestConfig config) async {
    final contentType = config.contentType ?? _defaultContentType;
    final headers = _buildHeaders(contentType, config.extraHeaders);

    final options = Options(
      headers: headers,
      contentType: _contentTypeString(contentType),
      sendTimeout: config.connectTimeoutMs != null
          ? Duration(milliseconds: config.connectTimeoutMs!)
          : Duration(milliseconds: _defaultConnectTimeoutMs),
      receiveTimeout: config.receiveTimeoutMs != null
          ? Duration(milliseconds: config.receiveTimeoutMs!)
          : Duration(milliseconds: _defaultReceiveTimeoutMs),
    );

    final data = await _buildBody(config.body, contentType);

    switch (config.method) {
      case ApiMethod.get:
        return _dio.get(
          config.endpoint,
          queryParameters: config.queryParams,
          options: options,
        );
      case ApiMethod.post:
        return _dio.post(
          config.endpoint,
          data: data,
          queryParameters: config.queryParams,
          options: options,
        );
      case ApiMethod.put:
        return _dio.put(
          config.endpoint,
          data: data,
          queryParameters: config.queryParams,
          options: options,
        );
      case ApiMethod.patch:
        return _dio.patch(
          config.endpoint,
          data: data,
          queryParameters: config.queryParams,
          options: options,
        );
      case ApiMethod.delete:
        return _dio.delete(
          config.endpoint,
          data: data,
          queryParameters: config.queryParams,
          options: options,
        );
    }
  }

  Map<String, String> _buildHeaders(
      ApiContentType contentType,
      Map<String, String>? extra,
      ) {
    final headers = <String, String>{};
    if (_token != null) {
      headers[ApiHeaderKey.authorization.value] = 'Bearer $_token';
    }
    if (extra != null) headers.addAll(extra);
    return headers;
  }

  String _contentTypeString(ApiContentType type) {
    switch (type) {
      case ApiContentType.json:
        return ApiHeaderValue.applicationJson.value;
      case ApiContentType.multipart:
        return ApiHeaderValue.multipartFormData.value;
      case ApiContentType.formUrlEncoded:
        return ApiHeaderValue.formUrlEncoded.value;
    }
  }

  Future<dynamic> _buildBody(dynamic body, ApiContentType contentType) async {
    if (body == null) return null;
    return body;
  }

  ApiResult<T> _parseResponse<T>(
      Response<dynamic> response,
      T Function(dynamic json)? fromJson,
      ) {
    final statusCode = response.statusCode ?? 0;
    if (statusCode >= 200 && statusCode < 300) {
      try {
        final raw = response.data;
        if (fromJson != null) {
          return ApiResult.success(fromJson(raw));
        }
        return ApiResult.success(raw as T);
      } catch (e) {
        return ApiResult.failure(
          ApiError(
            type: ApiErrorType.parseError,
            message: 'Failed to parse response: $e',
            statusCode: statusCode,
            serverData: response.data,
          ),
        );
      }
    }
    return ApiResult.failure(
      ApiError(
        type: ApiErrorType.serverError,
        message:
        _extractServerMessage(response.data) ??
            'Server error ($statusCode)',
        statusCode: statusCode,
        serverData: response.data,
      ),
    );
  }

  ApiError _mapDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiError(
          type: ApiErrorType.timeout,
          message: 'Request timed out. Please try again.',
          statusCode: e.response?.statusCode,
        );
      case DioExceptionType.connectionError:
        return ApiError(
          type: ApiErrorType.connectionError,
          message: e.error is SocketException
              ? 'No internet connection.'
              : 'Connection error. Please check your network.',
          statusCode: e.response?.statusCode,
        );
      case DioExceptionType.cancel:
        return ApiError(
          type: ApiErrorType.cancelled,
          message: 'Request was cancelled.',
        );
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        return ApiError(
          type: ApiErrorType.serverError,
          message:
          _extractServerMessage(e.response?.data) ??
              'Server error (${statusCode ?? 'unknown'})',
          statusCode: statusCode,
          serverData: e.response?.data,
        );
      case DioExceptionType.badCertificate:
        return ApiError(
          type: ApiErrorType.connectionError,
          message: 'SSL certificate error.',
          statusCode: e.response?.statusCode,
        );
      case DioExceptionType.unknown:
        return ApiError(
          type: ApiErrorType.unknown,
          message: e.message ?? 'An unexpected error occurred.',
          statusCode: e.response?.statusCode,
          serverData: e.response?.data,
        );
    }
  }

  String? _extractServerMessage(dynamic data) {
    if (data == null) return null;
    if (data is String && data.isNotEmpty) return data;
    if (data is Map) {
      for (final key in const [
        'message',
        'error',
        'detail',
        'msg',
        'description',
      ]) {
        final val = data[key];
        if (val is String && val.isNotEmpty) return val;

        // 'error' oru Map ah irundha ulla irukkura 'message' edukkum
        if (key == 'error' && val is Map) {
          final nestedMsg = val['message'];
          if (nestedMsg is String && nestedMsg.isNotEmpty) return nestedMsg;
        }
      }
    }
    return null;
  }

  void _showToast(String message) {
    AppToast.global(message, type: ToastType.error);
  }
}