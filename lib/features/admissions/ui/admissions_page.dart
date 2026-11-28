import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';

class AdmissionsPage extends ConsumerWidget {
  const AdmissionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(admissionsControllerProvider);
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final readOnly = role == 'principal' || role == 'admin';
    return state.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('招生数据加载失败：$error')),
      data: (overview) => _AdmissionsBody(
        overview: overview,
        readOnly: readOnly,
      ),
    );
  }
}

class _AdmissionsBody extends ConsumerWidget {
  const _AdmissionsBody({required this.overview, required this.readOnly});
  final AdmissionsOverview overview;
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(admissionsControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(readOnly ? '招生数据' : '招生工作台', style: AppText.title24),
                    SizedBox(height: 6),
                    Text(
                      readOnly
                          ? '查看从采单、沟通到成交的线索进展和招生老师工作情况。'
                          : '按线索阶段推进咨询，记录每一次沟通和下一步安排。',
                      style: AppText.body13,
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: controller.load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('刷新'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetricCard(label: '全部线索', value: '${overview.total}', color: const Color(0xFF715EFE)),
              _MetricCard(label: '待首次联系', value: '${overview.newCount}', color: const Color(0xFFFFA450)),
              _MetricCard(label: '沟通中', value: '${overview.followingCount}', color: const Color(0xFF5D8EFF)),
              _MetricCard(label: '准备到访', value: '${overview.visitCount}', color: const Color(0xFF2CC7B0)),
              _MetricCard(label: '已成交', value: '${overview.wonCount}', color: const Color(0xFF48A868)),
              _MetricCard(label: '超时未跟进', value: '${overview.overdueCount}', color: const Color(0xFFE35D6A)),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _LeadList(
                    leads: overview.leads,
                    onOpen: (lead) => _showLead(context, ref, lead),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: _FunnelCard(overview: overview)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showLead(
    BuildContext context,
    WidgetRef ref,
    AdmissionsLead lead,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _LeadDialog(lead: lead, readOnly: readOnly),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 154,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE8EAF2)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: AppText.body13),
          const SizedBox(height: 8),
          Text(value, style: AppText.displayNumber(size: 24, color: color)),
        ]),
      );
}

class _LeadList extends StatelessWidget {
  const _LeadList({required this.leads, required this.onOpen});
  final List<AdmissionsLead> leads;
  final ValueChanged<AdmissionsLead> onOpen;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE8EAF2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 10), child: Text('线索池', style: AppText.title16)),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: leads.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                final lead = leads[index];
                return InkWell(
                  onTap: () => onOpen(lead),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: const Color(0xFFF8F8FC), borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      CircleAvatar(backgroundColor: const Color(0xFFEAE5FF), child: Text(lead.name.characters.first, style: const TextStyle(color: Color(0xFF715EFE)))),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${lead.name} · ${lead.subject}', style: AppText.body16),
                        const SizedBox(height: 4),
                        Text('${lead.source} · ${lead.campus} · ${lead.owner}', style: AppText.body13),
                        const SizedBox(height: 4),
                        Text('下一步：${lead.nextFollowUp}', style: AppText.caption12),
                      ])),
                      _StageTag(label: _stageLabel(lead.stage)),
                      const SizedBox(width: 8),
                      Text('${lead.communicationCount}/3 轮', style: AppText.caption12),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ),
                );
              },
            ),
          ),
        ]),
      );
}

class _FunnelCard extends StatelessWidget {
  const _FunnelCard({required this.overview});
  final AdmissionsOverview overview;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE8EAF2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('阶段分布', style: AppText.title16),
          const SizedBox(height: 16),
          for (final entry in const [
            ('new', '待首次联系'),
            ('following', '沟通中'),
            ('visit', '准备到访'),
            ('won', '已成交'),
          ]) ...[
            Row(children: [Expanded(child: Text(entry.$2, style: AppText.body13)), Text('${overview.byStage[entry.$1] ?? 0}', style: AppText.body16)]),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: overview.total == 0 ? 0 : (overview.byStage[entry.$1] ?? 0) / overview.total, minHeight: 7, borderRadius: BorderRadius.circular(4), color: const Color(0xFF715EFE), backgroundColor: const Color(0xFFF0F0F5)),
            const SizedBox(height: 14),
          ],
          Text('来源渠道', style: AppText.title16),
          const SizedBox(height: 10),
          for (final entry in overview.bySource.entries) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [Expanded(child: Text(entry.key, style: AppText.body13)), Text('${entry.value}', style: AppText.body13)])),
        ]),
      );
}

