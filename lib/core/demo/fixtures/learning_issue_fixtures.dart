import '../demo_accounts.dart';
import '../demo_backend.dart';
import '../demo_clock.dart';
import '../demo_store.dart';

const _base = '/app/learning-issues';

void registerLearningIssueFixtures(DemoRouter router) {
  router.get(_base, _summary);
  router.post(_base, _create);
  router.post('$_base/{id}/resolve', _resolve);
}

List<Map<String, dynamic>> _issues() => DemoStore.list('learning_issues:v1', () => [
      {
        'id': 'issue-1001',
        'studentId': '900001',
        'studentName': '林小雨',
        'teacherId': 't-1',
        'teacherName': '李静',
        'subject': '素描',
        'title': '明暗交界线不够稳定',
        'observation': '最近两份作品的明暗交界线位置反复变化，体积关系容易松掉。',
        'suggestion': '重点学习《石膏头像的明暗交界线》，完成两张几何体明暗练习后再复查。',
        'sourceType': 'artwork',
        'sourceId': 'art-1001',
        'sourceTitle': '几何体明暗关系',
        'status': 'open',
        'createdAt': '2026-11-27 14:20',
        'reviewAt': '2026-12-02',
        'resolutionNote': '',
        'resolvedAt': '',
      },
      {
        'id': 'issue-1002',
        'studentId': '900001',
        'studentName': '林小雨',
        'teacherId': 't-4',
        'teacherName': '赵雪',
        'subject': '速写',
        'title': '动态重心容易偏移',
        'observation': '试卷中的人物动态重心向后倒，支撑腿和躯干关系需要重新检查。',
        'suggestion': '先看本场试卷讲评中的重心示例，再完成三张单人动态速写。',
        'sourceType': 'exam',
        'sourceId': '21',
        'sourceTitle': '10 月月考 · 速写',
        'status': 'resolved',
        'createdAt': '2026-11-10 09:00',
        'reviewAt': '2026-11-17',
        'resolutionNote': '复查三张动态练习，支撑腿和躯干关系已经稳定。',
        'resolvedAt': '2026-11-18 16:30',
      },
      {
        'id': 'issue-1003',
        'studentId': '900002',
        'studentName': '周子涵',
        'teacherId': 't-1',
        'teacherName': '李静',
        'subject': '素描',
        'title': '画面主次层次偏弱',
        'observation': '主体与背景的边缘关系接近，画面焦点不够明确。',
        'suggestion': '重点学习《边缘虚实与画面主次》，下次作品保留一个明确视觉中心。',
        'sourceType': 'critique',
        'sourceId': 'critique-21-38',
        'sourceTitle': '月考原卷讲评 · 素描',
        'status': 'open',
        'createdAt': '2026-11-26 11:40',
        'reviewAt': '2026-12-03',
        'resolutionNote': '',
        'resolvedAt': '',
      },
    ]);

Object? _summary(DemoRequest req) {
  final visible = _visible(req);
  final status = req.str('status');
  final studentId = req.str('studentId');
  final filtered = visible.where((item) {
    return (status.isEmpty || item['status'] == status) &&
        (studentId.isEmpty || item['studentId'] == studentId);
  }).toList();
  final byTeacher = <String, int>{};
  final bySubject = <String, int>{};
  for (final issue in filtered) {
    final teacher = '${issue['teacherName']}';
    final subject = '${issue['subject']}';
    byTeacher[teacher] = (byTeacher[teacher] ?? 0) + 1;
    bySubject[subject] = (bySubject[subject] ?? 0) + 1;
  }
  return {
    'issues': filtered,
    'total': filtered.length,
    'openCount': filtered.where((item) => item['status'] == 'open').length,
    'resolvedCount': filtered.where((item) => item['status'] == 'resolved').length,
    'byTeacher': byTeacher,
    'bySubject': bySubject,
  };
}

Object? _create(DemoRequest req) {
  if (!req.account.role.teaches) {
    throw const DemoApiException('只有任课老师可以提出学习问题', code: 403);
  }
  final studentId = req.str('studentId');
  final title = req.str('title');
  final suggestion = req.str('suggestion');
  if (studentId.isEmpty || title.isEmpty || suggestion.isEmpty) {
    throw const DemoApiException('请填写学生、问题标题和学习建议', code: 400);
  }
  final personIndex = int.tryParse(studentId.replaceFirst('900', '')) ?? 1;
  final names = const ['林小雨', '周子涵', '陈思远', '赵可欣'];
  _issues().add({
    'id': DemoStore.nextId('issue-'),
    'studentId': studentId,
    'studentName': personIndex > 0 && personIndex <= names.length ? names[personIndex - 1] : '学生',
    'teacherId': req.account.teacherId ?? '',
    'teacherName': req.account.name,
    'subject': req.str('subject', '素描'),
    'title': title,
    'observation': req.str('observation'),
    'suggestion': suggestion,
    'sourceType': req.str('sourceType', 'artwork'),
    'sourceId': req.str('sourceId'),
    'sourceTitle': req.str('sourceTitle'),
    'status': 'open',
    'createdAt': DemoClock.now().toString().substring(0, 16),
    'reviewAt': req.str('reviewAt'),
    'resolutionNote': '',
    'resolvedAt': '',
  });
  DemoStore.save('learning_issues:v1');
  return _summary(req);
}

Object? _resolve(DemoRequest req) {
  final issue = _issues().where((item) => item['id'] == req.param('id')).firstOrNull;
  if (issue == null) throw const DemoApiException('问题不存在', code: 404);
  if (req.account.role != DemoRole.principal &&
      req.account.teacherId != issue['teacherId']) {
    throw const DemoApiException('只能处理自己提出的问题', code: 403);
  }
  issue['status'] = 'resolved';
  issue['resolutionNote'] = req.str('note', '复查后已达到阶段目标。');
  issue['resolvedAt'] = DemoClock.now().toString().substring(0, 16);
  DemoStore.save('learning_issues:v1');
  return _summary(req);
}

List<Map<String, dynamic>> _visible(DemoRequest req) {
  final role = req.account.role;
  if (role == DemoRole.principal || role == DemoRole.admin) return _issues();
  if (role == DemoRole.student) {
    final studentId = req.account.personIndex == null
        ? ''
        : '${900000 + req.account.personIndex!}';
    return _issues().where((item) => item['studentId'] == studentId).toList();
  }
  if (role.teaches) {
    return _issues().where((item) => item['teacherId'] == req.account.teacherId).toList();
  }
  return const [];
}
