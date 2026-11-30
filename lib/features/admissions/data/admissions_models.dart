/// 每条线索在同一负责人名下最多记录的沟通次数。
const admissionsMaxRounds = 3;

/// 线索阶段：接口里的写法和页面上的叫法。
///
/// 正规招生跟进：采单后反复沟通（最多三次）；三次仍未成交进入「公共池」
/// 供其他招生老师认领，而不是把三轮写成「了解 / 试课 / 成交」的固定剧本。
const admissionsStages = <(String, String)>[
  ('new', '待联系'),
  ('following', '沟通中'),
  ('visit', '已约到访'),
  ('pool', '公共池'),
  ('won', '已成交'),
  ('paused', '暂缓'),
  ('invalid', '无效'),
];

String admissionsStageLabel(String stage) {
  for (final (value, label) in admissionsStages) {
    if (value == stage) return label;
  }
  return stage;
}

/// 第几次沟通的展示名（不绑定固定剧本）。
String admissionsRoundLabel(int round) => '第 $round 次沟通';

/// 一次沟通可以选的结果，以及选了之后线索进入的阶段。
/// 选「继续跟进 / 已约到访」且已用满三次时，接口会把线索放入公共池。
const admissionsOutcomes = <(String, String)>[
  ('继续跟进', 'following'),
  ('已约到访', 'visit'),
  ('已报名', 'won'),
  ('暂缓', 'paused'),
  ('无效', 'invalid'),
];

/// 接口还没返回 `campuses` 时的意向校区候选。
const admissionsDefaultCampuses = <String>['城东校区', '城西校区', '安宁校区'];

class AdmissionsLead {
  const AdmissionsLead({
    required this.id,
    required this.name,
    required this.guardian,
    required this.mobile,
    required this.grade,
    required this.school,
    required this.source,
    required this.campus,
    required this.subject,
    required this.stage,
    required this.intent,
    required this.owner,
    required this.nextFollowUp,
    required this.nextAction,
    required this.followUpState,
    required this.createdAt,
    required this.closedAt,
    required this.lastContactAt,
    required this.note,
    required this.communications,
    required this.roundBase,
  });

  factory AdmissionsLead.fromJson(Map<String, dynamic> json) {
    final raw = json['communications'];
    return AdmissionsLead(
      id: _text(json['id']),
      name: _text(json['name']),
      guardian: _text(json['guardian']),
      mobile: _text(json['mobile']),
      grade: _text(json['grade']),
      school: _text(json['school']),
      source: _text(json['source']),
      campus: _text(json['campus']),
      subject: _text(json['subject']),
      stage: _text(json['stage'], 'new'),
      intent: _text(json['intent']),
      owner: _text(json['owner']),
      nextFollowUp: _text(json['nextFollowUp']),
      nextAction: _text(json['nextAction']),
      followUpState: _text(json['followUpState'], 'none'),
      createdAt: _text(json['createdAt']),
      closedAt: _text(json['closedAt']),
      lastContactAt: _text(json['lastContactAt']),
      note: _text(json['note']),
      communications: raw is List
          ? raw
                .whereType<Map>()
                .map(
                  (item) => AdmissionsCommunication.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList()
          : const <AdmissionsCommunication>[],
      roundBase: _number(json['roundBase']),
    );
  }

  final String id;
  final String name;
  final String guardian;
  final String mobile;
  final String grade;
  final String school;
  final String source;
  final String campus;
  final String subject;
  final String stage;
  final String intent;
  final String owner;

  /// 下次跟进时间 `yyyy-MM-dd HH:mm`，已成交、无效和公共池线索为空。
  final String nextFollowUp;

  /// 下次跟进要做的事。
  final String nextAction;

  /// 接口按当前时间算好的跟进状态：overdue 已超时、today 今天要跟进、upcoming 之后、
  /// paused 暂缓、pool 公共池、closed 已成交或无效、none 没有安排。
  final String followUpState;
  final String createdAt;
  final String closedAt;
  final String lastContactAt;
  final String note;
  final List<AdmissionsCommunication> communications;

  /// 当前负责人名下沟通次数的起点（认领时设为已有沟通条数，历史仍保留）。
  final int roundBase;

  int get communicationCount => communications.length;

  /// 当前负责人已经用过的沟通次数。
  int get usedRounds {
    final used = communicationCount - roundBase;
    return used < 0 ? 0 : used;
  }

  bool get closed => stage == 'won' || stage == 'invalid';
  bool get inPool => stage == 'pool';
  bool get overdue => followUpState == 'overdue';
  bool get dueToday => followUpState == 'today';
  bool get canCommunicate =>
      !closed && !inPool && owner.isNotEmpty && usedRounds < admissionsMaxRounds;
  bool get canClaim => inPool;

  /// 下一轮沟通的展示名；用满或已在公共池时为空。
  String get nextPurpose =>
      canCommunicate ? admissionsRoundLabel(usedRounds + 1) : '';
}

class AdmissionsCommunication {
  const AdmissionsCommunication({
    required this.round,
    required this.purpose,
    required this.summary,
    required this.outcome,
    required this.createdAt,
    required this.nextAction,
  });

  factory AdmissionsCommunication.fromJson(Map<String, dynamic> json) {
    return AdmissionsCommunication(
      round: _number(json['round']),
      purpose: _text(json['purpose']),
      summary: _text(json['summary']),
      outcome: _text(json['outcome']),
      createdAt: _text(json['createdAt']),
      nextAction: _text(json['nextAction']),
    );
  }

