import 'widgets/artwork_review_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/art/art_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/image_ask_layer.dart';
import '../../../core/widgets/image_gallery_viewer.dart';
import '../../smart_campus/ui/widgets/homework_voice_comment.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../../learning_issues/ui/learning_issue_create_drawer.dart';
import '../state/artwork_review_controller.dart';
import '../state/artwork_tags_controller.dart';
import '../state/principal_artwork_actions_controller.dart';
import 'artwork_compare_page.dart';
import 'artwork_tag_manager_dialog.dart';
import 'widgets/artwork_annotation.dart';
import 'widgets/artwork_mark_editor.dart';
import 'widgets/artwork_mark_layer.dart';
import 'widgets/artwork_mark_list.dart';
import 'widgets/artwork_previous_marks.dart';
import 'widgets/artwork_review_actions.dart';
import 'widgets/artwork_review_timeline.dart';
import 'widgets/artwork_voice_comment_field.dart';
import 'widgets/artwork_widgets.dart';
import 'widgets/voice_record_overlay.dart';
import 'widgets/voice_record_session.dart';

final _scoreFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'^\d{0,8}(\.\d{0,2})?'),
);

/// 点评工作台：左侧作品大图（缩放查看、批注改画），右侧评分、标签、评语与其他老师的点评。
class ArtworkReviewWorkspace extends ConsumerStatefulWidget {
  const ArtworkReviewWorkspace({
    required this.artworkId,
    required this.onBack,
    required this.onOpenArtwork,
    super.key,
  });

  final String artworkId;
  final VoidCallback onBack;

  /// 「保存并下一份」跳转到队列里的下一份作品。
  final ValueChanged<String> onOpenArtwork;

  @override
  ConsumerState<ArtworkReviewWorkspace> createState() =>
      _ArtworkReviewWorkspaceState();
}

