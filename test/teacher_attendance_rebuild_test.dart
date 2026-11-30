// 签课管理只 watch 自己用到的字段：加载标记、提交标记、统计区间、历史记录这些
// 主视图不显示的字段变化时，页面不重建；名单轮询结果没变时也不写 state。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/campus/campus_a_registry.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/campus/campus_b_registry.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_fixtures.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/features/school/data/school_repository.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/data/teacher_attendance_data.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/data/teacher_repository.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/state/teacher_attendance_controller.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/state/teacher_attendance_state.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/ui/teacher_class_attendance_view.dart';

class _ProbeController extends TeacherAttendanceController {
  _ProbeController({
    required super.repository,
    required super.schoolRepository,
  }) : super(currentTeacherId: '');

  void emit(TeacherAttendanceState next) => state = next;
}

Future<ProviderContainer> _container(List<Override> overrides) async {
  final account = DemoAccounts.teacher;
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': account.token,
    'schoolId': '1',
    'mobile': account.mobile,
  });
  final prefs = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(AppStorage(prefs)),
      ...overrides,
    ],
  );
}

void main() {
  setUpAll(() {
    registerPlatformCoreFixtures(DemoBackend.platform);
    registerCampusFixturesPartA(DemoBackend.platform);
    registerCampusFixturesPartB(DemoBackend.platform);
  });

  testWidgets('unrelated attendance fields do not rebuild the page', (
    tester,
  ) async {
    _ProbeController? probe;
    final container = await _container([
      teacherAttendanceControllerProvider.overrideWith((ref) {
        final controller = _ProbeController(
          repository: ref.watch(teacherRepositoryProvider),
          schoolRepository: ref.watch(schoolRepositoryProvider),
        );
        probe = controller;
        ref.onDispose(controller.stopLiveSync);
        return controller;
      }),
    ]);
    tester.view.physicalSize = const Size(950, 780);
    tester.view.devicePixelRatio = 1;
    final previousHook = debugOnRebuildDirtyWidget;
    var rebuilds = 0;
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(body: TeacherClassAttendanceView(onBack: () {})),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('今日课程'), findsOneWidget);
      probe!.stopLiveSync();

      debugOnRebuildDirtyWidget = (element, builtOnce) {
        if (element.widget is TeacherClassAttendanceView) rebuilds++;
      };
      final base = probe!.state;
      final unrelated = <TeacherAttendanceState>[
        base.copyWith(loadingOverview: !base.loadingOverview),
        base.copyWith(loadingCourseIds: {'course-x'}),
        base.copyWith(submittingCourseIds: {'course-x'}),
        base.copyWith(range: TeacherAttendanceRange.month),
        base.copyWith(historyRecords: [...base.recentRecords]),
        base.copyWith(loadingHistory: true, historyError: 'x'),
      ];
      for (final next in unrelated) {
        probe!.emit(next);
        await tester.pump();
      }
      expect(rebuilds, 0, reason: '无关字段变化不应重建签课页');

      probe!.emit(probe!.state.copyWith(error: '网络异常'));
      await tester.pump();
      expect(rebuilds, 1, reason: '页面显示的字段变化时要重建一次');
    } finally {
      debugOnRebuildDirtyWidget = previousHook;
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  });

  test('a silent poll with an unchanged roster does not emit state', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final container = await _container([
      teacherAttendanceControllerProvider.overrideWith(
        (ref) => _ProbeController(
          repository: ref.watch(teacherRepositoryProvider),
          schoolRepository: ref.watch(schoolRepositoryProvider),
        ),
      ),
    ]);
    addTearDown(container.dispose);
    final sub = container.listen(
      teacherAttendanceControllerProvider,
      (_, _) {},
    );
    final controller = container.read(
      teacherAttendanceControllerProvider.notifier,
    );
    await controller.initialize();
    final courseId = controller.state.selectedCourseId;
    expect(courseId, isNotNull);
    var emits = 0;
    container.listen(teacherAttendanceControllerProvider, (_, _) => emits++);
    await controller.loadCourseDetail(courseId!, silent: true);
    expect(emits, 0);
    sub.close();
  });
}
