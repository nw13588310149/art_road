import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/widgets/image_ask_layer.dart';

const _hold = Duration(milliseconds: 700);

void main() {
  late ui.Image picture;
  final requests = <ImageAskRequest>[];

  setUpAll(() async {
    picture = await createTestImage(width: 8, height: 6);
  });

  setUp(requests.clear);

  tearDown(() {
    for (final request in requests) {
      request.dispose();
    }
  });

  tearDownAll(() => picture.dispose());

  Future<void> pumpLayer(
    WidgetTester tester,
    Widget child, {
    bool withHandler = true,
  }) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (withHandler)
            imageAskHandlerProvider.overrideWithValue(requests.add),
        ],
        child: MaterialApp(
          home: ImageAskLayer(
            child: Scaffold(body: Center(child: child)),
          ),
        ),
      ),
    );
  }

  Widget image({
    double width = 300,
    double height = 200,
    String? label,
    Key key = const ValueKey('picture'),
  }) {
    return RawImage(
      key: key,
      image: picture,
      width: width,
      height: height,
      fit: BoxFit.cover,
      debugImageLabel: label,
    );
  }

  Future<void> hold(WidgetTester tester, Finder finder) async {
    final gesture = await tester.startGesture(tester.getCenter(finder));
    await tester.pump(_hold);
    await gesture.up();
    await tester.pump();
  }

  testWidgets('holding a marked image asks with its source', (tester) async {
    await pumpLayer(
      tester,
      ImageAskSource(
        title: '静物组合',
        subject: '素描',
        child: ImageAskSource(
          src: '/files/works/still-life.jpg',
          child: image(),
        ),
      ),
    );

    await hold(tester, find.byKey(const ValueKey('picture')));

    expect(requests, hasLength(1));
    final request = requests.single;
    expect(request.src, '/files/works/still-life.jpg');
    expect(request.title, '静物组合');
    expect(request.subject, '素描');
    expect(request.origin, ImageAskOrigin.page);
    expect(request.snapshot, isNotNull);
    expect(request.snapshot!.width, 8);
  });

  testWidgets('an unmarked image falls back to what is on screen', (
    tester,
  ) async {
    await pumpLayer(tester, image());

    await hold(tester, find.byKey(const ValueKey('picture')));

    expect(requests, hasLength(1));
    expect(requests.single.src, isEmpty);
    expect(requests.single.snapshot, isNotNull);
  });

  testWidgets('demo assets and network images keep their address', (
    tester,
  ) async {
    await pumpLayer(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          image(
            key: const ValueKey('demo'),
            label: 'assets/demo/art/sketch-bust-1.jpg - Resized(600×400)',
          ),
          image(
            key: const ValueKey('remote'),
            label: 'https://files.example.com/works/1.jpg',
          ),
        ],
      ),
    );

    await hold(tester, find.byKey(const ValueKey('demo')));
    await hold(tester, find.byKey(const ValueKey('remote')));

    expect(requests.map((r) => r.src), [
      'asset:assets/demo/art/sketch-bust-1.jpg',
      'https://files.example.com/works/1.jpg',
    ]);
  });

  testWidgets('interface art, small images and opted-out areas stay quiet', (
    tester,
  ) async {
    await pumpLayer(
      tester,
      Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          image(
            key: const ValueKey('banner'),
            label: 'assets/images/home/banner.png',
          ),
          ImageAskSource(
            src: 'assets/images/brand/meiyuji_logo.png',
            child: image(key: const ValueKey('logo')),
          ),
          image(key: const ValueKey('thumb'), width: 300, height: 96),
          ImageAskOptOut(
            child: ImageAskSource(
              src: '/files/faces/1.jpg',
              child: image(key: const ValueKey('face')),
            ),
          ),
        ],
      ),
    );

    for (final key in ['banner', 'logo', 'thumb', 'face']) {
      await hold(tester, find.byKey(ValueKey(key)));
    }

    expect(requests, isEmpty);
  });

  testWidgets('taps, drags and existing long presses keep working', (
    tester,
  ) async {
    var taps = 0;
    var longPresses = 0;
    await pumpLayer(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(onTap: () => taps += 1, child: image()),
          GestureDetector(
            onLongPress: () => longPresses += 1,
            child: image(key: const ValueKey('menu')),
          ),
        ],
      ),
    );

    await tester.tap(find.byKey(const ValueKey('picture')));
    await tester.pump();
    expect(taps, 1);
    expect(requests, isEmpty);

    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('picture'))),
    );
    await drag.moveBy(const Offset(0, 60));
    await tester.pump(_hold);
    await drag.up();
    await tester.pump();
    expect(requests, isEmpty);

    await hold(tester, find.byKey(const ValueKey('menu')));
    expect(longPresses, 1);
    expect(requests, isEmpty);

    // 只有点按的图片：按住就是问图，点按不再触发。
    await hold(tester, find.byKey(const ValueKey('picture')));
    expect(taps, 1);
    expect(requests, hasLength(1));
  });

  testWidgets('a second finger turns the hold into a pinch', (tester) async {
    await pumpLayer(tester, image());
    final center = tester.getCenter(find.byKey(const ValueKey('picture')));

    final first = await tester.startGesture(center, pointer: 1);
    await tester.pump(const Duration(milliseconds: 100));
    final second = await tester.startGesture(
      center + const Offset(40, 0),
      pointer: 2,
    );
    await tester.pump(_hold);
    await first.up();
    await second.up();
    await tester.pump();

    expect(requests, isEmpty);

    // 手指都抬起后，下一次长按照常生效。
    await hold(tester, find.byKey(const ValueKey('picture')));
    expect(requests, hasLength(1));
  });

  testWidgets('an image under a transparent button is still found', (
    tester,
  ) async {
    var taps = 0;
    await pumpLayer(
      tester,
      SizedBox(
        width: 300,
        height: 200,
        child: Stack(
          children: [
            Positioned.fill(
              child: ImageAskSource(src: '/files/gallery/9.jpg', child: image()),
            ),
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('cover'),
                behavior: HitTestBehavior.opaque,
                onTap: () => taps += 1,
              ),
            ),
          ],
        ),
      ),
    );

    await hold(tester, find.byKey(const ValueKey('cover')));
    expect(requests.single.src, '/files/gallery/9.jpg');

    await tester.tap(find.byKey(const ValueKey('cover')));
    expect(taps, 1);
  });

  testWidgets('hidden tabs are not searched', (tester) async {
    await pumpLayer(
      tester,
      SizedBox(
        width: 300,
        height: 200,
        child: IndexedStack(
          index: 1,
          children: [
            ImageAskSource(src: '/files/hidden.jpg', child: image()),
            const ColoredBox(
              key: ValueKey('shown'),
              color: Colors.white,
              child: SizedBox.expand(),
            ),
          ],
        ),
      ),
    );

    await hold(tester, find.byKey(const ValueKey('shown')));

    expect(requests, isEmpty);
  });

  testWidgets('without a handler the layer does not join the gesture', (
    tester,
  ) async {
    var taps = 0;
    await pumpLayer(
      tester,
      GestureDetector(onTap: () => taps += 1, child: image()),
      withHandler: false,
    );

    // 没有别的识别器时，按多久抬手都算一次点按。
    await hold(tester, find.byKey(const ValueKey('picture')));

    expect(taps, 1);
    expect(requests, isEmpty);
  });

  testWidgets('the right mouse button is ignored', (tester) async {
    await pumpLayer(tester, image());

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('picture'))),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pump(_hold);
    await gesture.up();
    await tester.pump();

    expect(requests, isEmpty);
  });
}
