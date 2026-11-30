import 'api_response.dart';

/// 接口业务失败，放进 `AsyncError` 交给页面：[toString] 仍是提示文案，
/// 页面用 [isForbiddenError] 判断要不要换成无权限状态。
class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.code = -1});

  factory ApiFailure.from(ApiResponse response) =>
      ApiFailure(response.displayMsg, code: response.code);

  final String message;
  final int code;

  bool get forbidden => code == 403;

  @override
  String toString() => message;
}

bool isForbiddenError(Object? error) => error is ApiFailure && error.forbidden;
