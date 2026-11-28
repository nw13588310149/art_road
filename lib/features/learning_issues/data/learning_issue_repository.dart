import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';

final learningIssueRepositoryProvider = Provider<LearningIssueRepository>((ref) {
  return LearningIssueRepository(ref.watch(markingApiClientProvider));
});

class LearningIssueRepository {
  const LearningIssueRepository(this._client);
  final ApiClient _client;

  Future<ApiResponse> getSummary({String? studentId, String? status}) =>
      _client.get(
        '/app/learning-issues',
        queryParameters: {
          'studentId': ?studentId,
          'status': ?status,
        },
      );

  Future<ApiResponse> create({
    required String studentId,
    required String subject,
    required String title,
    required String observation,
    required String suggestion,
    required String sourceType,
    required String sourceId,
    required String sourceTitle,
    required String reviewAt,
  }) =>
      _client.post(
        '/app/learning-issues',
        data: {
          'studentId': studentId,
          'subject': subject,
          'title': title,
          'observation': observation,
          'suggestion': suggestion,
          'sourceType': sourceType,
          'sourceId': sourceId,
          'sourceTitle': sourceTitle,
          'reviewAt': reviewAt,
        },
      );

  Future<ApiResponse> resolve(String id, String note) =>
      _client.post('/app/learning-issues/$id/resolve', data: {'note': note});
}
