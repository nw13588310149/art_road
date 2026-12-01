import '../../artworks/data/artwork_models.dart';
import 'teaching_overview_repository.dart';

/// 学生的一次模考：总分和总排名。
class TeachingExamPoint {
  const TeachingExamPoint({
    required this.name,
    required this.date,
    this.mean,
    this.rank,
  });

  factory TeachingExamPoint.fromRow(TeachingRow row) => TeachingExamPoint(
    name: teachingText(row['name']),
    date: teachingText(row['date']),
    mean: (row['mean'] as num?)?.toDouble(),
    rank: (row['rank'] as num?)?.toInt(),
  );

  final String name;
  final String date;

  /// 学生是总分，班级是均分。
  final double? mean;
  final int? rank;
}

/// 一科的分项观察：近期作品里各分项的平均档位（5 级）。
class TeachingDimensionGroup {
  const TeachingDimensionGroup({
    required this.subject,
    required this.items,
    this.sampleCount = 0,
    this.reviewCount = 0,
    this.fromDate = '',
    this.toDate = '',
  });

  factory TeachingDimensionGroup.fromRow(TeachingRow row) =>
      TeachingDimensionGroup(
        subject: teachingText(row['subject']),
        items: [
          for (final item in teachingRows(row['items']))
            (
              name: teachingText(item['name']),
              level: (item['level'] as num?)?.toDouble(),
            ),
        ],
        sampleCount: (row['sampleCount'] as num?)?.toInt() ?? 0,
        reviewCount: (row['reviewCount'] as num?)?.toInt() ?? 0,
        fromDate: teachingText(row['fromDate']),
        toDate: teachingText(row['toDate']),
      );

  final String subject;
  final List<({String name, double? level})> items;
  final int sampleCount;
  final int reviewCount;
  final String fromDate;
  final String toDate;

  bool get hasSample => items.any((item) => item.level != null);
}

/// 教学跟进的一条记录。
class TeachingFollowUp {
  const TeachingFollowUp({
    required this.status,
    this.owner = '',
    this.updatedAt = '',
    this.note = '',
  });

  factory TeachingFollowUp.fromRow(TeachingRow row) => TeachingFollowUp(
    status: teachingText(row['status']).isEmpty
        ? 'pending'
        : teachingText(row['status']),
    owner: teachingText(row['owner']),
    updatedAt: teachingText(row['updatedAt']),
    note: teachingText(row['note']),
  );

  /// `pending` / `following` / `resolved`。
  final String status;
  final String owner;
  final String updatedAt;
  final String note;
}

/// 名单里的一位学生（需要关注、我的学生、未到校、班级学生）。
class TeachingStudent {
  TeachingStudent._(this.raw)
    : id = teachingText(raw['id']),
      name = teachingText(raw['name']),
      className = teachingText(raw['className']),
      campus = teachingText(raw['campus']),
      teacher = teachingText(raw['teacher']),
      reasons = [
        for (final reason in raw['reasons'] as List? ?? const []) '$reason',
      ],
      unresolvedCount = (raw['unresolvedCount'] as num?)?.toInt() ?? 0,
      latestWork = teachingText(raw['latestWork']),
      workCount = (raw['workCount'] as num?)?.toInt() ?? 0,
      followUp = raw['followUp'] is Map && (raw['followUp'] as Map).isNotEmpty
          ? TeachingFollowUp.fromRow(teachingRow(raw['followUp']))
          : null,
      insights = [
        for (final row in teachingRows(raw['subjectInsights']))
          (
            subject: teachingText(row['subject']),
            sampleCount: (row['sampleCount'] as num?)?.toInt() ?? 0,
            issues: [
              for (final issue in teachingRows(row['issues']))
                if (issue['latestResolved'] != true)
                  teachingText(issue['name']),
            ],
          ),
      ];

  factory TeachingStudent.fromRow(TeachingRow row) => TeachingStudent._(row);

  final TeachingRow raw;
  final String id;
  final String name;
  final String className;
  final String campus;

  /// 负责老师（需要关注的学生才有）。
  final String teacher;

  /// 关注信号，例如「两次模考之间总排名下降 9 名」。
  final List<String> reasons;
  final int unresolvedCount;

  /// 最近一次提交作品的时间，`yyyy-MM-dd HH:mm:ss`。
  final String latestWork;
  final int workCount;
  final TeachingFollowUp? followUp;
  final List<({String subject, int sampleCount, List<String> issues})> insights;

  String get followStatus => followUp?.status ?? 'pending';

  /// 关注信号越多越靠前，其次是还没改好的问题数。
  int get risk => reasons.length * 100 + unresolvedCount;

  late final List<TeachingExamPoint> exams = [
    for (final row in teachingRows(raw['exams']))
      TeachingExamPoint.fromRow(row),
  ];
  late final List<TeachingDimensionGroup> dimensions = [
    for (final row in teachingRows(raw['dimensions']))
      TeachingDimensionGroup.fromRow(row),
  ];
  late final List<ArtworkSummary> works = [
    for (final row in teachingRows(raw['works'])) ArtworkSummary.fromJson(row),
  ];
  late final List<TeachingFollowUp> history = [
    for (final row in teachingRows(teachingRow(raw['followUp'])['history']))
      TeachingFollowUp.fromRow(row),
  ];

