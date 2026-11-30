import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/api_response.dart';
import '../data/admissions_models.dart';
import '../data/admissions_repository.dart';

final admissionsControllerProvider =
    StateNotifierProvider.autoDispose<
      AdmissionsController,
      AsyncValue<AdmissionsOverview>
    >((ref) {
      return AdmissionsController(ref.watch(admissionsRepositoryProvider));
    });

class AdmissionsController
    extends StateNotifier<AsyncValue<AdmissionsOverview>> {
  AdmissionsController(this._repository) : super(const AsyncLoading()) {
    load();
  }

  final AdmissionsRepository _repository;

  Future<void> load() async {
    if (state.valueOrNull == null) state = const AsyncLoading();
    try {
      final response = await _repository.getOverview();
      if (!mounted) return;
      if (response.code != 0) {
        state = AsyncError(ApiFailure.from(response), StackTrace.current);
        return;
      }
      state = AsyncData(_parse(response.data));
    } catch (error, stack) {
      if (mounted) state = AsyncError(error, stack);
    }
  }

  /// 采单。成功返回新线索的 id，失败抛出接口给的提示。
  Future<({String? id, String? error})> createLead({
    required String name,
    required String guardian,
    required String mobile,
    required String grade,
    required String school,
    required String subject,
    required String campus,
    required String source,
    required String note,
  }) async {
    final response = await _repository.createLead(
      name: name,
      guardian: guardian,
      mobile: mobile,
      grade: grade,
      school: school,
      subject: subject,
      campus: campus,
      source: source,
      note: note,
    );
    if (response.code != 0) return (id: null, error: response.displayMsg);
    _apply(response);
    final data = response.data;
    return (id: data is Map ? '${data['createdId'] ?? ''}' : null, error: null);
  }

  /// 记一次沟通：[outcome] 是 [admissionsOutcomes] 里的一项。
  /// 同一负责人满三次仍未成交时，接口会把线索放入公共池。
  Future<String?> saveCommunication({
    required AdmissionsLead lead,
    required String summary,
    required String outcome,
    required String nextAction,
    required String nextFollowUp,
  }) async {
    final stage = admissionsOutcomes
        .firstWhere(
          (item) => item.$1 == outcome,
          orElse: () => admissionsOutcomes.first,
        )
        .$2;
    final response = await _repository.saveCommunication(
      leadId: lead.id,
      purpose: lead.nextPurpose,
      summary: summary,
      outcome: outcome,
      nextAction: nextAction,
      nextFollowUp: nextFollowUp,
      stage: stage,
    );
    return _apply(response);
  }

  /// 从公共池认领线索，开始新的三次沟通。
  Future<String?> claimLead(String leadId) async {
    final response = await _repository.claimLead(leadId);
    return _apply(response);
  }

  /// 改阶段：登记成交、暂缓、标记无效、放回公共池、约到访。
  Future<String?> updateStage({
    required String leadId,
    required String stage,
    String note = '',
    String nextFollowUp = '',
    String nextAction = '',
  }) async {
    final response = await _repository.updateLead(
      leadId: leadId,
      stage: stage,
      intent: admissionsStageLabel(stage),
      note: note.isEmpty ? null : note,
      nextFollowUp: nextFollowUp.isEmpty ? null : nextFollowUp,
      nextAction: nextAction.isEmpty ? null : nextAction,
    );
    return _apply(response);
  }

  String? _apply(ApiResponse response) {
    if (response.code != 0) return response.displayMsg;
    if (mounted) state = AsyncData(_parse(response.data));
    return null;
  }

  static AdmissionsOverview _parse(Object? data) => AdmissionsOverview.fromJson(
    data is Map ? Map<String, dynamic>.from(data) : const <String, dynamic>{},
  );
}

/// 线索列表的筛选：阶段（空为全部，`due` 为今天要跟进和已超时的）和关键字。
@immutable
class AdmissionsFilter {
  const AdmissionsFilter({this.stage = '', this.keyword = ''});

  final String stage;
  final String keyword;

  bool get active => stage.isNotEmpty || keyword.trim().isNotEmpty;

  AdmissionsFilter copyWith({String? stage, String? keyword}) =>
      AdmissionsFilter(
        stage: stage ?? this.stage,
        keyword: keyword ?? this.keyword,
      );
}

final admissionsFilterProvider =
    StateNotifierProvider.autoDispose<AdmissionsFilterController, AdmissionsFilter>(
      (ref) => AdmissionsFilterController(),
    );

class AdmissionsFilterController extends StateNotifier<AdmissionsFilter> {
  AdmissionsFilterController() : super(const AdmissionsFilter());

  void setStage(String stage) => state = state.copyWith(stage: stage);
  void setKeyword(String keyword) => state = state.copyWith(keyword: keyword);
  void clear() => state = const AdmissionsFilter();
}

/// 跟进的先后：超时的、今天要跟进的、之后的、公共池、暂缓的，最后是已成交和无效。
int _followRank(AdmissionsLead lead) => switch (lead.followUpState) {
  'overdue' => 0,
  'today' => 1,
  'upcoming' => 2,
  'none' => 3,
  'pool' => 4,
  'paused' => 5,
  _ => lead.stage == 'won' ? 6 : 7,
};

/// 按筛选和跟进先后排好的线索。
final visibleAdmissionsLeadsProvider =
    Provider.autoDispose<List<AdmissionsLead>>((ref) {
      final overview = ref.watch(admissionsControllerProvider).valueOrNull;
      final filter = ref.watch(admissionsFilterProvider);
      if (overview == null) return const <AdmissionsLead>[];
      final keyword = filter.keyword.trim();
      final rows = overview.leads.where((lead) {
        final stageOk = switch (filter.stage) {
          '' => true,
          'due' => lead.overdue || lead.dueToday,
          _ => lead.stage == filter.stage,
        };
        final keywordOk =
            keyword.isEmpty ||
            [
              lead.name,
              lead.guardian,
              lead.mobile,
              lead.school,
              lead.source,
            ].any((field) => field.contains(keyword));
        return stageOk && keywordOk;
      }).toList();
      rows.sort((a, b) {
        final rank = _followRank(a).compareTo(_followRank(b));
        if (rank != 0) return rank;
        final at = a.nextFollowUp.isEmpty ? a.closedAt : a.nextFollowUp;
        final bt = b.nextFollowUp.isEmpty ? b.closedAt : b.nextFollowUp;
        return a.closed ? bt.compareTo(at) : at.compareTo(bt);
      });
      return rows;
    });

/// 今天最该先跟进的一条：超时最久的，其次是今天时间最早的。
final nextAdmissionsLeadProvider = Provider.autoDispose<AdmissionsLead?>((
  ref,
) {
  final overview = ref.watch(admissionsControllerProvider).valueOrNull;
  if (overview == null) return null;
  final due = overview.leads.where((l) => l.overdue || l.dueToday).toList()
    ..sort((a, b) {
      final rank = _followRank(a).compareTo(_followRank(b));
      return rank != 0 ? rank : a.nextFollowUp.compareTo(b.nextFollowUp);
    });
  return due.isEmpty ? null : due.first;
});
