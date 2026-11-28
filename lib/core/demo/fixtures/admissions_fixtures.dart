/// 招生线索的演示接口：从采单到成交，每条线索最多三轮沟通。
///
/// - `GET /app/admissions/overview`：全部线索、阶段数量、转化漏斗、来源渠道、
///   招生老师的工作情况和近 7 天数字；招生老师、管理员和校长能看；
/// - `POST /app/admissions/leads`：采单（只有招生老师）；
/// - `POST /app/admissions/leads/{id}/communications`：记一轮沟通（第 4 轮报错）；
/// - `POST /app/admissions/leads/{id}/update`：改阶段（登记成交、暂缓、无效、约到访）。
///
/// 写操作都返回更新后的概览。线索的时间以 [DemoClock] 为基准往前、往后推，
/// 任何时候打开都有今天要跟进和已经超时的线索。
library;

import '../demo_accounts.dart';
import '../demo_backend.dart';
import '../demo_clock.dart';
import '../demo_store.dart';

const _base = '/app/admissions';
const _key = 'admissions:leads:v2';
const _maxRounds = 3;

void registerAdmissionsFixtures(DemoRouter router) {
  router.get('$_base/overview', (req) {
    _checkRead(req);
    return _overview(req.account);
  });
  router.post('$_base/leads', _createLead);
  router.post('$_base/leads/{id}/communications', _saveCommunication);
  router.post('$_base/leads/{id}/update', _updateLead);
}

String _two(int value) => value.toString().padLeft(2, '0');

String _date(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';

String _time(DateTime t) => '${_date(t)} ${_two(t.hour)}:${_two(t.minute)}';

DateTime? _parse(Object? raw) {
  final text = '${raw ?? ''}'.trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text.replaceFirst(' ', 'T'));
}

/// 今天之后第 [days] 天的 [hour]:[minute]。
String _day(int days, int hour, [int minute = 0]) {
  final now = DemoClock.now();
  return _time(DateTime(now.year, now.month, now.day + days, hour, minute));
}

/// 往前推 [hours] 小时（落在白天）。
String _ago(double hours) =>
    _time(DemoClock.ago(Duration(minutes: (hours * 60).round())));

/// 今天稍后：现在往后推 [minutes] 分钟，最晚到 21:30。
String _later(int minutes) {
  final now = DemoClock.now();
  final end = DateTime(now.year, now.month, now.day, 21, 30);
  var at = now.add(Duration(minutes: minutes));
  if (at.isAfter(end)) at = end;
  if (!at.isAfter(now)) at = now.add(const Duration(minutes: 15));
  return _time(at);
}

Map<String, dynamic> _round(
  int round,
  String summary,
  String outcome,
  String nextAction,
  String createdAt,
) => {
  'round': round,
  'purpose': switch (round) {
    1 => '需求了解',
    2 => '方案匹配',
    _ => '确认意向',
  },
  'summary': summary,
  'outcome': outcome,
  'createdAt': createdAt,
  'nextAction': nextAction,
};

Map<String, dynamic> _lead({
  required String id,
  required String name,
  required String guardian,
  required String mobile,
  required String grade,
  required String school,
  required String source,
  required String campus,
  required String subject,
  required String stage,
  required String createdAt,
  String nextFollowUp = '',
  String nextAction = '',
  String closedAt = '',
  String note = '',
  List<Map<String, dynamic>> communications = const [],
}) => {
  'id': id,
  'name': name,
  'guardian': guardian,
  'mobile': mobile,
  'grade': grade,
  'school': school,
  'source': source,
  'campus': campus,
  'subject': subject,
  'stage': stage,
  'intent': communications.isEmpty
      ? '待了解'
      : '${communications.last['outcome']}',
  'owner': DemoAccounts.admissionsTeacher.name,
  'nextFollowUp': nextFollowUp,
  'nextAction': nextAction,
  'createdAt': createdAt,
  'closedAt': closedAt,
  'note': note,
  'communications': [...communications],
};

