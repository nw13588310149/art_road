// =============================================================================
// 管理员 / 校长端「加入申请」独立页面
//
// 入口：管理端首页快捷区「加入申请」（角标是待审批数）→ controller.openJoinRequests()
//      → mainView == joinRequests。返回：banner 左上角返回按钮 → onBack。
//
// 版式沿用同一组的「教职工请假审批」：banner + 3 张统计卡 + 提示行 + 状态页签 +
// 双列卡片；待审批卡片底部「拒绝 / 通过」。通过时可选分班，拒绝时必填原因。
// =============================================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:the_road_of_art_flutter/core/theme/app_font.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/core/widgets/app_loading_indicator.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/network/api_failure.dart';
import '../../shell/ui/shell_layout.dart';
import '../data/join_request_data.dart';
import '../state/join_request_controller.dart';
import 'widgets/smart_campus_page_banner.dart';
import 'widgets/smart_campus_stat_card.dart';

/// 拒绝原因的字数上限（接口同样限制 100 字）。
const kJoinRejectReasonMax = 100;

extension _JoinStatusStyle on JoinRequestStatus {
  AppTone get tone => switch (this) {
    JoinRequestStatus.pending => AppTone.warning,
    JoinRequestStatus.approved => AppTone.success,
    JoinRequestStatus.rejected => AppTone.danger,
  };
}

class AdminJoinRequestView extends ConsumerWidget {
  const AdminJoinRequestView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = DashboardScaleScope.of(context).ui;
    final state = ref.watch(joinRequestControllerProvider);
    final controller = ref.read(joinRequestControllerProvider.notifier);
    final error = state.error;

