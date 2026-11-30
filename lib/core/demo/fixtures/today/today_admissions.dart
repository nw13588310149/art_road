/// 招生老师的「今日工作」：首次联系新线索、按约回访、到访接待、录入当天的名单，
/// 加上转化漏斗、近 7 天新增线索和来源渠道。
///
/// 数字都取自招生工作台的接口（`/app/admissions/overview`），和工作台上一致。
/// 每条要跟进的线索是一件自动完成的事：今天记过一次沟通就算完成。
library;

import 'today_support.dart';

Future<Json> buildAdmissionsToday(TodayContext ctx) async {
  final overview = todayMap(await ctx.platformGet('/app/admissions/overview'));
  final leads = todayRows(overview['leads']);
  final today = todayText(overview['date']).isEmpty
      ? ctx.date
      : todayText(overview['date']);

  bool contactedToday(Json lead) {
    final rounds = todayRows(lead['communications']);
    return rounds.isNotEmpty &&
        todayText(rounds.last['createdAt']).startsWith(today);
  }

  final steps = <Json>[
    for (final lead in leads)
      if (lead['followUpState'] == 'overdue' ||
          lead['followUpState'] == 'today' ||
          contactedToday(lead))
        _leadStep(lead, today, done: contactedToday(lead)),
    todayStep(
      id: 'admissions:intake',
      kind: 'note',
      title: '录入今天收到的名单',
      detail: '开放日、线上咨询、转介绍留下的联系方式，当天录进线索池',
      time: '17:30',
      required: false,
      manual: true,
      minutes: 10,
      source: '招生工作台',
      guide: const [
        '点「去录入」打开新增线索。',
        '写上学生姓名、家长电话和来源渠道，意向科目和校区能问到就一起填上。',
        '录完回到这里打勾，新线索要在 24 小时内完成首次联系。',
      ],
      action: actionRoute('去录入', '/admissions', {'create': true}),
    ),
  ];

  final byStage = todayMap(overview['byStage']);
  final total = leads.length;
  final won = todayInt(byStage['won']);
  final overdue = todayInt(overview['overdueCount']);
  final week = todayMap(overview['week']);
  final followed = steps
      .where((s) => s['kind'] == 'follow' && s['status'] == 'done')
      .length;
  final followTotal = steps.where((s) => s['kind'] == 'follow').length;

  final newByDay = <String, int>{};
  for (final lead in leads) {
    final day = todayText(lead['createdAt']);
    if (day.length >= 10) {
      newByDay[day.substring(0, 10)] = (newByDay[day.substring(0, 10)] ?? 0) + 1;
    }
  }
  final funnel = todayRows(overview['funnel']);
  final top = funnel.isEmpty ? 0 : todayInt(funnel.first['count']);

  return todayAssemble(
    ctx,
    title: '今日工作',
    steps: steps,
    highlights: [
      todayHighlight(
        'follow',
        '今天要跟进',
        '$followTotal',
        unit: '条',
        caption: followTotal == 0 ? '今天没有到期的回访' : '已跟进 $followed 条',
        icon: 'follow',
        tone: 'purple',
        ratio: followTotal == 0 ? null : followed / followTotal,
        action: actionRoute('待跟进', '/admissions', {'stage': 'due'}),
      ),
      todayHighlight(
        'overdue',
        '超时未跟进',
        '$overdue',
        unit: '条',
        caption: overdue == 0 ? '没有超时的线索' : '先联系这几位家长',
        icon: 'supervise',
        tone: 'pink',
        action: actionRoute('待跟进', '/admissions', {'stage': 'due'}),
      ),
      todayHighlight(
        'new',
        '近 7 天新增线索',
        '${todayInt(week['newLeads'])}',
        unit: '条',
        caption: '线索池共 $total 条',
        icon: 'leads',
        tone: 'teal',
        action: actionRoute('招生工作台', '/admissions'),
      ),
      todayHighlight(
        'won',
        '已成交',
        '$won',
        unit: '人',
        caption: total == 0 ? '还没有线索' : '线索到成交 ${(won * 100 / total).round()}%',
        icon: 'approval',
        tone: 'amber',
        action: actionRoute('已成交', '/admissions', {'stage': 'won'}),
      ),
    ],
    charts: [
      chartMeters(
        'funnel',
        '转化漏斗',
        subtitle: '全部线索',
        empty: '录入线索后显示转化情况',
        action: actionRoute('招生工作台', '/admissions'),
        rows: [
          for (final (index, step) in funnel.indexed)
            meterRow(
              todayText(step['label']),
              todayInt(step['count']),
              top == 0 ? 1 : top,
              text: '${todayInt(step['count'])} 条',
              tone: index == funnel.length - 1 ? 'brand' : 'neutral',
            ),
        ],
      ),
      chartColumns(
        'leads',
        '新增线索',
        subtitle: '近 7 天',
        unit: '条',
        headline: chartHeadline(
          '${newByDay[today] ?? 0}',
          unit: '条',
          label: '今天',
        ),
        action: actionRoute('招生工作台', '/admissions'),
        items: [
          for (var offset = -6; offset <= 0; offset++)
            () {
              final day = ctx.now.add(Duration(days: offset));
              final value = newByDay[todayDate(day)] ?? 0;
              return columnItem(
                offset == 0 ? '今天' : todayShortDate(day),
                value,
                emphasis: offset == 0,
                note: '${todayShortDate(day)} 新增 $value 条',
              );
            }(),
        ],
      ),
      chartMeters(
        'sources',
        '来源渠道',
        subtitle: '成交 / 线索',
        action: actionRoute('招生工作台', '/admissions'),
        rows: [
          for (final source in todayRows(overview['sources']))
            meterRow(
              todayText(source['name']),
              todayInt(source['won']),
              todayInt(source['total']) == 0 ? 1 : todayInt(source['total']),
              text: '${todayInt(source['won'])} / ${todayInt(source['total'])}',
              caption: '${todayInt(source['total'])} 条线索',
            ),
        ],
      ),
    ],
    streakLabel: '连续完成',
    streakDays: ctx.seeded('streak', 3, 9),
    shortcuts: [
      todayShortcut('招生工作台', 'leads', actionRoute('招生工作台', '/admissions')),
      todayShortcut(
        '新增线索',
        'upload',
        actionRoute('新增线索', '/admissions', {'create': true}),
      ),
      todayShortcut(
        '今天要跟进',
        'follow',
        actionRoute('今天要跟进', '/admissions', {'stage': 'due'}),
      ),
      todayShortcut('已约到访', 'schedule',
          actionRoute('已约到访', '/admissions', {'stage': 'visit'})),
    ],
  );
}