List<Map<String, dynamic>> _seed() => [
  _lead(
    id: 'lead-1001',
    name: '苏念安',
    guardian: '苏女士',
    mobile: '13909310021',
    grade: '高一',
    school: '兰州一中',
    source: '短视频平台',
    campus: '城东校区',
    subject: '素描',
    stage: 'new',
    createdAt: _ago(4),
    nextFollowUp: _later(60),
    nextAction: '首次联系，了解孩子的绘画基础',
    note: '在画室短视频下留言，想了解周末素描课。',
  ),
  _lead(
    id: 'lead-1002',
    name: '夏知遥',
    guardian: '夏先生',
    mobile: '13909310022',
    grade: '高二',
    school: '兰州二中',
    source: '线上咨询',
    campus: '城西校区',
    subject: '色彩',
    stage: 'new',
    createdAt: _ago(28),
    nextFollowUp: _ago(3),
    nextAction: '首次联系，确认寒假是否有时间来上课',
    note: '在线咨询色彩专项，留了家长电话。',
  ),
  _lead(
    id: 'lead-1003',
    name: '温书言',
    guardian: '温女士',
    mobile: '13909310023',
    grade: '高一',
    school: '西北师大附中',
    source: '校园开放日',
    campus: '城东校区',
    subject: '素描',
    stage: 'new',
    createdAt: _ago(2),
    nextFollowUp: _day(1, 10),
    nextAction: '首次联系，发送开放日作品点评',
    note: '开放日现场画了一张几何体，家长留了联系方式。',
  ),
  _lead(
    id: 'lead-1004',
    name: '顾以宁',
    guardian: '顾女士',
    mobile: '13909310024',
    grade: '高一',
    school: '兰州一中',
    source: '校园开放日',
    campus: '城东校区',
    subject: '素描',
    stage: 'following',
    createdAt: _ago(54),
    nextFollowUp: _later(150),
    nextAction: '发送基础测评说明和试听时间',
    note: '家长关心周末课程安排和文化课时间冲突。',
    communications: [
      _round(
        1,
        '了解到孩子初中学过两年素描，想走联考。家长担心周末和文化课冲突。',
        '继续了解',
        '发送基础测评说明和试听时间',
        _ago(50),
      ),
    ],
  ),
  _lead(
    id: 'lead-1005',
    name: '叶清和',
    guardian: '叶先生',
    mobile: '13909310025',
    grade: '高二',
    school: '兰州五十一中',
    source: '老生转介绍',
    campus: '城西校区',
    subject: '速写',
    stage: 'following',
    createdAt: _ago(80),
    nextFollowUp: _ago(26),
    nextAction: '回访确认是否参加周六试听',
    note: '由在读学生林小雨的同学介绍。',
    communications: [
      _round(
        1,
        '孩子速写基础较弱，想先上一个月速写专项。已介绍速写课的练习安排。',
        '继续了解',
        '回访确认是否参加周六试听',
        _ago(76),
      ),
    ],
  ),
  _lead(
    id: 'lead-1006',
    name: '江予白',
    guardian: '江女士',
    mobile: '13909310026',
    grade: '高三',
    school: '兰州三中',
    source: '线上咨询',
    campus: '安宁校区',
    subject: '素描、色彩、速写',
    stage: 'following',
    createdAt: _ago(120),
    nextFollowUp: _day(2, 15),
    nextAction: '确认插班时间和住宿需求',
    note: '高三插班，三科都要补。',
    communications: [
      _round(
        1,
        '高三插班，三科都要系统补。家长关心距离联考的时间是否够用。',
        '继续了解',
        '整理三科的阶段安排',
        _ago(110),
      ),
      _round(
        2,
        '介绍了三科阶段安排和月考讲评方式，家长希望看一下安宁校区的住宿条件。',
        '继续了解',
        '确认插班时间和住宿需求',
        _ago(30),
      ),
    ],
  ),
  _lead(
    id: 'lead-1007',
    name: '秦朗月',
    guardian: '秦先生',
    mobile: '13909310027',
    grade: '高二',
    school: '兰州二中',
    source: '线上咨询',
    campus: '城西校区',
    subject: '色彩',
    stage: 'visit',
    createdAt: _ago(140),
    nextFollowUp: _later(240),
    nextAction: '到访接待：带家长参观城西校区色彩教室',
    note: '已约好今天下午到访。',
    communications: [
      _round(
        1,
        '色彩基础一般，想提升色调把握。介绍了色彩专项的训练内容。',
        '继续了解',
        '发送校区地址和课程安排',
        _ago(130),
      ),
      _round(
        2,
        '家长认可训练安排，约好今天下午带孩子到城西校区参观并试画。',
        '已约到访',
        '到访接待',
        _ago(20),
      ),
    ],
  ),
  _lead(
    id: 'lead-1008',
    name: '沈星禾',
    guardian: '沈女士',
    mobile: '13909310028',
    grade: '高二',
    school: '兰州一中',
    source: '老生转介绍',
    campus: '城东校区',
    subject: '素描',
    stage: 'visit',
    createdAt: _ago(100),
    nextFollowUp: _day(1, 14, 30),
    nextAction: '到访接待：安排一节素描试听',
    communications: [
      _round(
        1,
        '学过一年素描，想系统准备联考。家长关注师资和班级人数。',
        '继续了解',
        '介绍任课老师和班级安排',
        _ago(96),
      ),
      _round(
        2,
        '介绍了任课老师和作品点评方式，约好明天下午来试听。',
        '已约到访',
        '到访接待',
        _ago(22),
      ),
    ],
  ),
  _lead(
    id: 'lead-1009',
    name: '方亦舟',
    guardian: '方女士',
    mobile: '13909310029',
    grade: '高三',
    school: '兰州五十一中',
    source: '老生转介绍',
    campus: '城西校区',
    subject: '速写',
    stage: 'won',
    createdAt: _ago(220),
    closedAt: _ago(110),
    note: '已完成报名，等待编入联考冲刺2班。',
    communications: [
      _round(1, '确认备考阶段和速写薄弱环节。', '继续了解', '准备入学测评', _ago(210)),
      _round(2, '匹配速写专项和晚间练习安排，约好到访。', '已约到访', '到访接待', _ago(180)),
      _round(3, '到访后回应了入班和课程衔接的问题，家长确认报名。', '已报名', '完成入班交接', _ago(110)),
    ],
  ),
  _lead(
    id: 'lead-1010',
    name: '程一禾',
    guardian: '程先生',
    mobile: '13909310030',
    grade: '高一',
    school: '兰州一中',
    source: '校园开放日',
    campus: '城东校区',
    subject: '素描',
    stage: 'won',
    createdAt: _ago(170),
    closedAt: _ago(30),
    note: '开放日后到访试听，当天确认报名。',
    communications: [
      _round(1, '了解到孩子想从素描入门，家长重视基础训练。', '继续了解', '邀约到访试听', _ago(160)),
      _round(2, '试听后家长认可教学方式，确认报名周末素描课。', '已报名', '完成入班交接', _ago(30)),
    ],
  ),
  _lead(
    id: 'lead-1011',
    name: '季清欢',
    guardian: '季女士',
    mobile: '13909310031',
    grade: '高二',
    school: '兰州三中',
    source: '短视频平台',
    campus: '安宁校区',
    subject: '色彩',
    stage: 'paused',
    createdAt: _ago(260),
    nextFollowUp: _day(14, 10),
    nextAction: '期末考试后回访',
    note: '家长希望期末考试后再决定。',
    communications: [
      _round(1, '色彩零基础，家长想先了解学习周期。', '继续了解', '发送课程周期说明', _ago(250)),
      _round(2, '介绍了从基础到联考的阶段安排，家长需要和孩子商量。', '继续了解', '三天后回访', _ago(200)),
      _round(3, '家长表示期末考试后再决定是否报名。', '暂缓', '期末考试后回访', _ago(150)),
    ],
  ),
  _lead(
    id: 'lead-1012',
    name: '钟远山',
    guardian: '钟先生',
    mobile: '13909310032',
    grade: '高三',
    school: '兰州二中',
    source: '社区宣讲',
    campus: '城东校区',
    subject: '速写',
    stage: 'invalid',
    createdAt: _ago(190),
    closedAt: _ago(180),
    note: '已在其他画室报名。',
    communications: [
      _round(1, '家长告知孩子已经在其他画室报名，暂不需要。', '无效', '', _ago(180)),
    ],
  ),
];

