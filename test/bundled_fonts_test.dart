import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();

  test('every font asset in pubspec exists', () {
    final assets = RegExp(
      r'^\s+- asset: (assets/fonts/.+)$',
      multiLine: true,
    ).allMatches(pubspec).map((m) => m.group(1)!.trim()).toList();
    expect(assets, isNotEmpty);
    for (final path in assets) {
      expect(File(path).existsSync(), isTrue, reason: path);
    }
  });

  test('PingFang SC bundles only w400–w600', () {
    final start = pubspec.indexOf('- family: PingFang SC');
    expect(start, isNonNegative);
    final next = pubspec.indexOf('- family:', start + 1);
    final block = pubspec.substring(start, next < 0 ? pubspec.length : next);
    final weights = RegExp(
      r'weight: (\d+)',
    ).allMatches(block).map((m) => int.parse(m.group(1)!)).toSet();
    expect(weights, {400, 500, 600});
  });
}
