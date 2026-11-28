import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';
import 'admissions_parts.dart';

/// 打开一条线索：流程、基本信息、三轮沟通记录。招生老师在这里记下一轮沟通、
/// 登记成交、暂缓或标记无效；校长和管理员只读。
Future<void> showAdmissionsLeadDrawer(
  BuildContext context, {
  required String leadId,
}) => showAppDrawer<void>(
  context: context,
  builder: (_) => AdmissionsLeadDrawer(leadId: leadId),
);

/// 每一轮的重点，写在这一轮的表单上面。
String _roundGuide(int round) => switch (round) {
  1 => '了解孩子的绘画基础、目标院校和家长的顾虑。',
  2 => '介绍对应的训练安排，邀约到访或试听。',
  _ => '回应到访后的疑问，确认是否报名。',
};

/// 下次跟进的几种常用时间，相对接口给的当天日期算。
const _followChoices = <(String, int)>[
  ('明天', 1),
  ('后天', 2),
  ('三天后', 3),
  ('一周后', 7),
];

class AdmissionsLeadDrawer extends ConsumerStatefulWidget {
  const AdmissionsLeadDrawer({required this.leadId, super.key});

  final String leadId;

  @override
  ConsumerState<AdmissionsLeadDrawer> createState() =>
      _AdmissionsLeadDrawerState();
}

