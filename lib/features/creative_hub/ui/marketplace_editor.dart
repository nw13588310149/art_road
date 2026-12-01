import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ui/ui.dart';
import '../../courseware/ui/courseware_file_picker.dart';
import '../data/creative_models.dart';
import '../state/creative_controllers.dart';
import '../state/market_controller.dart';
import 'creative_widgets.dart';
import 'market/market_parts.dart';

/// 表单一栏的宽度，和新增课件一致。
const _formWidth = 640.0;

/// 选交易方式时，下面一行说清楚保存后会怎样。
const _kindNotes = {
  MarketKind.showcase: '只公开展示，不出售，作者保留作品相关权利。',
  MarketKind.digital: '买家付款后下载你选的交付文件，按下面的授权范围使用。',
  MarketKind.physical: '买家付款后由你寄出原作，运费计入订单，不转让著作权。',
};

/// 发布到集市 / 编辑作品：单栏表单，作品图片放最前，然后是创作信息、交易方式和
/// 权属确认；「保存草稿」和唯一的主按钮「提交审核」在页头右侧，页头不随表单滚动。
class MarketplaceEditor extends ConsumerStatefulWidget {
  const MarketplaceEditor({required this.onClose, this.initial, super.key});
  final VoidCallback onClose;
  final MarketListing? initial;
  @override
  ConsumerState<MarketplaceEditor> createState() => _MarketplaceEditorState();
}

class _MarketplaceEditorState extends ConsumerState<MarketplaceEditor> {
  final _title = TextEditingController(),
      _description = TextEditingController(),
      _price = TextEditingController(text: '18.00'),
      _shipping = TextEditingController(text: '12.00'),
      _stock = TextEditingController(text: '1'),
      _dispatch = TextEditingController(text: '3'),
      _specification = TextEditingController(),
      _rightsNote = TextEditingController();
  String _subject = '素描',
      _imageId = '',
      _artworkId = '',
      _cover = '',
      _error = '';
  MarketKind _kind = MarketKind.showcase;
  MarketLicense _license = MarketLicense.study;
  final _deliveryIds = <String>{};
  bool _rights = false,
      _dirty = false,
      _uploading = false,
      _deliverOriginal = false;
  List<TextEditingController> get _fields => [
    _title,
    _description,
    _price,
    _shipping,
    _stock,
    _dispatch,
    _specification,
    _rightsNote,
  ];
  @override
  void initState() {
    super.initState();
    final row = widget.initial;
    if (row != null) {
      _title.text = row.title;
      _description.text = row.description;
      _price.text = (row.priceCents / 100).toStringAsFixed(2);
      _shipping.text = (row.shippingCents / 100).toStringAsFixed(2);
      _stock.text = '${row.stock}';
      _dispatch.text = '${row.dispatchDays}';
      _specification.text = row.specification;
      _rightsNote.text = row.rightsNote;
      _kind = row.kind;
      _license = row.license;
      _subject = row.subject;
      _imageId = row.imageId;
      _artworkId = row.artworkId;
      _cover = row.cover;
      _deliveryIds.addAll(row.deliveryIds);
    }
    for (final c in _fields) {
      c.addListener(() => _dirty = true);
    }
  }

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _close() async {
    if (_dirty) {
      final discard = await showAppConfirm(
        context: context,
        title: '离开未保存的作品？',
        message: '可先保存草稿，再回来继续编辑。直接离开会丢失本次修改。',
        confirmLabel: '放弃修改',
        cancelLabel: '继续编辑',
        danger: true,
      );
      if (!discard || !mounted) return;
    }
    widget.onClose();
  }

