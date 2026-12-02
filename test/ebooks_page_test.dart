import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/api_client.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/ebooks/data/ebook_models.dart';
import 'package:the_road_of_art_flutter/features/ebooks/data/ebook_repository.dart';
import 'package:the_road_of_art_flutter/features/ebooks/ui/ebooks_page.dart';
import 'package:the_road_of_art_flutter/features/ebooks/ui/widgets/ebook_side_cards.dart';
import 'package:the_road_of_art_flutter/features/ebooks/ui/widgets/ebook_widgets.dart';
import 'package:the_road_of_art_flutter/features/shell/ui/shell_layout.dart';

/// 封面网格里的文字（右栏的接着读和编辑推荐里也会出现同一本书）。
Finder _inGrid(String text) =>
    find.descendant(of: find.byType(EbookTile), matching: find.text(text));

Map<String, dynamic> _book(
  String id,
  String title, {
  String category = 'sketch',
  String categoryLabel = '素描教程',
  List<String> subjects = const ['素描'],
  String stage = '基础',
  int? progress,
  bool favorite = false,
  String featuredIntro = '',
}) => <String, dynamic>{
  'id': id,
  'title': title,
  'subtitle': '构图 · 明暗',
  'editor': '李静',
  'publisher': '示范画室教研组（示例）',
  'category': category,
  'categoryLabel': categoryLabel,
  'subjects': subjects,
  'stage': stage,
  'tags': const ['静物'],
  'pageCount': 10,
  'coverUrl': '',
  'intro': '一句话简介。',
  'featuredIntro': featuredIntro,
  'publishDate': '2026-10-01',
  'readers': 1200,
  'favorite': favorite,
  'progress': progress == null
      ? null
      : {'page': progress, 'updatedAt': '2026-11-0$progress 20:00:00'},
};

/// 立即应答的假仓库：书架 = 收藏 + 读过，收藏开关会改变书架与详情。
class _FakeRepository implements EbookRepository {
  bool shelfUnavailable = false;

  final Map<String, Map<String, dynamic>> books = {
    for (final book in [
      _book('b1', '素描静物解析（示例）', progress: 4, featuredIntro: '编辑推荐一'),
      _book(
        'b2',
        '色彩冷暖关系（示例）',
        category: 'color',
        categoryLabel: '色彩教程',
        subjects: const ['色彩'],
        favorite: true,
        featuredIntro: '编辑推荐二',
      ),
      _book(
        'b3',
        '速写动态（示例）',
        category: 'speed',
        categoryLabel: '速写教程',
        subjects: const ['速写'],
        featuredIntro: '编辑推荐三',
      ),
      _book(
        'b4',
        '美院校考作品集（示例）',
        category: 'academy',
        categoryLabel: '美院校考',
        subjects: const ['素描', '色彩', '速写'],
        stage: '冲刺',
      ),
      _book('b5', '石膏头像入门（示例）', progress: 10),
    ])
      book['id'] as String: book,
  };

  @override
  ApiClient get client => throw UnimplementedError();

  Future<ApiResponse> _ok(Object? data) =>
      Future<ApiResponse>.value(ApiResponse(code: 0, msg: 'ok', data: data));

  @override
  Future<ApiResponse> getCategories() => _ok([
    {'key': 'all', 'label': '全部', 'count': books.length},
    {'key': 'sketch', 'label': '素描教程', 'count': 2},
    {'key': 'color', 'label': '色彩教程', 'count': 1},
    {'key': 'speed', 'label': '速写教程', 'count': 1},
    {'key': 'academy', 'label': '美院校考', 'count': 1},
  ]);

  @override
  Future<ApiResponse> getBooks({
    String category = '',
    String keyword = '',
    EbookSort sort = EbookSort.recommend,
    bool featured = false,
    int current = 1,
    int size = 12,
  }) {
    final list = books.values
        .where((b) => category.isEmpty || category == 'all' || b['category'] == category)
        .where((b) => keyword.isEmpty || (b['title'] as String).contains(keyword))
        .where((b) => !featured || (b['featuredIntro'] as String).isNotEmpty)
        .toList();
    return _ok({'records': list, 'total': list.length});
  }

  @override
  Future<ApiResponse> searchBooks(String keyword, {int size = 30}) =>
      getBooks(keyword: keyword, size: size);

  @override
  Future<ApiResponse> getDetail(String id) => _ok({
    ...books[id]!,
    'description': '这是一段示例简介。',
    'toc': [
      {'title': '构图', 'page': 3},
      {'title': '明暗', 'page': 5},
    ],
    'related': [for (final b in books.values) if (b['id'] != id) b].take(3).toList(),
  });

  @override
  Future<ApiResponse> getShelf() => shelfUnavailable
      ? Future.value(ApiResponse(code: 500, msg: '暂时无法加载书架'))
      // 按最近活动排：刚收藏、没读过的排在在读的前面，界面要把在读的提到最前。
      : _ok({
          'records': [
            for (final b in books.values.toList().reversed)
              if (b['favorite'] == true || b['progress'] != null) b,
          ],
        });

