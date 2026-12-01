import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../../core/art/art_subject.dart';
import '../../../app/router/route_paths.dart';
import '../../../core/widgets/app_date_time_pickers.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/student_artworks_controller.dart';
import '../state/artwork_tasks_controller.dart';
import 'artwork_photo_straighten_page.dart';
import 'widgets/artwork_review_parts.dart';

/// 学生上传作品：右侧抽屉（长表单不用弹窗）；提交成功返回 true。
///
/// [parentId] 非空时为改画重交，科目与责任老师沿用上一版。
Future<bool?> showArtworkUploadDialog(
  BuildContext context, {
  String parentId = '',
  String title = '',
  String subject = '',
  String taskId = '',
  String description = '',
  Map<String, String> practiceSource = const {},
}) {
  return showAppDrawer<bool>(
    context: context,
    builder: (_) => ArtworkUploadDialog(
      parentId: parentId,
      initialTitle: title,
      initialSubject: subject,
      taskId: taskId,
      initialDescription: description,
      practiceSource: practiceSource,
    ),
  );
}

class ArtworkUploadDialog extends ConsumerStatefulWidget {
  const ArtworkUploadDialog({
    this.parentId = '',
    this.initialTitle = '',
    this.initialSubject = '',
    this.taskId = '',
    this.initialDescription = '',
    this.practiceSource = const {},
    super.key,
  });

  final String parentId;
  final String initialTitle;
  final String initialSubject;
  final String taskId;
  final String initialDescription;
  final Map<String, String> practiceSource;

  @override
  ConsumerState<ArtworkUploadDialog> createState() =>
      _ArtworkUploadDialogState();
}

class _ArtworkUploadDialogState extends ConsumerState<ArtworkUploadDialog> {
  static final _subjects = <String>[
    for (final subject in ArtSubject.values) subject.label,
    _otherSubject,
  ];
  static const _otherSubject = '其他';

  final _teacherIds = <String>{};
  final _images = <ArtworkDraftImage>[];
  final _uploaded = <ArtworkDraftImage, String>{};
  final _title = TextEditingController();
  final _customSubject = TextEditingController();
  final _description = TextEditingController();
  late String _subject;
  late String _taskId = widget.taskId;
  DateTime _date = ArtworkRules.dateOnly(DateTime.now());
  bool _picking = false;
  bool _submitting = false;
  double _progress = 0;
  String _progressText = '';

