// 题库为空：不再对三类练习各初始化一次，只显示一个「题库暂时还没有题目」空状态。
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/network/api_client.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/features/quiz_practice/data/quiz_practice_repository.dart';
import 'package:the_road_of_art_flutter/features/quiz_practice/state/quiz_practice_controller.dart';
import 'package:the_road_of_art_flutter/features/quiz_practice/state/quiz_practice_state.dart';

class _EmptyBankRepository extends QuizPracticeRepository {
  _EmptyBankRepository({required super.client, required this.summary});

  final Map<String, dynamic> summary;
  final List<String> created = [];

  @override
  Future<ApiResponse> getSummary({required String schoolId}) async =>
      ApiResponse(code: 0, msg: 'ok', data: summary);

  @override
  Future<ApiResponse> createPractice({
    required String schoolId,
    required String practiceType,
    int size = 25,
  }) async {
    created.add(practiceType);
    return ApiResponse.failure(quizBankEmptyMessage, code: 500);
  }
}

Map<String, dynamic> _nullSummary({bool? empty}) => <String, dynamic>{
  for (final type in const ['sequence', 'random', 'exam', 'error'])
    type: <String, dynamic>{
      'practiceId': null,
      'allCount': 0,
      'doneCount': 0,
      'errorCount': 0,
      'notDoneCount': 0,
      'status': null,
    },
  'empty': ?empty,
};

Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late ApiClient client;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    client = ApiClient(
      storage: AppStorage(await SharedPreferences.getInstance()),
    );
  });

  test(
    'summary with empty: true shows the empty state without creating',
    () async {
      final repo = _EmptyBankRepository(
        client: client,
        summary: _nullSummary(empty: true),
      );
      final controller = QuizPracticeController(
        repository: repo,
        schoolId: '0',
      );
      await _settle();
      expect(controller.state.bankEmpty, isTrue);
      expect(controller.state.errorMessage, isEmpty);
      expect(repo.created, isEmpty);
      controller.dispose();
    },
  );

  test('a create rejected as empty bank stops after the first type', () async {
    final repo = _EmptyBankRepository(client: client, summary: _nullSummary());
    final controller = QuizPracticeController(repository: repo, schoolId: '0');
    await _settle();
    expect(repo.created, ['sequence']);
    expect(controller.state.bankEmpty, isTrue);
    expect(controller.state.errorMessage, isEmpty);
    controller.dispose();
  });
}
