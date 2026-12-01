import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/campus/teaching_overview_fixtures.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/data/teaching_overview_repository.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/ui/artwork_sync_note.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/ui/teaching_overview_page.dart';

const _incompleteReport =
    '作品数量、点评超时、点评及时率及批改率仅统计已同步作品；复核超时按复核池记录统计，签到按课堂记录统计。';
const _completeReport = '作品数据已与机构端同步（最近 30 天）；复核超时按复核池记录统计，签到按课堂记录统计。';

class _FakeRepo implements TeachingOverviewRepository {
  _FakeRepo({required this.report, required this.sync});

  final ApiResponse report;
  final ApiResponse sync;
  int syncCalls = 0;

  @override
  Future<ApiResponse> load(TeachingRequest request) async => report;

  @override
  Future<ApiResponse> artworkSync() async {
    syncCalls++;
    return sync;
  }

  @override
  Future<ApiResponse> followUp(String id, String status, String note) async =>
      const ApiResponse(code: 0, msg: 'ok');
}

const _syncJson = <String, dynamic>{
  'complete': true,
  'syncedAt': '2026-11-19 09:30:00',
  'windowDays': 30,
};

Future<void> _pumpReport(
  WidgetTester tester,
  _FakeRepo repo,
  TeachingReport report,
) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        teachingOverviewRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: TeachingReportPage(
            initial: (report: report, campus: '', parameter: ''),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('统计口径文案', () {
    test('不完整、认不出或请求失败时保持原文；完整时写同步窗口与时间', () {
      expect(teachingReportSyncNote(null), _incompleteReport);
      expect(
        teachingReportSyncNote(
          ArtworkSyncStatus.tryParse({..._syncJson, 'complete': false}),
        ),
        _incompleteReport,
      );
      expect(ArtworkSyncStatus.tryParse({'syncedAt': null}), isNull);
      expect(
        teachingReportSyncNote(ArtworkSyncStatus.tryParse(_syncJson)),
        _completeReport,
      );
      expect(
        principalOverviewSyncNote(null),
        '作品提交、点评超时、点评及时率及批改率仅统计已同步作品；复核池按实际复核记录统计。',
      );
      expect(
        principalOverviewSyncNote(ArtworkSyncStatus.tryParse(_syncJson)),
        '作品数据已与机构端同步（最近 30 天，2026-11-19 09:30 更新）；复核池按实际复核记录统计。',
      );
    });
  });

  group('教学报表页', () {
    testWidgets('返回数组的报表读 artwork-sync：完整时切换文案', (tester) async {
      final repo = _FakeRepo(
        report: const ApiResponse(code: 0, msg: 'ok', data: <Object>[]),
        sync: const ApiResponse(code: 0, msg: 'ok', data: _syncJson),
      );
      await _pumpReport(tester, repo, TeachingReport.teachers);
      expect(find.text(_completeReport), findsOneWidget);
      expect(repo.syncCalls, 1);
    });

    testWidgets('artwork-sync 请求失败时保持原文', (tester) async {
      final repo = _FakeRepo(
        report: const ApiResponse(code: 0, msg: 'ok', data: <Object>[]),
        sync: const ApiResponse(code: 500, msg: '服务繁忙'),
      );
      await _pumpReport(tester, repo, TeachingReport.groupClasses);
      expect(find.text(_incompleteReport), findsOneWidget);
    });

    testWidgets('返回对象的报表直接用对象里的 artworkSync，不另外请求', (tester) async {
      final repo = _FakeRepo(
        report: const ApiResponse(
          code: 0,
          msg: 'ok',
          data: <String, dynamic>{
            'records': <Object>[],
            'total': 0,
            'size': 24,
            'artworkSync': <String, dynamic>{
              'complete': false,
              'syncedAt': '2026-11-19 09:30:00',
              'windowDays': 30,
            },
          },
        ),
        sync: const ApiResponse(code: 0, msg: 'ok', data: _syncJson),
      );
      await _pumpReport(tester, repo, TeachingReport.reviewChain);
      expect(find.text(_incompleteReport), findsOneWidget);
      expect(repo.syncCalls, 0);
    });
  });

  group('演示夹具', () {
    late DemoRouter marking;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await DemoStore.init();
      await DemoStore.reset();
      marking = DemoRouter('artwork-sync-test');
      registerTeachingOverviewFixtures(marking);
    });

    Object? get(String path, DemoAccount account) {
      final match = marking.match('GET', path)!;
      return match.handler(
        DemoRequest(
          method: 'GET',
          path: path,
          query: const <String, dynamic>{},
          body: const <String, dynamic>{},
          headers: <String, dynamic>{'school-token': account.token},
          pathParams: match.params,
        ),
      );
    }

    test('对象报表和状态接口给同一份完整的 artworkSync，学生 403', () {
      final status = get('/school/teaching/artwork-sync', DemoAccounts.teacher)
          as Map<String, dynamic>;
      expect(status['complete'], isTrue);
      expect(status['windowDays'], 30);
      expect(
        status['syncedAt'],
        matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:(00|30):00$')),
      );

      for (final (path, account) in [
        ('/school/principal/overview', DemoAccounts.principal),
        ('/school/principal/review-chain', DemoAccounts.principal),
        ('/school/teacher/performance', DemoAccounts.teacher),
      ]) {
        final body = get(path, account) as Map<String, dynamic>;
        expect(body['artworkSync'], status, reason: path);
      }
      expect(
        get('/school/teaching/artwork-sync', DemoAccounts.principal),
        status,
      );
      expect(
        () => get('/school/teaching/artwork-sync', DemoAccounts.student),
        throwsA(isA<DemoApiException>().having((e) => e.code, 'code', 403)),
      );
    });
  });
}