class _AdmissionsLeadDrawerState extends ConsumerState<AdmissionsLeadDrawer> {
  final _summary = TextEditingController();
  final _next = TextEditingController();
  String _outcome = admissionsOutcomes.first.$1;
  int _followDays = 1;
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _summary.addListener(_changed);
    _next.addListener(_changed);
  }

  @override
  void dispose() {
    _summary.dispose();
    _next.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _dirty =>
      _summary.text.trim().isNotEmpty || _next.text.trim().isNotEmpty;

  AdmissionsController get _controller =>
      ref.read(admissionsControllerProvider.notifier);

  Future<void> _leave() async {
    final leave = await showAppConfirm(
      context: context,
      title: '放弃这一轮的记录？',
      message: '写好的沟通摘要和下一步安排不会保存。',
      confirmLabel: '放弃',
      cancelLabel: '继续填写',
      danger: true,
    );
    if (leave && mounted) {
      _summary.clear();
      _next.clear();
      Navigator.of(context).pop();
    }
  }

  String _followUpAt(String today) {
    final base = DateTime.tryParse(today) ?? DateTime.now();
    final day = DateTime(base.year, base.month, base.day + _followDays, 10);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${day.year}-${two(day.month)}-${two(day.day)} 10:00';
  }

  Future<void> _save(AdmissionsLead lead, String today) async {
    final summary = _summary.text.trim();
    if (summary.isEmpty) {
      setState(() => _error = '请写下这一轮沟通的摘要');
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final closing = _outcome == '已报名' || _outcome == '无效';
    final round = lead.communicationCount + 1;
    final error = await _controller.saveCommunication(
      lead: lead,
      summary: summary,
      outcome: _outcome,
      nextAction: _next.text.trim(),
      nextFollowUp: closing ? '' : _followUpAt(today),
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    _summary.clear();
    _next.clear();
    Navigator.of(context).pop();
    AppToast.showSuccess(
      context,
      _outcome == '已报名' ? '已登记成交' : '已记录第 $round 轮沟通',
    );
  }

  Future<void> _changeStage(
    AdmissionsLead lead,
    String stage,
    String today,
  ) async {
    final (title, message, label, danger) = switch (stage) {
      'won' => ('登记「${lead.name}」已成交？', '登记后线索结束，转入入班交接。', '登记成交', false),
      'paused' => ('暂缓跟进「${lead.name}」？', '两周后提醒你回访。', '暂缓', false),
      _ => (
        '把「${lead.name}」标记为无效？',
        '无效的线索不再出现在待跟进里，也不能再记录沟通。',
        '标记无效',
        true,
      ),
    };
    final confirmed = await showAppConfirm(
      context: context,
      title: title,
      message: message,
      confirmLabel: label,
      danger: danger,
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    final base = DateTime.tryParse(today) ?? DateTime.now();
    final later = DateTime(base.year, base.month, base.day + 14, 10);
    String two(int v) => v.toString().padLeft(2, '0');
    final error = await _controller.updateStage(
      leadId: lead.id,
      stage: stage,
      nextFollowUp: stage == 'paused'
          ? '${later.year}-${two(later.month)}-${two(later.day)} 10:00'
          : '',
      nextAction: stage == 'paused' ? '暂缓后回访' : '',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      AppToast.showError(context, error);
      return;
    }
    _summary.clear();
    _next.clear();
    Navigator.of(context).pop();
    AppToast.showSuccess(context, '已$label');
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(admissionsControllerProvider).valueOrNull;
    final lead = overview?.lead(widget.leadId);
    if (overview == null || lead == null) {
      return const AppDrawer(
        title: '线索',
        child: SizedBox(
          height: 320,
          child: AppEmptyState(
            title: '找不到这条线索',
            description: '它可能已经被删除，回到线索池看看。',
          ),
        ),
      );
    }
    final today = overview.date;
    final canEdit = overview.canEdit && !lead.closed;
    final writing = canEdit && lead.canCommunicate;
    final actions = <Widget>[
      if (canEdit)
        AppPlainButton(
          label: '标记无效',
          onTap: _saving ? null : () => _changeStage(lead, 'invalid', today),
        ),
      if (canEdit && !writing && lead.stage != 'paused')
        AppPlainButton(
          label: '暂缓',
          onTap: _saving ? null : () => _changeStage(lead, 'paused', today),
        ),
      if (writing)
        AppButton(
          label: '保存第 ${lead.communicationCount + 1} 轮沟通',
          loading: _saving,
          onTap: () => _save(lead, today),
        )
      else if (canEdit)
        AppButton(
          label: '登记成交',
          loading: _saving,
          onTap: () => _changeStage(lead, 'won', today),
        ),
    ];
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppDrawer(
        width: AppSize.drawerWide,
        title: lead.name,
        subtitle: [
          lead.grade,
          lead.school,
          lead.subject,
          lead.campus,
        ].where((t) => t.isNotEmpty).join(' · '),
        actions: actions,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusLine(lead: lead, today: today),
            const SizedBox(height: AppSpace.s16),
            _Flow(lead: lead),
            const _Gap(),
            _Info(lead: lead, today: today),
            const _Gap(),
            AppSectionTitle(
              title: '沟通记录',
              note:
                  '${lead.communicationCount} / $admissionsMaxRounds 轮 · 每条线索最多三轮',
            ),
            const SizedBox(height: AppSpace.s8),
            for (var round = 1; round <= admissionsMaxRounds; round++)
              _Round(
                round: round,
                record: round <= lead.communicationCount
                    ? lead.communications[round - 1]
                    : null,
                today: today,
                form: writing && round == lead.communicationCount + 1
                    ? _form()
                    : null,
              ),
            if (canEdit && !writing) ...[
              const SizedBox(height: AppSpace.s8),
              Text(
                '三轮沟通已用完，按最后一轮的结果登记成交、暂缓或标记无效。',
                style: AppText.body13,
              ),
            ],
            if (!overview.canEdit) ...[
              const SizedBox(height: AppSpace.s8),
              Text('只读查看，线索由招生老师跟进。', style: AppText.caption12),
            ],
          ],
        ),
      ),
    );
  }

  Widget _form() {
    final closing = _outcome == '已报名' || _outcome == '无效';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpace.s12),
        AppInputField(
          controller: _summary,
          label: '沟通摘要',
          required: true,
          hint: '记录家长的需求、疑问和已经确认的内容',
          multiline: true,
          minLines: 3,
          maxLines: 5,
          maxLength: 300,
          errorText: _error.isEmpty ? null : _error,
        ),
        const SizedBox(height: AppSpace.s12),
        const AppFieldLabel('本轮结果', required: true),
        AppFilterBar<String>(
          items: [
            for (final (outcome, _) in admissionsOutcomes)
              AppFilterItem(value: outcome, label: outcome),
          ],
          value: _outcome,
          onChanged: (value) => setState(() => _outcome = value),
        ),
        const SizedBox(height: AppSpace.s12),
        AppInputField(
          controller: _next,
          label: '下一步安排',
          hint: closing ? '例如：完成入班交接' : '例如：发送试听时间和校区地址',
        ),
        if (!closing) ...[
          const SizedBox(height: AppSpace.s12),
          const AppFieldLabel('下次跟进'),
          AppFilterBar<int>(
            items: [
              for (final (label, days) in _followChoices)
                AppFilterItem(value: days, label: label),
            ],
            value: _followDays,
            onChanged: (value) => setState(() => _followDays = value),
          ),
        ],
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.lead, required this.today});

  final AdmissionsLead lead;
  final String today;

  @override
  Widget build(BuildContext context) {
    final when = admissionsWhenText(lead.nextFollowUp, today);
    final note = switch (lead.stage) {
      'won' => '${admissionsWhenText(lead.closedAt, today)} 成交',
      'invalid' => lead.note.isEmpty ? '已标记无效' : lead.note,
      'paused' => when.isEmpty ? '暂缓跟进' : '$when 回访',
      _ when lead.overdue => '下次跟进已超时，原定 $when',
      _ => when.isEmpty ? '还没有安排下次跟进' : '下次跟进 $when',
    };
    return Row(
      children: [
        AppStatusTag(
          label: admissionsStageLabel(lead.stage),
          tone: switch (lead.stage) {
            'won' => AppTone.success,
            _ when lead.overdue => AppTone.warning,
            _ => AppTone.neutral,
          },
        ),
        const SizedBox(width: AppSpace.s12),
        Expanded(
          child: Text(
            note,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.body13,
          ),
        ),
      ],
    );
  }
}

