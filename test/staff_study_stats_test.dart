// 班级学情的统计在 state 层算：成绩、科目或打分规则变了才重算，搜索只影响排名表。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/features/study_center/state/staff_study_controller.dart';
import 'package:the_road_of_art_flutter/features/study_center/state/staff_study_stats.dart';

void main() {
  setUpAll(registerDemoFixtures);

  test('统计随科目重算，搜索时沿用同一份统计', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'token': DemoAccounts.teacher.token,
    });
    final prefs = await SharedPreferences.getInstance();
    await DemoStore.init();
    await DemoStore.reset();
    final container = ProviderContainer(
      overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
    );
    addTearDown(container.dispose);

    final controllerProvider = staffStudyControllerProvider('');
    container.listen(controllerProvider, (_, _) {});
    container.listen(staffStudyStatsProvider(''), (_, _) {});
    container.listen(staffRankedRowsProvider(''), (_, _) {});
    for (var i = 0; i < 100; i++) {
      final state = container.read(controllerProvider);
      if (!state.loading && !state.rowsLoading && state.rows.isNotEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final controller = container.read(controllerProvider.notifier);
    final rows = container.read(controllerProvider).rows;
    expect(rows, isNotEmpty);

    final total = container.read(staffStudyStatsProvider(''))!;
    expect(total.subjectLabel, '总分');
    expect(total.byGrade, isFalse);
    expect(total.summary.count, rows.length);
    expect(total.aboveAverage, inInclusiveRange(1, rows.length - 1));
    expect(
      total.buckets.fold<int>(0, (sum, bucket) => sum + bucket.count),
      rows.length,
    );
    expect(
      total.groups.fold<int>(0, (sum, group) => sum + group.count),
      rows.length,
    );
    expect(total.subjects.map((s) => s.subject.subjectName), [
      '素描',
      '色彩',
      '速写',
    ]);

    controller.setKeyword('林小雨');
    expect(
      identical(container.read(staffStudyStatsProvider('')), total),
      isTrue,
    );
    final matched = container.read(staffRankedRowsProvider(''));
    expect(matched.map((row) => row.studentName), ['林小雨']);

    controller.selectSubject('素描');
    final sketch = container.read(staffStudyStatsProvider(''))!;
    expect(identical(sketch, total), isFalse);
    expect(sketch.subjectLabel, '素描');
    expect(sketch.byGrade, isTrue);
    expect(sketch.buckets.first.label, 'A 档');
    expect(sketch.fullScore, 100);
    // 各科一行的数字不随所选科目变化。
    expect(
      sketch.subjects.first.summary.average,
      total.subjects.first.summary.average,
    );
  });
}
