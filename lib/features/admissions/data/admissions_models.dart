/// 每条线索最多记录的沟通轮数。
const admissionsMaxRounds = 3;

/// 线索阶段：接口里的写法和页面上的叫法，按推进的先后排列。
const admissionsStages = <(String, String)>[
  ('new', '待联系'),
  ('following', '沟通中'),
  ('visit', '已约到访'),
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

/// 第几轮沟通要做什么：第 1 轮了解需求，第 2 轮匹配方案并邀约到访，第 3 轮确认意向。
String admissionsRoundPurpose(int round) => switch (round) {
  1 => '需求了解',
  2 => '方案匹配',
  _ => '确认意向',
};

/// 一轮沟通可以选的结果，以及选了之后线索进入的阶段。
const admissionsOutcomes = <(String, String)>[
  ('继续了解', 'following'),
  ('已约到访', 'visit'),
  ('已报名', 'won'),
  ('暂缓', 'paused'),
  ('无效', 'invalid'),
];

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

  /// 下次跟进时间 `yyyy-MM-dd HH:mm`，已成交和无效的线索为空。
  final String nextFollowUp;

  /// 下次跟进要做的事。
  final String nextAction;

  /// 接口按当前时间算好的跟进状态：overdue 已超时、today 今天要跟进、upcoming 之后、
  /// paused 暂缓、closed 已成交或无效、none 没有安排。
  final String followUpState;
  final String createdAt;
  final String closedAt;
  final String lastContactAt;
  final String note;
  final List<AdmissionsCommunication> communications;

  int get communicationCount => communications.length;
  bool get closed => stage == 'won' || stage == 'invalid';
  bool get overdue => followUpState == 'overdue';
  bool get dueToday => followUpState == 'today';
  bool get canCommunicate =>
      communicationCount < admissionsMaxRounds && !closed;

  /// 下一轮沟通的用途；三轮都用完时为空。
  String get nextPurpose => canCommunicate
      ? admissionsRoundPurpose(communicationCount + 1)
      : '';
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
    required this.funnel,
    required this.sources,
    required this.owners,
    required this.weekNewLeads,
    required this.weekCommunications,
    required this.weekWon,
    required this.canEdit,
  });

  factory AdmissionsOverview.fromJson(Map<String, dynamic> json) {
    final week = _map(json['week']);
    return AdmissionsOverview(
      date: _text(json['date']),
      leads: _maps(json['leads']).map(AdmissionsLead.fromJson).toList(),
      byStage: _numberMap(json['byStage']),
      overdueCount: _number(json['overdueCount']),
      dueTodayCount: _number(json['dueTodayCount']),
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
  final List<AdmissionsFunnelStep> funnel;
  final List<AdmissionsSourceStat> sources;
  final List<AdmissionsOwnerStat> owners;
  final int weekNewLeads;
  final int weekCommunications;
  final int weekWon;

  /// 当前账号能不能新增线索、记录沟通、改阶段（只有招生老师能）。
  final bool canEdit;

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

Map<String, int> _numberMap(Object? value) => value is Map
    ? value.map((key, item) => MapEntry('$key', _number(item)))
    : const <String, int>{};