class _ArtworkReviewWorkspaceState
    extends ConsumerState<ArtworkReviewWorkspace> {
  final _score = TextEditingController();
  final _maxScore = TextEditingController(text: '100');
  final _comment = TextEditingController();
  final _transform = TransformationController();
  final _tagIds = <String>[];
  final _dimensions = <String, int>{};
  final _tagResolutions = <String, bool>{};
  String _voiceUrl = '';
  int _voiceSeconds = 0;
  bool _requestLeadReview = false;
  bool _formReady = false;
  String _savedForm = '';
  int _imageIndex = 0;
  bool _annotating = false;

  /// 「定点点评」模式：点画上加一处，右栏换成这一处的编辑。
  bool _marking = false;
  String? _selectedMarkId;

  /// 只读时（组长、校长）点中的那一处，key 见 [NumberedArtworkMark.key]。
  String? _viewedMarkKey;
  final _markText = TextEditingController();
  final _markTextFocus = FocusNode();

  /// 定点点评共用的录音：长按画面直接说，或按住右栏的话筒。
  final _markVoice = VoiceRecordSession();
  final _markLayerKey = GlobalKey();
  String _penColor = kAnnotationPenColors.first;
  double _penWidth = kAnnotationPenWidths[1];
  bool _savingNext = false;
  final _principalComment = TextEditingController();
  final _principalScore = TextEditingController();

  AutoDisposeStateNotifierProvider<ArtworkReviewController, ArtworkReviewState>
  get _provider => artworkReviewControllerProvider(widget.artworkId);

  @override
  void dispose() {
    _score.dispose();
    _maxScore.dispose();
    _comment.dispose();
    _principalComment.dispose();
    _principalScore.dispose();
    _transform.dispose();
    _markText.dispose();
    _markTextFocus.dispose();
    _markVoice.dispose();
    super.dispose();
  }

  String _formSignature() => <String>[
    _score.text.trim(),
    _maxScore.text.trim(),
    _comment.text.trim(),
    '$_requestLeadReview',
    _voiceUrl,
    '$_voiceSeconds',
    ..._tagResolutions.entries.map((e) => '${e.key}:${e.value}'),
    ..._tagIds,
    ..._dimensions.entries.map((e) => '${e.key}:${e.value}'),
    for (final mark in ref.read(_provider).marks)
      if (!mark.isEmpty) mark.toJson().toString(),
  ].join('\u0001');

  bool get _formDirty => _formReady && _formSignature() != _savedForm;

  void _initForm(ArtworkDetail detail) {
    final mine = detail.myReview;
    final saved = mine != null && mine.reviewed ? mine : null;
    final score = saved?.score;
    _score.text = score == null ? '' : ArtworkRules.formatScore(score);
    _dimensions
      ..clear()
      ..addAll(saved?.dimensions ?? const <String, int>{});
    _requestLeadReview = saved?.requestLeadReview ?? false;
    _voiceUrl = saved?.voiceUrl ?? '';
    _voiceSeconds = saved?.voiceSeconds ?? 0;
    _tagResolutions
      ..clear()
      ..addEntries([
        for (final item in saved?.tagResolutions ?? [])
          MapEntry(item.tag, item.resolved),
      ]);
    _maxScore.text = ArtworkRules.formatScore(
      detail.requiredFullScore ??
          saved?.maxScore ??
          ArtworkRules.defaultFullScore,
    );
    _comment.text = saved?.content ?? '';
    _tagIds
      ..clear()
      ..addAll(saved?.tags.map((t) => t.id) ?? const <String>[]);
    _formReady = true;
    _savedForm = _formSignature();
  }

  void _toggleTag(String id) {
    if (_tagIds.contains(id)) {
      setState(() => _tagIds.remove(id));
      return;
    }
    if (_tagIds.length >= ArtworkRules.tagsPerReview) {
      AppToast.showError(context, '每份作品最多选择 ${ArtworkRules.tagsPerReview} 个标签');
      return;
    }
    setState(() => _tagIds.add(id));
  }

  void _selectImage(int index) {
    if (index == _imageIndex) {
      return;
    }
    _transform.value = Matrix4.identity();
    _selectMark(null);
    setState(() => _imageIndex = index);
  }

  /// 选中一处定点点评（null 为不选）。离开的那一处没写字也没录音时去掉。
  void _selectMark(String? id, {bool focusText = false}) {
    final controller = ref.read(_provider.notifier);
    // 有一段语音还在上传时先不清空的标记：它的语音马上就到。
    if (id != _selectedMarkId && !_markVoice.busy) {
      controller.pruneEmptyMarks(keep: id);
    }
    final mark = ref.read(_provider).marks.where((m) => m.id == id).firstOrNull;
    setState(() {
      _selectedMarkId = mark?.id;
      _markText.text = mark?.text ?? '';
      if (mark != null && mark.imageIndex != _imageIndex) {
        _transform.value = Matrix4.identity();
        _imageIndex = mark.imageIndex;
      }
    });
    if (mark != null && focusText) {
      _markTextFocus.requestFocus();
    } else {
      _markTextFocus.unfocus();
    }
  }

  void _startMarking({String? markId}) {
    setState(() => _marking = true);
    _selectMark(markId);
  }

  void _finishMarking() {
    _selectMark(null);
    setState(() => _marking = false);
  }

  void _addMark(int imageIndex, Offset at) {
    final controller = ref.read(_provider.notifier);
    controller.pruneEmptyMarks();
    final id = controller.addMark(imageIndex, at);
    if (id == null) {
      AppToast.showError(context, '每张图最多 ${ArtworkRules.marksPerImage} 处定点点评');
      return;
    }
    _selectMark(id, focusText: true);
  }

  /// 长按画面：在那里加一处并直接开始录，松手后语音挂到这一处上。
  void _holdToSpeak(int imageIndex, Offset at, Offset global) {
    if (_markVoice.busy) {
      return;
    }
    final controller = ref.read(_provider.notifier);
    controller.pruneEmptyMarks();
    final id = controller.addMark(imageIndex, at);
    if (id == null) {
      AppToast.showError(context, '每张图最多 ${ArtworkRules.marksPerImage} 处定点点评');
      return;
    }
    _selectMark(id);
    final number = _numberedMine(
      ref.read(_provider),
    ).where((m) => m.mark.id == id).firstOrNull?.number;
    startVoiceRecording(
      context,
      session: _markVoice,
      owner: artworkMarkVoiceOwner(id),
      upload: controller.uploadVoice,
      origin: global,
      spot: global,
      title: number == null ? '' : '第 $number 处',
      onSaved: (path, seconds) {
        if (mounted) {
          controller.setMarkVoice(id, path, seconds);
        }
      },
      onDiscarded: (end) {
        // 说得太短时留着这一处，可以再按话筒说或直接写字；其他情况收回。
        if (!mounted || end == VoiceRecordEnd.tooShort) {
          return;
        }
        final mark = ref
            .read(_provider)
            .marks
            .where((m) => m.id == id)
            .firstOrNull;
        if (mark != null && mark.isEmpty) {
          controller.removeMark(id);
          if (_selectedMarkId == id) {
            _selectMark(null);
          }
        }
      },
    );
  }

  /// 选中的那一处在屏幕上的位置。
  Offset? _selectedMarkSpot() {
    final id = _selectedMarkId;
    final box = _markLayerKey.currentContext?.findRenderObject();
    final mark = ref.read(_provider).marks.where((m) => m.id == id).firstOrNull;
    if (mark == null ||
        mark.imageIndex != _imageIndex ||
        box is! RenderBox ||
        !box.hasSize) {
      return null;
    }
    return box.localToGlobal(
      Offset(mark.x * box.size.width, mark.y * box.size.height),
    );
  }

  Future<void> _confirmDeleteMark(int number) async {
    final id = _selectedMarkId;
    if (id == null) {
      return;
    }
    final mark = ref.read(_provider).marks.where((m) => m.id == id).firstOrNull;
    if (mark != null && !mark.isEmpty) {
      final confirmed = await showAppConfirm(
        context: context,
        title: '删除第 $number 处点评',
        message: mark.hasVoice ? '这一处的文字和语音都会删除。' : '这一处的文字会删除。',
        confirmLabel: '删除',
        danger: true,
      );
      if (!confirmed || !mounted) {
        return;
      }
    }
    ref.read(_provider.notifier).removeMark(id);
    _selectMark(null);
  }

  List<NumberedArtworkMark> _numberedMine(ArtworkReviewState state) {
    final mine = state.detail?.myReview;
    return numberArtworkMarks(<ArtworkReview>[
      ArtworkReview(
        teacherId: mine?.teacherId ?? 'me',
        teacherName: mine?.teacherName ?? '',
        marks: state.marks,
      ),
    ]);
  }

  Future<void> _saveStrokes() async {
    final saved = await ref.read(_provider.notifier).saveAnnotations();
    if (saved && mounted) {
      AppToast.showSuccess(context, '批注已保存');
    }
  }

  Future<void> _finishAnnotating() async {
    if (ref.read(_provider).hasUnsavedStrokes) {
      final saved = await ref.read(_provider.notifier).saveAnnotations();
      if (!mounted || !saved) {
        return;
      }
      AppToast.showSuccess(context, '批注已保存');
    }
    setState(() => _annotating = false);
  }

  Future<void> _confirmClear(int imageIndex) async {
    final confirmed = await showAppConfirm(
      context: context,
      title: '清空批注',
      message: '清空这张图上你的全部批注？保存批注后生效。',
      confirmLabel: '清空',
      danger: true,
    );
    if (confirmed && mounted) {
      ref.read(_provider.notifier).clear(imageIndex);
    }
  }

  Future<void> _save({required bool next}) async {
    final detail = ref.read(_provider).detail;
    if (detail == null || !detail.canReview) {
      return;
    }
    if (_markVoice.busy) {
      AppToast.showInfo(context, '语音还在上传，稍等一下再保存');
      return;
    }
    FocusScope.of(context).unfocus();
    ref.read(_provider.notifier).pruneEmptyMarks();
    if (_selectedMarkId != null &&
        !ref.read(_provider).marks.any((m) => m.id == _selectedMarkId)) {
      _selectMark(null);
    }
    final parsed = ArtworkRules.parseScore(
      _score.text,
      _maxScore.text,
      requiredFullScore: detail.requiredFullScore,
    );
    final error =
        parsed.error ??
        ArtworkRules.validateReview(
          score: parsed.score,
          tagCount: _tagIds.length,
          comment: _comment.text,
          markCount: ref.read(_provider).marks.length,
        );
    if (error != null) {
      AppToast.showError(context, error);
      return;
    }
    setState(() => _savingNext = next);
    final result = await ref
        .read(_provider.notifier)
        .save(
          score: parsed.score,
          maxScore: parsed.maxScore,
          content: _comment.text.trim(),
          tagIds: List<String>.of(_tagIds),
          next: next,
          dimensions: Map<String, int>.of(_dimensions),
          requestLeadReview: _requestLeadReview,
          tagResolutions: [
            for (final entry in _tagResolutions.entries)
              (tag: entry.key, resolved: entry.value),
          ],
          voiceUrl: _voiceUrl,
          voiceSeconds: _voiceSeconds,
        );
    if (!mounted || result == null) {
      return;
    }
    _savedForm = _formSignature();
    final nextId = result.nextArtworkId;
    if (!next) {
      AppToast.showSuccess(context, '点评已保存');
    } else if (nextId == null) {
      AppToast.showSuccess(context, '已保存，待点评的作品都已完成');
    } else {
      AppToast.showSuccess(context, '已保存，进入下一份');
      widget.onOpenArtwork(nextId);
    }
  }

  Future<void> _back() async {
    if (ref.read(_provider).hasUnsavedStrokes) {
      final saved = await ref.read(_provider.notifier).saveAnnotations();
      if (!mounted) {
        return;
      }
      if (!saved) {
        final leave = await showAppConfirm(
          context: context,
          title: '批注未保存',
          message: '批注还没有保存成功，仍要返回列表吗？',
          confirmLabel: '返回',
          cancelLabel: '留下',
        );
        if (!leave || !mounted) {
          return;
        }
      }
    }
    ref.read(_provider.notifier).pruneEmptyMarks();
    if (_formDirty) {
      final leave = await showAppConfirm(
        context: context,
        title: '放弃未保存的点评？',
        message: '分数、标签、评语或定点点评还没有保存，返回后这些修改将丢失。',
        confirmLabel: '放弃修改',
        cancelLabel: '继续点评',
        danger: true,
      );
      if (!leave || !mounted) {
        return;
      }
    }
    widget.onBack();
  }

  Future<void> _createLearningIssue(ArtworkDetail detail) async {
    final work = detail.work;
    if (work.archiveId.isEmpty) {
      AppToast.showError(context, '缺少学生档案，暂时不能提出问题');
      return;
    }
    final created = await showLearningIssueCreateDrawer(
      context,
      studentId: work.archiveId,
      studentName: work.studentName,
      subject: work.subject,
      sourceType: 'artwork',
      sourceId: work.id,
      sourceTitle: work.title,
    );
    if (created && mounted) {
      AppToast.showSuccess(context, '学生问题已保存');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_provider);
    final tagsState = ref.watch(artworkTagsControllerProvider);
    final controller = ref.read(_provider.notifier);
    final tagsController = ref.read(artworkTagsControllerProvider.notifier);
    ref.listen<ArtworkReviewState>(_provider, (previous, next) {
      final detail = next.detail;
      if (previous?.detail?.work.leadStatus == ArtworkLeadStatus.inReview &&
          detail?.work.leadStatus == ArtworkLeadStatus.done) {
        AppToast.showSuccess(context, '复核已提交');
      }
      if (!_formReady && detail != null) {
        setState(() => _initForm(detail));
      }
      final message = next.errorMessage;
      if (message.isNotEmpty && message != previous?.errorMessage) {
        AppToast.showError(context, message);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (controller.mounted) {
            controller.clearError();
          }
        });
      }
    });
    ref.listen<ArtworkTagsState>(artworkTagsControllerProvider, (
      previous,
      next,
    ) {
      final message = next.errorMessage;
      if (message.isNotEmpty && message != previous?.errorMessage) {
        AppToast.showError(context, message);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (tagsController.mounted) {
            tagsController.clearError();
          }
        });
      }
    });

    final detail = state.detail;
    final work = detail?.work;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _back();
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPageHeader(
            title: work == null || work.studentName.isEmpty
                ? '作品点评'
                : '点评 · ${work.studentName}',
            subtitle: work == null
                ? null
                : <String>[
                    work.title,
                    work.subject,
                    if (work.createTime.isNotEmpty)
                      '提交于 ${ArtworkRules.shortTime(work.createTime)}',
                  ].where((s) => s.isNotEmpty).join(' · '),
            onBack: _back,
            actions: [
              if (detail != null && detail.canReview)
                AppButton(
                  label: '提出学生问题',
                  icon: Icons.flag_outlined,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.sm,
                  onTap: () => _createLearningIssue(detail),
                ),
            ],
          ),
          Expanded(
            child: detail == null
                ? (state.loading
                      ? const Center(child: AppLoadingIndicator(size: 36))
                      : AppErrorState(
                          title: '作品加载失败',
                          description: '请检查网络后重试',
                          onRetry: controller.load,
                        ))
                : _buildBody(detail, state, tagsState),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    ArtworkDetail detail,
    ArtworkReviewState state,
    ArtworkTagsState tagsState,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final imagePanel = _buildImagePanel(detail, state);
        final form = _marking && detail.canReview
            ? <Widget>[_buildMarkPanel(state)]
            : _buildFormSections(detail, state, tagsState);
        final actions = _buildActions(state);
        const padding = EdgeInsets.fromLTRB(
          AppSpace.page,
          AppSpace.s4,
          AppSpace.page,
          AppSpace.s16,
        );
        if (constraints.maxWidth >= 800) {
          return Padding(
            padding: padding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: imagePanel),
                const SizedBox(width: AppSpace.s16),
                SizedBox(
                  width: 380,
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: AppSpace.s8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: form,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s12),
                      actions,
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: padding,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  // 批注、拖动编号时禁止滚动，竖向手势才不会被当成滚动。
                  physics: _annotating || _marking
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  padding: const EdgeInsets.only(bottom: AppSpace.s8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 440, child: imagePanel),
                      const SizedBox(height: AppSpace.s16),
                      ...form,
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.s12),
              actions,
            ],
          ),
        );
      },
    );
  }

  Widget _buildImagePanel(ArtworkDetail detail, ArtworkReviewState state) {
    final images = detail.images;
    if (images.isEmpty) {
      return const AppCard(
        color: AppColors.surfaceSubtle,
        bordered: false,
        child: AppEmptyState(
          icon: Icons.image_outlined,
          title: '这份作品没有图片',
          description: '请联系学生重新上传作品照片',
        ),
      );
    }
    final index = _imageIndex.clamp(0, images.length - 1);
    final strokes = state.strokesOf(index);
    final controller = ref.read(_provider.notifier);
    final image = ArtworkAnnotatedImage(
      url: images[index].url,
      imageIndex: index,
      strokes: strokes,
      pen: _annotating
          ? AnnotationPen(color: _penColor, width: _penWidth)
          : null,
      onStrokeEnd: controller.addStroke,
      overlay: _buildMarkOverlay(detail, state, index),
    );
    return AppCard(
      color: AppColors.surfaceSubtle,
      bordered: false,
      padding: const EdgeInsets.all(AppSpace.s12),
      child: Column(
        children: [
          if (_annotating)
            _buildAnnotationToolbar(state, index, strokes)
          else if (_marking)
            _buildMarkingToolbar(state, index)
          else
            _buildViewerToolbar(state, images, index, strokes),
          const SizedBox(height: AppSpace.s12),
          Expanded(
            child: ClipRRect(
              borderRadius: AppRadius.br8,
              child: _annotating || _marking
                  // 保留当前缩放位置绘制；不放在 InteractiveViewer 里，避免手势相互抢占。
                  ? Transform(transform: _transform.value, child: image)
                  : InteractiveViewer(
                      transformationController: _transform,
                      minScale: 1,
                      maxScale: 5,
                      child: image,
                    ),
            ),
          ),
          if (images.length > 1) ...[
            const SizedBox(height: AppSpace.s12),
            ArtworkThumbnailStrip(
              images: images,
              selectedIndex: index,
              onSelect: _selectImage,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildViewerToolbar(
    ArtworkReviewState state,
    List<ArtworkImage> images,
    int index,
    List<AnnotationStroke> strokes,
  ) {
    final marks = state.detail?.canReview == true
        ? state.marksOf(index).length
        : (state.detail?.review?.marks ?? const <ArtworkMark>[])
              .where((m) => m.imageIndex == index)
              .length;
    final parts = <String>[
      images.length > 1 ? '第 ${index + 1}/${images.length} 张' : '作品原图',
      if (strokes.isNotEmpty) '批注 ${strokes.length} 笔',
      if (marks > 0) '定点 $marks 处',
      if (state.dirtyImages.contains(index)) '未保存',
    ];
    final askHandler = ref.watch(imageAskHandlerProvider);
    return Row(
      children: [
        Expanded(
          child: Text(
            parts.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12,
          ),
        ),
        AppIconButton(
          icon: Icons.center_focus_strong_outlined,
          semanticLabel: '还原缩放',
          size: AppButtonSize.sm,
          filled: false,
          color: AppColors.textSecondary,
          onTap: () => _transform.value = Matrix4.identity(),
        ),
        AppIconButton(
          icon: Icons.fullscreen_rounded,
          semanticLabel: '全屏查看原图',
          size: AppButtonSize.sm,
          filled: false,
          color: AppColors.textSecondary,
          onTap: () => showImageGallery(
            context,
            images: images.map((e) => e.url).toList(),
            initialIndex: index,
            heroTagPrefix: 'review_${widget.artworkId}',
          ),
        ),
        // 这里的长按用来语音定点，问图改成按钮。
        if (askHandler != null && index < images.length)
          AppButton(
            label: '问小美',
            icon: Icons.auto_awesome_outlined,
            variant: AppButtonVariant.quiet,
            size: AppButtonSize.sm,
            onTap: () => askHandler(
              ImageAskRequest(
                src: images[index].url,
                title: state.detail?.work.title ?? '',
                subject: state.detail?.work.subject ?? '',
                origin: ImageAskOrigin.review,
              ),
            ),
          ),
        if ((state.previous?.images.isNotEmpty ?? false) && images.isNotEmpty)
          AppButton(
            label: '版本对比',
            variant: AppButtonVariant.quiet,
            size: AppButtonSize.sm,
            onTap: () => openArtworkCompare(
              context,
              images: images.map((image) => image.url).toList(),
              previousImages: state.previous!.images
                  .map((image) => image.url)
                  .toList(),
              initialIndex: index,
              subject: state.detail!.work.subject,
            ),
          ),
        if (state.detail?.canReview == true) const SizedBox(width: AppSpace.s8),
        if (state.detail?.canReview == true)
          AppButton(
            label: '定点点评',
            icon: Icons.place_outlined,
            variant: AppButtonVariant.quiet,
            size: AppButtonSize.sm,
            onTap: _startMarking,
          ),
        if (state.detail?.canReview == true)
          AppButton(
            label: '批注改画',
            icon: Icons.brush_outlined,
            variant: AppButtonVariant.quiet,
            size: AppButtonSize.sm,
            onTap: () => setState(() => _annotating = true),
          ),
      ],
    );
  }

  /// 图上的定点点评编号：能点评的老师看自己的（定点点评模式下可加、可拖），
  /// 组长、校长看责任老师的（只读，点编号高亮右栏那一行）。
  Widget? _buildMarkOverlay(
    ArtworkDetail detail,
    ArtworkReviewState state,
    int index,
  ) {
    if (_annotating) {
      return null;
    }
    final editable = detail.canReview;
    final numbered = editable
        ? _numberedMine(state)
        : numberArtworkMarks(<ArtworkReview>[?detail.review]);
    final here = numbered.where((m) => m.mark.imageIndex == index).toList();
    final adding = editable && _marking;
    if (here.isEmpty && !adding) {
      return null;
    }
    String idOf(String key) => here.firstWhere((m) => m.key == key).mark.id;
    final controller = ref.read(_provider.notifier);
    return ArtworkMarkLayer(
      key: _markLayerKey,
      pins: <ArtworkMarkPin>[
        for (final item in here)
          ArtworkMarkPin(
            key: item.key,
            position: item.mark.position,
            number: item.number,
            hasVoice: item.mark.hasVoice,
            voiceSeconds: item.mark.voiceSeconds,
            voiceSource: item.mark.voiceUrl,
            semanticLabel: ArtworkRules.markSemantics(
              item.number,
              item.mark.text,
              hasVoice: item.mark.hasVoice,
              voiceSeconds: item.mark.voiceSeconds,
              response: item.mark.response?.status,
            ),
          ),
      ],
      selectedKey: editable
          ? here.where((m) => m.mark.id == _selectedMarkId).firstOrNull?.key
          : _viewedMarkKey,
      zoom: _transform,
      onTapPin: !editable
          ? (key) => setState(
              () => _viewedMarkKey = _viewedMarkKey == key ? null : key,
            )
          : (adding
                ? (key) => _selectMark(idOf(key), focusText: true)
                : (key) => _startMarking(markId: idOf(key))),
      onMovePin: adding
          ? (key, position) {
              final id = idOf(key);
              controller.moveMark(id, position);
              if (_selectedMarkId != id) {
                _selectMark(id);
              }
            }
          : null,
      onTapBlank: adding ? (position) => _addMark(index, position) : null,
      onHoldBlank: adding
          ? (position, global) => _holdToSpeak(index, position, global)
          : null,
      onHoldMove: _markVoice.move,
      onHoldEnd: _markVoice.release,
    );
  }

  Widget _buildMarkingToolbar(ArtworkReviewState state, int index) {
    final count = state.marksOf(index).length;
    return Row(
      children: [
        const Icon(Icons.mic_none_rounded, size: 16, color: AppColors.ink),
        const SizedBox(width: AppSpace.s4),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '长按画面直接说',
                  style: AppText.caption12Strong.copyWith(color: AppColors.ink),
                ),
                TextSpan(
                  text: count == 0
                      ? ' · 点一下写字'
                      : ' · 点一下写字 · 这张 $count / ${ArtworkRules.marksPerImage} 处',
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12,
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        AppButton(
          label: '完成',
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.sm,
          onTap: _finishMarking,
        ),
      ],
    );
  }

  Widget _buildMarkPanel(ArtworkReviewState state) {
    final controller = ref.read(_provider.notifier);
    final numbered = _numberedMine(state);
    final selected = numbered
        .where((m) => m.mark.id == _selectedMarkId)
        .firstOrNull;
    return ArtworkMarkEditorPanel(
      marks: numbered,
      selected: selected,
      textController: _markText,
      textFocus: _markTextFocus,
      onTextChanged: (text) {
        final id = _selectedMarkId;
        if (id != null) {
          controller.setMarkText(id, text);
        }
      },
      onVoiceChanged: (path, seconds) {
        final id = _selectedMarkId;
        if (id != null) {
          controller.setMarkVoice(id, path, seconds);
        }
      },
      onUpload: controller.uploadVoice,
      onDelete: () => _confirmDeleteMark(selected?.number ?? 0),
      onSelect: (item) => _selectMark(item.mark.id, focusText: true),
      voiceSession: _markVoice,
      voiceSpot: _selectedMarkSpot,
    );
  }

  /// 点评表单里的「定点点评」：列出我的几处，点一行进入定点点评模式改它。
  Widget _buildMarkSummary(ArtworkReviewState state) {
    final numbered = _numberedMine(state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: '定点点评',
          titleStyle: AppText.title16,
          subtitle: numbered.isEmpty
              ? '在画上指出具体位置'
              : ArtworkRules.markCount(state.marks),
          trailing: AppButton(
            label: numbered.isEmpty ? '在画上标记' : '继续标记',
            variant: AppButtonVariant.text,
            size: AppButtonSize.sm,
            onTap: _startMarking,
          ),
        ),
        if (numbered.isNotEmpty)
          ArtworkMarkList(
            marks: numbered,
            maxLines: 2,
            showResponse: true,
            onSelect: (item) => _startMarking(markId: item.mark.id),
          ),
      ],
    );
  }

  Widget _buildAnnotationToolbar(
    ArtworkReviewState state,
    int index,
    List<AnnotationStroke> strokes,
  ) {
    final controller = ref.read(_provider.notifier);
    Widget divider() => Container(width: 1, height: 20, color: AppColors.line);
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: AppSpace.s8,
        runSpacing: AppSpace.s8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final color in kAnnotationPenColors)
            _PenColorButton(
              color: color,
              selected: color == _penColor,
              onTap: () => setState(() => _penColor = color),
            ),
          divider(),
          for (final width in kAnnotationPenWidths)
            _PenWidthButton(
              width: width,
              color: _penColor,
              selected: width == _penWidth,
              onTap: () => setState(() => _penWidth = width),
            ),
          divider(),
          AppIconButton(
            icon: Icons.undo_rounded,
            semanticLabel: '撤销',
            size: AppButtonSize.sm,
            filled: false,
            color: AppColors.textSecondary,
            onTap: strokes.isEmpty ? null : () => controller.undo(index),
          ),
          AppIconButton(
            icon: Icons.layers_clear_outlined,
            semanticLabel: '清空本张',
            size: AppButtonSize.sm,
            filled: false,
            color: AppColors.textSecondary,
            onTap: strokes.isEmpty ? null : () => _confirmClear(index),
          ),
          AppButton(
            label: '保存批注',
            icon: Icons.save_outlined,
            size: AppButtonSize.sm,
            loading: state.savingStrokes,
            onTap: state.hasUnsavedStrokes ? _saveStrokes : null,
          ),
          AppButton(
            label: '完成',
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.sm,
            onTap: state.savingStrokes ? null : _finishAnnotating,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFormSections(
    ArtworkDetail detail,
    ArtworkReviewState state,
    ArtworkTagsState tagsState,
  ) {
    final review = detail.review;
    final previousTags =
        state.previous?.review?.tags
            .where((tag) => !ArtworkRules.isHighlightTag(tag.color))
            .toList() ??
        const <ArtworkTag>[];
    final previous = state.previous;
    final previousMarks =
        previous == null || previous.images.isEmpty || detail.images.isEmpty
        ? const <NumberedArtworkMark>[]
        : artworkDetailMarks(previous);
    return <Widget>[
      _StudentCard(detail: detail),
      const SizedBox(height: 12),
      ArtworkReviewSummary(detail: detail),
      const SizedBox(height: AppSpace.s12),
      if (previousMarks.isNotEmpty) ...[
        ArtworkPreviousMarks(
          marks: previousMarks,
          responsePrefix: '学生：',
          onOpen: (item) => openArtworkMarkBeforeAfter(
            context,
            current: detail,
            previous: previous!,
            item: item,
          ),
        ),
        const SizedBox(height: AppSpace.s12),
      ],
      if (!detail.canReview && review != null) ...[
        ArtworkReviewCard(review: review),
        if (review.voiceUrl.isNotEmpty)
          HomeworkVoiceCommentBubble(
            relativePath: review.voiceUrl,
            durationSec: review.voiceSeconds,
          ),
        if (review.marks.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s12),
          AppSectionHeader(
            title: '定点点评',
            subtitle:
                review.marks.any(
                  (m) =>
                      m.response?.status == ArtworkMarkResponseStatus.unclear,
                )
                ? ArtworkRules.markCount(review.marks)
                : '${review.marks.length} 处 · 点编号对照画上的位置',
          ),
          ArtworkMarkList(
            marks: numberArtworkMarks(<ArtworkReview>[review]),
            selectedKey: _viewedMarkKey,
            showResponse: true,
            onSelect: (item) => setState(() {
              _viewedMarkKey = item.key;
              if (item.mark.imageIndex != _imageIndex) {
                _transform.value = Matrix4.identity();
                _imageIndex = item.mark.imageIndex;
              }
            }),
          ),
        ],
        if (review.dimensions.isNotEmpty)
          Wrap(
            spacing: AppSpace.s8,
            children: [
              for (final dimension in detail.dimensions)
                if (review.dimensions[dimension.key] case final level?)
                  AppTag(label: '${dimension.name} $level 级'),
            ],
          ),
      ],
      if (detail.canLeadReview) ArtworkLeadReviewForm(detail: detail),
      if (detail.leadReview case final lead?)
        if (detail.seesLeadReasons ||
            (detail.seesQuality && lead.qualityStars > 0))
          AppCard(
            title: '复核记录',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (detail.seesLeadReasons)
                  Wrap(
                    spacing: AppSpace.s8,
                    children: [
                      for (final reason in lead.reasons)
                        AppTag(
                          label: artworkLeadReasonLabels[reason] ?? reason,
                        ),
                    ],
                  ),
                if (detail.seesQuality && lead.qualityStars > 0)
                  Text('点评质量 ${lead.qualityStars} 星', style: AppText.body14),
                if (detail.seesQuality && lead.qualityNote.isNotEmpty)
                  Text(lead.qualityNote, style: AppText.body13),
              ],
            ),
          ),
      if (detail.canSupplement && !detail.canLeadReview)
        ArtworkSupplementReviewForm(artworkId: widget.artworkId),
      if (detail.canReview)
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSectionHeader(
                title: '评分',
                subtitle: '可以只写评语、不打分',
                titleStyle: AppText.title16,
              ),
              const SizedBox(height: AppSpace.s8),
              _buildScoreInputs(detail),
              const SizedBox(height: AppSpace.s16),
              AppSectionHeader(
                title: '点评标签',
                subtitle:
                    '已选 ${_tagIds.length} 个，最多 ${ArtworkRules.tagsPerReview} 个',
                titleStyle: AppText.title16,
                trailing: AppButton(
                  label: '管理标签',
                  variant: AppButtonVariant.text,
                  size: AppButtonSize.sm,
                  onTap: () => showArtworkTagManager(context),
                ),
              ),
              const SizedBox(height: AppSpace.s8),
              _buildTagPicker(detail, tagsState),
              const SizedBox(height: AppSpace.s16),
              AppSectionHeader(title: '评语', titleStyle: AppText.title16),
              const SizedBox(height: AppSpace.s8),
              AppInputField(
                controller: _comment,
                hint: '写下这张画的优点和需要改进的地方',
                multiline: true,
                minLines: 4,
                maxLines: 8,
                maxLength: ArtworkRules.commentLimit,
              ),
              const SizedBox(height: AppSpace.s16),
              const AppSectionHeader(title: '语音评语'),
              ArtworkVoiceCommentField(
                path: _voiceUrl,
                seconds: _voiceSeconds,
                onUpload: ref.read(_provider.notifier).uploadVoice,
                onChanged: (path, seconds) => setState(() {
                  _voiceUrl = path;
                  _voiceSeconds = seconds;
                }),
              ),
              const SizedBox(height: AppSpace.s16),
              _buildMarkSummary(state),
              if (previousTags.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s16),
                const AppSectionHeader(title: '上版问题'),
                for (final tag in previousTags)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s8),
                    child: AppSegmented<int>(
                      segments: [
                        AppSegment(value: 0, label: tag.name),
                        const AppSegment(value: 1, label: '已改善'),
                        const AppSegment(value: 2, label: '仍需加强'),
                      ],
                      value: switch (_tagResolutions[tag.name]) {
                        true => 1,
                        false => 2,
                        null => 0,
                      },
                      onChanged: (choice) => setState(() {
                        if (choice == 0) {
                          _tagResolutions.remove(tag.name);
                        } else {
                          _tagResolutions[tag.name] = choice == 1;
                        }
                      }),
                    ),
                  ),
              ],
              if (detail.dimensions.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s16),
                AppSectionHeader(title: '分项评价', titleStyle: AppText.title16),
                const SizedBox(height: AppSpace.s8),
                for (final def in detail.dimensions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.s8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 72,
                          child: Text(def.name, style: AppText.body13),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (var level = 1; level <= 5; level++)
                                AppChip(
                                  label: '$level',
                                  selected: _dimensions[def.key] == level,
                                  onTap: () => setState(() {
                                    if (_dimensions[def.key] == level) {
                                      _dimensions.remove(def.key);
                                    } else {
                                      _dimensions[def.key] = level;
                                    }
                                  }),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: AppSpace.s12),
              AppPressable(
                onTap: () =>
                    setState(() => _requestLeadReview = !_requestLeadReview),
                child: Row(
                  children: [
                    Icon(
                      _requestLeadReview
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      color: AppColors.brand,
                      size: 22,
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(child: Text('请组长复核', style: AppText.body14)),
                  ],
                ),
              ),
            ],
          ),
        ),
      if (detail.canComment || detail.canFeature) ...[
        const SizedBox(height: AppSpace.s12),
        AppCard(
          title: '校长点评与推优',
          child: _PrincipalActions(
            detail: detail,
            artworkId: widget.artworkId,
            commentController: _principalComment,
            scoreController: _principalScore,
          ),
        ),
      ],
      if (detail.timeline.isNotEmpty) ...[
        const SizedBox(height: AppSpace.s12),
        AppCard(
          title: '时间线',
          child: ArtworkReviewTimeline(events: detail.timeline),
        ),
      ],
      if (detail.otherReviews.isNotEmpty) ...[
        const SizedBox(height: AppSpace.s12),
        AppCard(
          title: '任课老师评价',
          child: _OtherReviews(detail: detail),
        ),
      ],
    ];
  }

  Widget _buildScoreInputs(ArtworkDetail detail) {
    final required = detail.requiredFullScore;
    final locked = required != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 104,
          child: AppInputField(
            controller: _score,
            hint: '分数',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_scoreFormatter],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8),
          child: Text(
            '/',
            style: AppText.number(size: 16, color: AppColors.textTertiary),
          ),
        ),
        SizedBox(
          width: 80,
          child: AppInputField(
            controller: _maxScore,
            hint: '满分',
            readOnly: locked,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_scoreFormatter],
          ),
        ),
        const SizedBox(width: AppSpace.s12),
        Expanded(
          child: Text(
            locked
                ? '已有老师按 ${ArtworkRules.formatScore(required)} 分制评分，满分保持一致'
                : '满分默认 100，可修改',
            maxLines: 3,
            style: AppText.caption12,
          ),
        ),
      ],
    );
  }

  Widget _buildTagPicker(ArtworkDetail detail, ArtworkTagsState tagsState) {
    final tags = tagsState.tags;
    final known = tags.map((t) => t.id).toSet();
    // 已删除的标签只保留在原点评里：仍可取消，不能再次添加。
    final retired = <ArtworkTag>[
      for (final tag in detail.myReview?.tags ?? const <ArtworkTag>[])
        if (!known.contains(tag.id) && _tagIds.contains(tag.id)) tag,
    ];
    if (tagsState.loading && tags.isEmpty) {
      return const AppSkeletonText(lines: 2, lineHeight: 30);
    }
    if (tags.isEmpty && retired.isEmpty) {
      return Text(
        '还没有点评标签，点「管理标签」把常见问题和亮点做成标签，点评时一键选用',
        style: AppText.caption12,
      );
    }
    final problems = [
      for (final tag in tags)
        if (!ArtworkRules.isHighlightTag(tag.color)) tag,
    ];
    final highlights = [
      for (final tag in tags)
        if (ArtworkRules.isHighlightTag(tag.color)) tag,
    ];
    Widget chip(ArtworkTag tag, {String? label}) {
      final Widget item = AppChip(
        label: label ?? tag.name,
        selected: _tagIds.contains(tag.id),
        onTap: () => _toggleTag(tag.id),
      );
      return tag.explanation.isEmpty
          ? item
          : Tooltip(
              message: tag.explanation,
              triggerMode: TooltipTriggerMode.longPress,
              child: item,
            );
    }

    Widget group(String title, List<Widget> chips) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 36,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(title, style: AppText.caption12),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s8,
              children: chips,
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problems.isNotEmpty)
          group('问题', [for (final tag in problems) chip(tag)]),
        if (highlights.isNotEmpty)
          group('亮点', [for (final tag in highlights) chip(tag)]),
        if (retired.isNotEmpty)
          group('已删除', [
            for (final tag in retired) chip(tag, label: '${tag.name}（已删除）'),
          ]),
      ],
    );
  }

  Widget _buildActions(ArtworkReviewState state) {
    if (state.detail?.canReview != true) return const SizedBox.shrink();
    final busy = state.saving;
    return Row(
      children: [
        Expanded(
          child: AppButton(
            label: '保存',
            variant: AppButtonVariant.secondary,
            expand: true,
            loading: busy && !_savingNext,
            onTap: busy ? null : () => _save(next: false),
          ),
        ),
        const SizedBox(width: AppSpace.s12),
        Expanded(
          child: AppButton(
            label: '保存并下一份',
            icon: Icons.skip_next_rounded,
            expand: true,
            loading: busy && _savingNext,
            onTap: busy ? null : () => _save(next: true),
          ),
        ),
      ],
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.detail});

  final ArtworkDetail detail;

  @override
  Widget build(BuildContext context) {
    final work = detail.work;
    final myId = detail.myReview?.teacherId;
    final finalScore = work.finalScore;
    return AppCard(
      title: work.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(name: work.studentName, url: work.avatarUrl, size: 40),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      work.studentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.title16,
                    ),
                    Text(
                      <String>[
                        work.organizationName,
                        if (work.studentNo.isNotEmpty) '学号 ${work.studentNo}',
                      ].where((s) => s.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption12,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              if (work.reviewed && finalScore != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('最终得分', style: AppText.caption12),
                    ArtworkScore(score: finalScore, maxScore: work.maxScore),
                  ],
                )
              else
                ArtworkStatusTag(done: work.myReviewed),
            ],
          ),
          const SizedBox(height: AppSpace.s12),
          Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ArtworkSubjectTag(subject: work.subject),
              Text(
                '绘于 ${ArtworkRules.dateText(work.drawingDate)}',
                style: AppText.caption12,
              ),
              Text(
                '提交于 ${ArtworkRules.shortTime(work.createTime)}',
                style: AppText.caption12,
              ),
            ],
          ),
          if (work.description.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text(work.description, style: AppText.body13),
          ],
          if (detail.teachers.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s12),
            Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s8,
              children: [
                for (final teacher in detail.teachers)
                  AppTag(
                    label:
                        '${teacher.teacherName}${teacher.teacherId == myId ? '（我）' : ''} · ${teacher.reviewed ? '已点评' : '待点评'}',
                    tone: teacher.reviewed ? AppTone.success : AppTone.warning,
                    icon: teacher.reviewed
                        ? Icons.check_rounded
                        : Icons.schedule_rounded,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 其他老师的点评：保存自己的点评前只显示是否已点评。
class _OtherReviews extends StatelessWidget {
  const _OtherReviews({required this.detail});

  final ArtworkDetail detail;

  @override
  Widget build(BuildContext context) {
    final others = artworkReviewsByTime(detail.otherReviews);
    if (!detail.work.myReviewed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppNotice(
            tone: AppTone.neutral,
            icon: Icons.visibility_off_outlined,
            message: '保存你的点评后，即可查看其他老师的分数与评语',
          ),
          for (final review in others) _PendingTeacherRow(review: review),
        ],
      );
    }
    return Column(
      children: [
        for (var i = 0; i < others.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.s8),
          if (others[i].visible)
            ArtworkReviewCard(review: others[i])
          else
            _PendingTeacherRow(review: others[i]),
        ],
      ],
    );
  }
}