  @override
  Future<ApiResponse> setFavorite(String id, {required bool favorite}) {
    books[id]!['favorite'] = favorite;
    return _ok({'favorite': favorite});
  }

  @override
  Future<ApiResponse> getPages(String id) => _ok({'pages': const <dynamic>[]});

  @override
  Future<ApiResponse> getProgress(String id) => _ok(const <String, dynamic>{});

  @override
  Future<ApiResponse> saveProgress(String id, int page) =>
      _ok({'page': page, 'updatedAt': '2026-11-07 09:00:00'});

  @override
  Future<ApiResponse> setBookmark(String id, int page, {required bool bookmarked}) =>
      _ok({'bookmarks': const <int>[]});
}

Future<void> _pumpInShell(
  WidgetTester tester,
  Widget child,
  _FakeRepository repository, {
  double width = 950,
}) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [ebookRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            // 外壳内容区约 950 × 740。
            child: SizedBox(width: width, height: 740, child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('ebooks page browses, opens a detail, toggles the shelf and filters', (
    tester,
  ) async {
    final repository = _FakeRepository();
    await _pumpInShell(tester, const EbooksPage(args: <String, dynamic>{}), repository);

    // 普通页头，没有渐变头图和数字卡；页头里只有搜索和排序，主按钮在接着读卡上。
    expect(find.byType(AppTitleBar), findsOneWidget);
    expect(find.byType(AppDataHero), findsNothing);
    expect(find.byType(AppDataTiles), findsNothing);
    expect(find.byType(AppButton), findsOneWidget);
    // 接着读是在读的那一本，带进度；右栏编辑推荐里不再重复它。
    expect(find.text('电子书刊'), findsOneWidget);
    expect(find.text('接着读'), findsOneWidget);
    expect(find.text('继续阅读'), findsOneWidget);
    expect(find.text('编辑推荐'), findsOneWidget);
    expect(find.text('编辑推荐一'), findsNothing);
    expect(find.text('编辑推荐二'), findsOneWidget);
    expect(_inGrid('读到第 4 / 10 页'), findsOneWidget);
    expect(_inGrid('已读完'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(EbookContinueCard),
        matching: find.text('读到第 4 / 10 页'),
      ),
      findsOneWidget,
    );
    // 书库一共几本写在网格上方。
    expect(find.text('全部书刊'), findsOneWidget);
    expect(find.text('共 5 本'), findsOneWidget);
    expect(find.byType(EbookTile), findsNWidgets(5));

    // 打开详情：基本信息、目录、相关书刊，加入书架后按钮立即变化。
    await tester.tap(find.text('美院校考作品集（示例）').first);
    await tester.pump();
    await tester.pump();
    expect(find.text('内容简介'), findsOneWidget);
    expect(find.text('相关书刊'), findsOneWidget);
    // 入口屏铺外壳底色，详情自己铺回白底板。
    expect(find.byType(ShellPageSurface), findsOneWidget);
    expect(find.text('明暗'), findsOneWidget);
    expect(find.text('开始阅读'), findsOneWidget);
    await tester.tap(find.text('加入书架'));
    await tester.pump();
    expect(find.text('已在书架'), findsOneWidget);
    expect(repository.books['b4']!['favorite'], isTrue);

    await tester.tap(find.byTooltip('返回'));
    await tester.pump();
    expect(find.text('内容简介'), findsNothing);

    // 我的书架：收藏与读过的书刊，格子下面写阅读进度，在读的排在最前。
    await tester.tap(find.text('我的书架'));
    await tester.pump();
    await tester.pump();
    expect(find.text('全部 4'), findsOneWidget);
    expect(find.text('在读 1'), findsOneWidget);
    expect(_inGrid('读到第 4 / 10 页'), findsOneWidget);
    expect(_inGrid('已读完'), findsOneWidget);
    expect(_inGrid('尚未开始阅读'), findsNWidgets(2));
    final shelfOrder = [
      for (final title in ['素描静物解析（示例）', '美院校考作品集（示例）'])
        tester.getTopLeft(_inGrid(title)).dx,
    ];
    expect(shelfOrder.first, lessThan(shelfOrder.last));

    // 书架上接着读还在。
    expect(find.text('接着读'), findsOneWidget);

    // 回到书库按分类筛选：网格上方写出筛选结果的数量，接着读让位，编辑推荐留着。
    await tester.tap(find.text('书库'));
    await tester.pump();
    await tester.tap(find.text('色彩教程').first);
    await tester.pump();
    await tester.pump();
    expect(find.text('共 1 本'), findsOneWidget);
    expect(find.text('接着读'), findsNothing);
    expect(find.text('编辑推荐'), findsOneWidget);
    expect(_inGrid('色彩冷暖关系（示例）'), findsOneWidget);
    expect(_inGrid('速写动态（示例）'), findsNothing);

    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('shelf tabs carry the counts and filter the shelf', (
    tester,
  ) async {
    final repository = _FakeRepository();
    await _pumpInShell(tester, const EbooksPage(), repository);

    await tester.tap(find.text('我的书架'));
    await tester.pump();
    await tester.pump();
    expect(find.text('全部 3'), findsOneWidget);
    expect(find.text('在读 1'), findsOneWidget);
    expect(find.text('收藏 1'), findsOneWidget);
    expect(find.byType(EbookTile), findsNWidgets(3));
    // 书架上没有搜索和排序。
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('推荐'), findsNothing);

    await tester.tap(find.text('在读 1'));
    await tester.pump();
    expect(find.byType(EbookTile), findsOneWidget);
    expect(_inGrid('读到第 4 / 10 页'), findsOneWidget);

    await tester.tap(find.text('收藏 1'));
    await tester.pump();
    expect(find.byType(EbookTile), findsOneWidget);
    expect(_inGrid('色彩冷暖关系（示例）'), findsOneWidget);
  });

  testWidgets('no 接着读 card when nothing is being read', (tester) async {
    final repository = _FakeRepository();
    repository.books['b1']!['progress'] = null;
    await _pumpInShell(tester, const EbooksPage(), repository);

    expect(find.text('接着读'), findsNothing);
    expect(find.byType(EbookContinueCard), findsNothing);
    expect(find.byType(AppButton), findsNothing);
    // 三本编辑推荐都在右栏。
    expect(find.text('编辑推荐'), findsOneWidget);
    expect(find.text('编辑推荐一'), findsOneWidget);
    expect(find.text('编辑推荐二'), findsOneWidget);
    expect(find.text('编辑推荐三'), findsOneWidget);
    expect(find.byType(EbookTile), findsNWidgets(5));
  });

  testWidgets('接着读 opens the detail from its cover and title', (tester) async {
    final repository = _FakeRepository();
    await _pumpInShell(tester, const EbooksPage(), repository);

    // 点封面和书名进详情。
    await tester.tap(
      find.descendant(
        of: find.byType(EbookContinueCard),
        matching: find.text('素描静物解析（示例）'),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('内容简介'), findsOneWidget);
  });

  testWidgets('接着读 sits above 编辑推荐 in the side column, and above the grid '
      'when the page is narrow', (tester) async {
    final repository = _FakeRepository();
    await _pumpInShell(tester, const EbooksPage(), repository);
    final grid = find.byType(EbookTile).first;
    final card = find.byType(EbookContinueCard);
    final picks = find.byType(EbookPicksCard);
    // 两栏：右栏从上到下是接着读、编辑推荐，都在网格右边。
    expect(
      tester.getTopLeft(card).dx,
      greaterThan(tester.getTopRight(grid).dx),
    );
    expect(tester.getTopLeft(card).dx, tester.getTopLeft(picks).dx);
    expect(
      tester.getBottomLeft(card).dy,
      lessThan(tester.getTopLeft(picks).dy),
    );

    await _pumpInShell(tester, const EbooksPage(), repository, width: 700);
    // 单列：接着读在网格上面，主按钮在卡片右边；编辑推荐排到网格下面。
    expect(tester.getBottomLeft(card).dy, lessThan(tester.getTopLeft(grid).dy));
    expect(
      tester.getTopLeft(find.text('继续阅读')).dx,
      greaterThan(tester.getTopRight(find.text('读到第 4 / 10 页').first).dx),
    );
    expect(
      tester.getTopLeft(picks).dy,
      greaterThan(tester.getBottomLeft(find.byType(EbookTile).last).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('shelf failure offers retry and recovers', (tester) async {
    final repository = _FakeRepository()..shelfUnavailable = true;
    await _pumpInShell(tester, const EbooksPage(), repository);

    await tester.tap(find.text('我的书架'));
    await tester.pump();
    await tester.pump();
    expect(find.text('书架加载失败'), findsOneWidget);
    expect(find.text('书架还是空的'), findsNothing);

    repository.shelfUnavailable = false;
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();
    expect(find.text('书架加载失败'), findsNothing);
    expect(find.text('全部 3'), findsOneWidget);
  });

  testWidgets('search without results offers to clear the search', (tester) async {
    final repository = _FakeRepository();
    await _pumpInShell(tester, const EbooksPage(), repository);

    await tester.enterText(find.byType(EditableText), '水彩');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump();
    expect(find.text('没有找到与「水彩」相关的书刊'), findsOneWidget);
    expect(find.byType(EbookTile), findsNothing);
    // 搜索时接着读让位给结果。
    expect(find.text('接着读'), findsNothing);

    await tester.tap(find.text('清除搜索'));
    await tester.pump();
    await tester.pump();
    expect(find.text('没有找到与「水彩」相关的书刊'), findsNothing);
    expect(find.text('接着读'), findsOneWidget);
    expect(find.text('共 5 本'), findsOneWidget);
    expect(find.byType(EbookTile), findsNWidgets(5));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('sort menu marks the current order and switches it', (tester) async {
    final repository = _FakeRepository();
    await _pumpInShell(tester, const EbooksPage(), repository);

    // 外壳之外打开本页时不能返回，打开菜单也不会多出返回按钮。
    expect(find.byTooltip('返回'), findsNothing);
    await tester.tap(find.text('推荐'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('最新'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byTooltip('返回'), findsNothing);

    await tester.tap(find.text('最新'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('最新'), findsOneWidget);
    expect(find.text('推荐'), findsNothing);
  });
}