/// 成单流程：采单、三轮沟通、成交。走过的打勾，正在进行的加粗。
class _Flow extends StatelessWidget {
  const _Flow({required this.lead});

  final AdmissionsLead lead;

  @override
  Widget build(BuildContext context) {
    final labels = [
      '采单',
      for (var round = 1; round <= admissionsMaxRounds; round++)
        admissionsRoundPurpose(round),
      '成交',
    ];
    final done = lead.stage == 'won'
        ? labels.length
        : 1 + lead.communicationCount;
    final current = lead.closed || lead.stage == 'paused' ? -1 : done;
    return Semantics(
      label: '成单流程：${labels.take(done).join('、')}已完成',
      excludeSemantics: true,
      child: Row(
        children: [
          for (final (index, label) in labels.indexed) ...[
            if (index > 0)
              Expanded(
                child: Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: index < done ? AppColors.ink : AppColors.line,
                ),
              ),
            _FlowStep(
              label: label,
              done: index < done,
              current: index == current,
            ),
          ],
        ],
      ),
    );
  }
}

class _FlowStep extends StatelessWidget {
  const _FlowStep({
    required this.label,
    required this.done,
    required this.current,
  });

  final String label;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.ink : AppColors.surface,
            border: done
                ? null
                : Border.all(
                    color: current ? AppColors.ink : AppColors.line,
                    width: current ? 1.5 : 1,
                  ),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
              : null,
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          label,
          style: current
              ? AppText.caption12Strong.copyWith(color: AppColors.ink)
              : AppText.caption12.copyWith(
                  color: done ? AppColors.textSecondary : AppColors.textTertiary,
                ),
        ),
      ],
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.lead, required this.today});

  final AdmissionsLead lead;
  final String today;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      (
        '家长',
        [lead.guardian, lead.mobile].where((t) => t.isNotEmpty).join(' · '),
      ),
      ('来源', lead.source),
      ('采单时间', admissionsWhenText(lead.createdAt, today)),
      ('负责老师', lead.owner),
      if (lead.note.isNotEmpty && lead.stage != 'invalid') ('备注', lead.note),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value) in rows)
          if (value.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(label, style: AppText.body13),
                  ),
                  Expanded(child: Text(value, style: AppText.body14)),
                ],
              ),
            ),
      ],
    );
  }
}

/// 一轮沟通：记过的写出摘要和结果；要记的这一轮下面是表单；还没到的只写名称。
class _Round extends StatelessWidget {
  const _Round({
    required this.round,
    required this.record,
    required this.today,
    this.form,
  });

  final int round;
  final AdmissionsCommunication? record;
  final String today;
  final Widget? form;

  @override
  Widget build(BuildContext context) {
    final item = record;
    final writing = form != null;
    final purpose = item?.purpose.isNotEmpty == true
        ? item!.purpose
        : admissionsRoundPurpose(round);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: item != null ? AppColors.ink : AppColors.surface,
              border: item != null
                  ? null
                  : Border.all(
                      color: writing ? AppColors.ink : AppColors.line,
                      width: writing ? 1.5 : 1,
                    ),
            ),
            child: Text(
              '$round',
              style: AppText.caption12Strong.copyWith(
                color: item != null
                    ? Colors.white
                    : (writing ? AppColors.ink : AppColors.textTertiary),
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '第 $round 轮 · $purpose',
                        style: item != null || writing
                            ? AppText.body14Strong
                            : AppText.body14.copyWith(
                                color: AppColors.textTertiary,
                              ),
                      ),
                    ),
                    if (item != null)
                      Text(
                        admissionsWhenText(item.createdAt, today),
                        style: AppText.caption12,
                      )
                    else if (!writing)
                      Text('还没进行', style: AppText.caption12),
                  ],
                ),
                if (item != null) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(item.summary, style: AppText.body14),
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    [
                      '结果：${item.outcome}',
                      if (item.nextAction.isNotEmpty) '下一步：${item.nextAction}',
                    ].join(' · '),
                    style: AppText.caption12,
                  ),
                ] else if (writing) ...[
                  const SizedBox(height: 2),
                  Text(_roundGuide(round), style: AppText.caption12),
                  form!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s20),
    child: AppRule(),
  );
}
