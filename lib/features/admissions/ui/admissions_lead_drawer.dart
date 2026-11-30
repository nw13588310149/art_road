import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';
import 'admissions_lead_sections.dart';
import 'admissions_parts.dart';

/// 打开一条线索。招生老师在这里先记这次沟通（表单在最上面，选什么结果、保存后会怎样都写明），
/// 下面是学生和家长的资料、之前的沟通；认领公共池线索、登记成交、暂缓、标记无效也在这里。
/// 校长和管理员只读。
Future<void> showAdmissionsLeadDrawer(
  BuildContext context, {
  required String leadId,
}) => showAppDrawer<void>(
  context: context,
  builder: (_) => AdmissionsLeadDrawer(leadId: leadId),
);

/// 下次联系的几种常用时间，相对接口给的当天日期算。
const _followChoices = <(String, int)>[
  ('明天', 1),
  ('后天', 2),
  ('三天后', 3),
  ('一周后', 7),
];

/// 底部「更多」菜单里的操作。
enum _More { pool, invalid }

/// 接口给的当天（`yyyy-MM-dd`）往后 [days] 天的 10:00。
DateTime _dayAfter(String today, int days) {
  final base = DateTime.tryParse(today) ?? DateTime.now();
  return DateTime(base.year, base.month, base.day + days, 10);
}

