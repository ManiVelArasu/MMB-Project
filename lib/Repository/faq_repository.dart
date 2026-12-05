import 'package:mmb_app/Api%20Model/faq_content.dart';
import 'package:mmb_app/Api%20Model/notification_model.dart';
import 'package:mmb_app/core/api/api_endpoints.dart';
import 'package:mmb_app/core/api/api_repository.dart';
import 'package:mmb_app/core/api/models/api_request_config.dart';
import 'package:mmb_app/core/api/models/api_result.dart';

import '../core/api/enums/api_method.dart';

class FaqRepository {
  FaqRepository._();

  static final FaqRepository instance = FaqRepository._();

  Future<ApiResult<FaqContentModel>> getNotification() {
    return ApiRepository.instance.request<FaqContentModel>(
      config: ApiRequestConfig(
        endpoint: ApiEndpoints.faq,
        method: ApiMethod.get,
      ),
      fromJson: (json) => FaqContentModel.fromJson(json),
    );
  }
}
