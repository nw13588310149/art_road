import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../data/admin_repository.dart';
import '../data/join_request_data.dart';
import '../data/manager_org_repository.dart';

@immutable
class JoinRequestState {
  const JoinRequestState({
    this.status = JoinRequestStatus.pending,
    this.records = const <JoinRequest>[],
    this.loading = true,
    this.error,
    this.pendingCount = 0,
    this.approvedCount = 0,
    this.rejectedCount = 0,
    this.classes = const <JoinClassOption>[],
    this.auditingId,
  });

  final JoinRequestStatus status;
  final List<JoinRequest> records;
  final bool loading;
  final ApiFailure? error;
  final int pendingCount;
  final int approvedCount;
  final int rejectedCount;
  final List<JoinClassOption> classes;

  /// 正在提交审批的申请。
  final String? auditingId;

  JoinRequestState copyWith({
    JoinRequestStatus? status,
    List<JoinRequest>? records,
    bool? loading,
    ApiFailure? error,
    bool clearError = false,
    int? pendingCount,
    int? approvedCount,
    int? rejectedCount,
    List<JoinClassOption>? classes,
    String? auditingId,
    bool clearAuditing = false,
  }) {
    return JoinRequestState(
      status: status ?? this.status,
      records: records ?? this.records,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      pendingCount: pendingCount ?? this.pendingCount,
      approvedCount: approvedCount ?? this.approvedCount,
      rejectedCount: rejectedCount ?? this.rejectedCount,
      classes: classes ?? this.classes,
      auditingId: clearAuditing ? null : (auditingId ?? this.auditingId),
    );
  }
}

/// 审批后的提示：[ok] 为 false 时 [message] 是接口原话。
typedef JoinAuditOutcome = ({bool ok, String message});

final joinRequestControllerProvider =
    StateNotifierProvider.autoDispose<JoinRequestController, JoinRequestState>(
      (ref) => JoinRequestController(
        repository: ref.watch(managerOrgRepositoryProvider),
        adminRepository: ref.watch(adminRepositoryProvider),
      )..load(),
    );

class JoinRequestController extends StateNotifier<JoinRequestState> {
  JoinRequestController({
    required ManagerOrgRepository repository,
    required AdminRepository adminRepository,
  }) : _repository = repository,
       _adminRepository = adminRepository,
       super(const JoinRequestState());

  final ManagerOrgRepository _repository;
  final AdminRepository _adminRepository;
  int _token = 0;

  static const _pageSize = 200;

  Future<void> load() async {
    await Future.wait([_loadList(), _loadCounts(), _loadClasses()]);
  }

  Future<void> selectStatus(JoinRequestStatus status) async {
    if (status == state.status) return;
    state = state.copyWith(status: status, records: const <JoinRequest>[]);
    await _loadList();
  }

  Future<void> _loadList() async {
    final token = ++_token;
    final status = state.status;
    state = state.copyWith(loading: true, clearError: true);
    final resp = await _repository.joinRequestList(
      status: status.code,
      size: _pageSize,
    );
    if (!mounted || token != _token) return;
    if (!resp.isSuccess) {
      state = state.copyWith(loading: false, error: ApiFailure.from(resp));
      return;
    }
    final page = JoinRequestPage.parse(resp.data);
    state = state.copyWith(
      loading: false,
      records: page.records,
      pendingCount: page.pendingCount,
      approvedCount: status == JoinRequestStatus.approved ? page.total : null,
      rejectedCount: status == JoinRequestStatus.rejected ? page.total : null,
    );
  }

  Future<void> _loadCounts() async {
    final results = await Future.wait([
      _repository.joinRequestList(status: JoinRequestStatus.approved.code, size: 1),
      _repository.joinRequestList(status: JoinRequestStatus.rejected.code, size: 1),
    ]);
    if (!mounted) return;
    final approved = JoinRequestPage.parse(results[0].data);
    final rejected = JoinRequestPage.parse(results[1].data);
    state = state.copyWith(
      approvedCount: results[0].isSuccess ? approved.total : null,
      rejectedCount: results[1].isSuccess ? rejected.total : null,
      pendingCount: results[0].isSuccess ? approved.pendingCount : null,
    );
  }

  Future<void> _loadClasses() async {
    final resp = await _adminRepository.classList();
    if (!mounted || !resp.isSuccess) return;
    state = state.copyWith(classes: JoinClassOption.parseList(resp.data));
  }

  /// 通过时 [classId] 可选；拒绝时 [reason] 必填（界面先校验）。
  Future<JoinAuditOutcome> audit(
    JoinRequest request, {
    required bool pass,
    String? classId,
    String? reason,
  }) async {
    if (state.auditingId != null) return (ok: false, message: '');
    state = state.copyWith(auditingId: request.id);
    final resp = await _repository.joinRequestAudit(
      id: request.id,
      pass: pass,
      classId: classId,
      reason: reason,
    );
    if (!mounted) return (ok: resp.isSuccess, message: resp.displayMsg);
    state = state.copyWith(clearAuditing: true);
    // 成功或失败（例如别人已经处理过）都按接口的最新状态刷新。
    await Future.wait([_loadList(), _loadCounts()]);
    if (!resp.isSuccess) {
      return (ok: false, message: resp.displayMsg);
    }
    final result = JoinRequestAuditResult.parse(resp.data, pass: pass);
    if (!pass) {
      return (ok: true, message: '已拒绝 ${request.displayName} 的申请');
    }
    final hasClass = classId != null && classId.isNotEmpty;
    if (hasClass && result.classAssigned == false) {
      return (ok: true, message: '已通过，分班没成功，请到班级管理里分班');
    }
    final className = result.className;
    return (
      ok: true,
      message: hasClass && className != null
          ? '已通过，已分到$className'
          : '已通过 ${request.displayName} 的申请',
    );
  }
}