List<Map<String, dynamic>> _leads() => DemoStore.list(_key, _seed);

List<Map<String, dynamic>> _rounds(Map<String, dynamic> lead) =>
    (lead['communications'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

/// 按当前时间算出跟进状态。
String _followUpState(Map<String, dynamic> lead, DateTime now) {
  final stage = '${lead['stage']}';
  if (stage == 'won' || stage == 'invalid') return 'closed';
  if (stage == 'paused') return 'paused';
  final next = _parse(lead['nextFollowUp']);
  if (next == null) return 'none';
  if (next.isBefore(now)) return 'overdue';
  if (_date(next) == _date(now)) return 'today';
  return 'upcoming';
}

Map<String, dynamic> _overview(DemoAccount account) {
  final now = DemoClock.now();
  final weekAgo = now.subtract(const Duration(days: 7));
  bool inWeek(Object? raw) {
    final at = _parse(raw);
    return at != null && !at.isBefore(weekAgo);
  }

  final leads = [
    for (final lead in _leads())
      {
        ...lead,
        'followUpState': _followUpState(lead, now),
        'lastContactAt': _rounds(lead).isEmpty
            ? ''
            : '${_rounds(lead).last['createdAt']}',
      },
  ];
  final byStage = <String, int>{};
  final sources = <String, Map<String, dynamic>>{};
  for (final lead in leads) {
    final stage = '${lead['stage']}';
    byStage[stage] = (byStage[stage] ?? 0) + 1;
    final source = sources.putIfAbsent(
      '${lead['source']}',
      () => {'name': '${lead['source']}', 'total': 0, 'won': 0},
    );
    source['total'] = (source['total'] as int) + 1;
    if (stage == 'won') source['won'] = (source['won'] as int) + 1;
  }
  int count(bool Function(Map<String, dynamic>) test) =>
      leads.where(test).length;
  final visited = count((l) => l['stage'] == 'visit' || l['stage'] == 'won');
  final owners = <String, Map<String, dynamic>>{};
  for (final lead in leads) {
    final owner = owners.putIfAbsent(
      '${lead['owner']}',
      () => {
        'name': '${lead['owner']}',
        'leads': 0,
        'open': 0,
        'communications': 0,
        'visits': 0,
        'won': 0,
        'overdue': 0,
      },
    );
    void add(String key) => owner[key] = (owner[key] as int) + 1;
    add('leads');
    final stage = '${lead['stage']}';
    if (stage != 'won' && stage != 'invalid') add('open');
    if (stage == 'visit' || stage == 'won') add('visits');
    if (stage == 'won') add('won');
    if (lead['followUpState'] == 'overdue') add('overdue');
    owner['communications'] =
        (owner['communications'] as int) +
        _rounds(lead).where((r) => inWeek(r['createdAt'])).length;
  }
  return {
    'date': _date(now),
    'leads': leads,
    'byStage': byStage,
    'overdueCount': count((l) => l['followUpState'] == 'overdue'),
    'dueTodayCount': count((l) => l['followUpState'] == 'today'),
    'funnel': [
      {'label': '采单', 'count': leads.length},
      {'label': '首次沟通', 'count': count((l) => _rounds(l).isNotEmpty)},
      {'label': '约到访', 'count': visited},
      {'label': '成交', 'count': byStage['won'] ?? 0},
    ],
    'sources': sources.values.toList()
      ..sort((a, b) => (b['total'] as int).compareTo(a['total'] as int)),
    'owners': owners.values.toList(),
    'week': {
      'newLeads': count((l) => inWeek(l['createdAt'])),
      'communications': leads.fold<int>(
        0,
        (sum, l) => sum + _rounds(l).where((r) => inWeek(r['createdAt'])).length,
      ),
      'won': count((l) => l['stage'] == 'won' && inWeek(l['closedAt'])),
    },
    'canEdit': account.role == DemoRole.admissionsTeacher,
  };
}

Object? _createLead(DemoRequest req) {
  _checkOwner(req);
  final name = req.str('name');
  final mobile = req.str('mobile');
  final source = req.str('source');
  if (name.isEmpty || name.length > 10) {
    throw const DemoApiException('请填写学生姓名（不超过 10 个字）', code: 400);
  }
  if (!RegExp(r'^1\d{10}$').hasMatch(mobile)) {
    throw const DemoApiException('请填写 11 位手机号', code: 400);
  }
  if (source.isEmpty) {
    throw const DemoApiException('请选择来源渠道', code: 400);
  }
  if (_leads().any((lead) => lead['mobile'] == mobile)) {
    throw const DemoApiException('这个手机号已经在线索池里了', code: 409);
  }
  final id = DemoStore.nextId('lead-');
  _leads().insert(
    0,
    _lead(
      id: id,
      name: name,
      guardian: req.str('guardian'),
      mobile: mobile,
      grade: req.str('grade'),
      school: req.str('school'),
      source: source,
      campus: req.str('campus', '城东校区'),
      subject: req.str('subject', '素描'),
      stage: 'new',
      createdAt: _time(DemoClock.now()),
      nextFollowUp: _later(120),
      nextAction: '首次联系，了解孩子的绘画基础',
      note: req.str('note'),
    ),
  );
  DemoStore.save(_key);
  return {..._overview(req.account), 'createdId': id};
}

Object? _saveCommunication(DemoRequest req) {
  _checkOwner(req);
  final lead = _findLead(req.param('id'));
  final rounds = _rounds(lead);
  final stage = '${lead['stage']}';
  if (stage == 'won' || stage == 'invalid') {
    throw const DemoApiException('这条线索已经结束，不能再记录沟通', code: 409);
  }
  if (rounds.length >= _maxRounds) {
    throw const DemoApiException('每条线索最多记录三轮沟通', code: 409);
  }
  final summary = req.str('summary');
  if (summary.isEmpty) {
    throw const DemoApiException('请填写本轮沟通摘要', code: 400);
  }
  if (summary.length > 300) {
    throw const DemoApiException('沟通摘要不超过 300 字', code: 400);
  }
  final next = req.str('stage', 'following');
  final now = _time(DemoClock.now());
  rounds.add(
    _round(
      rounds.length + 1,
      summary,
      req.str('outcome', '继续了解'),
      req.str('nextAction'),
      now,
    ),
  );
  lead['communications'] = rounds;
  lead['stage'] = next;
  lead['intent'] = req.str('intent', req.str('outcome', '继续了解'));
  lead['nextAction'] = req.str('nextAction');
  if (next == 'won' || next == 'invalid') {
    lead['nextFollowUp'] = '';
    lead['closedAt'] = now;
  } else {
    final follow = req.str('nextFollowUp');
    lead['nextFollowUp'] = follow.isEmpty ? _day(1, 10) : follow;
  }
  DemoStore.save(_key);
  return _overview(req.account);
}

Object? _updateLead(DemoRequest req) {
  _checkOwner(req);
  final lead = _findLead(req.param('id'));
  final stage = req.str('stage');
  if (stage.isNotEmpty) {
    const allowed = ['new', 'following', 'visit', 'won', 'paused', 'invalid'];
    if (!allowed.contains(stage)) {
      throw const DemoApiException('阶段不正确', code: 400);
    }
    lead['stage'] = stage;
    if (stage == 'won' || stage == 'invalid') {
      lead['closedAt'] = _time(DemoClock.now());
      lead['nextFollowUp'] = '';
      lead['nextAction'] = '';
    }
  }
  for (final key in const ['intent', 'nextFollowUp', 'nextAction', 'note']) {
    if (req.str(key).isNotEmpty) lead[key] = req.str(key);
  }
  DemoStore.save(_key);
  return _overview(req.account);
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