    return SmartCampusSecondaryPageShell(
      bodyTopClipRadius: 8,
      header: SmartCampusPageBanner(
        title: '加入申请',
        subtitle: '审批申请加入本校的学生，通过后可直接分班',
        onBack: onBack,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SmartCampusStatCard(
                  backgroundAsset: AppAssets.adminStaffLeaveStatCard1,
                  label: '待审批',
                  value: state.pendingCount,
                ),
              ),
              SizedBox(width: ui(12)),
              Expanded(
                child: SmartCampusStatCard(
                  backgroundAsset: AppAssets.adminStaffLeaveStatCard2,
                  label: '已通过',
                  value: state.approvedCount,
                ),
              ),
              SizedBox(width: ui(12)),
              Expanded(
                child: SmartCampusStatCard(
                  backgroundAsset: AppAssets.adminStaffLeaveStatCard3,
                  label: '已拒绝',
                  value: state.rejectedCount,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.s8, top: AppSpace.s8),
            child: Text(
              '审批结果会以系统消息通知申请人；刚注册的学生没有姓名时显示手机号。',
              style: AppText.caption12,
            ),
          ),
          SizedBox(height: ui(16)),
          SmartCampusStatusTabs<JoinRequestStatus>(
            segments: [
              AppSegment(
                value: JoinRequestStatus.pending,
                label: '待审批（${state.pendingCount}）',
              ),
              AppSegment(
                value: JoinRequestStatus.approved,
                label: '已通过（${state.approvedCount}）',
              ),
              AppSegment(
                value: JoinRequestStatus.rejected,
                label: '已拒绝（${state.rejectedCount}）',
              ),
            ],
            value: state.status,
            onChanged: (status) => unawaited(controller.selectStatus(status)),
          ),
          SizedBox(height: ui(16)),
          MainContentLoadingShell(
            loading: state.loading && state.records.isEmpty,
            minHeight: ui(200),
            child: error != null && state.records.isEmpty
                ? (isForbiddenError(error)
                      ? AppForbiddenState(description: error.toString())
                      : AppErrorState(
                          title: '加入申请加载失败',
                          description: error.toString(),
                          onRetry: controller.load,
                        ))
                : _CardsGrid(
                    status: state.status,
                    records: state.records,
                    auditingId: state.auditingId,
                    onApprove: (r) => _approve(context, ref, r),
                    onReject: (r) => _reject(context, ref, r),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _approve(
    BuildContext context,
    WidgetRef ref,
    JoinRequest request,
  ) async {
    final classes = ref.read(joinRequestControllerProvider).classes;
    final choice = await showAppDialog<_ApproveChoice>(
      context: context,
      builder: (_) => _ApproveDialog(request: request, classes: classes),
    );
    if (choice == null || !context.mounted) return;
    final outcome = await ref
        .read(joinRequestControllerProvider.notifier)
        .audit(request, pass: true, classId: choice.classId);
    if (!context.mounted || outcome.message.isEmpty) return;
    outcome.ok
        ? AppToast.showSuccess(context, outcome.message)
        : AppToast.showError(context, outcome.message);
  }

  Future<void> _reject(
    BuildContext context,
    WidgetRef ref,
    JoinRequest request,
  ) async {
    final reason = await showAppDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(request: request),
    );
    if (reason == null || !context.mounted) return;
    final outcome = await ref
        .read(joinRequestControllerProvider.notifier)
        .audit(request, pass: false, reason: reason);
    if (!context.mounted || outcome.message.isEmpty) return;
    outcome.ok
        ? AppToast.showSuccess(context, outcome.message)
        : AppToast.showError(context, outcome.message);
  }
}

class _CardsGrid extends StatelessWidget {
  const _CardsGrid({
    required this.status,
    required this.records,
    required this.auditingId,
    required this.onApprove,
    required this.onReject,
  });

  final JoinRequestStatus status;
  final List<JoinRequest> records;
  final String? auditingId;
  final ValueChanged<JoinRequest> onApprove;
  final ValueChanged<JoinRequest> onReject;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    if (records.isEmpty) {
      return AppCard(
        child: AppEmptyState(
          icon: Icons.how_to_reg_outlined,
          title: switch (status) {
            JoinRequestStatus.pending => '暂无待审批的申请',
            JoinRequestStatus.approved => '暂无已通过的申请',
            JoinRequestStatus.rejected => '暂无已拒绝的申请',
          },
          description: status == JoinRequestStatus.pending
              ? '学生在应用里填写画室编码申请加入后，会出现在这里。'
              : null,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = ui(16);
        final cardWidth = (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final r in records)
              SizedBox(
                width: cardWidth,
                child: _JoinCard(
                  request: r,
                  busy: auditingId == r.id,
                  locked: auditingId != null,
                  onApprove: () => onApprove(r),
                  onReject: () => onReject(r),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _JoinCard extends StatelessWidget {
  const _JoinCard({
    required this.request,
    required this.busy,
    required this.locked,
    required this.onApprove,
    required this.onReject,
  });

  final JoinRequest request;
  final bool busy;
  final bool locked;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    final pending = request.status == JoinRequestStatus.pending;
    return Container(
      padding: EdgeInsets.all(ui(12)),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(ui(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (request.name.isEmpty)
                Container(
                  width: ui(40),
                  height: ui(40),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.person_outline_rounded,
                    size: ui(20),
                    color: AppColors.textTertiary,
                  ),
                )
              else
                AppAvatar(name: request.name, size: ui(40)),
              SizedBox(width: ui(8)),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        request.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: ui(14),
                          color: AppColors.ink,
                          fontWeight: AppFont.w500,
                          height: 1.0,
                        ),
                      ),
                    ),
                    if (request.name.isNotEmpty) ...[
                      SizedBox(width: ui(12)),
                      Text(
                        request.mobile,
                        style: TextStyle(
                          fontSize: ui(12),
                          color: AppColors.textSecondary,
                          fontWeight: AppFont.w400,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: ui(8)),
              AppStatusTag(label: request.status.label, tone: request.status.tone),
            ],
          ),
          SizedBox(height: ui(8)),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(ui(16)),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(ui(12)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InfoLine(label: '手机号码：', value: request.mobile),
                SizedBox(height: ui(6)),
                _InfoLine(label: '申请时间：', value: request.createTime),
                if (request.reviewTime.isNotEmpty) ...[
                  SizedBox(height: ui(6)),
                  _InfoLine(label: '审批时间：', value: request.reviewTime),
                ],
                if (request.rejectReason.isNotEmpty) ...[
                  SizedBox(height: ui(6)),
                  _InfoLine(label: '拒绝原因：', value: request.rejectReason),
                ],
              ],
            ),
          ),
          if (pending) ...[
            SizedBox(height: ui(8)),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: '拒绝',
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.sm,
                    expand: true,
                    onTap: locked ? null : onReject,
                  ),
                ),
                SizedBox(width: ui(12)),
                Expanded(
                  child: AppButton(
                    label: '通过',
                    size: AppButtonSize.sm,
                    expand: true,
                    loading: busy,
                    onTap: locked ? null : onApprove,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: ui(12),
            color: AppColors.textPlaceholder,
            fontWeight: AppFont.w400,
            height: 1.5,
          ),
        ),
        Expanded(
          child: Text(
            value.isEmpty ? '—' : value,
            style: TextStyle(
              fontSize: ui(12),
              color: AppColors.ink,
              fontWeight: AppFont.w400,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

// —— 通过：可选分班 ————————————————————————————————————————————————

class _ApproveChoice {
  const _ApproveChoice(this.classId);

  /// 空串表示不分班。
  final String classId;
}

class _ApproveDialog extends StatefulWidget {
  const _ApproveDialog({required this.request, required this.classes});

  final JoinRequest request;
  final List<JoinClassOption> classes;

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  String _classId = '';

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '通过申请',
      message: '通过后${widget.request.displayName}立即成为本校成员。可以现在分班，也可以稍后到班级管理里分班。',
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          onTap: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: '通过',
          onTap: () => Navigator.of(context).pop(_ApproveChoice(_classId)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('分到班级', style: AppText.body14Strong),
          const SizedBox(height: AppSpace.s8),
          AppSelect<String>(
            options: [
              const AppSelectOption(value: '', label: '暂不分班'),
              for (final c in widget.classes)
                AppSelectOption(value: c.id, label: c.name),
            ],
            value: _classId,
            onChanged: (id) => setState(() => _classId = id),
          ),
        ],
      ),
    );
  }
}

// —— 拒绝：必填原因 ————————————————————————————————————————————————

class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.request});

  final JoinRequest request;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _controller.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = '请填写拒绝原因');
      return;
    }
    if (reason.runes.length > kJoinRejectReasonMax) {
      setState(() => _error = '拒绝原因不能超过 $kJoinRejectReasonMax 个字');
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '拒绝申请',
      message: '拒绝原因会原样发给${widget.request.displayName}。',
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          onTap: () => Navigator.of(context).pop(),
        ),
        AppButton(label: '拒绝', onTap: _submit),
      ],
      child: AppInputField(
        controller: _controller,
        label: '拒绝原因',
        hint: '例如：画室还没有收到报名登记，请先到前台登记',
        required: true,
        multiline: true,
        maxLength: kJoinRejectReasonMax,
        inputFormatters: [
          LengthLimitingTextInputFormatter(kJoinRejectReasonMax),
        ],
        errorText: _error,
        autofocus: true,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
      ),
    );
  }
}
