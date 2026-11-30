import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../data/learning_issue_models.dart';
import '../data/learning_issue_repository.dart';

final learningIssueSummaryProvider =
    FutureProvider.autoDispose<LearningIssueSummary>((ref) async {
      final response = await ref
          .watch(learningIssueRepositoryProvider)
          .getSummary();
      if (response.code != 0) throw ApiFailure.from(response);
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

/// 问题列表的视图（open 待解决、resolved 已解决、all 全部）和关键字。
@immutable
class LearningIssueFilter {
  const LearningIssueFilter({this.view = 'open', this.keyword = ''});

  final String view;
  final String keyword;

  LearningIssueFilter copyWith({String? view, String? keyword}) =>
      LearningIssueFilter(
        view: view ?? this.view,
        keyword: keyword ?? this.keyword,
      );
}

final learningIssueFilterProvider =
    StateNotifierProvider.autoDispose<
      LearningIssueFilterController,
      LearningIssueFilter
    >((ref) => LearningIssueFilterController());

class LearningIssueFilterController extends StateNotifier<LearningIssueFilter> {
  LearningIssueFilterController() : super(const LearningIssueFilter());

  void setView(String view) => state = state.copyWith(view: view);
  void setKeyword(String keyword) => state = state.copyWith(keyword: keyword);
}

/// 按视图和关键字筛好的问题：到复查时间的排前面，其余新提出的在前。
final visibleLearningIssuesProvider = Provider.autoDispose<List<LearningIssue>>(
  (ref) {
    final summary = ref.watch(learningIssueSummaryProvider).valueOrNull;
    final filter = ref.watch(learningIssueFilterProvider);
    if (summary == null) return const <LearningIssue>[];
    final keyword = filter.keyword.trim();
    final rows = summary.issues.where((issue) {
      final viewOk = switch (filter.view) {
        'open' => !issue.resolved,
        'resolved' => issue.resolved,
        _ => true,
      };
      final keywordOk =
          keyword.isEmpty ||
          [
            issue.studentName,
            issue.title,
            issue.teacherName,
            issue.subject,
          ].any((field) => field.contains(keyword));
      return viewOk && keywordOk;
    }).toList();
    int rank(LearningIssue issue) => issue.due ? 0 : (issue.resolved ? 2 : 1);
    rows.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return a.resolved
          ? b.resolvedAt.compareTo(a.resolvedAt)
          : b.createdAt.compareTo(a.createdAt);
    });
    return rows;
  },
);
