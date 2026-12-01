import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import '../constants/app_constants.dart';

/// 全局文件 URL 解析器。
///
/// 后端文件接口（`/app/common/v2/fileUpload`）返回的是相对路径，例如：
/// `app/upload/1788178798952914945/2026-05-01/2050084458168000513.png`。
/// 实际加载这些文件需要拼上一个独立的「文件服务器域名」，该域名通过
/// `/app/common/v2/configList` 接口在登录后获取，并写入 [AppStorage] 与
/// [MediaUrl.fileBaseUrl]。
///
/// - 在 `main()` 启动时，从持久化存储读取上次的 fileBaseUrl 注入此处；
/// - 登录 / 注册 / 游客登录成功后，AuthController 会调用 configList，命中
///   后再次调用 [setFileBaseUrl] 更新；
/// - 所有需要把"相对文件 path"变成"完整 URL"的位置（图片、音频、HTTP
///   预览…）都应使用 [resolve]，而不是直接拼 `AppConstants.apiBaseUrl`。
class MediaUrl {
  MediaUrl._();

  static String _fileBaseUrl = '';
  static const _previewMediaOrigin = String.fromEnvironment(
    'ART_ROAD_PREVIEW_MEDIA_ORIGIN',
  );

  /// 当前生效的文件服务器域名；为空时回退到 [AppConstants.apiBaseUrl]。
  static String get fileBaseUrl =>
      _fileBaseUrl.isNotEmpty ? _fileBaseUrl : AppConstants.apiBaseUrl;

  /// 是否已经收到过 configList 的回包（用于调试/避免重复刷新等）。
  static bool get hasFileBaseUrl => _fileBaseUrl.isNotEmpty;

  /// 同步设置文件服务器域名（来自 `configList` 或 `AppStorage`）。空字符串
  /// 会清空覆盖，回退到 `apiBaseUrl`。
  static void setFileBaseUrl(String url) {
    _fileBaseUrl = url.trim();
  }

  /// 把后端返回的相对路径补齐为完整 URL：
  /// - 已经是 `http(s)://` 直接原样返回；
  /// - `//host/...` 视为 `https://host/...`；
  /// - 其它（包括 `app/upload/...`、`/app/upload/...`）拼到 [fileBaseUrl] 上。
  static String resolve(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    if (value.startsWith('http://') ||
        value.startsWith('https://') ||
        value.startsWith('blob:') ||
        value.startsWith('data:')) {
      return _previewFileUrl(value);
    }
    if (value.startsWith('//')) {
      return 'https:$value';
    }
    final normalized = value.startsWith('/') ? value : '/$value';
    return _previewFileUrl(
      '${fileBaseUrl.replaceFirst(RegExp(r'/$'), '')}$normalized',
    );
  }

  /// 仅网页版：这些文件域名不回跨域头，浏览器里改走页面同源代理
  /// （`tool/serve_web.py` 转发 `/files/` 与 `/exam-cdn/`）。原生端不改写。
  static String _previewFileUrl(String value) {
    if (!kIsWeb) return value;
    final proxied = webSameOriginUrl(value, Uri.base);
    if (proxied != value || _previewMediaOrigin.isEmpty) return proxied;
    final allowed = Uri.tryParse(_previewMediaOrigin);
    final target = Uri.tryParse(value);
    if (allowed == null ||
        target == null ||
        !target.path.startsWith('/files/') ||
        target.scheme != allowed.scheme ||
        target.host != allowed.host ||
        target.port != allowed.port ||
        target.userInfo.isNotEmpty) {
      return value;
    }
    final page = Uri.base;
    return Uri(
      scheme: page.scheme,
      host: page.host,
      port: page.hasPort ? page.port : null,
      path: target.path,
      query: target.hasQuery ? target.query : null,
      fragment: target.hasFragment ? target.fragment : null,
    ).toString();
  }

  static const _artApiHost = 'art-api.yyzl0931.com';
  static const _examCdnHost = 'exam-cdn.yyzl0931.com';

  /// 把新后端 `/files/...` 与阅卷 CDN 的绝对地址换成 [page] 同源路径：
  /// `https://art-api…/files/x` → `<origin>/files/x`，
  /// `https://exam-cdn…/x` → `<origin>/exam-cdn/x`。其它地址原样返回。
  @visibleForTesting
  static String webSameOriginUrl(String value, Uri page) {
    final target = Uri.tryParse(value);
    if (target == null ||
        target.scheme != 'https' ||
        target.userInfo.isNotEmpty ||
        target.port != 443) {
      return value;
    }
    final String path;
    if (target.host == _artApiHost && target.path.startsWith('/files/')) {
      path = target.path;
    } else if (target.host == _examCdnHost && target.path.length > 1) {
      path = '/exam-cdn${target.path}';
    } else {
      return value;
    }
    final origin = Uri(
      scheme: page.scheme,
      host: page.host,
      port: page.hasPort ? page.port : null,
    ).toString();
    final query = target.hasQuery ? '?${target.query}' : '';
    final fragment = target.hasFragment ? '#${target.fragment}' : '';
    return '$origin$path$query$fragment';
  }
}
