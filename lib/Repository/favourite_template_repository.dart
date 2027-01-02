import 'package:dio/dio.dart';
import 'package:mmb_app/core/api/api_endpoints.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../Api Model/favourite_template_model.dart';

class FavouriteTemplateRepository {
  /// NOTE: if the app already has a common API client (with token refresh),
  /// use that here instead of this plain Dio.
  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: ApiEndpoints.baseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  Future<List<FavouriteTemplate>> fetchFavourites() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? '';

    final response = await _dio.get(
      ApiEndpoints.favouriteTemplates,
      options: Options(
        headers: {
          'Accept': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ),
    );

    final body = response.data;
    if (body is! Map || body['success'] != true || body['data'] is! List) {
      throw Exception('Invalid favourites response');
    }

    return (body['data'] as List)
        .whereType<Map>()
        .map((e) => FavouriteTemplate.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
