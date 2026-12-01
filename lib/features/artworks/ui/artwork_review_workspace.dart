import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../../core/widgets/image_ask_layer.dart';
import '../../../core/widgets/image_gallery_viewer.dart';
import '../../smart_campus/ui/widgets/homework_voice_comment.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../../learning_issues/ui/learning_issue_create_drawer.dart';
import '../state/artwork_review_controller.dart';
import '../state/artwork_tags_controller.dart';
import 'artwork_compare_page.dart';
import 'artwork_tag_manager_dialog.dart';
import 'widgets/artwork_annotation.dart';
import 'widgets/artwork_mark_editor.dart';
import 'widgets/artwork_mark_layer.dart';
import 'widgets/artwork_mark_list.dart';
import 'widgets/artwork_previous_marks.dart';
import 'widgets/artwork_page_parts.dart';
import 'widgets/artwork_review_actions.dart';
import 'widgets/artwork_review_parts.dart';
import 'widgets/artwork_review_summary.dart';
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
    final images = detail?.images ?? const <ArtworkImage>[];
    final index = images.isEmpty ? 0 : _imageIndex.clamp(0, images.length - 1);
    final askHandler = ref.watch(imageAskHandlerProvider);
    final canReview = detail?.canReview == true;
    final busy = state.saving;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _back();
        }
      },
      child: AppPageBody(
        scrollable: false,
        builder: (context, wide) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTitleBar(
              title: work == null || work.title.isEmpty ? '作品点评' : work.title,
              caption: work == null
                  ? ''
                  : <String>[
                      work.studentName,
                      if (work.studentNo.isNotEmpty) '学号 ${work.studentNo}',
                    ].where((s) => s.isNotEmpty).join(' · '),
              onBack: _back,
              actions: [
                // 这里的长按用来语音定点，问图改成按钮。
                if (askHandler != null && images.isNotEmpty)
                  AppPlainButton(
                    label: '问小美',
                    onTap: () => askHandler(
                      ImageAskRequest(
                        src: images[index].url,
                        title: work?.title ?? '',
                        subject: work?.subject ?? '',
                        origin: ImageAskOrigin.review,
                      ),
                    ),
                  ),
                if ((state.previous?.images.isNotEmpty ?? false) &&
                    images.isNotEmpty)
                  AppPlainButton(
                    label: '版本对比',
                    onTap: () => openArtworkCompare(
                      context,
                      images: images.map((image) => image.url).toList(),
                      previousImages: state.previous!.images
                          .map((image) => image.url)
                          .toList(),
                      initialIndex: index,
                      subject: work!.subject,
                    ),
                  ),
                if (canReview) ...[
                  AppPlainButton(
                    label: '提出学生问题',
                    onTap: () => _createLearningIssue(detail!),
                  ),
                  AppPlainButton(
                    label: '保存',
                    onTap: busy ? null : () => _save(next: false),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  AppButton(
                    label: '保存并下一份',
                    icon: Icons.skip_next_rounded,
                    loading: busy && _savingNext,
                    onTap: busy ? null : () => _save(next: true),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpace.s16),
            Expanded(
              child: detail == null
                  ? (state.loading
                        ? const Center(child: AppLoadingIndicator(size: 36))
                        : AppErrorState(
                            title: '作品加载失败',
                            description: '请检查网络后重试',
                            onRetry: controller.load,
                          ))
                  : _buildBody(detail, state, tagsState, wide),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    ArtworkDetail detail,
    ArtworkReviewState state,
    ArtworkTagsState tagsState,
    bool wide,
  ) {
    final images = detail.images;
    final index = images.isEmpty ? 0 : _imageIndex.clamp(0, images.length - 1);
    final strokes = images.isEmpty
        ? const <AnnotationStroke>[]
        : state.strokesOf(index);
    final List<Widget> panel;
    if (_annotating && detail.canReview) {
      panel = <Widget>[_buildAnnotationPanel(state, index, strokes)];
    } else if (_marking && detail.canReview) {
      panel = <Widget>[_buildMarkPanel(state)];
    } else {
      panel = _buildFormSections(detail, state, tagsState);
    }
    return AppCanvasLayout(
      wide: wide,
      panelWidth: wide ? 320 : 280,
      canvas: _buildCanvas(detail, state, index, strokes),
      hint: images.isEmpty
          ? ''
          : _annotating
          ? _annotationHint(state, index, strokes)
          : _marking
          ? _markingHint(state, index)
          : _viewerHint(state, images, index, strokes),
      canvasActions: images.isEmpty
          ? const <Widget>[]
          : _canvasActions(detail, images, index),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...panel,
          const SizedBox(height: AppSpace.s8),
        ],
      ),
    );
  }

  Widget _buildCanvas(
    ArtworkDetail detail,
    ArtworkReviewState state,
    int index,
    List<AnnotationStroke> strokes,
  ) {
    final images = detail.images;
    if (images.isEmpty) {
      return const AppEmptyState(
        icon: Icons.image_outlined,
        title: '这份作品没有图片',
        description: '请联系学生重新上传作品照片',
      );
    }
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
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s16),
      child: _annotating || _marking
          // 保留当前缩放位置绘制；不放在 InteractiveViewer 里，避免手势相互抢占。
          ? Transform(transform: _transform.value, child: image)
          : InteractiveViewer(
              transformationController: _transform,
              minScale: 1,
              maxScale: 5,
              child: image,
            ),
    );
  }

  String _viewerHint(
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
    return <String>[
      images.length > 1 ? '第 ${index + 1}/${images.length} 张' : '双指缩放',
      if (strokes.isNotEmpty) '批注 ${strokes.length} 笔',
      if (marks > 0) '定点 $marks 处',
      if (state.dirtyImages.contains(index)) '批注未保存',
    ].join(' · ');
  }

  String _markingHint(ArtworkReviewState state, int index) {
    final count = state.marksOf(index).length;
    return count == 0
        ? '长按画面直接说 · 点一下写字'
        : '长按画面直接说 · 点一下写字 · 这张 $count / ${ArtworkRules.marksPerImage} 处';
  }

  String _annotationHint(
    ArtworkReviewState state,
    int index,
    List<AnnotationStroke> strokes,
  ) => <String>[
    '在画上直接画',
    if (strokes.isNotEmpty) '这张 ${strokes.length} 笔',
    if (state.dirtyImages.contains(index)) '未保存',
  ].join(' · ');

  /// 画布下一行右侧：几张图的缩略图，再接这一模式的小操作。
  List<Widget> _canvasActions(
    ArtworkDetail detail,
    List<ArtworkImage> images,
    int index,
  ) {
    final thumbs = images.length > 1
        ? <Widget>[
            const SizedBox(width: AppSpace.s12),
            SizedBox(
              width: math.min(images.length, 5) * 48 - 8,
              child: ArtworkThumbnailStrip(
                images: images,
                selectedIndex: index,
                onSelect: _selectImage,
                size: 40,
              ),
            ),
            const SizedBox(width: AppSpace.s4),
          ]
        : const <Widget>[];
    if (_annotating) {
      return [
        ...thumbs,
        Transform.translate(
          offset: const Offset(AppSpace.s12, 0),
          child: AppPlainButton(
            label: '完成',
            onTap: ref.read(_provider).savingStrokes ? null : _finishAnnotating,
          ),
        ),
      ];
    }
    if (_marking) {
      return [
        ...thumbs,
        Transform.translate(
          offset: const Offset(AppSpace.s12, 0),
          child: AppPlainButton(label: '完成', onTap: _finishMarking),
        ),
      ];
    }
    return [
      ...thumbs,
      if (detail.canReview) ...[
        AppPlainButton(
          label: '定点点评',
          icon: Icons.place_outlined,
          onTap: _startMarking,
        ),
        AppPlainButton(
          label: '批注改画',
          icon: Icons.brush_outlined,
          onTap: () => setState(() => _annotating = true),
        ),
      ],
      AppIconAction(
        icon: Icons.center_focus_strong_outlined,
        semanticLabel: '还原缩放',
        onTap: () => _transform.value = Matrix4.identity(),
      ),
      Transform.translate(
        offset: const Offset(AppSpace.s12, 0),
        child: AppIconAction(
          icon: Icons.fullscreen_rounded,
          semanticLabel: '全屏查看原图',
          onTap: () => showImageGallery(
            context,
            images: images.map((e) => e.url).toList(),
            initialIndex: index,
            heroTagPrefix: 'review_${widget.artworkId}',
          ),
        ),
      ),
    ];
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
        AppSectionTitle(
          title: '定点点评',
          note: numbered.isEmpty
              ? '在画上指出具体位置'
              : ArtworkRules.markCount(state.marks),
          trailing: Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: AppPlainButton(
              label: numbered.isEmpty ? '在画上标记' : '继续标记',
              onTap: _startMarking,
            ),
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

  /// 批注改画时右栏换成画笔设置：颜色、粗细、撤销和清空，最后是保存批注。
  Widget _buildAnnotationPanel(
    ArtworkReviewState state,
    int index,
    List<AnnotationStroke> strokes,
  ) {
    final controller = ref.read(_provider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: '批注改画',
          note: strokes.isEmpty ? '在画上直接画' : '这张 ${strokes.length} 笔',
        ),
        const SizedBox(height: AppSpace.s16),
        const AppFieldLabel('颜色'),
        Wrap(
          spacing: AppSpace.s8,
          runSpacing: AppSpace.s8,
          children: [
            for (final color in kAnnotationPenColors)
              ArtworkPenColorButton(
                color: color,
                selected: color == _penColor,
                onTap: () => setState(() => _penColor = color),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        const AppFieldLabel('粗细'),
        Wrap(
          spacing: AppSpace.s8,
          runSpacing: AppSpace.s8,
          children: [
            for (final width in kAnnotationPenWidths)
              ArtworkPenWidthButton(
                width: width,
                color: _penColor,
                selected: width == _penWidth,
                onTap: () => setState(() => _penWidth = width),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        Transform.translate(
          offset: const Offset(-AppSpace.s12, 0),
          child: Row(
            children: [
              AppPlainButton(
                label: '撤销',
                icon: Icons.undo_rounded,
                onTap: strokes.isEmpty ? null : () => controller.undo(index),
              ),
              AppPlainButton(
                label: '清空本张',
                icon: Icons.layers_clear_outlined,
                onTap: strokes.isEmpty ? null : () => _confirmClear(index),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        AppButton(
          label: '保存批注',
          variant: AppButtonVariant.secondary,
          expand: true,
          loading: state.savingStrokes,
          onTap: state.hasUnsavedStrokes ? _saveStrokes : null,
        ),
        const SizedBox(height: AppSpace.s8),
        Text('画完点画布下面的「完成」回到点评。', style: AppText.caption12),
      ],
    );
  }

  static const _section = Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
    child: AppRule(),
  );

  /// 右栏：出处和进度；能点评时是评分、标签、评语、语音、定点点评；只读时是责任老师
  /// 的点评；然后是组长复核、校长点评、上一版、点评流程、其他老师和时间线。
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
      ArtworkReviewHead(detail: detail),
      if (previousMarks.isNotEmpty) ...[
        _section,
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
      ],
      if (detail.canReview) ...[
        _section,
        const AppSectionTitle(title: '评分', note: '可以只写评语、不打分'),
        const SizedBox(height: AppSpace.s8),
        _buildScoreInputs(detail),
        const SizedBox(height: AppSpace.s24),
        AppSectionTitle(
          title: '点评标签',
          note: '已选 ${_tagIds.length} 个，最多 ${ArtworkRules.tagsPerReview} 个',
          trailing: Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: AppPlainButton(
              label: '管理标签',
              onTap: () => showArtworkTagManager(context),
            ),
          ),
        ),
        _buildTagPicker(detail, tagsState),
        const SizedBox(height: AppSpace.s24),
        const AppSectionTitle(title: '评语'),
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
        const AppSectionTitle(title: '语音评语'),
        const SizedBox(height: AppSpace.s8),
        ArtworkVoiceCommentField(
          path: _voiceUrl,
          seconds: _voiceSeconds,
          onUpload: ref.read(_provider.notifier).uploadVoice,
          onChanged: (path, seconds) => setState(() {
            _voiceUrl = path;
            _voiceSeconds = seconds;
          }),
        ),
        const SizedBox(height: AppSpace.s24),
        _buildMarkSummary(state),
        if (previousTags.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s24),
          const AppSectionTitle(title: '上版问题', note: '这一版改得怎样'),
          for (final tag in previousTags)
            Row(
              children: [
                Expanded(child: Text(tag.name, style: AppText.body14)),
                AppViewTabs<int>(
                  dense: true,
                  items: const [
                    AppViewTab(value: 1, label: '已改善'),
                    AppViewTab(value: 2, label: '仍需加强'),
                  ],
                  value: switch (_tagResolutions[tag.name]) {
                    true => 1,
                    false => 2,
                    null => 0,
                  },
                  onChanged: (choice) => setState(() {
                    final current = _tagResolutions[tag.name];
                    if ((choice == 1 && current == true) ||
                        (choice == 2 && current == false)) {
                      _tagResolutions.remove(tag.name);
                    } else {
                      _tagResolutions[tag.name] = choice == 1;
                    }
                  }),
                ),
              ],
            ),
        ],
        if (detail.dimensions.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s24),
          const AppSectionTitle(title: '分项评价', note: '1 到 5 级'),
          for (final def in detail.dimensions)
            Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(def.name, style: AppText.body13),
                ),
                Expanded(
                  child: Wrap(
                    spacing: 4,
                    children: [
                      for (var level = 1; level <= 5; level++)
                        ArtworkChoicePill(
                          label: '$level',
                          semanticLabel: '${def.name} $level 级',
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
        ],
        const SizedBox(height: AppSpace.s16),
        AppPressable(
          onTap: () => setState(() => _requestLeadReview = !_requestLeadReview),
          selected: _requestLeadReview,
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                Icon(
                  _requestLeadReview
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  color: AppColors.ink,
                  size: 22,
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(child: Text('请组长复核', style: AppText.body14)),
              ],
            ),
          ),
        ),
      ],
      if (!detail.canReview && review != null) ...[
        _section,
        const AppSectionTitle(title: '任课老师点评'),
        ArtworkReviewCard(review: review),
        if (review.voiceUrl.isNotEmpty)
          HomeworkVoiceCommentBubble(
            relativePath: review.voiceUrl,
            durationSec: review.voiceSeconds,
            accent: AppColors.ink,
            background: AppColors.canvas,
          ),
        if (review.marks.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s24),
          AppSectionTitle(
            title: '定点点评',
            note:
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
        if (review.dimensions.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s24),
          const AppSectionTitle(title: '分项评价'),
          for (final dimension in detail.dimensions)
            if (review.dimensions[dimension.key] case final level?)
              ArtworkSideRow(label: dimension.name, value: '$level / 5'),
        ],
      ],
      if (detail.canLeadReview) ...[
        _section,
        ArtworkLeadReviewForm(detail: detail),
      ],
      if (detail.leadReview case final lead?)
        if (detail.seesLeadReasons ||
            (detail.seesQuality && lead.qualityStars > 0)) ...[
          _section,
          AppSectionTitle(
            title: '复核记录',
            note: detail.seesLeadReasons
                ? lead.reasons
                      .map(
                        (reason) => artworkLeadReasonLabels[reason] ?? reason,
                      )
                      .join('、')
                : '',
          ),
          if (detail.seesQuality && lead.qualityStars > 0) ...[
            const SizedBox(height: AppSpace.s8),
            Text('点评质量 ${lead.qualityStars} 星', style: AppText.body14),
          ],
          if (detail.seesQuality && lead.qualityNote.isNotEmpty)
            Text(lead.qualityNote, style: AppText.body13),
        ],
      if (detail.canSupplement && !detail.canLeadReview) ...[
        _section,
        ArtworkSupplementReviewForm(artworkId: widget.artworkId),
      ],
      if (detail.canComment || detail.canFeature) ...[
        _section,
        const AppSectionTitle(title: '校长点评与推优'),
        const SizedBox(height: AppSpace.s12),
        ArtworkPrincipalActions(
          detail: detail,
          artworkId: widget.artworkId,
          commentController: _principalComment,
          scoreController: _principalScore,
        ),
      ],
      _section,
      ArtworkReviewSummary(detail: detail),
      if (detail.otherReviews.isNotEmpty) ...[
        _section,
        const AppSectionTitle(title: '任课老师评价'),
        ArtworkOtherReviews(detail: detail),
      ],
      if (detail.timeline.isNotEmpty) ...[
        _section,
        const AppSectionTitle(title: '时间线'),
        const SizedBox(height: AppSpace.s12),
        ArtworkReviewTimeline(events: detail.timeline),
      ],
    ];
  }

  Widget _buildScoreInputs(ArtworkDetail detail) {
    final required = detail.requiredFullScore;
    final locked = required != null;
    final note = Text(
      locked
          ? '已有老师按 ${ArtworkRules.formatScore(required)} 分制评分，满分保持一致'
          : '满分默认 100，可修改',
      style: AppText.caption12,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 104,
              child: AppInputField(
                controller: _score,
                hint: '分数',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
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
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_scoreFormatter],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s4),
        note,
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
      final Widget item = ArtworkChoicePill(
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
              padding: const EdgeInsets.only(top: 14),
              child: Text(title, style: AppText.caption12),
            ),
          ),
          Expanded(
            child: Wrap(spacing: AppSpace.s4, children: chips),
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
}
