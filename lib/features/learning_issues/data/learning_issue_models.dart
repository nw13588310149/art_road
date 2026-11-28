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
    required this.createdAt,
    required this.reviewAt,
    required this.resolutionNote,
    required this.resolvedAt,
  });

  factory LearningIssue.fromJson(Map<String, dynamic> json) => LearningIssue(
        id: '${json['id'] ?? ''}',
        studentId: '${json['studentId'] ?? ''}',
        studentName: '${json['studentName'] ?? ''}',
        teacherId: '${json['teacherId'] ?? ''}',
        teacherName: '${json['teacherName'] ?? ''}',
        subject: '${json['subject'] ?? ''}',
        title: '${json['title'] ?? ''}',
        observation: '${json['observation'] ?? ''}',
        suggestion: '${json['suggestion'] ?? ''}',
        sourceType: '${json['sourceType'] ?? ''}',
        sourceId: '${json['sourceId'] ?? ''}',
        sourceTitle: '${json['sourceTitle'] ?? ''}',
        status: '${json['status'] ?? 'open'}',
        createdAt: '${json['createdAt'] ?? ''}',
        reviewAt: '${json['reviewAt'] ?? ''}',
        resolutionNote: '${json['resolutionNote'] ?? ''}',
        resolvedAt: '${json['resolvedAt'] ?? ''}',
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
  final String sourceType;
  final String sourceId;
  final String sourceTitle;
  final String status;
  final String createdAt;
  final String reviewAt;
  final String resolutionNote;
  final String resolvedAt;

  bool get resolved => status == 'resolved';
}

class LearningIssueSummary {
  const LearningIssueSummary({
    required this.issues,
    required this.total,
    required this.openCount,
    required this.resolvedCount,
    required this.byTeacher,
    required this.bySubject,
  });

  factory LearningIssueSummary.fromJson(Map<String, dynamic> json) {
    final raw = json['issues'];
    return LearningIssueSummary(
      issues: raw is List
          ? raw.whereType<Map>().map((item) => LearningIssue.fromJson(Map<String, dynamic>.from(item))).toList()
          : const [],
      total: _int(json['total']),
      openCount: _int(json['openCount']),
      resolvedCount: _int(json['resolvedCount']),
      byTeacher: _map(json['byTeacher']),
      bySubject: _map(json['bySubject']),
    );
  }

  final List<LearningIssue> issues;
  final int total;
  final int openCount;
  final int resolvedCount;
  final Map<String, int> byTeacher;
  final Map<String, int> bySubject;

  int get resolutionRate => total == 0 ? 0 : (resolvedCount * 100 ~/ total);
}

int _int(Object? value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;
Map<String, int> _map(Object? value) => value is Map
    ? value.map((key, item) => MapEntry('$key', _int(item)))
    : const {};