  Future<void> _upload({bool delivery = false}) async {
    setState(() => _uploading = true);
    try {
      final files = await pickCoursewareFiles(
        allowMultiple: false,
        type: delivery ? CoursewarePickType.any : CoursewarePickType.image,
      );
      if (files.isEmpty) return;
      final file = files.first;
      final resource = await ref
          .read(creativeUploadProvider.notifier)
          .upload(name: file.name, bytes: file.bytes, path: file.path);
      if (!mounted) return;
      setState(() {
        _dirty = true;
        if (delivery) {
          _deliveryIds.add(resource.id);
        } else {
          _imageId = resource.id;
          _artworkId = '';
          _cover = resource.cover;
        }
      });
      ref.invalidate(readingResourcesProvider);
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e'.replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save(bool submit) async {
    final price = marketCents(_price.text),
        shipping = marketCents(_shipping.text);
    String? error;
    if (submit && _cover.isEmpty) {
      error = '请先选择作品图片';
    } else if (_kind != MarketKind.showcase && (price == null || price < 100)) {
      error = '售价须为 1 至 100000 元，最多两位小数';
    } else if (_kind == MarketKind.physical &&
        (shipping == null ||
            int.tryParse(_stock.text) == null ||
            int.tryParse(_dispatch.text) == null)) {
      error = '请填写有效运费、库存与发货时限';
    }
    if (error != null) {
      setState(() => _error = error!);
      return;
    }
    final result = await ref.read(commerceProvider.notifier).saveListing({
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      'subject': _subject,
      'imageId': _imageId,
      'artworkId': _artworkId,
      'kind': _kind.key,
      'priceCents': _kind == MarketKind.showcase ? 0 : price,
      'license': _license.key,
      'rightsConfirmed': _rights,
      'rightsNote': _rightsNote.text.trim(),
      'submit': submit,
      'stock': int.tryParse(_stock.text) ?? 1,
      'dispatchDays': int.tryParse(_dispatch.text) ?? 3,
      'shippingCents': shipping ?? 0,
      'specification': _specification.text.trim(),
      'deliveryIds': _deliveryIds.toList(),
      'deliverArtwork': _deliverOriginal,
    }, id: widget.initial?.id);
    if (!mounted) return;
    if (!result.success) {
      setState(() => _error = result.error);
    } else {
      _dirty = false;
      AppToast.showSuccess(context, submit ? '已提交审核，通过后公开上架' : '草稿已保存');
      widget.onClose();
    }
  }

  void _pick({String imageId = '', String artworkId = '', String cover = ''}) =>
      setState(() {
        _dirty = true;
        _imageId = imageId;
        _artworkId = artworkId;
        _cover = cover;
      });

  @override
  Widget build(BuildContext context) {
    ref.watch(creativeUploadProvider);
    final busy = ref.watch(commerceProvider.select((s) => s.busy));
    final locked = busy || _uploading;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !locked) _close();
      },
      child: AppPageBody(
        scrollable: false,
        builder: (context, wide) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTitleBar(
              title: widget.initial == null ? '发布作品' : '编辑作品',
              caption: '作品、交易方式与交付内容一并审核',
              onBack: locked ? () {} : _close,
              actions: [
                AppPlainButton(
                  label: '保存草稿',
                  onTap: locked ? null : () => _save(false),
                ),
                const SizedBox(width: AppSpace.s8),
                AppButton(
                  label: '提交审核',
                  loading: busy,
                  onTap: locked ? null : () => _save(true),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: AppPageBody.bottom),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _formWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error.isNotEmpty) ...[
                          const SizedBox(height: AppSpace.s16),
                          AppNotice(message: _error, tone: AppTone.danger),
                        ],
                        const SizedBox(height: AppSpace.s24),
                        ..._image(locked),
                        const MarketGap(),
                        ..._info(),
                        const MarketGap(),
                        ..._trade(locked),
                        const MarketGap(),
                        ..._rightsFields(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _image(bool locked) {
    final own = ref.watch(marketMyArtworksProvider).asData?.value ?? const [];
    final samples = ref.watch(marketSamplesProvider);
    Widget choice(
      String id,
      String title,
      String cover,
      bool selected,
      VoidCallback onTap,
    ) => AppPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: '选择$title',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: AppImageTile.radius,
              border: Border.all(
                color: selected ? AppColors.ink : const Color(0x00000000),
                width: 2,
              ),
            ),
            child: MarketThumb(src: cover),
          ),
          const SizedBox(height: AppSpace.s4),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: selected ? AppText.caption12Strong : AppText.caption12,
          ),
        ],
      ),
    );
    return [
      AppSectionTitle(
        title: '作品图片',
        note: 'JPG / PNG / WebP · 不超过 20 MB',
        trailing: Transform.translate(
          offset: const Offset(AppSpace.s12, 0),
          child: AppPlainButton(
            label: '上传作品图片',
            icon: Icons.file_upload_outlined,
            onTap: locked ? null : () => _upload(),
          ),
        ),
      ),
      const SizedBox(height: AppSpace.s12),
      SizedBox(
        height: 240,
        child: ClipRRect(
          borderRadius: AppImageTile.radius,
          child: ColoredBox(
            color: AppColors.canvas,
            child: _cover.isEmpty
                ? Center(
                    child: Text(
                      _uploading ? '正在上传…' : '上传作品，或从下面选一幅',
                      style: AppText.body13,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(AppSpace.s12),
                    child: AppImage(src: _cover, fit: BoxFit.contain),
                  ),
          ),
        ),
      ),
      if (own.isNotEmpty) ...[
        const SizedBox(height: AppSpace.s20),
        Text('我的作品', style: AppText.body14Strong),
        const SizedBox(height: AppSpace.s8),
        AppTileGrid(
          columns: 6,
          gap: AppSpace.s12,
          children: [
            for (final work in own.take(6))
              choice(
                creativeText(work['id']),
                creativeText(work['title']),
                creativeText(work['cover']),
                _artworkId == work['id'],
                () {
                  _pick(
                    artworkId: creativeText(work['id']),
                    cover: creativeText(work['cover']),
                  );
                  if (_title.text.isEmpty) {
                    _title.text = creativeText(work['title']);
                  }
                },
              ),
          ],
        ),
      ],
      const SizedBox(height: AppSpace.s20),
      Text('演示素材', style: AppText.body14Strong),
      Text('用来体验发布流程', style: AppText.caption12),
      const SizedBox(height: AppSpace.s8),
      samples.when(
        loading: () => const AppLoadingIndicator(),
        error: (_, _) => Align(
          alignment: Alignment.centerLeft,
          child: Transform.translate(
            offset: const Offset(-AppSpace.s12, 0),
            child: AppPlainButton(
              label: '重新加载素材',
              onTap: () => ref.invalidate(marketSamplesProvider),
            ),
          ),
        ),
        data: (items) => AppTileGrid(
          columns: 6,
          gap: AppSpace.s12,
          children: [
            for (final r in items)
              choice(
                r.id,
                r.title,
                r.cover,
                _imageId == r.id,
                () => _pick(imageId: r.id, cover: r.cover),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _info() => [
    const AppSectionTitle(title: '创作信息'),
    const SizedBox(height: AppSpace.s16),
    AppInputField(
      controller: _title,
      label: '作品名称',
      required: true,
      maxLength: 40,
      hint: '给这份创作起个名字',
    ),
    const SizedBox(height: AppSpace.s16),
    const AppFieldLabel('科目', required: true),
    AppFilterBar<String>(
      items: [
        for (final s in creativeSubjects)
          AppFilterItem(value: s, label: marketSubjectLabel(s)),
      ],
      value: _subject,
      onChanged: (v) => setState(() {
        _subject = v;
        _dirty = true;
      }),
    ),
    const SizedBox(height: AppSpace.s16),
    AppInputField(
      controller: _description,
      label: '创作说明',
      required: true,
      multiline: true,
      maxLength: 1000,
      hint: '分享观察、材料与创作过程',
    ),
  ];

  List<Widget> _trade(bool locked) {
    final resources = _kind == MarketKind.digital
        ? ref.watch(readingResourcesProvider).asData?.value
        : null;
    final samples = ref.watch(marketSamplesProvider).asData?.value;
    final delivery = <String, ReadingResource>{
      for (final r in resources ?? const <ReadingResource>[]) r.id: r,
      for (final r in samples ?? const <ReadingResource>[]) r.id: r,
    };
    return [
      const AppFieldLabel('交易方式', required: true),
      AppFilterBar<MarketKind>(
        items: [
          for (final k in MarketKind.values)
            AppFilterItem(value: k, label: k.label),
        ],
        value: _kind,
        onChanged: (v) => setState(() {
          _kind = v;
          _dirty = true;
        }),
      ),
      const SizedBox(height: AppSpace.s4),
      Text(_kindNotes[_kind]!, style: AppText.body13),
      if (_kind != MarketKind.showcase) ...[
        const SizedBox(height: AppSpace.s16),
        AppInputField(
          controller: _price,
          label: '售价（元）',
          required: true,
          hint: '1.00–100000.00',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
      ],
      if (_kind == MarketKind.digital) ...[
        const SizedBox(height: AppSpace.s16),
        const AppFieldLabel('授权范围', required: true),
        AppFilterBar<MarketLicense>(
          items: [
            for (final l in MarketLicense.values)
              AppFilterItem(value: l, label: l.label),
          ],
          value: _license,
          onChanged: (v) => setState(() {
            _license = v;
            _dirty = true;
          }),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(_license.description, style: AppText.body13),
        const SizedBox(height: AppSpace.s24),
        AppSectionTitle(
          title: '数字交付文件',
          note: '付款后交付 · 每份不超过 20 MB',
          trailing: Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: AppPlainButton(
              label: '上传交付文件',
              icon: Icons.file_upload_outlined,
              onTap: locked ? null : () => _upload(delivery: true),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s4),
        Text('封面只用于公开预览，买家付款后拿到下面勾选的原图或 PDF。', style: AppText.body13),
        const SizedBox(height: AppSpace.s8),
        if (_artworkId.isNotEmpty)
          _deliveryOption(
            label: '交付所选作品的原图',
            value: _deliverOriginal,
            onChanged: (v) => setState(() {
              _dirty = true;
              _deliverOriginal = v;
            }),
          ),
        for (final r in delivery.values.where(
          (r) =>
              r.id.startsWith('sample-') ||
              r.id.startsWith('resource-') ||
              _deliveryIds.contains(r.id),
        ))
          _deliveryOption(
            label: '${r.title} · ${r.isPdf ? 'PDF' : '图片'}',
            semanticLabel: '交付${r.title}',
            value: _deliveryIds.contains(r.id),
            onChanged: (v) => setState(() {
              _dirty = true;
              v ? _deliveryIds.add(r.id) : _deliveryIds.remove(r.id);
            }),
          ),
        if (widget.initial != null &&
            widget.initial!.deliveryCount > 0 &&
            _deliveryIds.isEmpty)
          Text(
            '原有 ${widget.initial!.deliveryCount} 份文件保持可用；选择新文件后替换。',
            style: AppText.caption12,
          ),
      ],
      if (_kind == MarketKind.physical) ...[
        const SizedBox(height: AppSpace.s16),
        AppInputField(
          controller: _specification,
          label: '规格与品相',
          required: true,
          multiline: true,
          maxLength: 200,
          hint: '材料、尺寸、装裱、创作年份及瑕疵',
        ),
        const SizedBox(height: AppSpace.s16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppInputField(
                controller: _stock,
                label: '库存（件）',
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: AppSpace.s16),
            Expanded(
              child: AppInputField(
                controller: _shipping,
                label: '运费（元）',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ),
            const SizedBox(width: AppSpace.s16),
            Expanded(
              child: AppInputField(
                controller: _dispatch,
                label: '发货时限（天）',
                hint: '1–30 天',
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s4),
        Text('原作建议库存为 1。发货时限从买家付款起算。', style: AppText.body13),
      ],
    ];
  }

  Widget _deliveryOption({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
    String? semanticLabel,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
    child: Semantics(
      label: semanticLabel,
      child: AppCheckbox(label: label, value: value, onChanged: onChanged),
    ),
  );

  List<Widget> _rightsFields() => [
    const AppSectionTitle(title: '权属'),
    const SizedBox(height: AppSpace.s16),
    AppInputField(
      controller: _rightsNote,
      label: '创作与权属说明',
      multiline: true,
      maxLength: 500,
      hint: '创作者、创作时间与授权来源',
    ),
    const SizedBox(height: AppSpace.s8),
    AppCheckbox(
      label: '我有权发布并按上述范围出售此作品。演示素材仅用于体验。',
      semanticLabel: '确认作品发布权限',
      value: _rights,
      onChanged: (v) => setState(() {
        _rights = v;
        _dirty = true;
      }),
    ),
  ];
}