  final int round;
  final String purpose;
  final String summary;
  final String outcome;
  final String createdAt;
  final String nextAction;
}

/// 转化漏斗的一级：到过这一步的线索数（累计）。
class AdmissionsFunnelStep {
  const AdmissionsFunnelStep({required this.label, required this.count});

  factory AdmissionsFunnelStep.fromJson(Map<String, dynamic> json) =>
      AdmissionsFunnelStep(
        label: _text(json['label']),
        count: _number(json['count']),
      );

  final String label;
  final int count;
}

/// 一个来源渠道带来了几条线索、成交几条。
class AdmissionsSourceStat {
  const AdmissionsSourceStat({
    required this.name,
    required this.total,
    required this.won,
  });

  factory AdmissionsSourceStat.fromJson(Map<String, dynamic> json) =>
      AdmissionsSourceStat(
        name: _text(json['name']),
        total: _number(json['total']),
        won: _number(json['won']),
      );

  final String name;
  final int total;
  final int won;
}

/// 一位招生老师的工作情况。
class AdmissionsOwnerStat {
  const AdmissionsOwnerStat({
    required this.name,
    required this.leads,
    required this.open,
    required this.communications,
    required this.visits,
    required this.won,
    required this.overdue,
  });

  factory AdmissionsOwnerStat.fromJson(Map<String, dynamic> json) =>
      AdmissionsOwnerStat(
        name: _text(json['name']),
        leads: _number(json['leads']),
        open: _number(json['open']),
        communications: _number(json['communications']),
        visits: _number(json['visits']),
        won: _number(json['won']),
        overdue: _number(json['overdue']),
      );

  final String name;

  /// 负责的线索、其中还在跟进的。
  final int leads;
  final int open;

  /// 近 7 天记录的沟通次数。
  final int communications;

  /// 已约到访和已成交的线索。
  final int visits;
  final int won;
  final int overdue;
}

class AdmissionsOverview {
  const AdmissionsOverview({
    required this.date,
    required this.leads,
    required this.byStage,
    required this.overdueCount,
    required this.dueTodayCount,
    required this.poolCount,
    required this.funnel,
    required this.sources,
    required this.owners,
    required this.weekNewLeads,
    required this.weekCommunications,
    required this.weekWon,
    required this.canEdit,
    this.campuses = const <String>[],
  });

  factory AdmissionsOverview.fromJson(Map<String, dynamic> json) {
    final week = _map(json['week']);
    return AdmissionsOverview(
      campuses: _names(json['campuses']),
      date: _text(json['date']),
      leads: _maps(json['leads']).map(AdmissionsLead.fromJson).toList(),
      byStage: _numberMap(json['byStage']),
      overdueCount: _number(json['overdueCount']),
      dueTodayCount: _number(json['dueTodayCount']),
      poolCount: _number(json['poolCount']),
      funnel: _maps(json['funnel']).map(AdmissionsFunnelStep.fromJson).toList(),
      sources: _maps(
        json['sources'],
      ).map(AdmissionsSourceStat.fromJson).toList(),
      owners: _maps(json['owners']).map(AdmissionsOwnerStat.fromJson).toList(),
      weekNewLeads: _number(week['newLeads']),
      weekCommunications: _number(week['communications']),
      weekWon: _number(week['won']),
      canEdit: json['canEdit'] == true,
    );
  }

  /// 接口的当天日期 `yyyy-MM-dd`。
  final String date;
  final List<AdmissionsLead> leads;
  final Map<String, int> byStage;
  final int overdueCount;
  final int dueTodayCount;
  final int poolCount;
  final List<AdmissionsFunnelStep> funnel;
  final List<AdmissionsSourceStat> sources;
  final List<AdmissionsOwnerStat> owners;
  final int weekNewLeads;
  final int weekCommunications;
  final int weekWon;

  /// 当前账号能不能新增线索、记录沟通、改阶段（只有招生老师能）。
  final bool canEdit;

  /// 本校的校区名（新增线索时选意向校区）；接口没给时为空。
  final List<String> campuses;

  /// 意向校区的候选：优先用接口的 `campuses`，缺失时退回 [admissionsDefaultCampuses]。
  List<String> get campusOptions =>
      campuses.isEmpty ? admissionsDefaultCampuses : campuses;

  int get total => leads.length;
  int get wonCount => byStage['won'] ?? 0;

  /// 线索到成交的转化率（百分比，取整）。
  int get conversionRate => total == 0 ? 0 : (wonCount * 100 / total).round();

  AdmissionsLead? lead(String id) {
    for (final lead in leads) {
      if (lead.id == id) return lead;
    }
    return null;
  }
}

String _text(Object? value, [String fallback = '']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty || text == 'null' ? fallback : text;
}

int _number(Object? value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;

Map<String, dynamic> _map(Object? value) => value is Map
    ? value.map((key, item) => MapEntry('$key', item))
    : const <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) _map(item),
      ]
    : const <Map<String, dynamic>>[];

/// `campuses` 可以是字符串数组，也可以是带 `name` 的对象数组。
List<String> _names(Object? value) {
  if (value is! List) return const <String>[];
  final names = <String>[];
  for (final item in value) {
    final name = item is Map ? _text(item['name']) : _text(item);
    if (name.isNotEmpty && !names.contains(name)) names.add(name);
  }
  return names;
}

Map<String, int> _numberMap(Object? value) => value is Map
    ? value.map((key, item) => MapEntry('$key', _number(item)))
    : const <String, int>{};