  @override
  void initState() {
    super.initState();
    _description.text = widget.initialDescription;
    final initial = widget.initialSubject.trim();
    if (initial.isNotEmpty && _subjects.contains(initial)) {
      _subject = initial;
    } else if (initial.isNotEmpty) {
      _subject = _otherSubject;
      _customSubject.text = initial;
    } else {
      _subject = _subjects.first;
    }
    if (widget.initialTitle.isNotEmpty) {
      _title.text = widget.initialTitle;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _customSubject.dispose();
    _description.dispose();
    super.dispose();
  }

  bool get _hasInput =>
      _images.isNotEmpty ||
      _title.text.trim().isNotEmpty ||
      _description.text.trim().isNotEmpty;

  String get _resolvedSubject =>
      _subject == _otherSubject ? _customSubject.text.trim() : _subject;

  Future<void> _close() async {
    if (_submitting) {
      return;
    }
    if (_hasInput) {
      final discard = await showAppConfirm(
        context: context,
        title: '放弃上传？',
        message: '已选择的照片和填写的内容不会保存。',
        confirmLabel: '放弃',
        cancelLabel: '继续编辑',
        danger: true,
      );
      if (!discard || !mounted) {
        return;
      }
    }
    Navigator.of(context).pop(false);
  }

  Future<void> _pickImages() async {
    if (_picking || _submitting) {
      return;
    }
    final remaining = ArtworkRules.imageLimit - _images.length;
    if (remaining <= 0) {
      AppToast.showError(context, '每份作品最多 ${ArtworkRules.imageLimit} 张照片');
      return;
    }
    setState(() => _picking = true);
    FilePickerResult? result;
    var failed = false;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
        withData: true,
        compressionQuality: 85,
      );
    } catch (_) {
      failed = true;
    }
    if (!mounted) {
      return;
    }
    setState(() => _picking = false);
    if (failed) {
      AppToast.showError(context, '无法打开相册，请稍后重试');
      return;
    }
    if (result == null) {
      return;
    }
    String? problem;
    final picked = <ArtworkDraftImage>[];
    for (final file in result.files) {
      final bytes = file.bytes;
      final error = ArtworkRules.imageError(bytes);
      if (error != null || bytes == null) {
        problem ??= error;
        continue;
      }
      final name = file.name.trim();
      picked.add(
        ArtworkDraftImage(
          bytes: bytes,
          name: name.isEmpty ? 'artwork.jpg' : name,
        ),
      );
    }
    if (picked.length > remaining) {
      problem ??= '每份作品最多 ${ArtworkRules.imageLimit} 张照片，已保留前 $remaining 张';
    }
    setState(() => _images.addAll(picked.take(remaining)));
    if (problem != null) {
      AppToast.showError(context, problem);
    }
  }

  Future<void> _straighten(ArtworkDraftImage image) async {
    final index = _images.indexOf(image);
    if (index < 0 || _submitting) {
      return;
    }
    final bytes = await showArtworkPhotoStraighten(
      context,
      bytes: image.bytes,
      caption: '第 ${index + 1} 张',
    );
    if (bytes == null || !mounted) {
      return;
    }
    final at = _images.indexOf(image);
    if (at < 0) {
      return;
    }
    final base = image.name.replaceFirst(RegExp(r'\.[^.]*$'), '');
    setState(() {
      _images[at] = ArtworkDraftImage(
        bytes: bytes,
        name: '${base.isEmpty ? 'artwork' : base}.jpg',
      );
      _uploaded.remove(image);
    });
  }

  Future<void> _pickDate() async {
    final today = ArtworkRules.dateOnly(DateTime.now());
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(today.year - 5),
      lastDate: today,
      helpText: '选择绘画日期',
    );
    if (picked != null && mounted) {
      setState(() => _date = ArtworkRules.dateOnly(picked));
    }
  }

  Future<void> _submit() async {
    if (_submitting) {
      return;
    }
    FocusScope.of(context).unfocus();
    final error = ArtworkRules.validateDraft(
      imageCount: _images.length,
      title: _title.text,
      subject: _resolvedSubject,
      drawingDate: _date,
      description: _description.text,
    );
    if (error != null) {
      AppToast.showError(context, error);
      return;
    }
    final total = _images.length;
    setState(() {
      _submitting = true;
      _progress = 0;
      _progressText = '正在上传第 1/$total 张照片…';
    });
    final message = await ref
        .read(studentArtworksControllerProvider.notifier)
        .submit(
          ArtworkDraft(
            title: _title.text.trim(),
            subject: _resolvedSubject,
            drawingDate: ArtworkRules.ymd(_date),
            description: _description.text.trim(),
            images: List<ArtworkDraftImage>.of(_images),
            parentId: widget.parentId,
            teacherIds: _teacherIds.toList(),
            taskId: _taskId,
            practiceSource: widget.practiceSource,
          ),
          uploaded: _uploaded,
          onProgress: (done, count) {
            if (!mounted) {
              return;
            }
            setState(() {
              _progress = done / (count + 1);
              _progressText = done < count
                  ? '正在上传第 ${done + 1}/$count 张照片…'
                  : '照片已上传，正在提交作品…';
            });
          },
        );
    if (!mounted) {
      return;
    }
    if (message != null) {
      setState(() => _submitting = false);
      AppToast.showError(context, message);
      return;
    }
    ref.invalidate(artworkTasksControllerProvider);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _close();
        }
      },
      child: AppDrawer(
        title: widget.parentId.isEmpty ? '上传作品' : '改画重交',
        subtitle: '多位任课老师独立点评，全部完成后交给教学组长',
        width: AppSize.drawerWide,
        onClose: _close,
        actions: [
          AppPlainButton(label: '取消', onTap: _submitting ? null : _close),
          AppButton(
            label: _submitting ? '提交中' : '提交作品',
            loading: _submitting,
            onTap: _submit,
          ),
        ],
        child: _buildForm(),
      ),
    );
  }

  Widget _buildForm() {
    final enabled = !_submitting;
    final taskState = widget.parentId.isEmpty
        ? ref.watch(artworkTasksControllerProvider)
        : null;
    final availableTasks = [
      for (final task in taskState?.items ?? const <ArtworkTask>[])
        if (task.status == 'PENDING' ||
            task.status == 'OVERDUE' ||
            task.id == _taskId)
          task,
    ];
    final subjectEditable =
        enabled && widget.parentId.isEmpty && _taskId.isEmpty;
    final selectedTask = availableTasks
        .where((task) => task.id == _taskId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldLabel(
          label: '作品照片',
          required: true,
          hint:
              '${_images.length}/${ArtworkRules.imageLimit} · JPG / PNG，单张不超过 20MB',
        ),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s12,
          children: [
            for (final (index, image) in _images.indexed)
              _PickedThumb(
                image: image,
                index: index,
                onTap: enabled ? () => _straighten(image) : null,
                onRemove: enabled
                    ? () => setState(() => _images.remove(image))
                    : null,
              ),
            if (_images.length < ArtworkRules.imageLimit)
              _AddImageTile(
                loading: _picking,
                onTap: enabled ? _pickImages : null,
              ),
          ],
        ),
        if (_images.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          Text('点照片可以拉正歪斜、裁掉画纸外的背景', style: AppText.caption12),
        ],
        if (taskState != null) ...[
          const SizedBox(height: AppSpace.s20),
          const _FieldLabel(label: '关联作品（可选）'),
          AppSelect<String>(
            value: _taskId,
            enabled:
                enabled && widget.taskId.isEmpty && availableTasks.isNotEmpty,
            hint: taskState.loading ? '正在加载作品' : '关联作品',
            options: [
              const AppSelectOption(value: '', label: '自主练习'),
              for (final task in availableTasks)
                AppSelectOption(
                  value: task.id,
                  label: '${task.subject} · ${task.title}',
                ),
            ],
            onChanged: (id) => setState(() {
              _taskId = id;
              for (final task in availableTasks) {
                if (task.id == id && _subjects.contains(task.subject)) {
                  _subject = task.subject;
                  if (_title.text.trim().isEmpty) _title.text = task.title;
                }
              }
            }),
          ),
          if (taskState.errorMessage.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: const Offset(-AppSpace.s12, 0),
                child: AppPlainButton(
                  label: '重新加载作品',
                  onTap: ref
                      .read(artworkTasksControllerProvider.notifier)
                      .refresh,
                ),
              ),
            ),
          if (selectedTask != null && selectedTask.requirement.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s8),
              child: Text(selectedTask.requirement, style: AppText.body13),
            ),
          if (selectedTask != null && selectedTask.referenceWorkId.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: const Offset(-AppSpace.s12, 0),
                child: AppPlainButton(
                  label: '查看参考范画',
                  onTap: () => Navigator.of(context).pushNamed(
                    RoutePaths.gallery,
                    arguments: {'workId': selectedTask.referenceWorkId},
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: AppSpace.s20),
        AppInputField(
          controller: _title,
          label: '作品名称',
          required: true,
          hint: '例如：石膏头像结构练习',
          enabled: enabled,
          maxLength: ArtworkRules.titleLimit,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: AppSpace.s20),
        const AppFieldLabel('科目', required: true),
        if (subjectEditable)
          AppFilterBar<String>(
            items: [
              for (final subject in _subjects)
                AppFilterItem(value: subject, label: subject),
            ],
            value: _subject,
            onChanged: (subject) => setState(() => _subject = subject),
          )
        else
          SizedBox(
            height: 44,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${_resolvedSubject.isEmpty ? _subject : _resolvedSubject}'
                '${widget.parentId.isEmpty ? '（跟随关联作品）' : '（沿用上一版）'}',
                style: AppText.body14,
              ),
            ),
          ),
        if (_subject == _otherSubject) ...[
          const SizedBox(height: AppSpace.s12),
          AppInputField(
            controller: _customSubject,
            hint: '填写科目，如：设计、创作、书法',
            enabled: subjectEditable,
            maxLength: ArtworkRules.subjectLimit,
          ),
        ],
        const SizedBox(height: AppSpace.s20),
        const AppFieldLabel('绘画日期', required: true),
        _DateField(date: _date, onTap: enabled ? _pickDate : null),
        const SizedBox(height: AppSpace.s20),
        if (widget.parentId.isEmpty) ...[
          const AppFieldLabel('共同点评老师（可多选）'),
          ref
              .watch(artworkReviewTeachersProvider)
              .when(
                loading: () => const AppLoadingIndicator(),
                error: (_, _) => Align(
                  alignment: Alignment.centerLeft,
                  child: Transform.translate(
                    offset: const Offset(-AppSpace.s12, 0),
                    child: AppPlainButton(
                      label: '重新加载老师',
                      onTap: () =>
                          ref.invalidate(artworkReviewTeachersProvider),
                    ),
                  ),
                ),
                data: (teachers) => Wrap(
                  spacing: AppSpace.s4,
                  children: [
                    for (final teacher in teachers)
                      ArtworkChoicePill(
                        label: teacher.teacherName,
                        selected: _teacherIds.contains(teacher.teacherId),
                        onTap: () => setState(() {
                          if (!_teacherIds.add(teacher.teacherId)) {
                            _teacherIds.remove(teacher.teacherId);
                          }
                        }),
                      ),
                  ],
                ),
              ),
          Text('科目责任老师自动加入，每位老师分别评分与点评。', style: AppText.caption12),
          const SizedBox(height: AppSpace.s20),
        ],
        AppInputField(
          controller: _description,
          label: '作品说明（选填）',
          hint: '记录这张画的练习重点或遇到的困难，方便老师有针对性地点评',
          enabled: enabled,
          multiline: true,
          minLines: 3,
          maxLines: 5,
          maxLength: ArtworkRules.descriptionLimit,
        ),
        if (_submitting) ...[
          const SizedBox(height: AppSpace.s16),
          AppProgressBar(value: _progress, height: 6),
          const SizedBox(height: AppSpace.s4),
          Text(_progressText, style: AppText.caption12),
        ],
      ],
    );
  }
}

