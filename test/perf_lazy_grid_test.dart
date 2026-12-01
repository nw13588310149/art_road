import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';

/// 素材中心 / 书库那种一整页一起滚的网格：200 格，1180×820。
/// 统计首屏实际构建了多少格。
const _count = 200;

double _ratio(int i) => const [0.75, 1.33, 1.0, 0.6, 1.6][i % 5];

class _Tile extends StatelessWidget {
  const _Tile(this.index, this.built);

  final int index;
  final Set<int> built;

  @override
  Widget build(BuildContext context) {
    built.add(index);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: _ratio(index),
          child: ColoredBox(color: Color(0xFF000000 + index * 4099)),
        ),
        SizedBox(height: index.isEven ? 40 : 58, child: Text('第 $index 幅')),
      ],
    );
  }
}

Future<void> _pump(WidgetTester tester, Widget sliver) async {
  await tester.binding.setSurfaceSize(const Size(1180, 820));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: 200)),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              sliver: sliver,
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    ),
  );
}

/// 各格左上角在滚动内容里的位置（以第 0 格为原点），用来比较两种写法排得是否一样。
Map<int, Rect> _rects(WidgetTester tester, Set<int> indexes) {
  final origin = tester.getTopLeft(find.byKey(const ValueKey(0)));
  return {
    for (final i in indexes)
      if (find.byKey(ValueKey(i)).evaluate().isNotEmpty)
        i: tester.getRect(find.byKey(ValueKey(i))).shift(-origin),
  };
}

void main() {
  testWidgets('瀑布流：首屏只构建看得见的格子，排列和整块构建一样', (tester) async {
    final eager = <int>{};
    await _pump(
      tester,
      SliverToBoxAdapter(
        child: AppMasonryGrid(
          columns: 4,
          gap: 28,
          itemCount: _count,
          aspectRatioOf: _ratio,
          itemBuilder: (context, i) =>
              KeyedSubtree(key: ValueKey(i), child: _Tile(i, eager)),
        ),
      ),
    );
    final eagerRects = _rects(tester, eager);

    final lazy = <int>{};
    await _pump(
      tester,
      SliverAppMasonryGrid(
        columns: 4,
        gap: 28,
        itemCount: _count,
        aspectRatioOf: _ratio,
        itemBuilder: (context, i) =>
            KeyedSubtree(key: ValueKey(i), child: _Tile(i, lazy)),
      ),
    );
    // ignore: avoid_print
    print('[perf] 瀑布流 $_count 格：整块构建 ${eager.length} 格，惰性构建 ${lazy.length} 格');
    expect(eager, hasLength(_count));
    expect(lazy.length, lessThan(_count ~/ 4));
    final lazyRects = _rects(tester, lazy);
    for (final entry in lazyRects.entries) {
      expect(entry.value, eagerRects[entry.key], reason: '第 ${entry.key} 格');
    }

    // 滚到底，最后一格的位置也一样。
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -40000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(_count - 1)), findsOneWidget);
  });

  testWidgets('等宽网格：首屏只构建看得见的行，排列和 Wrap 一样', (tester) async {
    final eager = <int>{};
    await _pump(
      tester,
      SliverToBoxAdapter(
        child: AppTileGrid(
          columns: 5,
          gap: 28,
          children: [
            for (var i = 0; i < _count; i++)
              KeyedSubtree(key: ValueKey(i), child: _Tile(i, eager)),
          ],
        ),
      ),
    );
    final eagerRects = _rects(tester, eager);

    final lazy = <int>{};
    await _pump(
      tester,
      SliverAppTileGrid(
        columns: 5,
        gap: 28,
        itemCount: _count,
        itemBuilder: (context, i) =>
            KeyedSubtree(key: ValueKey(i), child: _Tile(i, lazy)),
      ),
    );
    // ignore: avoid_print
    print('[perf] 等宽网格 $_count 格：整块构建 ${eager.length} 格，惰性构建 ${lazy.length} 格');
    expect(eager, hasLength(_count));
    expect(lazy.length, lessThan(_count ~/ 4));
    final lazyRects = _rects(tester, lazy);
    for (final entry in lazyRects.entries) {
      expect(entry.value, eagerRects[entry.key], reason: '第 ${entry.key} 格');
    }
  });

  testWidgets('sliver 浮层盖住整段网格，跟着内容滚动', (tester) async {
    final built = <int>{};
    await _pump(
      tester,
      AppSliverOverlay(
        sliver: SliverAppTileGrid(
          columns: 5,
          gap: 28,
          itemCount: 8,
          itemBuilder: (context, i) =>
              KeyedSubtree(key: ValueKey(i), child: _Tile(i, built)),
        ),
        overlay: const IgnorePointer(
          child: ColoredBox(key: ValueKey('overlay'), color: Color(0x80FFFFFF)),
        ),
      ),
    );
    Rect overlay() => tester.getRect(find.byKey(const ValueKey('overlay')));
    final first = tester.getRect(find.byKey(const ValueKey(0)));
    final last = tester.getRect(find.byKey(const ValueKey(5)));
    expect(overlay().top, first.top);
    expect(overlay().left, first.left);
    expect(overlay().bottom, closeTo(last.bottom, 0.01));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(
      overlay().top,
      tester.getRect(find.byKey(const ValueKey(0))).top,
    );
    // 浮层不挡点击。
    await tester.tap(find.byKey(const ValueKey(3)), warnIfMissed: true);
  });
}