class _StageTag extends StatelessWidget {
  const _StageTag({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFEAE5FF), borderRadius: BorderRadius.circular(8)), child: Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF5C49C8))));
}

class _LeadDialog extends ConsumerStatefulWidget {
  const _LeadDialog({required this.lead, required this.readOnly});
  final AdmissionsLead lead;
  final bool readOnly;
  @override
  ConsumerState<_LeadDialog> createState() => _LeadDialogState();
}

class _LeadDialogState extends ConsumerState<_LeadDialog> {
  final _summary = TextEditingController();
  final _next = TextEditingController();
  String _outcome = '继续了解';
  bool _saving = false;
  @override
  void dispose() { _summary.dispose(); _next.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final lead = widget.lead;
    final canAdd = lead.canCommunicate && !widget.readOnly;
    return AlertDialog(
      title: Text('${lead.name} · 线索详情'),
      content: SizedBox(width: 620, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${lead.guardian}  ${lead.mobile} · ${lead.source}', style: AppText.body13),
        const SizedBox(height: 8),
        Text('意向：${lead.intent}  |  校区：${lead.campus}  |  科目：${lead.subject}', style: AppText.body13),
        const SizedBox(height: 16),
        Text(lead.note, style: AppText.body13),
        const SizedBox(height: 16),
        Text('沟通时间线', style: AppText.title16),
        const SizedBox(height: 8),
        for (final item in lead.communications) ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(radius: 15, child: Text('${item.round}')), title: Text('${item.purpose} · ${item.outcome}'), subtitle: Text('${item.summary}\n下一步：${item.nextAction}')),
        if (canAdd) ...[
          const Divider(),
          Text('第 ${lead.communicationCount + 1} 轮沟通', style: AppText.title16),
          const SizedBox(height: 8),
          TextField(controller: _summary, maxLines: 3, decoration: const InputDecoration(labelText: '沟通摘要', hintText: '记录需求、疑问与已确认内容')), 
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(initialValue: _outcome, decoration: const InputDecoration(labelText: '本轮结果'), items: const ['继续了解', '准备到访', '已报名', '暂缓', '无效'].map((item) => DropdownMenuItem(value: item, child: Text(item))).toList(), onChanged: (value) => setState(() => _outcome = value ?? _outcome)),
          const SizedBox(height: 8),
          TextField(controller: _next, decoration: const InputDecoration(labelText: '下一步安排')),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              widget.readOnly
                  ? '校长端只读查看线索、沟通记录和当前阶段。'
                  : '已完成三轮沟通，后续请通过阶段和待办管理继续跟进。',
            ),
          ),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')), if (canAdd) FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? '保存中' : '保存本轮沟通'))],
    );
  }

  Future<void> _save() async {
    if (_summary.text.trim().isEmpty) return;
    setState(() => _saving = true);
    final error = await ref.read(admissionsControllerProvider.notifier).saveCommunication(
      leadId: widget.lead.id,
      purpose: widget.lead.communicationCount == 0 ? '需求了解' : widget.lead.communicationCount == 1 ? '方案匹配' : '确认下一步',
      summary: _summary.text.trim(),
      outcome: _outcome,
      nextAction: _next.text.trim(),
      stage: _outcome == '准备到访' ? 'visit' : _outcome == '已报名' ? 'won' : _outcome == '无效' ? 'invalid' : 'following',
      intent: _outcome,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() => _saving = false);
    }
  }
}

String _stageLabel(String value) => switch (value) { 'new' => '待联系', 'following' => '沟通中', 'visit' => '准备到访', 'won' => '已成交', 'invalid' => '无效', _ => '暂缓' };
