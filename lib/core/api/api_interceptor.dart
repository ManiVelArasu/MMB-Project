import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_endpoints.dart';
import 'api_handler.dart';
import 'enums/refreh_result.dart';

class TokenRefreshInterceptor extends Interceptor {
  final Dio dio;

  bool _isRefreshing = false;
  Future<RefreshResult>? _refreshFuture;

  TokenRefreshInterceptor(this.dio);

  // ============================================================
  // ON ERROR (network retry + 401 fallback)
  // ============================================================

  @override
  Future<void> onError(
      DioException err,
      ErrorInterceptorHandler handler,
      ) async {
    // App resume aana udane network late-a ready aagum,
    // so GET request-a 3 thadava retry pannum.
    // POST retry illa (duplicate request poga koodadhu).
    if (_isNetworkError(err) &&
        err.requestOptions.method.toUpperCase() == 'GET') {
      for (var i = 1; i <= 3; i++) {
        await Future.delayed(Duration(seconds: i));
        debugPrint('🌐 Network retry $i → ${err.requestOptions.path}');
        try {
          final response = await dio.fetch(err.requestOptions);
          return handler.resolve(response);
        } on DioException catch (e) {
          err = e;
          if (!_isNetworkError(e)) break;
        }
      }
    }

    if (err.response?.statusCode != 401) {
      return handler.next(err);
    }

    final request = err.requestOptions;

    // Infinite retry thadukka
    if (request.extra['tokenRefreshRetried'] == true) {
      debugPrint('❌ Request still returned 401 after token refresh');
      return handler.next(err);
    }

    // Refresh API ye intercept panna koodathu
    if (request.path.contains(ApiEndpoints.refreshToken)) {
      debugPrint('❌ Refresh token API itself returned 401');
      return handler.next(err);
    }

    final prefs = await SharedPreferences.getInstance();
    final refreshToken = prefs.getString('refresh_token');

    if (refreshToken == null || refreshToken.trim().isEmpty) {
      debugPrint('❌ Refresh token missing');
      return handler.next(err);
    }

    // Vera request already token refresh pannirundha, latest token oda retry
    final sentAuth = request.headers['Authorization']?.toString();
    final storedAccess =
        prefs.getString('access_token') ?? prefs.getString('auth_token');

    if (!_isRefreshing &&
        sentAuth != null &&
        storedAccess != null &&
        storedAccess.trim().isNotEmpty &&
        sentAuth != 'Bearer $storedAccess') {
      debugPrint('🔄 Token already refreshed → retrying with latest token');
      try {
        final Response response = await _retryRequest(request, storedAccess);
        return handler.resolve(response);
      } on DioException catch (e) {
        return handler.next(e);
      }
    }

    try {
      // Already running na adhe future ah wait pannum, illa na puthusa start
      final RefreshResult refreshResult = await refreshAccessTokenOnAppStart();

      debugPrint('🔑 Token refresh result: $refreshResult');

      if (refreshResult == RefreshResult.success) {
        debugPrint('✅ Token refresh successful');
      } else if (refreshResult == RefreshResult.networkError) {
        debugPrint('🌐 Refresh API network error → keeping session');
        return handler.next(err);
      } else if (refreshResult == RefreshResult.invalidRefreshToken) {
        debugPrint('🔐 Refresh token is invalid/expired');
        // Session clear panradhu session layer decision.
        return handler.next(err);
      } else {
        debugPrint('⚠️ Token refresh failed');
        return handler.next(err);
      }

      final latestPrefs = await SharedPreferences.getInstance();
      final String? newAccessToken =
          latestPrefs.getString('access_token') ??
              latestPrefs.getString('auth_token');

      if (newAccessToken == null || newAccessToken.trim().isEmpty) {
        debugPrint('❌ New access token not found after refresh');
        return handler.next(err);
      }

      debugPrint('🔄 Retrying original request with new access token');

      final Response response = await _retryRequest(request, newAccessToken);

      debugPrint('✅ Original request succeeded after token refresh');
      return handler.resolve(response);
    } on DioException catch (e) {
      // Refresh success, retry la vera error (402, 400, 500) - adhaiye kaattanum
      debugPrint('❌ Retry after refresh failed: ${e.response?.statusCode}');
      return handler.next(e);
    } catch (e, stackTrace) {
      debugPrint('❌ Token refresh/retry exception: $e');
      debugPrintStack(stackTrace: stackTrace);
      return handler.next(err);
    }
  }

  // ============================================================
  // NETWORK ERROR CHECK
  // ============================================================

  bool _isNetworkError(DioException e) =>
      e.type == DioExceptionType.connectionError ||
          (e.type == DioExceptionType.unknown && e.error is SocketException);

  // ============================================================
  // RETRY ORIGINAL REQUEST WITH A NEW ACCESS TOKEN
  // ============================================================

