/// 加入本校的申请（`manager/joinRequestList` / `joinRequestAudit`）。
library;

enum JoinRequestStatus {
  pending(0, '待审批'),
  approved(1, '已通过'),
  rejected(2, '已拒绝');

  const JoinRequestStatus(this.code, this.label);

  final int code;
  final String label;

  static JoinRequestStatus fromCode(Object? raw) {
    final code = int.tryParse('${raw ?? ''}');
    return values.firstWhere(
      (s) => s.code == code,
      orElse: () => JoinRequestStatus.pending,
    );
  }
}

class JoinRequest {
  const JoinRequest({
    required this.id,
    required this.name,
    required this.mobile,
    required this.createTime,
    required this.status,
    this.rejectReason = '',
    this.reviewTime = '',
  });

  final String id;

  /// 刚注册、还没实名的学生可能没有姓名，这时只显示手机号。
  final String name;

  /// 接口已经打码（中间四位）。
  final String mobile;
  final String createTime;
  final JoinRequestStatus status;
  final String rejectReason;
  final String reviewTime;

  String get displayName => name.isEmpty ? mobile : name;

  factory JoinRequest.fromJson(Map<String, dynamic> json) => JoinRequest(
    id: _text(json['id']),
    name: _text(json['name']),
    mobile: _text(json['mobile']),
    createTime: _text(json['createTime']),
    status: JoinRequestStatus.fromCode(json['status']),
    rejectReason: _text(json['rejectReason']),
    reviewTime: _text(json['reviewTime']),
  );
}

class JoinRequestPage {
  const JoinRequestPage({
    this.records = const <JoinRequest>[],
    this.total = 0,
    this.pendingCount = 0,
  });

  final List<JoinRequest> records;
  final int total;

  /// 本校待审批的总数，不受状态和分页影响。
  final int pendingCount;

  static JoinRequestPage parse(dynamic raw) {
    if (raw is! Map) return const JoinRequestPage();
    final list = raw['records'];
    final records = [
      if (list is List)
        for (final item in list)
          if (item is Map) JoinRequest.fromJson(Map<String, dynamic>.from(item)),
    ];
    return JoinRequestPage(
      records: [
        for (final r in records)
          if (r.id.isNotEmpty) r,
      ],
      total: int.tryParse('${raw['total'] ?? ''}') ?? records.length,
      pendingCount: int.tryParse('${raw['pendingCount'] ?? ''}') ?? 0,
    );
  }
}

/// 审批结果：通过时传了班级才有 [classAssigned]。
class JoinRequestAuditResult {
  const JoinRequestAuditResult({
    required this.status,
    this.className,
    this.classAssigned,
  });

  final JoinRequestStatus status;
  final String? className;
  final bool? classAssigned;

  static JoinRequestAuditResult parse(dynamic raw, {required bool pass}) {
    final json = raw is Map ? raw : const <String, dynamic>{};
    final assigned = json['classAssigned'];
    final className = _text(json['className']);
    return JoinRequestAuditResult(
      status: json['status'] == null
          ? (pass ? JoinRequestStatus.approved : JoinRequestStatus.rejected)
          : JoinRequestStatus.fromCode(json['status']),
      className: className.isEmpty ? null : className,
      classAssigned: assigned is bool ? assigned : null,
    );
  }
}

/// 通过时可选的分班（`manager/classList`）。
class JoinClassOption {
  const JoinClassOption({required this.id, required this.name});

  final String id;
  final String name;

  static List<JoinClassOption> parseList(dynamic raw) {
    final list = raw is List
        ? raw
        : (raw is Map && raw['records'] is List ? raw['records'] as List : []);
    final options = <JoinClassOption>[];
    for (final item in list) {
      if (item is! Map) continue;
      final id = _text(item['id'] ?? item['classId']);
      final name = _text(item['name'] ?? item['className']);
      if (id.isNotEmpty && name.isNotEmpty) {
        options.add(JoinClassOption(id: id, name: name));
      }
    }
    return options;
  }
}

String _text(Object? raw) {
  final text = raw?.toString().trim() ?? '';
  return text == 'null' ? '' : text;
}
