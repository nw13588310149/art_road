import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/features/study_center/data/study_logic.dart';
import 'package:the_road_of_art_flutter/features/study_center/ui/staff/staff_score_charts.dart';

Future<void> pumpCard(
  WidgetTester tester,
  List<GroupStat> groups, {
  double maxBodyHeight = 280,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 360,
            child: StaffCampusCard(
              groups: groups,
              overallAverage: 246,
              fullScore: 300,
              subjectLabel: '总分',
              maxBodyHeight: maxBodyHeight,
            ),
          ),
        ),
      ),
    ),
  );
}

GroupStat _group(int i) {
  return GroupStat(
    name: '校区$i',
    count: 10 + i,
    average: 250 - i.toDouble(),
    max: 280,
  );
}

void main() {
  testWidgets('三所校区完整放进卡片，不裁切最后一行', (tester) async {
    await pumpCard(tester, [for (var i = 0; i < 3; i++) _group(i)]);
    final listBottom = tester.getRect(find.byType(Scrollable)).bottom;
    final lastLine = tester.getRect(find.text('12 人参考 · 最高 280 分'));
    expect(lastLine.bottom, lessThanOrEqualTo(listBottom));
  });

  testWidgets('校区对比超出最大高度后在卡片内滚动，不显示滚动条', (tester) async {
    final groups = [for (var i = 0; i < 8; i++) _group(i)];
    await pumpCard(tester, groups);

    final scrollable = find.byType(Scrollable);
    expect(scrollable, findsOneWidget);
    expect(tester.getSize(scrollable).height, 280);
    expect(tester.getSize(find.byType(StaffCampusCard)).height, lessThan(420));
    expect(find.byType(Scrollbar), findsNothing);
    expect(find.byType(RawScrollbar), findsNothing);
    expect(find.text('校区0'), findsOneWidget);
    expect(find.text('校区7'), findsNothing);

    await tester.drag(scrollable, const Offset(0, -800));
    await tester.pump();

    expect(find.text('校区7'), findsOneWidget);
  });
}
