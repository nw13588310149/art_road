import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'snowflake_id.dart';

/// Dio Transformer，在 JSON 解码前把 16+ 位整数替换成 JSON 字符串。
///
/// ### 背景
/// Web 端 Dart 使用 JavaScript `Number`（IEEE-754 双精度浮点），能精确表示的
/// 最大整数为 2^53 ≈ 9 × 10¹⁵（15~16 位）。后端雪花 ID（Snowflake）为
/// 19 位，直接交给 `jsonDecode` 解析后末几位会被截断：
///   `1801911384317390848` → `1801911384317390850`（丢 2）
///
/// ### 修复方案
/// - **响应**：在 `jsonDecode` 之前，把 JSON 文本中作为 **值** 出现的 16+ 位整数
///   用双引号包裹，使其在解码后保持为 `String` 而非精度受损的 `double`。
/// - **请求**：序列化前递归把 `classId` / `id` 等雪花字段强制保持为 String，
///   并对 `jsonEncode` 输出再做一次大整数引号兜底。
///
/// 替换时 **跳过 JSON 字符串内部**，避免误改 `teacherIds` 等逗号分隔 id 字段。
class BigIntSafeTransformer implements Transformer {
  const BigIntSafeTransformer();

  /// 响应体解码：大整数引号兜底后再 `jsonDecode`。
  static dynamic decodeBigIntSafeJson(String raw) => _safeDecode(raw);

  /// 轻量解码：仅修补已知 id 字段上的大整数，适合 HTML 体量大的刷题列表。
  static dynamic decodeLightweightJson(String raw) {
    if (raw.isEmpty) return null;
    if (!_knownIdFieldRe.hasMatch(raw)) {
      return jsonDecode(raw);
    }
    final patched = raw.replaceAllMapped(
      _knownIdFieldRe,
      (m) => '"${m.group(1)}":"${m.group(2)}"',
    );
    try {
      return jsonDecode(patched);
    } catch (_) {
      return jsonDecode(raw);
    }
  }

  /// 请求体序列化：雪花 id 字段保持 String + 大整数引号兜底。
  static String encodeBigIntSafeJson(Object? data) => _safeEncode(data);

  /// 刷题等接口常见 id 字段；只匹配 JSON 键值，不会误改 HTML 字符串内容。
  static final RegExp _knownIdFieldRe = RegExp(
    r'"((?:id|practiceId|questionPracticeItemId|schoolId))"\s*:\s*(-?\d{16,})',
  );

  /// 仅在 JSON 字符串 **外部** 把裸大整数包上引号；没有需要修补的数字时原样
  /// 返回 [raw]，不复制。
  ///
  /// 匹配规则等价于正则 `([:\[,]\s*)(-?\d{16,})(?=\s*[,\}\]])`：
  ///   - `[:\[,]\s*` — 值上下文：对象的值（`:`）或数组元素（`[` / `,`）
  ///   - `-?\d{16,}` — 可选负号 + 至少 16 位数字
  ///   - `(?=\s*[,\}\]])` — 后面紧跟值终止符（确认是独立值，非字段名）
  ///
  /// 只扫一遍 code unit：字符串内部整段跳过，不够 16 位的数字（含负数）整段
  /// 跳过，只在命中时才按段拷贝。
  @visibleForTesting
  static String patchBigIntLiteralsOutsideStrings(String raw) {
    StringBuffer? out;
    var copied = 0;
    final n = raw.length;
    var i = 0;
    while (i < n) {
      final c = raw.codeUnitAt(i);
      if (c == _quote) {
        i = _skipString(raw, i + 1);
        continue;
      }
      if (c != _colon && c != _comma && c != _openBracket) {
        i++;
        continue;
      }
      var j = i + 1;
      while (j < n && _isRegExpSpace(raw.codeUnitAt(j))) {
        j++;
      }
      final numberStart = j;
      if (j < n && raw.codeUnitAt(j) == _minus) j++;
      final digitsStart = j;
      while (j < n && _isDigit(raw.codeUnitAt(j))) {
        j++;
      }
      if (j - digitsStart < 16) {
        // 冒号 / 逗号 / 左括号后面不是大整数：空白、负号和数字都不可能再起一次匹配。
        i = j > i + 1 ? j : i + 1;
        continue;
      }
      var k = j;
      while (k < n && _isRegExpSpace(raw.codeUnitAt(k))) {
        k++;
      }
      if (k < n) {
        final t = raw.codeUnitAt(k);
        if (t == _comma || t == _closeBrace || t == _closeBracket) {
          out ??= StringBuffer();
          out
            ..write(raw.substring(copied, numberStart))
            ..write('"')
            ..write(raw.substring(numberStart, j))
            ..write('"');
          copied = j;
        }
      }
      i = j;
    }
    if (out == null) return raw;
    out.write(raw.substring(copied));
    return out.toString();
  }

