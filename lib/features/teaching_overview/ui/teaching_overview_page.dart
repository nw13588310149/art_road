import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/art/art_subject.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/ui/ui.dart';
import '../../artworks/data/artwork_models.dart';
import '../../shell/state/shell_controller.dart';
import '../data/teaching_overview_repository.dart';
import '../state/teaching_overview_controller.dart';
import 'artwork_sync_note.dart';
import 'teaching_trend_chart.dart';
import 'teaching_student_list.dart';

TeachingRequest _request(
  TeachingReport report,
  String campus, [
  String parameter = '',
]) => (report: report, campus: campus, parameter: parameter);

Future<void> openTeachingReport(
  BuildContext context,
  TeachingReport report, {
  String campus = '',
  String parameter = '',
}) async {
  await Navigator.of(context).pushNamed(
    RoutePaths.teachingOverview,
    arguments: _request(report, campus, parameter),
  );
}

class TeachingReportPage extends ConsumerStatefulWidget {
  const TeachingReportPage({this.initial, super.key});

  final TeachingRequest? initial;

  @override
  ConsumerState<TeachingReportPage> createState() => _TeachingReportPageState();
}

class _TeachingReportPageState extends ConsumerState<TeachingReportPage> {
  TeachingRequest? _base;
  String? _date;
  String _subject = '';
  String _sort = '';
  bool _descending = true;
  int _page = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    _base ??=
        widget.initial ??
        (args is TeachingRequest ? args : _request(TeachingReport.classes, ''));
  }

  @override
  Widget build(BuildContext context) {
    final base = _base!;
    final filter =
        base.report == TeachingReport.reviewChain && base.parameter.isNotEmpty
        ? Uri.splitQueryString(base.parameter)
        : <String, String>{};
    final request = base.report == TeachingReport.reviewChain
        ? _request(
            base.report,
            base.campus,
            Uri(
              queryParameters: {...filter, 'date': ?_date, 'current': '$_page'},
            ).query,
          )
        : base;
    final provider = teachingOverviewProvider(request);
    final state = ref.watch(provider);
    final schoolName = ref.watch(
      shellControllerProvider.select((s) => s.schoolName),
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s16,
        children: [
          Row(
            children: [
              AppIconButton.back(onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(base.report.title, style: AppText.title24),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (schoolName.isNotEmpty) schoolName,
                        base.campus.isEmpty ? '全部校区' : '当前校区',
                      ].join(' · '),
                      style: AppText.body13,
                    ),
                  ],
                ),
              ),
              AppIconButton(
                icon: Icons.refresh,
                semanticLabel: '刷新报表',
                onTap: ref.read(provider.notifier).refresh,
              ),
            ],
          ),
          Expanded(
            child: state.when(
              loading: () => const Center(child: AppLoadingIndicator()),
              error: (error, _) => isForbiddenError(error)
                  ? const AppForbiddenState()
                  : AppErrorState(
                      title: '数据加载失败',
                      description: '$error',
                      onRetry: ref.read(provider.notifier).refresh,
                    ),
              data: (raw) => ListView(
                children: [
                  if (base.report != TeachingReport.attendance)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        teachingReportSyncNote(
                          raw is Map && raw.containsKey('artworkSync')
                              ? ArtworkSyncStatus.tryParse(raw['artworkSync'])
                              : ref.watch(artworkSyncStatusProvider).valueOrNull,
                        ),
                        style: AppText.body13,
                      ),
                    ),
                  switch (base.report) {
                    TeachingReport.attendance => _attendance(
                      teachingRow(raw),
                      base.parameter,
                    ),
                    TeachingReport.teachers || TeachingReport.groupTeachers =>
                      _teachers(teachingRows(raw), base),
                    TeachingReport.teacher ||
                    TeachingReport.myPerformance => _teacher(teachingRow(raw)),
                    TeachingReport.classes ||
                    TeachingReport.groupClasses => _classes(teachingRows(raw)),
                    TeachingReport.attention ||
                    TeachingReport.myAttention ||
                    TeachingReport.myStudents => _people(
                      teachingRows(raw),
                      base.parameter,
                    ),
                    TeachingReport.reviewChain => _chain(
                      teachingRow(raw),
                      base,
                    ),
                    _ => const SizedBox.shrink(),
                  },
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _attendance(TeachingRow data, String category) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.s12,
    children: [
      if (category != 'teachers')
        AppCard(
          title:
              '今日未到校学生 · ${(data['studentExpected'] as int? ?? 0) - (data['studentPresent'] as int? ?? 0)} 人',
          child: _people(teachingRows(data['students']), ''),
        ),
      if (category != 'students')
        AppCard(
          title:
              '今日未签到老师 · ${(data['teacherExpected'] as int? ?? 0) - (data['teacherPresent'] as int? ?? 0)} 人',
          child: Column(
            children: [
              if (teachingRows(data['teachers']).isEmpty)
                Text('暂无未签到老师', style: AppText.body13),
              for (final teacher in teachingRows(data['teachers']))
                AppListRow(
                  title: teachingText(teacher['name']),
                  subtitle: teachingText(teacher['subject']),
                  onTap: () => openTeachingReport(
                    context,
                    TeachingReport.teacher,
                    campus: _base!.campus,
                    parameter: teachingText(teacher['id']),
                  ),
                ),
            ],
          ),
        ),
    ],
  );

  static const _metrics = <(String, String, String)>[
    ('timely', '点评及时率', '%'),
    ('quality', '点评质量', ' 星'),
    ('punctual', '签到准时率', '%'),
    ('taskCount', '作品任务', ' 个'),
    ('taskReviewRate', '批改率', '%'),
    ('scoreChange', '成绩变化', ' 分'),
    ('adjustRate', '调分率', '%'),
  ];

  Widget _teachers(List<TeachingRow> rows, TeachingRequest base) {
    final columns = base.report == TeachingReport.groupTeachers
        ? [
            ..._metrics.where(
              (metric) =>
                  ['timely', 'quality', 'adjustRate'].contains(metric.$1),
            ),
            ('reviewCount', '本周点评', ' 份'),
            ('adjustAverage', '平均调分', ' 分'),
          ]
        : _metrics;
    final filtered = rows
        .where((row) => _subject.isEmpty || row['subject'] == _subject)
        .toList();
    if (_sort.isNotEmpty) {
      filtered.sort((a, b) {
        final first = a[_sort] as num?;
        final second = b[_sort] as num?;
        if (first == null) return second == null ? 0 : 1;
        if (second == null) return -1;
        return _descending ? second.compareTo(first) : first.compareTo(second);
      });
    }
    return AppCard(
      title: '履职概览',
      subtitle: '及时率与签到为近 7 天；作品与质量为近 30 天。成绩变化对比最近两次模考。',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s12,
        children: [
          Wrap(
            spacing: AppSpace.s8,
            children: [
              AppChip(
                label: '全部科目',
                selected: _subject.isEmpty,
                onTap: () => setState(() => _subject = ''),
              ),
              for (final subject in <String>{
                ...ArtSubject.values.map((subject) => subject.label),
                ...rows.map((row) => teachingText(row['subject'])),
              })
                AppChip(
                  label: subject,
                  selected: subject == _subject,
                  onTap: () => setState(() => _subject = subject),
                ),
            ],
          ),
          if (filtered.isEmpty)
            Text('暂无履职数据', style: AppText.body13)
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                horizontalMargin: AppSpace.s8,
                columnSpacing: AppSpace.s12,
                sortColumnIndex: _sort.isEmpty
                    ? null
                    : columns.indexWhere((metric) => metric.$1 == _sort) + 1,
                sortAscending: !_descending,
                columns: [
                  const DataColumn(label: Text('老师')),
                  for (final (key, label, _) in columns)
                    DataColumn(
                      label: Text(label),
                      numeric: true,
                      onSort: (_, ascending) => setState(() {
                        _sort = key;
                        _descending = !ascending;
                      }),
                    ),
                ],
                rows: [
                  for (final row in filtered)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(teachingText(row['name'])),
                          onTap: base.report == TeachingReport.teachers
                              ? () => openTeachingReport(
                                  context,
                                  TeachingReport.teacher,
                                  campus: base.campus,
                                  parameter: teachingText(row['id']),
                                )
                              : null,
                        ),
                        for (final (key, _, suffix) in columns)
                          DataCell(Text(_number(row[key], suffix: suffix))),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _teacher(TeachingRow row) => Column(
    spacing: AppSpace.s12,
    children: [
      AppCard(
        title: '${row['name']} · ${row['subject']}',
        subtitle: '点评仅统计本人记录，缺少样本时显示 —。',
        child: Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          children: [
            for (final (key, label, suffix) in _metrics)
              AppTag(label: '$label ${_number(row[key], suffix: suffix)}'),
          ],
        ),
      ),
      AppCard(
        title: '近 7 天点评及时率',
        child: SizedBox(
          height: 172,
          child: TeachingTrendChart(
            rows: teachingRows(row['trend']),
            percent: true,
          ),
        ),
      ),
      AppCard(
        title: '点评质量',
        subtitle:
            '近 30 天 · ${row['reviewSampleCount'] ?? 0} 份个人点评 · ${row['qualitySampleCount'] ?? 0} 条组长质量评价',
        child: Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          children: [
            AppTag(label: '评语字数 ${_number(row['commentLength'])}'),
            AppTag(label: '批注率 ${_number(row['annotationRate'], suffix: '%')}'),
            AppTag(
              label: '分项填写率 ${_number(row['dimensionRate'], suffix: '%')}',
            ),
          ],
        ),
      ),
      AppCard(
        title: '点评样本',
        subtitle: '最近已点评作品，点击查看原作和点评依据',
        child: Column(
          children: [
            for (final work in teachingRows(row['reviews']))
              _workCard(ArtworkSummary.fromJson(work)),
          ],
        ),
      ),
      AppCard(
        title: '课堂签到记录',
        child: Column(
          children: [
            for (final sign in teachingRows(row['signs']))
              AppListRow(
                title: '${sign['date']} · ${sign['course']}',
                subtitle: '开课 ${sign['start']} · 签到 ${sign['time'] ?? '—'}',
              ),
          ],
        ),
      ),
    ],
  );

  Widget _classes(List<TeachingRow> rows) => Column(
    spacing: AppSpace.s12,
    children: [
      if (rows.length > 1)
        AppCard(
          title: '校区学情对比',
          subtitle: '最近一次模考均分 · 点击柱形查看分数',
          child: SizedBox(
            height: 210,
            child: TeachingComparisonChart(
              rows: [
                for (final row in rows)
                  {
                    'label': row['campus'],
                    'value': teachingRows(row['exams']).lastOrNull?['mean'],
                  },
              ],
            ),
          ),
        ),
      for (final row in rows)
        AppCard(
          title: '${row['name']} · ${row['campus']}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.s12,
            children: [
              SizedBox(
                height: 180,
                child: TeachingTrendChart(
                  unit: '分',
                  rows: [
                    for (final exam in teachingRows(row['exams']))
                      {...exam, 'value': exam['mean']},
                  ],
                ),
              ),
              for (final subject in teachingRows(row['dimensions']))
                Wrap(
                  spacing: AppSpace.s8,
                  runSpacing: AppSpace.s4,
                  children: [
                    AppTag.subject(teachingText(subject['subject'])),
                    for (final dimension in teachingRows(subject['items']))
                      AppTag(
                        label:
                            '${dimension['name']} ${_number(dimension['level'])}',
                      ),
                  ],
                ),
              if (row['students'] != null)
                AppButton(
                  label: '查看班级学生',
                  variant: AppButtonVariant.secondary,
                  onTap: () => showAppDrawer<void>(
                    context: context,
                    builder: (context) => AppDrawer(
                      title: teachingText(row['name']),
                      child: _people(teachingRows(row['students']), ''),
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  );

  Widget _people(List<TeachingRow> rows, String selected) =>
      TeachingStudentList(
        rows: rows,
        selected: selected,
        request: _base!,
        onSelect: _showStudent,
        allowFollowUp: [
          TeachingReport.attention,
          TeachingReport.myAttention,
          TeachingReport.myStudents,
        ].contains(_base!.report),
      );

  void _showStudent(TeachingRow row) {
    showAppDrawer<void>(
      context: context,
      builder: (context) => AppDrawer(
        title: teachingText(row['name']),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${row['className']} · ${row['campus']}',
              style: AppText.body14,
            ),
            const SizedBox(height: AppSpace.s12),
            Text('已提交作品 ${row['workCount']} 份', style: AppText.body14Strong),
            if (row['latestWork'] != null)
              AppListRow(
                title: '近次提交',
                subtitle: teachingText(row['latestWork']),
              ),
            if (row['goalTarget'] != null)
              AppListRow(
                title: '目标综合分 ${_number(row['goalTarget'], suffix: ' 分')}',
                subtitle: row['goalGap'] == null
                    ? '暂无综合分预估'
                    : '目标与预估相差 ${_change(row['goalGap'])} 分',
              ),
            const SizedBox(height: AppSpace.s12),
            SizedBox(
              height: 160,
              child: TeachingTrendChart(
                rows: [
                  for (final exam in teachingRows(row['exams']))
                    {...exam, 'value': exam['mean']},
                ],
              ),
            ),
            for (final exam in teachingRows(row['exams']).reversed)
              AppListRow(
                title: teachingText(exam['name']),
                subtitle: '${exam['date']} · 总排名 ${exam['rank'] ?? '—'}',
                trailing: Text(
                  _number(exam['mean'], suffix: ' 分'),
                  style: AppText.body14,
                ),
              ),
            if (teachingRows(row['dimensions']).isEmpty)
              const Text('暂无有效分项样本，任课老师完成分项点评后显示。'),
            for (final subject in teachingRows(row['dimensions']))
              _studentDimensions(subject),
            for (final work in teachingRows(row['works']))
              _workCard(ArtworkSummary.fromJson(work)),
          ],
        ),
      ),
    );
  }

  Widget _studentDimensions(TeachingRow subject) {
    final items = teachingRows(subject['items']);
    final hasSample = items.any((item) => item['level'] is num);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s12),
      child: AppCard(
        title: '${teachingText(subject['subject'])} · 分项观察',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasSample
                  ? '5 级评价 · 最近 ${subject['sampleCount'] ?? 0} 份作品 · ${subject['reviewCount'] ?? 0} 条任课点评'
                  : '暂无有效分项样本，任课老师完成分项点评后显示。',
              style: AppText.caption12,
            ),
            if (hasSample) ...[
              const SizedBox(height: AppSpace.s4),
              Text(
                '${teachingText(subject['fromDate'])}—${teachingText(subject['toDate'])}',
                style: AppText.caption12,
              ),
              const SizedBox(height: AppSpace.s4),
              Text('同一作品多位老师取均值，再按作品等权统计。', style: AppText.caption12),
              const SizedBox(height: AppSpace.s12),
              Wrap(
                spacing: AppSpace.s8,
                runSpacing: AppSpace.s8,
                children: [
                  for (final dimension in items)
                    AppTag(
                      label:
                          '${dimension['name']} ${_number(dimension['level'])} / 5',
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chain(TeachingRow data, TeachingRequest base) {
    final records = teachingRows(data['records']);
    final total = data['total'] as int? ?? 0;
    final size = data['size'] as int? ?? 24;
    final date = teachingText(data['date']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.s12,
      children: [
        AppCard(
          title: '点评链概览',
          child: Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s8,
            children: [
              AppTag(label: '提交 $total 份'),
              AppTag(label: '已点评 ${data['reviewed']}'),
              AppTag(label: '复核中 ${data['inReview']}'),
              AppTag(label: '已复核 ${data['done']}'),
              AppTag(label: '点评超时 ${data['overdue']}', tone: AppTone.danger),
              AppTag(
                label: '复核超时 ${data['leadOverdue']}',
                tone: AppTone.danger,
              ),
            ],
          ),
        ),
        Wrap(
          spacing: AppSpace.s4,
          runSpacing: AppSpace.s4,
          children: [
            AppChip(
              label: '全部日期',
              selected: date.isEmpty,
              onTap: () => _selectDate(''),
            ),
            for (final day in _strings(data['dates']))
              AppChip(
                label: _shortDay(day),
                selected: date == day,
                onTap: () => _selectDate(day),
              ),
          ],
        ),
        if (records.isEmpty)
          const AppEmptyState(
            icon: Icons.brush_outlined,
            title: '暂无作品',
            description: '可以切换日期查看其他作品',
          ),
        if (records.isNotEmpty)
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final work in records)
                  _workRow(ArtworkSummary.fromJson(work)),
              ],
            ),
          ),
        Center(
          child: Wrap(
            spacing: AppSpace.s12,
            children: [
              AppButton(
                label: '上一页',
                variant: AppButtonVariant.secondary,
                onTap: _page > 1 ? () => setState(() => _page--) : null,
              ),
              AppButton(
                label: '下一页',
                variant: AppButtonVariant.secondary,
                onTap: _page * size < total
                    ? () => setState(() => _page++)
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _selectDate(String date) => setState(() {
    _date = date;
    _page = 1;
  });

  Widget _workCard(ArtworkSummary work) =>
      AppCard(padding: EdgeInsets.zero, child: _workRow(work));

  Widget _workRow(ArtworkSummary work) => AppListRow(
    onTap: () async {
      await Navigator.of(
        context,
      ).pushNamed(RoutePaths.artworks, arguments: {'artworkId': work.id});
      if (mounted) ref.invalidate(teachingOverviewProvider);
    },
    divider: true,
    chevron: true,
    leading: SizedBox.square(
      dimension: 56,
      child: AppImage(src: work.coverUrl, borderRadius: AppRadius.br8),
    ),
    title: work.title,
    subtitle:
        '${work.studentName} · ${work.subject} · ${work.reviewedCount}/${work.teacherCount} 位任课老师已点评',
    trailing: AppTag(
      label: work.overdue
          ? '点评超时'
          : work.leadOverdue
          ? '复核超时'
          : work.hasPrincipalComment
          ? '校长已点评'
          : work.leadStatus == ArtworkLeadStatus.done
          ? '组长已点评'
          : work.reviewed
          ? '已点评'
          : '待点评',
      tone: work.overdue || work.leadOverdue
          ? AppTone.warning
          : AppTone.neutral,
    ),
  );
}

List<String> _strings(Object? raw) =>
    raw is List ? raw.whereType<String>().toList() : const [];
String _shortDay(String date) =>
    date.length >= 10 ? date.substring(5, 10) : date;
String _number(Object? raw, {String suffix = ''}) {
  if (raw is! num) return '—';
  return '${raw.toStringAsFixed(raw % 1 == 0 ? 0 : 1)}$suffix';
}

String _change(Object? raw) =>
    raw is num && raw > 0 ? '+${_number(raw)}' : _number(raw);
