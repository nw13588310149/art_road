/// 学生问题的演示接口：老师在作品点评、月考讲评里给学生提出问题，复查后标记已解决。
///
/// - `GET /app/learning-issues`：学生看自己的，老师看自己提出的，校长和管理员看全部；
///   可按 `status`、`studentId` 筛选；
/// - `POST /app/learning-issues`：任课老师（含组长、班主任）提出问题；
/// - `POST /app/learning-issues/{id}/resolve`：提出它的老师或校长标记为已解决。
///
/// 学生姓名取阅卷演示数据，老师取校园名册，和作品、学情里的人一致。
library;

import '../data/demo_campus_data.dart';
import '../data/demo_marking_data.dart';
import '../demo_accounts.dart';
import '../demo_backend.dart';
import '../demo_clock.dart';
import '../demo_store.dart';

const _base = '/app/learning-issues';
const _key = 'learning_issues:v2';

void registerLearningIssueFixtures(DemoRouter router) {
  router.get(
    _base,
    (req) => _summary(
      req.account,
      status: req.str('status'),
      studentId: req.str('studentId'),
    ),
  );
  router.post(_base, _create);
  router.post('$_base/{id}/resolve', _resolve);
}

String _two(int value) => value.toString().padLeft(2, '0');

String _date(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';

String _time(DateTime t) => '${_date(t)} ${_two(t.hour)}:${_two(t.minute)}';

String _daysAgo(int days, [int hours = 0]) =>
    _time(DemoClock.ago(Duration(days: days, hours: hours)));

String _dayFromToday(int days) {
  final now = DemoClock.now();
  return _date(DateTime(now.year, now.month, now.day + days));
}

String _studentName(String archiveId) =>
    DemoMarkingData.instance.personByArchiveId(archiveId)?.name ?? '学生';

String _teacherName(String teacherId) =>
    DemoCampusData.staffById(teacherId)?.name ?? '';

Map<String, dynamic> _issue({
  required String id,
  required String studentId,
  required String teacherId,
  required String subject,
  required String title,
  required String observation,
  required String suggestion,
  required String sourceType,
  required String sourceId,
  required String sourceTitle,
  required String createdAt,
  required String reviewAt,
  String resolutionNote = '',
  String resolvedAt = '',
}) => {
  'id': id,
  'studentId': studentId,
  'studentName': _studentName(studentId),
  'teacherId': teacherId,
  'teacherName': _teacherName(teacherId),
  'subject': subject,
  'title': title,
  'observation': observation,
  'suggestion': suggestion,
  'sourceType': sourceType,
  'sourceId': sourceId,
  'sourceTitle': sourceTitle,
  'status': resolvedAt.isEmpty ? 'open' : 'resolved',
  'createdAt': createdAt,
  'reviewAt': reviewAt,
  'resolutionNote': resolutionNote,
  'resolvedAt': resolvedAt,
};

List<Map<String, dynamic>> _seed() => [
  _issue(
    id: 'issue-1001',
    studentId: '900001',
    teacherId: 't-1',
    subject: '素描',
    title: '明暗交界线不够稳定',
    observation: '最近两份作品的明暗交界线位置反复变化，体积关系容易松掉。',
    suggestion: '学习优秀课件《把明暗交界线画进体积里》，完成两张几何体明暗练习后再复查。',
    sourceType: 'artwork',
    sourceId: 'aw-lin-10',
    sourceTitle: '几何体明暗关系',
    createdAt: _daysAgo(2, 3),
    reviewAt: _dayFromToday(4),
  ),
  _issue(
    id: 'issue-1002',
    studentId: '900001',
    teacherId: 't-4',
    subject: '速写',
    title: '动态重心容易偏移',
    observation: '月考速写里人物重心向后倒，支撑腿和躯干的关系需要重新检查。',
    suggestion: '先看本场速写讲评里的重心示例，再完成三张单人动态速写。',
    sourceType: 'exam',
    sourceId: '26:40',
    sourceTitle: '9 月月考 · 速写',
    createdAt: _daysAgo(18),
    reviewAt: _dayFromToday(-11),
    resolutionNote: '复查了三张动态练习，支撑腿和躯干的关系已经稳定。',
    resolvedAt: _daysAgo(10),
  ),
  _issue(
    id: 'issue-1003',
    studentId: '900002',
    teacherId: 't-1',
    subject: '素描',
    title: '画面主次层次偏弱',
    observation: '主体和背景的边缘处理接近，画面的视觉中心不够明确。',
    suggestion: '下一张素描先确定一个视觉中心，主体边缘实、背景边缘虚，画完对照讲评卷检查。',
    sourceType: 'exam',
    sourceId: '26:38',
    sourceTitle: '9 月月考 · 素描',
    createdAt: _daysAgo(6),
    reviewAt: _dayFromToday(-1),
  ),
  _issue(
    id: 'issue-1004',
    studentId: '900005',
    teacherId: 't-1',
    subject: '素描',
    title: '透视消失点不统一',
    observation: '静物组合里几个物体的透视方向各不相同，桌面像是倾斜的。',
    suggestion: '用画室工具箱的透视辅助线检查一遍，再画两张方体组合练习。',
    sourceType: 'exam',
    sourceId: '26:38',
    sourceTitle: '9 月月考 · 素描',
    createdAt: _daysAgo(20),
    reviewAt: _dayFromToday(-12),
    resolutionNote: '复查两张方体组合，消失点已经统一。',
    resolvedAt: _daysAgo(9),
  ),
  _issue(
    id: 'issue-1005',
    studentId: '900003',
    teacherId: 't-5',
    subject: '色彩',
    title: '暗部颜色发闷',
    observation: '暗部只用黑色和深褐色压暗，缺少环境色，画面显得发闷。',
    suggestion: '学习优秀课件《一组静物，建立统一的色调》，每张色彩练习的暗部至少找出两种环境色。',
    sourceType: 'exam',
    sourceId: '26:39',
    sourceTitle: '9 月月考 · 色彩',
    createdAt: _daysAgo(4),
    reviewAt: _dayFromToday(3),
  ),
  _issue(
    id: 'issue-1006',
    studentId: '900004',
    teacherId: 't-2',
    subject: '素描',
    title: '头像五官比例偏差',
    observation: '五官位置整体偏高，下颌和颈部的衔接不准。',
    suggestion: '用画室工具箱的比例测量检查三庭五眼，再画两张石膏头像结构练习。',
    sourceType: 'exam',
    sourceId: '26:38',
    sourceTitle: '9 月月考 · 素描',
    createdAt: _daysAgo(1),
    reviewAt: _dayFromToday(6),
  ),
];

List<Map<String, dynamic>> _issues() => DemoStore.list(_key, _seed);

bool _canResolve(DemoAccount account, Map<String, dynamic> issue) =>
    account.role == DemoRole.principal ||
    (account.teacherId != null && account.teacherId == issue['teacherId']);

List<Map<String, dynamic>> _visible(DemoAccount account) {
  final role = account.role;
  if (role.managesSchool) return _issues();
  if (role == DemoRole.student) {
    final index = account.personIndex;
    final studentId = index == null ? '' : '${900000 + index}';
    return _issues().where((item) => item['studentId'] == studentId).toList();
  }
  if (role.teaches) {
    return _issues()
        .where((item) => item['teacherId'] == account.teacherId)
        .toList();
  }
  return const [];
}

Map<String, dynamic> _summary(
  DemoAccount account, {
  String status = '',
  String studentId = '',
}) {
  final today = _date(DemoClock.now());
  final rows = [
    for (final issue in _visible(account))
      if ((status.isEmpty || issue['status'] == status) &&
          (studentId.isEmpty || issue['studentId'] == studentId))
        {
          ...issue,
          'reviewState': issue['status'] == 'resolved'
              ? 'resolved'
              : ('${issue['reviewAt']}'.isNotEmpty &&
                        '${issue['reviewAt']}'.compareTo(today) <= 0
                    ? 'due'
                    : 'open'),
          'canResolve':
              issue['status'] != 'resolved' && _canResolve(account, issue),
        },
  ];
  final teachers = <String, Map<String, dynamic>>{};
  final bySubject = <String, int>{};
  for (final issue in rows) {
    final teacher = teachers.putIfAbsent(
      '${issue['teacherName']}',
      () => {'name': '${issue['teacherName']}', 'total': 0, 'resolved': 0},
    );
    teacher['total'] = (teacher['total'] as int) + 1;
    if (issue['status'] == 'resolved') {
      teacher['resolved'] = (teacher['resolved'] as int) + 1;
    }
    final subject = '${issue['subject']}';
    bySubject[subject] = (bySubject[subject] ?? 0) + 1;
  }
  return {
    'issues': rows,
    'total': rows.length,
    'openCount': rows.where((item) => item['status'] == 'open').length,
    'resolvedCount': rows.where((item) => item['status'] == 'resolved').length,
    'dueCount': rows.where((item) => item['reviewState'] == 'due').length,
    'teachers': teachers.values.toList()
      ..sort((a, b) => (b['total'] as int).compareTo(a['total'] as int)),
    'bySubject': bySubject,
  };
}

Object? _create(DemoRequest req) {
  final account = req.account;
  if (!account.role.teaches || account.teacherId == null) {
    throw const DemoApiException('只有任课老师可以提出学习问题', code: 403);
  }
  final studentId = req.str('studentId');
  final title = req.str('title');
  final suggestion = req.str('suggestion');
  if (studentId.isEmpty || title.isEmpty || suggestion.isEmpty) {
    throw const DemoApiException('请填写问题标题和学习建议', code: 400);
  }
  if (DemoMarkingData.instance.personByArchiveId(studentId) == null) {
    throw const DemoApiException('找不到这位学生', code: 404);
  }
  if (title.length > 40 || suggestion.length > 300) {
    throw const DemoApiException('标题不超过 40 字，学习建议不超过 300 字', code: 400);
  }
  final reviewAt = req.str('reviewAt');
  _issues().insert(
    0,
    _issue(
      id: DemoStore.nextId('issue-'),
      studentId: studentId,
      teacherId: account.teacherId!,
      subject: req.str('subject', '素描'),
      title: title,
      observation: req.str('observation'),
      suggestion: suggestion,
      sourceType: req.str('sourceType', 'artwork'),
      sourceId: req.str('sourceId'),
      sourceTitle: req.str('sourceTitle'),
      createdAt: _time(DemoClock.now()),
      reviewAt: reviewAt.isEmpty ? _dayFromToday(7) : reviewAt,
    ),
  );
  DemoStore.save(_key);
  return _summary(account);
}

Object? _resolve(DemoRequest req) {
  final issue = _issues()
      .where((item) => item['id'] == req.param('id'))
      .firstOrNull;
  if (issue == null) throw const DemoApiException('问题不存在', code: 404);
  if (!_canResolve(req.account, issue)) {
    throw const DemoApiException('只能处理自己提出的问题', code: 403);
  }
  if (issue['status'] == 'resolved') {
    throw const DemoApiException('这个问题已经标记为已解决', code: 409);
  }
  issue['status'] = 'resolved';
  issue['resolutionNote'] = req.str('note', '复查后已达到这一阶段的要求。');
  issue['resolvedAt'] = _time(DemoClock.now());
  DemoStore.save(_key);
  return _summary(req.account);
}