/// 字段名后面跟一句说明（张数、格式）：名称和 `AppFieldLabel` 一样。
class _FieldLabel extends StatelessWidget {
  const _FieldLabel({
    required this.label,
    this.hint = '',
    this.required = false,
  });

  final String label;
  final String hint;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppFieldLabel.gap),
      child: Row(
        children: [
          Text.rich(
            TextSpan(
              children: [
                if (required)
                  TextSpan(
                    text: '* ',
                    style: AppText.body14.copyWith(color: AppColors.danger),
                  ),
                TextSpan(text: label, style: AppText.body14),
              ],
            ),
          ),
          if (hint.isNotEmpty) ...[
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PickedThumb extends StatelessWidget {
  const _PickedThumb({
    required this.image,
    required this.index,
    required this.onTap,
    required this.onRemove,
  });

  final ArtworkDraftImage image;
  final int index;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final remove = onRemove;
    return SizedBox(
      width: 92,
      height: 92,
      child: Stack(
        children: [
          Positioned.fill(
            child: AppPressable(
              onTap: onTap,
              enabled: onTap != null,
              semanticLabel: '拉正裁边：第 ${index + 1} 张',
              child: ClipRRect(
                borderRadius: AppRadius.br8,
                child: Image.memory(
                  image.bytes,
                  fit: BoxFit.cover,
                  cacheWidth: 240,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const ColoredBox(
                    color: AppColors.canvas,
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: AppColors.textPlaceholder,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (remove != null)
            Positioned(
              top: AppSpace.s4,
              right: AppSpace.s4,
              child: AppPressable(
                onTap: remove,
                semanticLabel: '移除这张照片',
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: AppColors.ink.withValues(alpha: 0.56),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: AppColors.onBrand,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddImageTile extends StatelessWidget {
  const _AddImageTile({required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: loading ? null : onTap,
      enabled: onTap != null,
      semanticLabel: '添加照片',
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: AppRadius.br8,
          border: Border.all(color: AppColors.line),
        ),
        child: loading
            ? const Center(child: AppLoadingIndicator(size: 24))
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 24,
                    color: AppColors.ink,
                  ),
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    '添加照片',
                    style: AppText.caption12.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// 日期字段：整行可点，外观与下拉选择一致，右侧日历图标。
class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      enabled: onTap != null,
      semanticLabel: '选择绘画日期',
      child: Container(
        height: AppSize.control,
        padding: const EdgeInsets.only(left: AppSpace.s12, right: AppSpace.s8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.br8,
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                ArtworkRules.ymd(date),
                style: AppText.number(size: 14),
              ),
            ),
            const Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