/// 一条要跟进的线索：超时的放到优先处理，今天的按约定时间排。
Json _leadStep(Json lead, String today, {required bool done}) {
  final used = todayRows(lead['communications']).length - todayInt(lead['roundBase']);
  final rounds = used < 0 ? 0 : (used > 3 ? 3 : used);
  final stage = todayText(lead['stage']);
  final next = todayText(lead['nextFollowUp']);
  final overdue = lead['followUpState'] == 'overdue';
  final name = todayText(lead['name']);
  final title = switch (stage) {
    'new' => '首次联系：$name',
    'visit' => '到访接待：$name',
    _ => '第 ${rounds + 1} 次沟通：$name',
  };
  return todayStep(
    id: 'lead:${lead['id']}',
    kind: 'follow',
    title: title,
    detail: [
      todayText(lead['nextAction']),
      [
        todayText(lead['guardian']),
        todayText(lead['source']),
      ].where((t) => t.isNotEmpty).join(' · '),
    ].where((t) => t.isNotEmpty).join('。'),
    time: !overdue && next.startsWith(today) ? todayClock(next) : '',
    slot: overdue ? 'anytime' : '',
    status: done ? 'done' : (overdue ? 'overdue' : 'todo'),
    tag: overdue && !done ? '已超时' : '已沟通 $rounds/3 次',
    tagTone: overdue && !done ? 'danger' : 'neutral',
    source: '招生工作台',
    guide: switch (stage) {
      'new' => const [
        '点「去跟进」打开这条线索，先看来源和备注。',
        '电话联系家长，了解孩子的绘画基础、目标院校和顾虑。',
        '在线索里记下第 1 次沟通，约好下次跟进的时间。',
      ],
      'visit' => const [
        '提前确认到访时间，准备好校区和教室的介绍。',
        '到访时带家长看教室、看学生作品，可以安排一节试听。',
        '到访后记下这次沟通，结果选「已报名」或约下一次。',
      ],
      _ => const [
        '点「去跟进」看上一次的沟通记录和约定的下一步。',
        '按约定联系家长，回应上次的疑问。',
        '记下这次沟通。同一负责人最多沟通三次，三次后仍未成交的线索会进入公共池。',
      ],
    },
    action: actionRoute(done ? '看记录' : '去跟进', '/admissions', {
      'leadId': todayText(lead['id']),
    }),
  );
}
