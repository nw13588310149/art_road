import '../demo_accounts.dart';
import '../demo_backend.dart';
import '../demo_clock.dart';
import '../demo_store.dart';

const _base = '/app/admissions';

void registerAdmissionsFixtures(DemoRouter router) {
  router.get('$_base/overview', _overview);
  router.post('$_base/leads/{id}/communications', _saveCommunication);
  router.post('$_base/leads/{id}/update', _updateLead);
}

List<Map<String, dynamic>> _leads() => DemoStore.list('admissions:leads', () => [
      {
        'id': 'lead-1001',
        'name': '陈思远',
        'guardian': '陈女士',
        'mobile': '13909310021',
        'source': '校园开放日',
        'campus': '城东校区',
        'subject': '素描',
        'stage': 'following',
        'intent': '重点了解',
        'owner': '周老师',
        'nextFollowUp': '2026-11-29 10:00',
        'createdAt': '2026-11-25 09:20',
        'tags': ['高一', '素描基础'],
        'note': '家长关注课程节奏与周末安排。',
        'communications': [
          {
            'round': 1,
            'purpose': '需求了解',
            'summary': '了解学生目前素描基础和学习目标。',
            'outcome': '愿意继续了解',
            'createdAt': '2026-11-25 14:20',
            'nextAction': '准备基础测评说明',
          },
        ],
      },
      {
        'id': 'lead-1002',
        'name': '赵可欣',
        'guardian': '赵先生',
        'mobile': '13909310022',
        'source': '线上咨询',
        'campus': '城西校区',
        'subject': '色彩',
        'stage': 'visit',
        'intent': '准备到访',
        'owner': '周老师',
        'nextFollowUp': '2026-11-28 16:30',
        'createdAt': '2026-11-22 11:40',
        'tags': ['高二', '色彩提升'],
        'note': '已发送课程安排，等待确认到访时间。',
        'communications': [
          {
            'round': 1,
            'purpose': '需求了解',
            'summary': '确认色彩训练基础和目标考试时间。',
            'outcome': '认可方向',
            'createdAt': '2026-11-22 15:00',
            'nextAction': '发送校区与课程安排',
          },
          {
            'round': 2,
            'purpose': '方案匹配',
            'summary': '介绍色彩专项训练与阶段复盘安排。',
            'outcome': '准备到访',
            'createdAt': '2026-11-24 10:10',
            'nextAction': '确认到访时间',
          },
        ],
      },
      {
        'id': 'lead-1003',
        'name': '孙嘉禾',
        'guardian': '孙女士',
        'mobile': '13909310023',
        'source': '老生转介绍',
        'campus': '安宁校区',
        'subject': '速写',
        'stage': 'won',
        'intent': '已报名',
        'owner': '周老师',
        'nextFollowUp': '2026-12-03 09:30',
        'createdAt': '2026-11-10 08:30',
        'tags': ['高三', '速写'],
        'note': '已完成入学资料确认，等待入班。',
        'communications': [
          {
            'round': 1,
            'purpose': '需求了解',
            'summary': '确认备考阶段和薄弱环节。',
            'outcome': '继续沟通',
            'createdAt': '2026-11-10 10:00',
            'nextAction': '准备入学测评',
          },
          {
            'round': 2,
            'purpose': '方案匹配',
            'summary': '匹配速写训练与晚间练习安排。',
            'outcome': '认可方案',
            'createdAt': '2026-11-11 15:20',
            'nextAction': '确认报名资料',
          },
          {
            'round': 3,
            'purpose': '确认下一步',
            'summary': '回应家长关于入班和课程衔接的问题。',
            'outcome': '已报名',
            'createdAt': '2026-11-13 09:10',
            'nextAction': '完成入班交接',
          },
        ],
      },
      {
        'id': 'lead-1004',
        'name': '王子墨',
        'guardian': '王先生',
        'mobile': '13909310024',
        'source': '短视频平台',
        'campus': '城东校区',
        'subject': '素描 / 色彩',
        'stage': 'new',
        'intent': '待了解',
        'owner': '周老师',
        'nextFollowUp': '2026-11-28 18:00',
        'createdAt': '2026-11-28 08:50',
        'tags': ['高一', '首次咨询'],
        'note': '刚留下联系方式，尚未完成首次联系。',
        'communications': [],
      },
    ]);

Object? _overview(DemoRequest req) {
  _checkRead(req);
  final leads = _leads();
  final bySource = <String, int>{};
  final byStage = <String, int>{};
  for (final lead in leads) {
    final source = '${lead['source']}';
    final stage = '${lead['stage']}';
    bySource[source] = (bySource[source] ?? 0) + 1;
    byStage[stage] = (byStage[stage] ?? 0) + 1;
  }
  final today = DemoClock.now();
  final overdue = leads.where((lead) {
    final next = DateTime.tryParse('${lead['nextFollowUp']}');
    return next != null && next.isBefore(today) && lead['stage'] != 'won';
  }).length;
  return {
    'leads': leads,
    'total': leads.length,
    'newCount': leads.where((item) => item['stage'] == 'new').length,
    'followingCount': leads.where((item) => item['stage'] == 'following').length,
    'visitCount': leads.where((item) => item['stage'] == 'visit').length,
    'wonCount': leads.where((item) => item['stage'] == 'won').length,
    'overdueCount': overdue,
    'bySource': bySource,
    'byStage': byStage,
  };
}

Object? _saveCommunication(DemoRequest req) {
  _checkOwner(req);
  final lead = _findLead(req.param('id'));
  final communications = (lead['communications'] as List).cast<Map<String, dynamic>>();
  if (communications.length >= 3) {
    throw const DemoApiException('每条线索最多记录三轮沟通');
  }
  final summary = req.str('summary');
  if (summary.isEmpty) throw const DemoApiException('请填写本轮沟通摘要');
  communications.add({
    'round': communications.length + 1,
    'purpose': req.str('purpose', '需求了解'),
    'summary': summary,
    'outcome': req.str('outcome', '待确认'),
    'createdAt': DemoClock.now().toString().substring(0, 16),
    'nextAction': req.str('nextAction'),
  });
  lead['stage'] = req.str('stage', lead['stage']);
  lead['intent'] = req.str('intent', lead['intent']);
  DemoStore.save('admissions:leads');
  return _overview(req);
}

Object? _updateLead(DemoRequest req) {
  _checkOwner(req);
  final lead = _findLead(req.param('id'));
  for (final key in const ['stage', 'intent', 'nextFollowUp', 'note']) {
    if (req.str(key).isNotEmpty) lead[key] = req.str(key);
  }
  DemoStore.save('admissions:leads');
  return _overview(req);
}

Map<String, dynamic> _findLead(String id) {
  final match = _leads().where((item) => item['id'] == id).firstOrNull;
  if (match == null) throw const DemoApiException('线索不存在', code: 404);
  return match;
}

void _checkRead(DemoRequest req) {
  if (req.account.role != DemoRole.admissionsTeacher &&
      !req.account.role.managesSchool) {
    throw const DemoApiException('没有招生数据查看权限', code: 403);
  }
}

void _checkOwner(DemoRequest req) {
  if (req.account.role != DemoRole.admissionsTeacher) {
    throw const DemoApiException('只有招生老师可以修改线索', code: 403);
  }
}
