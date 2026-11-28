import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/learning_issue_models.dart';
import '../data/learning_issue_repository.dart';

final learningIssueSummaryProvider =
    FutureProvider.autoDispose<LearningIssueSummary>((ref) async {
  final response = await ref.watch(learningIssueRepositoryProvider).getSummary();
  if (response.code != 0) throw Exception(response.displayMsg);
  return LearningIssueSummary.fromJson(
    Map<String, dynamic>.from(response.data as Map),
  );
});

final learningIssueMutationProvider = Provider<LearningIssueMutation>((ref) {
  return LearningIssueMutation(ref.watch(learningIssueRepositoryProvider));
});

class LearningIssueMutation {
  const LearningIssueMutation(this._repository);

  final LearningIssueRepository _repository;

  Future<String?> create({
    required String studentId,
    required String subject,
    required String title,
    required String observation,
    required String suggestion,
    required String sourceType,
    required String sourceId,
    required String sourceTitle,
    required String reviewAt,
  }) async {
    final response = await _repository.create(
      studentId: studentId,
      subject: subject,
      title: title,
      observation: observation,
      suggestion: suggestion,
      sourceType: sourceType,
      sourceId: sourceId,
      sourceTitle: sourceTitle,
      reviewAt: reviewAt,
    );
    return response.code == 0 ? null : response.displayMsg;
  }

  Future<String?> resolve(String id, String note) async {
    final response = await _repository.resolve(id, note);
    return response.code == 0 ? null : response.displayMsg;
  }
}