  Future<Response<dynamic>> _retryRequest(
      RequestOptions request,
      String accessToken,
      ) {
    final headers = Map<String, dynamic>.from(request.headers)
      ..removeWhere((k, _) => k.toLowerCase() == 'authorization');
    headers['Authorization'] = 'Bearer $accessToken';

    // FormData single-use, so clone pannanum
    Object? data = request.data;
    if (data is FormData) data = data.clone();

    return dio.fetch(
      request.copyWith(
        headers: headers,
        data: data,
        extra: {...request.extra, 'tokenRefreshRetried': true},
      ),
    );
  }

  // ============================================================
  // SINGLE REFRESH ENTRY POINT
  // (app start, pre-request check, 401 fallback - ellam idhu vazhiya thaan)
  // ============================================================

  Future<RefreshResult> refreshAccessTokenOnAppStart() async {
    // Already running na adhe future ah wait pannum.
    // Check -> assign idaiyila await illa, so race illa.
    if (_refreshFuture != null) {
      debugPrint('⏳ Refresh already running → waiting...');
      return _refreshFuture!;
    }

    final future = _runRefresh();
    _refreshFuture = future;
    _isRefreshing = true;

    try {
      final result = await future;
      debugPrint('🔑 Refresh result: $result');
      return result;
    } finally {
      _isRefreshing = false;
      _refreshFuture = null;
    }
  }

  Future<RefreshResult> _runRefresh() async {
    final prefs = await SharedPreferences.getInstance();
    final refreshToken = prefs.getString('refresh_token');

    if (refreshToken == null || refreshToken.trim().isEmpty) {
      debugPrint('❌ No refresh token');
      return RefreshResult.invalidRefreshToken;
    }
    return _performRefresh(refreshToken);
  }

  // ============================================================
  // PERFORM REFRESH
  // ============================================================

  Future<RefreshResult> _performRefresh(String refreshToken) async {
    try {
      debugPrint('==============================================');
      debugPrint('🔄 ACCESS TOKEN EXPIRED');
      debugPrint('📡 Calling Refresh Token API...');
      debugPrint('==============================================');

      // Separate Dio (interceptor recursion varaama irukka)
      final Dio refreshDio = Dio(
        BaseOptions(
          baseUrl: dio.options.baseUrl,
          connectTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
        ),
      );

      final Response response = await refreshDio.post(
        ApiEndpoints.refreshToken,
        data: {'refresh_token': refreshToken},
      );

      debugPrint('🔑 Refresh API status: ${response.statusCode}');

      if (response.statusCode == 401 || response.statusCode == 403) {
        debugPrint('❌ REFRESH TOKEN INVALID / EXPIRED');
        return RefreshResult.invalidRefreshToken;
      }

      if (response.statusCode != 200 && response.statusCode != 201) {
        debugPrint('❌ Refresh API failed: ${response.statusCode}');
        return RefreshResult.failed;
      }

      final dynamic body = response.data;

      if (body is! Map) {
        debugPrint('❌ Invalid refresh response');
        return RefreshResult.failed;
      }

      final dynamic rawData = body['data'];
      final Map<dynamic, dynamic> tokenData = rawData is Map ? rawData : body;

      final dynamic accessToken =
          tokenData['access_token'] ??
              tokenData['accessToken'] ??
              tokenData['token'];

      final dynamic newRefreshToken =
          tokenData['refresh_token'] ??
              tokenData['refreshToken'] ??
              refreshToken;

      if (accessToken == null || accessToken.toString().trim().isEmpty) {
        debugPrint('❌ Refresh API did not return access token');
        return RefreshResult.failed;
      }

      // ApiHandler.setTokens ye auth_token + refresh_token save pannum
      await ApiHandler.instance.setTokens(
        token: accessToken.toString(),
        refreshToken: newRefreshToken.toString(),
      );

      // access_token key um save pannanum (interceptor idha padikkum)
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('access_token', accessToken.toString());
      await prefs.setString('auth_token', accessToken.toString());
      await prefs.setString('refresh_token', newRefreshToken.toString());

      debugPrint('✅ NEW ACCESS TOKEN GENERATED');
      debugPrint('✅ NEW REFRESH TOKEN SAVED');

      return RefreshResult.success;
    } on DioException catch (e) {
      debugPrint('❌ Refresh API DioException');
      debugPrint('Type: ${e.type}');
      debugPrint('Status: ${e.response?.statusCode}');
      debugPrint('Response: ${e.response?.data}');

      // Response illa = network problem
      if (e.response == null) {
        debugPrint('🌐 REFRESH API NETWORK ERROR → KEEPING SESSION');
        return RefreshResult.networkError;
      }

      if (e.response?.statusCode == 401 || e.response?.statusCode == 403) {
        debugPrint('❌ REFRESH TOKEN INVALID / EXPIRED');
        return RefreshResult.invalidRefreshToken;
      }

      debugPrint('⚠️ REFRESH API SERVER ERROR');
      return RefreshResult.failed;
    } catch (e, stackTrace) {
      debugPrint('❌ Refresh API Exception: $e');
      debugPrintStack(stackTrace: stackTrace);
      return RefreshResult.failed;
    }
  }
}