  double? get goalTarget => (raw['goalTarget'] as num?)?.toDouble();
  double? get goalGap => (raw['goalGap'] as num?)?.toDouble();
}

/// 班级学情里的一个班。
class TeachingClassStat {
  TeachingClassStat._(TeachingRow row)
    : id = teachingText(row['id']),
      name = teachingText(row['name']),
      campus = teachingText(row['campus']),
      exams = [
        for (final exam in teachingRows(row['exams']))
          TeachingExamPoint.fromRow(exam),
      ],
      dimensions = [
        for (final group in teachingRows(row['dimensions']))
          TeachingDimensionGroup.fromRow(group),
      ],
      hasStudents = row['students'] is List,
      studentCount = teachingRows(row['students']).length;

  factory TeachingClassStat.fromRow(TeachingRow row) =>
      TeachingClassStat._(row);

  final String id;
  final String name;
  final String campus;

  /// 按日期从早到晚。
  final List<TeachingExamPoint> exams;
  final List<TeachingDimensionGroup> dimensions;

  /// 接口带了学生名单（组长的本组学情不带）。
  final bool hasStudents;
  final int studentCount;

  TeachingExamPoint? get latest => exams.lastOrNull;

  /// 最近一次比上一次的均分变化。
  double? get change {
    if (exams.length < 2) return null;
    final last = exams.last.mean;
    final previous = exams[exams.length - 2].mean;
    return last == null || previous == null ? null : last - previous;
  }
}

/// 老师课堂签课的一条记录。
typedef TeachingSign = ({
  String date,
  String course,
  String start,
  String time,
});

/// 老师档案 / 我的履职。
class TeacherProfile {
  TeacherProfile._(this.raw)
    : id = teachingText(raw['id']),
      name = teachingText(raw['name']),
      subject = teachingText(raw['subject']),
      campus = teachingText(raw['campus']),
      trend = [
        for (final row in teachingRows(raw['trend']))
          (
            date: teachingText(row['date']),
            value: (row['value'] as num?)?.toDouble(),
          ),
      ],
      reviews = [
        for (final row in teachingRows(raw['reviews']))
          ArtworkSummary.fromJson(row),
      ],
      signs = [
        for (final row in teachingRows(raw['signs']))
          (
            date: teachingText(row['date']),
            course: teachingText(row['course']),
            start: teachingText(row['start']),
            time: teachingText(row['time']),
          ),
      ];

  factory TeacherProfile.fromRow(TeachingRow row) => TeacherProfile._(row);

  /// 指标都按键取（`timely`、`quality`…），缺少样本时为 null。
  final TeachingRow raw;
  final String id;
  final String name;
  final String subject;
  final String campus;

  /// 近 7 天每天的点评及时率，没有到期作品的一天为 null。
  final List<({String date, double? value})> trend;
  final List<ArtworkSummary> reviews;
  final List<TeachingSign> signs;

  num? metric(String key) => raw[key] as num?;
}

/// 作品点评链的一页。
class ReviewChainPage {
  ReviewChainPage._(TeachingRow row)
    : date = teachingText(row['date']),
      dates = [
        for (final day in row['dates'] as List? ?? const [])
          if (day is String) day,
      ],
      total = (row['total'] as num?)?.toInt() ?? 0,
      reviewed = (row['reviewed'] as num?)?.toInt() ?? 0,
      inReview = (row['inReview'] as num?)?.toInt() ?? 0,
      done = (row['done'] as num?)?.toInt() ?? 0,
      overdue = (row['overdue'] as num?)?.toInt() ?? 0,
      leadOverdue = (row['leadOverdue'] as num?)?.toInt() ?? 0,
      current = (row['current'] as num?)?.toInt() ?? 1,
      size = (row['size'] as num?)?.toInt() ?? 24,
      records = [
        for (final work in teachingRows(row['records']))
          ArtworkSummary.fromJson(work),
      ];

  factory ReviewChainPage.fromRow(TeachingRow row) => ReviewChainPage._(row);

  /// 当前筛的日期，空串是全部日期。
  final String date;
  final List<String> dates;
  final int total;
  final int reviewed;
  final int inReview;
  final int done;
  final int overdue;
  final int leadOverdue;
  final int current;
  final int size;
  final List<ArtworkSummary> records;

  int get pageCount => total == 0 || size <= 0 ? 1 : (total + size - 1) ~/ size;
}

/// 今日到校与在岗。
class TeachingAttendance {
  TeachingAttendance._(TeachingRow row)
    : studentPresent = (row['studentPresent'] as num?)?.toInt() ?? 0,
      studentExpected = (row['studentExpected'] as num?)?.toInt() ?? 0,
      teacherPresent = (row['teacherPresent'] as num?)?.toInt() ?? 0,
      teacherExpected = (row['teacherExpected'] as num?)?.toInt() ?? 0,
      teachers = teachingRows(row['teachers']);

  factory TeachingAttendance.fromRow(TeachingRow row) =>
      TeachingAttendance._(row);

  final int studentPresent;
  final int studentExpected;
  final int teacherPresent;
  final int teacherExpected;

  /// 今天有课、还没签课的老师。
  final List<TeachingRow> teachers;
}