  /// 从字符串内容的第一个 code unit 开始，返回收尾引号之后的位置。
  static int _skipString(String raw, int i) {
    final n = raw.length;
    while (i < n) {
      final c = raw.codeUnitAt(i);
      if (c == _backslash) {
        i += 2;
      } else if (c == _quote) {
        return i + 1;
      } else {
        i++;
      }
    }
    return n;
  }

  static const _quote = 0x22;
  static const _backslash = 0x5C;
  static const _colon = 0x3A;
  static const _comma = 0x2C;
  static const _minus = 0x2D;
  static const _openBracket = 0x5B;
  static const _closeBracket = 0x5D;
  static const _closeBrace = 0x7D;

  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

  /// Dart `RegExp` 的 `\s`（与 [_bigIntRe] 保持一致）。
  static bool _isRegExpSpace(int c) {
    if (c == 0x20 || (c >= 0x09 && c <= 0x0D)) return true;
    if (c < 0xA0) return false;
    return c == 0xA0 ||
        c == 0x1680 ||
        (c >= 0x2000 && c <= 0x200A) ||
        c == 0x2028 ||
        c == 0x2029 ||
        c == 0x202F ||
        c == 0x205F ||
        c == 0x3000 ||
        c == 0xFEFF;
  }

  /// 请求体序列化：雪花 id 字段保持 String + 大整数引号兜底。
  static String _safeEncode(Object? data) {
    final coerced = coerceSnowflakeRequestData(data);
    final encoded = jsonEncode(coerced);
    return patchBigIntLiteralsOutsideStrings(encoded);
  }

  /// 将 JSON 文本中的大整数包裹为字符串，再走标准 `jsonDecode`。
  static dynamic _safeDecode(String raw) {
    if (raw.isEmpty) return null;
    final patched = patchBigIntLiteralsOutsideStrings(raw);
    if (identical(patched, raw)) {
      return jsonDecode(raw);
    }
    try {
      return jsonDecode(patched);
    } catch (_) {
      // 补丁失败时退回原始 JSON，至少保证页面能渲染。
      return jsonDecode(raw);
    }
  }

  // ── Transformer interface ──────────────────────────────────────────────────

  @override
  Future<String> transformRequest(RequestOptions options) async {
    final data = options.data;
    if (data == null) return '';
    if (data is String) return data;
    if (data is FormData) return data.toString();
    return _safeEncode(data);
  }

  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody responseBody,
  ) async {
    final responseType = options.responseType;

    // 流式响应：原样返回。
    if (responseType == ResponseType.stream) {
      return responseBody;
    }

    // 收集所有字节。
    final builder = BytesBuilder(copy: false);
    await for (final chunk in responseBody.stream) {
      builder.add(chunk);
    }
    final bytes = builder.takeBytes();

    // 二进制响应：返回 Uint8List。
    if (responseType == ResponseType.bytes) {
      return bytes;
    }

    if (responseType == ResponseType.plain) {
      return utf8.decode(bytes, allowMalformed: true);
    }

    // JSON（默认）：大响应放到后台 isolate 解码，不占 UI 线程。
    final job = (
      bytes: bytes,
      lightweight: options.extra['lightweightJson'] == true,
    );
    if (bytes.length > computeThresholdBytes) {
      return compute(decodeJsonResponseBytes, job);
    }
    return decodeJsonResponseBytes(job);
  }

  /// 超过这个字节数的 JSON 响应用 `compute` 解码。
  static const computeThresholdBytes = 64 * 1024;
}

/// JSON 响应字节 → Dart 对象；刷题大 payload 走轻量解码，其余走通用安全解码。
/// 解析失败时原样返回字符串，让上层 `_toApiResponse` 兜底。
dynamic decodeJsonResponseBytes(({Uint8List bytes, bool lightweight}) job) {
  final rawStr = utf8.decode(job.bytes, allowMalformed: true);
  if (rawStr.trim().isEmpty) return null;
  try {
    if (job.lightweight) {
      return decodeLightweightJson(rawStr);
    }
    return BigIntSafeTransformer._safeDecode(rawStr);
  } catch (_) {
    return rawStr;
  }
}

/// 响应 JSON 文本安全解码（16+ 位整数 → String）。
dynamic decodeBigIntSafeJson(String raw) =>
    BigIntSafeTransformer.decodeBigIntSafeJson(raw);

/// 请求 JSON 安全编码（雪花 id 字段 → 带引号字符串）。
String encodeBigIntSafeJson(Object? data) =>
    BigIntSafeTransformer.encodeBigIntSafeJson(data);

/// 轻量 JSON 解码（仅修补已知 id 字段大整数）。
dynamic decodeLightweightJson(String raw) =>
    BigIntSafeTransformer.decodeLightweightJson(raw);
