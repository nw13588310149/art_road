/// 老师给学生提出的一个学习问题：看到的表现、学习建议、来源和复查。
class LearningIssue {
  const LearningIssue({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.teacherId,
    required this.teacherName,
    required this.subject,
    required this.title,
    required this.observation,
    required this.suggestion,
    required this.sourceType,
    required this.sourceId,
    required this.sourceTitle,
    required this.status,
    required this.reviewState,
    required this.createdAt,
    required this.reviewAt,
    required this.resolutionNote,
    required this.resolvedAt,
    required this.canResolve,
  });

  factory LearningIssue.fromJson(Map<String, dynamic> json) => LearningIssue(
    id: _text(json['id']),
    studentId: _text(json['studentId']),
    studentName: _text(json['studentName']),
    teacherId: _text(json['teacherId']),
    teacherName: _text(json['teacherName']),
    subject: _text(json['subject']),
    title: _text(json['title']),
    observation: _text(json['observation']),
    suggestion: _text(json['suggestion']),
    sourceType: _text(json['sourceType']),
    sourceId: _text(json['sourceId']),
    sourceTitle: _text(json['sourceTitle']),
    status: _text(json['status'], 'open'),
    reviewState: _text(json['reviewState'], 'open'),
    createdAt: _text(json['createdAt']),
    reviewAt: _text(json['reviewAt']),
    resolutionNote: _text(json['resolutionNote']),
    resolvedAt: _text(json['resolvedAt']),
    canResolve: json['canResolve'] == true,
  );

  final String id;
  final String studentId;
  final String studentName;
  final String teacherId;
  final String teacherName;
  final String subject;
  final String title;
  final String observation;
  final String suggestion;

  /// artwork 作品（[sourceId] 是作品 id）、exam 试卷（`考试 id:科目 id`）。
  final String sourceType;
  final String sourceId;
  final String sourceTitle;

  /// open 待解决、resolved 已解决。
  final String status;

  /// 接口按今天算好的：open 待解决、due 已到复查时间、resolved 已解决。
  final String reviewState;
  final String createdAt;

  /// 计划复查的日期 `yyyy-MM-dd`。
  final String reviewAt;
  final String resolutionNote;
  final String resolvedAt;

  /// 当前账号能不能把它标记为已解决（提出它的老师和校长）。
  final bool canResolve;

  bool get resolved => status == 'resolved';
  bool get due => reviewState == 'due';
}

/// 一位老师提出了几个问题、解决了几个。
class LearningIssueTeacherStat {
  const LearningIssueTeacherStat({
    required this.name,
    required this.total,
    required this.resolved,
  });

  factory LearningIssueTeacherStat.fromJson(Map<String, dynamic> json) =>
      LearningIssueTeacherStat(
        name: _text(json['name']),
        total: _number(json['total']),
        resolved: _number(json['resolved']),
      );

  final String name;
  final int total;
  final int resolved;
}

class LearningIssueSummary {
  const LearningIssueSummary({
    required this.issues,
    required this.total,
    required this.openCount,
    required this.resolvedCount,
    required this.dueCount,
    required this.teachers,
    required this.bySubject,
  });

  factory LearningIssueSummary.fromJson(Map<String, dynamic> json) {
    final raw = json['issues'];
    final teachers = json['teachers'];
    return LearningIssueSummary(
      issues: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (item) =>
                      LearningIssue.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const [],
      total: _number(json['total']),
      openCount: _number(json['openCount']),
      resolvedCount: _number(json['resolvedCount']),
      dueCount: _number(json['dueCount']),
      teachers: teachers is List
          ? teachers
                .whereType<Map>()
                .map(
                  (item) => LearningIssueTeacherStat.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList()
          : const [],
      bySubject: _numberMap(json['bySubject']),
    );
  }

  final List<LearningIssue> issues;
  final int total;
  final int openCount;
  final int resolvedCount;

  /// 还没解决、已经到了复查时间的。
  final int dueCount;
  final List<LearningIssueTeacherStat> teachers;
  final Map<String, int> bySubject;

  int get resolutionRate =>
      total == 0 ? 0 : (resolvedCount * 100 / total).round();
}

String _text(Object? value, [String fallback = '']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty || text == 'null' ? fallback : text;
}

int _number(Object? value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;

Map<String, int> _numberMap(Object? value) => value is Map
    ? value.map((key, item) => MapEntry('$key', _number(item)))
    : const {};