String _monthDay(DateTime day) => '${day.month}月${day.day}日';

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
      title: '放弃这次的记录？',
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
    final day = _dayAfter(today, _followDays);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${day.year}-${two(day.month)}-${two(day.day)} 10:00';
  }

  Future<void> _save(AdmissionsLead lead, String today) async {
    final summary = _summary.text.trim();
    if (summary.isEmpty) {
      setState(() => _error = '请写下这次沟通的摘要');
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final closing = _outcome == '已报名' || _outcome == '无效';
    final round = lead.usedRounds + 1;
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
    final pooled = !closing &&
        round >= admissionsMaxRounds &&
        (_outcome == '继续跟进' || _outcome == '已约到访');
    AppToast.showSuccess(
      context,
      _outcome == '已报名'
          ? '已登记成交'
          : pooled
          ? '已记录第 $round 次沟通，线索进入公共池'
          : '已记录第 $round 次沟通',
    );
  }

  Future<void> _claim(AdmissionsLead lead) async {
    final confirmed = await showAppConfirm(
      context: context,
      title: '认领「${lead.name}」？',
      message:
          '认领后由你继续跟进，可以再沟通 $admissionsMaxRounds 次。'
          '$admissionsMaxRounds 次仍未报名会再次进入公共池。',
      confirmLabel: '认领',
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    final error = await _controller.claimLead(lead.id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      AppToast.showError(context, error);
      return;
    }
    AppToast.showSuccess(context, '已认领，可以开始跟进');
  }

  Future<void> _changeStage(
    AdmissionsLead lead,
    String stage,
    String today,
  ) async {
    final (title, message, label, danger) = switch (stage) {
      'won' => ('登记「${lead.name}」已成交？', '登记后线索结束，转入入班交接。', '登记成交', false),
      'paused' => ('暂缓跟进「${lead.name}」？', '两周后提醒你回访。', '暂缓', false),
      'pool' => (
        '把「${lead.name}」放入公共池？',
        '你不再负责这条线索，其他招生老师可以认领继续跟进。',
        '放入公共池',
        false,
      ),
      _ => (
        '把「${lead.name}」标记为无效？',
        '号码打不通、已在别处报名这类情况才标记无效。之后不再提醒，也不能再记录沟通。',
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

  Future<void> _more(
    BuildContext anchor,
    AdmissionsLead lead,
    String today,
  ) async {
    final picked = await showAppMenu<_More>(
      context: anchor,
      width: 140,
      items: [
        if (lead.usedRounds > 0)
          const AppMenuItem(value: _More.pool, label: '放入公共池'),
        const AppMenuItem(value: _More.invalid, label: '标记无效', danger: true),
      ],
    );
    if (picked == null || !mounted) return;
    await _changeStage(
      lead,
      picked == _More.pool ? 'pool' : 'invalid',
      today,
    );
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
    final claiming = overview.canEdit && lead.canClaim;
    final history = lead.communications;
    final actions = <Widget>[
      if (writing)
        Builder(
          builder: (anchor) => AppPlainButton(
            label: '更多',
            icon: Icons.more_horiz_rounded,
            semanticLabel: '更多操作：放入公共池、标记无效',
            onTap: _saving ? null : () => _more(anchor, lead, today),
          ),
        )
      else if (canEdit && !lead.inPool) ...[
        AppPlainButton(
          label: '标记无效',
          onTap: _saving ? null : () => _changeStage(lead, 'invalid', today),
        ),
        if (lead.stage != 'paused')
          AppPlainButton(
            label: '暂缓',
            onTap: _saving ? null : () => _changeStage(lead, 'paused', today),
          ),
      ],
      if (claiming)
        AppButton(
          label: '认领跟进',
          loading: _saving,
          onTap: () => _claim(lead),
        )
      else if (writing)
        AppButton(
          label: '保存第 ${lead.usedRounds + 1} 次沟通',
          loading: _saving,
          onTap: () => _save(lead, today),
        )
      else if (canEdit && !lead.inPool)
        AppButton(
          label: '登记成交',
          loading: _saving,
          onTap: () => _changeStage(lead, 'won', today),
        ),
    ];
    final guidance = switch (lead) {
      _ when writing => '',
      _ when lead.inPool => overview.canEdit
          ? '沟通 $admissionsMaxRounds 次仍未报名，已进入公共池。认领后由你继续跟进，可以再沟通 $admissionsMaxRounds 次。'
          : '沟通 $admissionsMaxRounds 次仍未报名，已进入公共池，等待招生老师认领。',
      _ when lead.closed => '',
      _ when !overview.canEdit => '',
      _ => '这一轮 $admissionsMaxRounds 次沟通已经用完：家长报名就登记成交，暂时不考虑就暂缓，联系不上就标记无效。',
    };
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppDrawer(
        width: AppSize.drawerWide,
        title: lead.name,
        subtitle: [
          if (lead.guardian.isNotEmpty) '家长 ${lead.guardian}',
          lead.mobile,
        ].where((t) => t.isNotEmpty).join(' · '),
        actions: actions,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdmissionsStatusLine(lead: lead, today: today),
            const SizedBox(height: AppSpace.s16),
            AdmissionsFlow(lead: lead),
            const _Gap(),
            if (writing) ...[
              _formTitle(lead),
              _form(lead, today),
              const _Gap(),
            ] else if (guidance.isNotEmpty) ...[
              Text(guidance, style: AppText.body14),
              const _Gap(),
            ],
            const AppSectionTitle(title: '学生情况'),
            const SizedBox(height: AppSpace.s4),
            AdmissionsLeadInfo(lead: lead, today: today),
            if (history.isNotEmpty) ...[
              const _Gap(),
              AppSectionTitle(
                title: writing ? '之前的沟通' : '沟通记录',
                note: '共 ${history.length} 次',
              ),
              const SizedBox(height: AppSpace.s4),
              for (var i = history.length - 1; i >= 0; i--)
                AdmissionsRoundRecord(
                  round: i + 1,
                  record: history[i],
                  today: today,
                ),
            ],
            if (!overview.canEdit) ...[
              const SizedBox(height: AppSpace.s16),
              Text('只读查看，线索由招生老师跟进。', style: AppText.caption12),
            ],
          ],
        ),
      ),
    );
  }

  Widget _formTitle(AdmissionsLead lead) {
    final round = lead.usedRounds + 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(admissionsRoundLabel(round), style: AppText.title16),
              const SizedBox(height: 2),
              Text(
                '打完电话或见过家长后记下来。${admissionsRoundsText(lead)}。',
                style: AppText.caption12,
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.s12),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Semantics(
            label: '本轮第 $round 次，共 $admissionsMaxRounds 次',
            excludeSemantics: true,
            child: AdmissionsRoundDots(used: lead.usedRounds),
          ),
        ),
      ],
    );
  }

  Widget _form(AdmissionsLead lead, String today) {
    final closing = _outcome == '已报名' || _outcome == '无效';
    final lastRound = lead.usedRounds + 1 >= admissionsMaxRounds;
    final hint = admissionsOutcomeHint(_outcome, lastRound: lastRound);
    final pooling =
        lastRound && (_outcome == '继续跟进' || _outcome == '已约到访');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpace.s16),
        AppInputField(
          controller: _summary,
          label: '聊了什么',
          required: true,
          hint: '例如：孩子学过两年素描，想走联考；家长担心周末和文化课冲突',
          multiline: true,
          minLines: 3,
          maxLines: 5,
          maxLength: 300,
          errorText: _error.isEmpty ? null : _error,
        ),
        const SizedBox(height: AppSpace.s12),
        const AppFieldLabel('这次的结果', required: true),
        AppFilterBar<String>(
          items: [
            for (final (outcome, _) in admissionsOutcomes)
              AppFilterItem(value: outcome, label: outcome),
          ],
          value: _outcome,
          onChanged: (value) => setState(() => _outcome = value),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          hint,
          style: AppText.body13.copyWith(
            color: pooling ? AppColors.warning : AppColors.textSecondary,
          ),
        ),
        if (!closing && !pooling) ...[
          const SizedBox(height: AppSpace.s12),
          const AppFieldLabel('下次什么时候联系'),
          AppFilterBar<int>(
            items: [
              for (final (label, days) in _followChoices)
                AppFilterItem(
                  value: days,
                  label: '$label ${_monthDay(_dayAfter(today, days))}',
                ),
            ],
            value: _followDays,
            onChanged: (value) => setState(() => _followDays = value),
          ),
        ],
        if (!pooling) ...[
          const SizedBox(height: AppSpace.s12),
          AppInputField(
            controller: _next,
            label: closing ? '接下来要做的' : '下次联系要做的',
            hint: closing ? '例如：完成入班交接' : '例如：确认周六能不能来试听',
          ),
        ],
      ],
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
