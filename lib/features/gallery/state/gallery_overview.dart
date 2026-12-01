import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/gallery_models.dart';
import '../data/gallery_repository.dart';

/// 素材中心头图和数字卡用的全库概况：不跟随列表的科目、题材、搜索筛选。
final galleryOverviewProvider = FutureProvider.autoDispose<GalleryOverview>((
  ref,
) async {
  final response = await ref
      .watch(galleryRepositoryProvider)
      .getWorks(size: GalleryOverview.sampleSize);
  if (!response.isSuccess) {
    throw StateError(
      response.displayMsg.isEmpty ? '素材概况加载失败' : response.displayMsg,
    );
  }
  return GalleryOverview.fromWorks(GalleryWorksPage.fromJson(response.data));
});

@immutable
class GalleryOverview {
  const GalleryOverview({
    required this.total,
    required this.works,
    required this.bySubject,
    required this.masterCount,
    required this.examCount,
    required this.studentCount,
    required this.favoriteCount,
  });

  /// 一次取回的作品数上限；全库超过时各项按已取回的统计。
  static const sampleSize = 100;

  factory GalleryOverview.fromWorks(GalleryWorksPage page) {
    final works = page.records;
    final bySubject = <String, int>{};
    for (final work in works) {
      if (work.subject.isNotEmpty) {
        bySubject[work.subject] = (bySubject[work.subject] ?? 0) + 1;
      }
    }
    int count(String source) =>
        works.where((work) => work.source == source).length;
    return GalleryOverview(
      total: page.total,
      works: works,
      bySubject: bySubject,
      masterCount: count(GallerySource.master),
      examCount: works.where((work) => work.isExamPaper).length,
      studentCount: count(GallerySource.student),
      favoriteCount: works.where((work) => work.favorite).length,
    );
  }

  final int total;

  /// 按发布时间从新到旧。
  final List<GalleryWork> works;
  final Map<String, int> bySubject;
  final int masterCount;
  final int examCount;
  final int studentCount;
  final int favoriteCount;

  /// 分数最高的一份高分卷；[subject] 不为空时只在该科目里找。
  GalleryWork? topExamPaper({String subject = ''}) {
    GalleryWork? best;
    for (final work in works) {
      if (!work.isExamPaper || work.score == null) continue;
      if (subject.isNotEmpty && work.subject != subject) continue;
      if (best == null || work.score! > best.score!) best = work;
    }
    return best;
  }

  /// 最新发布的一幅；[subject] 不为空时只在该科目里找。
  GalleryWork? latest({String subject = ''}) {
    for (final work in works) {
      if (subject.isEmpty || work.subject == subject) return work;
    }
    return null;
  }
}
