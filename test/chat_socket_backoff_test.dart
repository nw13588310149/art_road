// 长连接重连：5 / 10 / 20 / 40 / 60 秒退避加抖动，握手成功后归零，回到前台立即重连一次。
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/chat_socket_service.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _Storage extends Fake implements AppStorage {
  @override
  String token = 'test-session';
}

class _Sink extends Fake implements WebSocketSink {
  final sent = <dynamic>[];
  @override
  void add(dynamic data) => sent.add(jsonDecode(data as String));
  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}
}

class _Wire extends Fake implements WebSocketChannel {
  final inbound = StreamController<dynamic>();
  @override
  final _Sink sink = _Sink();
  @override
  Stream<dynamic> get stream => inbound.stream;
  @override
  int? closeCode;
}

class _FixedRandom implements math.Random {
  _FixedRandom(this.value);

  double value;

  @override
  double nextDouble() => value;

  @override
  bool nextBool() => value >= 0.5;

  @override
  int nextInt(int max) => (value * max).floor();
}

ChatSocketService _service(List<_Wire> wires, {double jitter = 0}) {
  return ChatSocketService(
    storage: _Storage(),
    baseUrl: 'http://127.0.0.1:8787/',
    random: _FixedRandom(jitter),
    openChannel: (_) {
      final wire = _Wire();
      wires.add(wire);
      return wire;
    },
  );
}

Future<void> _dropLast(WidgetTester tester, List<_Wire> wires) async {
  unawaited(wires.last.inbound.close());
  await tester.pump();
}

void main() {
  test('delays follow 5/10/20/40/60 s with up to 20% jitter', () {
    final wires = <_Wire>[];
    final noJitter = _service(wires);
    expect(
      [for (var i = 0; i < 7; i++) noJitter.nextReconnectDelay().inSeconds],
      [5, 10, 20, 40, 60, 60, 60],
    );
    final fullJitter = _service(wires, jitter: 0.999);
    final delays = [
      for (var i = 0; i < 5; i++) fullJitter.nextReconnectDelay().inMilliseconds,
    ];
    for (var i = 0; i < 5; i++) {
      final base = ChatSocketService.reconnectBackoffSeconds[i] * 1000;
      expect(delays[i], lessThanOrEqualTo(base));
      expect(delays[i], greaterThan(base * 0.8 - 1));
    }
  });

  testWidgets('backs off while failing and resets after the handshake', (
    tester,
  ) async {
    final wires = <_Wire>[];
    final service = _service(wires);
    service.connect();
    expect(wires, hasLength(1));

    // 握手前就断：5 → 10 → 20 秒。
    await _dropLast(tester, wires);
    await tester.pump(const Duration(milliseconds: 4900));
    expect(wires, hasLength(1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(wires, hasLength(2));

    await _dropLast(tester, wires);
    await tester.pump(const Duration(seconds: 9));
    expect(wires, hasLength(2));
    await tester.pump(const Duration(seconds: 2));
    expect(wires, hasLength(3));

    await _dropLast(tester, wires);
    await tester.pump(const Duration(seconds: 19));
    expect(wires, hasLength(3));
    await tester.pump(const Duration(seconds: 2));
    expect(wires, hasLength(4));

    // 握手成功后再断，回到 5 秒。
    wires.last.inbound.add('{"type":1001}');
    await tester.pump();
    expect(service.isConnected, isTrue);
    await _dropLast(tester, wires);
    await tester.pump(const Duration(seconds: 5));
    expect(wires, hasLength(5));

    service.dispose();
    for (final wire in wires) {
      unawaited(wire.inbound.close());
    }
    await tester.pump();
  });

  testWidgets('returning to the foreground reconnects at once', (tester) async {
    final wires = <_Wire>[];
    final service = _service(wires);
    service.connect();
    wires.last.inbound.add('{"type":1001}');
    await tester.pump();

    // 在线时回前台不重连。
    service.resumeFromBackground();
    expect(wires, hasLength(1));

    // 断线后进入退避等待，回前台立刻连。
    await _dropLast(tester, wires);
    await tester.pump(const Duration(seconds: 1));
    expect(wires, hasLength(1));
    service.resumeFromBackground();
    expect(wires, hasLength(2));
    // 原来那次退避已取消，不会再多连一次。
    await tester.pump(const Duration(seconds: 6));
    expect(wires, hasLength(2));

    // 主动断开后回前台不连。
    service.disconnect();
    service.resumeFromBackground();
    expect(wires, hasLength(2));

    service.dispose();
    for (final wire in wires) {
      unawaited(wire.inbound.close());
    }
    await tester.pump();
  });
}
