// 大整数安全 JSON：单遍 code unit 扫描与原来逐字符 + 正则的实现逐字节一致；
// 超过 64KB 的响应在 compute 里解码，结果与同步解码相同。
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/big_int_safe_transformer.dart';

/// 改写前的实现，原样保留作对照。
abstract final class _Legacy {
  static final _bigIntRe = RegExp(r'([:\[,]\s*)(-?\d{16,})(?=\s*[,\}\]])');

  static String patch(String raw) {
    final out = StringBuffer();
    var i = 0;
    var inString = false;
    var escape = false;
    while (i < raw.length) {
      final ch = raw[i];
      if (inString) {
        out.write(ch);
        if (escape) {
          escape = false;
        } else if (ch == r'\') {
          escape = true;
        } else if (ch == '"') {
          inString = false;
        }
        i++;
        continue;
      }
      if (ch == '"') {
        inString = true;
        out.write(ch);
        i++;
        continue;
      }
      final match = _bigIntRe.matchAsPrefix(raw, i);
      if (match != null) {
        out.write('${match.group(1)}"${match.group(2)}"');
        i = match.end;
        continue;
      }
      out.write(ch);
      i++;
    }
    return out.toString();
  }

  static dynamic decode(String raw) {
    if (raw.isEmpty) return null;
    final patched = patch(raw);
    try {
      return jsonDecode(patched);
    } catch (_) {
      return jsonDecode(raw);
    }
  }
}

const _cases = <String>[
  '{"id":1801911384317390848,"name":"素描静物"}',
  '{"id":-1801911384317390848,"n":-12,"m":-123456789012345}',
  '[1801911384317390848,1801911384317390849, 1801911384317390850 ]',
  '{"a":{"b":[{"c":2065012345678901234},{"d":[9007199254740993]}]}}',
  '{"text":"雪花 1801911384317390848 在字符串里","ids":"1,2,1801911384317390848"}',
  '{"esc":"引号 \\" 后 :1801911384317390848, 不动","v":1801911384317390848}',
  '{"k" : 1801911384317390848 , "k2"\t:\n1801911384317390848\r\n}',
  '{"float":1801911384317390848.5,"exp":1801911384317390848e3}',
  '{"short":123456789012345,"edge":1234567890123456}',
  '{"neg":-1234567890123456,"negShort":-1,"zero":0}',
  '{"nbsp":\u00a01801911384317390848\u3000}',
  '{"unterminated":"abc',
  '{"trail":1801911384317390848',
  '[[[[1801911384317390848]]]]',
  ':,[-',
  '',
  '{"中文键":"色彩","分数":[88.5,-3,1801911384317390848],"空":null,"真":true}',
  r'{"backslash":"C:\\path\\","after":1801911384317390848}',
];

String _randomJson(Random rng, int depth) {
  String scalar() {
    switch (rng.nextInt(7)) {
      case 0:
        return '${rng.nextBool() ? '-' : ''}${List.generate(14 + rng.nextInt(6), (_) => rng.nextInt(10)).join()}';
      case 1:
        return '${rng.nextInt(1000) - 500}';
      case 2:
        return '"${['素描', '色彩', '速写', r'a\"b', '1801911384317390848', ':,[', r'\\'][rng.nextInt(7)]}"';
      case 3:
        return '${rng.nextDouble() * 100}';
      case 4:
        return ['true', 'false', 'null'][rng.nextInt(3)];
      case 5:
        return '1801911384317390848';
      default:
        return '-2065012345678901234';
    }
  }

  String ws() => [' ', '', '\n', '\t', ''][rng.nextInt(5)];
  if (depth <= 0 || rng.nextInt(3) == 0) return scalar();
  final count = rng.nextInt(5);
  if (rng.nextBool()) {
    return '[${List.generate(count, (_) => '${ws()}${_randomJson(rng, depth - 1)}${ws()}').join(',')}]';
  }
  return '{${List.generate(count, (i) => '"k$i${['', '中', '"', r'\'][rng.nextInt(2)]}"${ws()}:${ws()}${_randomJson(rng, depth - 1)}${ws()}').join(',')}}';
}

void main() {
  test('patch output is byte-identical to the legacy scanner', () {
    for (final raw in _cases) {
      expect(
        BigIntSafeTransformer.patchBigIntLiteralsOutsideStrings(raw),
        _Legacy.patch(raw),
        reason: raw,
      );
    }
    final rng = Random(20261201);
    for (var i = 0; i < 3000; i++) {
      final raw = _randomJson(rng, 5);
      expect(
        BigIntSafeTransformer.patchBigIntLiteralsOutsideStrings(raw),
        _Legacy.patch(raw),
        reason: raw,
      );
    }
  });

  test('decoded values match the legacy decoder', () {
    for (final raw in _cases.where((raw) {
      try {
        _Legacy.decode(raw);
        return true;
      } catch (_) {
        return false;
      }
    })) {
      expect(
        jsonEncode(decodeBigIntSafeJson(raw)),
        jsonEncode(_Legacy.decode(raw)),
        reason: raw,
      );
    }
    final decoded = decodeBigIntSafeJson(_cases[1]) as Map;
    expect(decoded['id'], '-1801911384317390848');
    expect(decoded['m'], -123456789012345);
  });

  test('requests keep big integers as strings', () {
    expect(
      encodeBigIntSafeJson({'id': '1801911384317390848', '名': '速写'}),
      '{"id":"1801911384317390848","名":"速写"}',
    );
  });

  test('responses over 64KB decode in compute with the same result', () async {
    final rows = [
      for (var i = 0; i < 2000; i++)
        {
          'id': 1801911384317390848 + i,
          'title': '色彩风景写生第$i张',
          'score': -i,
        },
    ];
    final raw = jsonEncode({'code': 0, 'data': rows});
    final bytes = Uint8List.fromList(utf8.encode(raw));
    expect(bytes.length, greaterThan(BigIntSafeTransformer.computeThresholdBytes));

    Future<dynamic> run(List<Uint8List> chunks) {
      return const BigIntSafeTransformer().transformResponse(
        RequestOptions(path: '/x'),
        ResponseBody(Stream.fromIterable(chunks), 200),
      );
    }

    final half = bytes.length ~/ 2;
    final viaCompute = await run([
      Uint8List.sublistView(bytes, 0, half),
      Uint8List.sublistView(bytes, half),
    ]);
    expect(jsonEncode(viaCompute), jsonEncode(_Legacy.decode(raw)));
    final first = (viaCompute as Map)['data'][0] as Map;
    expect(first['id'], '1801911384317390848');
    expect(first['title'], '色彩风景写生第0张');

    final small = await run([Uint8List.fromList(utf8.encode('{"id":1801911384317390848}'))]);
    expect(small, {'id': '1801911384317390848'});
  });
}