class _PendingTeacherRow extends StatelessWidget {
  const _PendingTeacherRow({required this.review});

  final ArtworkReview review;

  @override
  Widget build(BuildContext context) {
    return AppListRow(
      title: '${review.teacherName}老师',
      leading: AppAvatar(name: review.teacherName, size: 28),
      trailing: ArtworkStatusTag(done: review.reviewed),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s4,
        vertical: AppSpace.s8,
      ),
    );
  }
}

class _PrincipalActions extends ConsumerWidget {
  const _PrincipalActions({
    required this.detail,
    required this.artworkId,
    required this.commentController,
    required this.scoreController,
  });

  final ArtworkDetail detail;
  final String artworkId;
  final TextEditingController commentController;
  final TextEditingController scoreController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(principalArtworkActionsProvider(artworkId));
    final actions = ref.read(
      principalArtworkActionsProvider(artworkId).notifier,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (detail.canComment) ...[
          AppInputField(
            controller: scoreController,
            label: '校长评分（可选）',
            hint: '0–${ArtworkRules.displayScore(detail.work.maxScore)}',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          AppInputField(
            controller: commentController,
            hint: '写下校长点评',
            multiline: true,
            minLines: 2,
            maxLines: 4,
          ),
          const SizedBox(height: AppSpace.s8),
          AppButton(
            label: '提交校长点评',
            size: AppButtonSize.sm,
            onTap: busy
                ? null
                : () async {
                    final rawScore = scoreController.text.trim();
                    final score = double.tryParse(rawScore);
                    if (rawScore.isNotEmpty &&
                        (score == null ||
                            !score.isFinite ||
                            score < 0 ||
                            score > detail.work.maxScore)) {
                      AppToast.showError(context, '请填写有效的校长评分');
                      return;
                    }
                    final error = await actions.comment(
                      commentController.text,
                      score: score,
                    );
                    if (!context.mounted) {
                      return;
                    }
                    if (error != null) {
                      AppToast.showError(context, error);
                    } else {
                      AppToast.showSuccess(context, '校长点评已提交');
                      commentController.clear();
                      scoreController.clear();
                      await ref
                          .read(
                            artworkReviewControllerProvider(artworkId).notifier,
                          )
                          .load();
                    }
                  },
          ),
        ],
        if (detail.canFeature) ...[
          const SizedBox(height: AppSpace.s12),
          AppButton(
            label: detail.work.featured ? '取消推优' : '推优到优秀作品墙',
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.sm,
            onTap: busy
                ? null
                : () async {
                    final error = await actions.setFeatured(
                      !detail.work.featured,
                    );
                    if (!context.mounted) {
                      return;
                    }
                    if (error != null) {
                      AppToast.showError(context, error);
                    } else {
                      AppToast.showSuccess(
                        context,
                        detail.work.featured ? '已取消推优' : '已推优',
                      );
                      await ref
                          .read(
                            artworkReviewControllerProvider(artworkId).notifier,
                          )
                          .load();
                    }
                  },
          ),
        ],
      ],
    );
  }
}

class _PenColorButton extends StatelessWidget {
  const _PenColorButton({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = ArtColors.fromHex(color);
    return AppPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: '批注颜色',
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.br8,
          border: Border.all(
            color: selected ? tone : AppColors.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

class _PenWidthButton extends StatelessWidget {
  const _PenWidthButton({
    required this.width,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final double width;
  final String color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dot = 4 + width * 1.6;
    return AppPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: '笔画粗细',
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.brandWash : AppColors.surface,
          borderRadius: AppRadius.br8,
          border: Border.all(
            color: selected ? AppColors.brand : AppColors.line,
          ),
        ),
        child: Container(
          width: dot,
          height: dot,
          decoration: BoxDecoration(
            color: ArtColors.fromHex(color),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
