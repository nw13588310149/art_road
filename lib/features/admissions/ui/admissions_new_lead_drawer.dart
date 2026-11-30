import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';

/// 采单：录入一条新线索。保存后返回新线索的 id，取消返回 null。
Future<String?> showAdmissionsNewLeadDrawer(BuildContext context) =>
    showAppDrawer<String>(
      context: context,
      builder: (_) => const AdmissionsNewLeadDrawer(),
    );

const _grades = ['高一', '高二', '高三', '复读'];
const _subjects = <(String, String)>[
  ('素描', '素描'),
  ('色彩', '色彩'),
  ('速写', '速写'),
  ('素描、色彩、速写', '三科都学'),
];
const _sources = ['校园开放日', '线上咨询', '老生转介绍', '短视频平台', '社区宣讲'];

class AdmissionsNewLeadDrawer extends ConsumerStatefulWidget {
  const AdmissionsNewLeadDrawer({super.key});

  @override
  ConsumerState<AdmissionsNewLeadDrawer> createState() =>
      _AdmissionsNewLeadDrawerState();
}

class _AdmissionsNewLeadDrawerState
    extends ConsumerState<AdmissionsNewLeadDrawer> {
  final _name = TextEditingController();
  final _guardian = TextEditingController();
  final _mobile = TextEditingController();
  final _school = TextEditingController();
  final _note = TextEditingController();
  String _grade = _grades.first;
  String _subject = _subjects.first.$1;
  String _campus = '';
  String _source = '';
  bool _saving = false;
  final _errors = <String, String>{};

  @override
  void initState() {
    super.initState();
    for (final field in [_name, _guardian, _mobile, _school, _note]) {
      field.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final field in [_name, _guardian, _mobile, _school, _note]) {
      field.dispose();
    }
    super.dispose();
  }

  bool get _dirty => [
    _name,
    _guardian,
    _mobile,
    _school,
    _note,
  ].any((field) => field.text.trim().isNotEmpty);

  Future<void> _leave() async {
    final leave = await showAppConfirm(
      context: context,
      title: '放弃这条线索？',
      message: '已经填写的内容不会保存。',
      confirmLabel: '放弃',
      cancelLabel: '继续填写',
      danger: true,
    );
    if (leave && mounted) {
      for (final field in [_name, _guardian, _mobile, _school, _note]) {
        field.clear();
      }
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    final errors = <String, String>{
      if (_name.text.trim().isEmpty) 'name': '请填写学生姓名',
      if (!RegExp(r'^1\d{10}$').hasMatch(_mobile.text.trim()))
        'mobile': '请填写 11 位手机号',
      if (_source.isEmpty) 'source': '请选择来源渠道',
    };
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    final result = await ref
        .read(admissionsControllerProvider.notifier)
        .createLead(
          name: _name.text.trim(),
          guardian: _guardian.text.trim(),
          mobile: _mobile.text.trim(),
          grade: _grade,
          school: _school.text.trim(),
          subject: _subject,
          campus: _selectedCampus(_campusOptions),
          source: _source,
          note: _note.text.trim(),
        );
    if (!mounted) return;
    if (result.error != null) {
      setState(() {
        _saving = false;
        _errors['form'] = result.error!;
      });
      return;
    }
    for (final field in [_name, _guardian, _mobile, _school, _note]) {
      field.clear();
    }
    Navigator.of(context).pop(result.id);
  }

  List<String> get _campusOptions =>
      ref.read(admissionsControllerProvider).valueOrNull?.campusOptions ??
      admissionsDefaultCampuses;

  String _selectedCampus(List<String> options) =>
      options.contains(_campus) ? _campus : options.first;

  @override
  Widget build(BuildContext context) {
    final campuses =
        ref.watch(admissionsControllerProvider).valueOrNull?.campusOptions ??
        admissionsDefaultCampuses;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppDrawer(
        title: '新增线索',
        subtitle: '录入后请在 24 小时内完成首次联系',
        width: AppSize.drawerWide,
        actions: [
          AppPlainButton(
            label: '取消',
            onTap: _saving ? null : () => Navigator.of(context).maybePop(),
          ),
          AppButton(label: '保存线索', loading: _saving, onTap: _save),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppSectionTitle(title: '学生和家长'),
            const SizedBox(height: AppSpace.s12),
            AppInputField(
              controller: _name,
              label: '学生姓名',
              required: true,
              maxLength: 10,
              errorText: _errors['name'],
            ),
            const SizedBox(height: AppSpace.s12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppInputField(
                    controller: _guardian,
                    label: '家长称呼',
                    hint: '例如：王女士',
                  ),
                ),
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: AppInputField(
                    controller: _mobile,
                    label: '联系电话',
                    required: true,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(11),
                    ],
                    errorText: _errors['mobile'],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            AppInputField(
              controller: _school,
              label: '就读学校',
              hint: '例如：兰州一中',
            ),
            const SizedBox(height: AppSpace.s12),
            const AppFieldLabel('年级'),
            AppFilterBar<String>(
              items: [
                for (final grade in _grades)
                  AppFilterItem(value: grade, label: grade),
              ],
              value: _grade,
              onChanged: (value) => setState(() => _grade = value),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s20),
              child: AppRule(),
            ),
            const AppSectionTitle(title: '意向'),
            const SizedBox(height: AppSpace.s12),
            const AppFieldLabel('意向科目'),
            AppFilterBar<String>(
              items: [
                for (final (value, label) in _subjects)
                  AppFilterItem(value: value, label: label),
              ],
              value: _subject,
              onChanged: (value) => setState(() => _subject = value),
            ),
            const SizedBox(height: AppSpace.s12),
            const AppFieldLabel('意向校区'),
            AppFilterBar<String>(
              items: [
                for (final campus in campuses)
                  AppFilterItem(value: campus, label: campus),
              ],
              value: _selectedCampus(campuses),
              onChanged: (value) => setState(() => _campus = value),
            ),
            const SizedBox(height: AppSpace.s12),
            const AppFieldLabel('来源渠道', required: true),
            AppFilterBar<String>(
              items: [
                for (final source in _sources)
                  AppFilterItem(value: source, label: source),
              ],
              value: _source,
              onChanged: (value) => setState(() {
                _source = value;
                _errors.remove('source');
              }),
            ),
            if (_errors['source'] case final error?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s4),
                child: Text(
                  error,
                  style: AppText.caption12.copyWith(color: AppColors.danger),
                ),
              ),
            const SizedBox(height: AppSpace.s12),
            AppInputField(
              controller: _note,
              label: '备注',
              hint: '家长关心的问题、方便联系的时间',
              multiline: true,
              minLines: 2,
              maxLines: 4,
              maxLength: 200,
            ),
            if (_errors['form'] case final error?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s12),
                child: Text(
                  error,
                  style: AppText.body13.copyWith(color: AppColors.danger),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
