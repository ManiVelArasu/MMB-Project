import 'package:flutter/cupertino.dart';

import '../Api Model/Template_model.dart';
import '../Api Model/special_days.dart';
import '../Api Model/templatecategories.dart';
import '../core/api/api_endpoints.dart';
import '../core/api/api_repository.dart';
import '../core/api/enums/api_method.dart';
import '../core/api/models/api_request_config.dart';
import '../core/api/models/api_result.dart';

class HomeRepository {
  HomeRepository._();

  static final HomeRepository instance = HomeRepository._();

  Future<ApiResult<TemplateCategoriesModel>> templateCategory() async {
    return await ApiRepository.instance.request<TemplateCategoriesModel>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.templateCategory,
        method: ApiMethod.get,
        queryParams: {"homepage": "1"},
      ),
      fromJson: (json) =>
          TemplateCategoriesModel.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ApiResult<TemplateCategoriesModel>> templateCategoryTree() async {
    return await ApiRepository.instance.request<TemplateCategoriesModel>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.templateCategory,
        method: ApiMethod.get,
        queryParams: {"tree": "1"},
      ),
      fromJson: (json) =>
          TemplateCategoriesModel.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ApiResult<TemplatesResponseModel>> templatesByCategory(
      String categorySlug,
      String industry,
      ) async {
    final result = await ApiRepository.instance.request<TemplatesResponseModel>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.templates,
        method: ApiMethod.get,
        queryParams: {'category': categorySlug,'industry':industry},
      ),
      fromJson: (json) {
        return TemplatesResponseModel.fromJson(json as Map<String, dynamic>);
      },
    );

    return result;
  }

  Future<ApiResult<TemplatesResponseModel>> templatesByCategories(
      String categorySlug, {
        String? tag,
        String? templateType, // 'image' | 'video'
        String? language,
        String? size,
      }) async {
    final queryParams = <String, dynamic>{'industry': categorySlug};

    void put(String key, String? value) {
      final v = value?.trim() ?? '';
      if (v.isNotEmpty) queryParams[key] = v;
    }

    put('tags', tag);
    put('template_type', templateType);
    put('language', language);
    put('size', size);

    final result = await ApiRepository.instance.request<TemplatesResponseModel>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.templates,
        method: ApiMethod.get,
        queryParams: queryParams,
      ),
      fromJson: (json) {
        return TemplatesResponseModel.fromJson(json as Map<String, dynamic>);
      },
    );

    return result;
  }

  Future<ApiResult<TemplatesResponseModel>> myBrandCategory({
    required String industrySlug,
    required String language,
    required String keyword,
    // '' / 'image' -> image posts, 'video' -> video posts.
    String type = '',
  }) async {
    final templateType = type.trim().isEmpty ? 'image' : type.trim();
    final queryParams = <String, dynamic>{
      "template_type": templateType,
      "language": language,
      "industry": industrySlug,
    };

    final industry = industrySlug.trim();
    final searchKeyword = keyword.trim();

    if (industry.isNotEmpty) {
      queryParams["industry"] = industry;
    }

    // Keyword empty இல்லையென்றால் மட்டும் send ஆகும்
    if (searchKeyword.isNotEmpty) {
      queryParams["tags"] = searchKeyword;
    }

    debugPrint("Industry: [$industry]");
    debugPrint("Query params: $queryParams");

    return ApiRepository.instance.request<TemplatesResponseModel>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.templates,
        method: ApiMethod.get,
        queryParams: queryParams,
      ),
      fromJson: (json) =>
          TemplatesResponseModel.fromJson(json as Map<String, dynamic>),
    );
  }

  Future<ApiResult<SpecialDays>> specialDaysApi({
    String? range,
    String? from,
    String? to,
    String? type,
    String? language,
  }) async {
    final Map<String, dynamic> queryParams = {};

    if (range != null && range.isNotEmpty) {
      queryParams["range"] = range;
    }
    // Sent along with range (not instead of it).
    if (from != null && from.isNotEmpty && to != null && to.isNotEmpty) {
      queryParams["from"] = from;
      queryParams["to"] = to;
    }

    if (type != null && type.isNotEmpty) {
      queryParams["type"] = type;
    }
    if (language != null && language.isNotEmpty) {
      queryParams["language"] = language;
    }
    debugPrint("📅 Special Days API Params: $queryParams");

    final result = await ApiRepository.instance.request<SpecialDays>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.specialDays,
        method: ApiMethod.get,
        queryParams: queryParams,
      ),
      fromJson: (json) {
        // raw is_locked values straight from the server
        try {
          final data = (json as Map<String, dynamic>)['data'] as List? ?? [];
          for (final ev in data) {
            for (final t in (ev['Templates'] as List? ?? [])) {
              debugPrint('RAW is_locked=${t['is_locked']} uid=${t['uid']}');
            }
          }
        } catch (e) {
          debugPrint('RAW log error: $e');
        }
        return SpecialDays.fromJson(json as Map<String, dynamic>);
      },
    );

    return result;
  }

  Future<ApiResult<dynamic>> favorite(
      String? templateId, {
        required bool favourited,
        required int likesCount,
      }) {
    return ApiRepository.instance.request<dynamic>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.favoriteTemplate('$templateId'),
        method: favourited ? ApiMethod.put : ApiMethod.delete,
        body: {'favourited': favourited, 'likes_count': likesCount},
      ),
      fromJson: (json) => json,
    );
  }
}