import 'package:flutter/foundation.dart' show kIsWeb;

abstract final class AppConstants {
  static const _configuredApi = String.fromEnvironment('ART_ROAD_API_BASE_URL');
  static const _productionApi = 'https://art-api.yyzl0931.com/';

  /// 网页始终请求当前站点。正式站点由反向代理转到后端；
  /// 本机预览由 `tool/serve_web.py` 把 `/app`、`/school`、`/websocket`
  /// 转到 https://art-api.yyzl0931.com/。线上没有开放跨域，浏览器不能直接请求该地址。
  /// 原生包默认连接正式服务。构建参数 `ART_ROAD_API_BASE_URL` 可覆盖。
  static String get apiBaseUrl {
    if (_configuredApi.isNotEmpty) return secureApiBase(_configuredApi);
    if (kIsWeb) return secureApiBase('${Uri.base.origin}/');
    return secureApiBase(_productionApi);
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

  static const _configuredLegacyApi = String.fromEnvironment(
    'ART_ROAD_LEGACY_API_BASE_URL',
  );

  /// 老阅卷系统。新后端的兜底转发（`LEGACY_PROXY_ENABLED`）关着时，
  /// 转发白名单里的接口会回「接口不存在」，客户端用同一个令牌改问这里。
  static String get legacyApiBaseUrl => secureApiBase(
    _configuredLegacyApi.isNotEmpty
        ? _configuredLegacyApi
        : 'https://exam-api.yyzl0931.com/',
  );

  static const fallbackDeviceId = '17186897471475123686';
}
