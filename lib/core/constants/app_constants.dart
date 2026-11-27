import 'package:flutter/foundation.dart' show kIsWeb;

abstract final class AppConstants {
  static const _configuredApi = String.fromEnvironment('ART_ROAD_API_BASE_URL');
  static const _productionApi = 'https://art-api.yyzl0931.com/';

  /// Web 随当前站点的反向代理接入，原生包默认连接正式服务。
  /// 构建参数仍可覆盖默认地址，用于测试环境和本地联调。
  static String get apiBaseUrl {
    if (_configuredApi.isNotEmpty) return secureApiBase(_configuredApi);
    return kIsWeb
        ? secureApiBase('${Uri.base.origin}/')
        : secureApiBase(_productionApi);
  }

  static String secureApiBase(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return '';
    }
    final loopback = const {'localhost', '127.0.0.1', '::1'}.contains(uri.host);
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && loopback)) return '';
    return uri.toString();
  }

  static String get markingApiBaseUrl => apiBaseUrl;

  static const fallbackDeviceId = '17186897471475123686';
}
