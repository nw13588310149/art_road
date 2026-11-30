// 页面外层的灰度滤镜：没开时不推 color filter 层、不强制合成；开关切换不丢子树状态。
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/widgets/conditional_color_filter.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/ui/widgets/page_tool_overlay.dart';

const _gray = ColorFilter.matrix(pageGrayscaleMatrix);

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int value = 0;

  @override
  Widget build(BuildContext context) => Text(
    '$value',
    textDirection: TextDirection.ltr,
  );
}

int _colorFilterLayers(WidgetTester tester) {
  var count = 0;
  void visit(Layer? layer) {
    while (layer != null) {
      if (layer is ColorFilterLayer) count++;
      if (layer is ContainerLayer) visit(layer.firstChild);
      layer = layer.nextSibling;
    }
  }

  visit(tester.binding.renderViews.first.debugLayer);
  return count;
}

Widget _host(ColorFilter? filter) => Center(
  child: ConditionalColorFilter(
    colorFilter: filter,
    child: const ColoredBox(
      color: Color(0xFF715EFE),
      child: SizedBox(width: 40, height: 40, child: _Counter()),
    ),
  ),
);

void main() {
  testWidgets('no layer while inactive, one layer while active', (
    tester,
  ) async {
    await tester.pumpWidget(_host(null));
    final box = tester.renderObject<RenderConditionalColorFilter>(
      find.byType(ConditionalColorFilter),
    );
    expect(_colorFilterLayers(tester), 0);
    expect(box.needsCompositing, isFalse);

    tester.state<_CounterState>(find.byType(_Counter)).value = 7;
    await tester.pumpWidget(_host(_gray));
    expect(_colorFilterLayers(tester), 1);
    expect(box.needsCompositing, isTrue);
    expect(tester.state<_CounterState>(find.byType(_Counter)).value, 7);

    await tester.pumpWidget(_host(null));
    expect(_colorFilterLayers(tester), 0);
    expect(box.needsCompositing, isFalse);
    expect(tester.state<_CounterState>(find.byType(_Counter)).value, 7);
  });

  testWidgets('active filter pushes the same layer as ColorFiltered', (
    tester,
  ) async {
    ColorFilterLayer? only() {
      ColorFilterLayer? found;
      void visit(Layer? layer) {
        while (layer != null) {
          if (layer is ColorFilterLayer) found = layer;
          if (layer is ContainerLayer) visit(layer.firstChild);
          layer = layer.nextSibling;
        }
      }

      visit(tester.binding.renderViews.first.debugLayer);
      return found;
    }

    await tester.pumpWidget(_host(_gray));
    final ours = only()!;
    final oursChild = ours.firstChild.runtimeType;
    await tester.pumpWidget(
      const Center(
        child: ColorFiltered(
          colorFilter: _gray,
          child: ColoredBox(
            color: Color(0xFF715EFE),
            child: SizedBox(width: 40, height: 40, child: _Counter()),
          ),
        ),
      ),
    );
    final reference = only()!;
    expect(ours.colorFilter, reference.colorFilter);
    expect(oursChild, reference.firstChild.runtimeType);
  });
}
