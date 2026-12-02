// 页面预览：把一个页面按身份和尺寸渲染成 PNG，带左导航和顶栏，不需要网页构建。
// 走的是应用自己的路由、外壳、主题、演示后端和本地媒体服务，看到的就是这个身份
// 登录后的页面。每张图约 2 到 4 秒。
//
// 用法（参数都可省略；带逗号的参数在 PowerShell 里要整体加引号）：
//
//   flutter test --no-pub tool/qa/page_preview_test.dart `
//     "--dart-define=SHOTS=today,ebooks" "--dart-define=ROLES=student,teacher" `
//     "--dart-define=SIZES=1180x820,1024x768" "--dart-define=LABEL=before"
//
//   SHOTS   镜头 id，逗号分隔。和某个 id 完全相同时只选它；否则按前缀匹配
//           （`ebook` 会选中 ebooks、ebooks-shelf、ebook-detail）。省略时渲染全部镜头。
//   ROUTE   临时看一个不在清单里的路由，例如 `/toolbox?tool=grid`（问号后面是字符串
//           路由参数）。配合 TAPS 可以先点几下：`"--dart-define=TAPS=我的书架+在读"`，
//           多个用加号分隔，写法同下面的 steps。默认用学生身份，要换身份加 ROLES。
//           文件名由路由和点击的文字组成，不同状态不会互相覆盖。
//   BELOW   在目标页下面先垫一个页面（例如 `/`），这样依赖「能返回」才出现的返回
//           按钮也会画出来。镜头也可以用 `below:` 自己指定。
//   ROLES   身份：student teacher groupLeader headTeacher dormManager admin principal
//           admissionsTeacher。
//           省略时用镜头自己标注的身份。
//   SIZES   整屏尺寸，默认 1180x820 和 1024x768。想看首屏以下的内容就把高度加大，
//           例如 1180x2400，左导航会跟着拉长，内容区一次显示更多。高度超过 1200
//           时另外按 820 一段切成几张（文件名后加 -p1、-p2…），读图工具看长图会缩得
//           很小，看切片更清楚。
//   LABEL   输出子目录，默认 current，可以带斜杠分层（before/sort）。改版前后各用
//           一个名字，方便并排比较。
//   SCALE   像素比，默认 2。设成 0.25 得到一张小图，用来只看大关系；不是 2 时文件名
//           后面会带上倍数（@0.25x），不会覆盖正常的图。
//   CROP    只导出一个区域，写法是「左,上,宽,高」（逻辑像素，以整屏左上角为原点），
//           例如 `"--dart-define=CROP=180,430,560,300" "--dart-define=SCALE=4"`。
//           用来放大看细节：对齐、截断、小字。读图工具会把宽于一千像素左右的图缩小，
//           区域宽度 × SCALE 不超过 1000 最清楚。
//   COMMERCE 设成 off 时按 iOS 上架版渲染：不显示顶栏算力和集市的价格、购买、订单
//           与发布（inAppCommerceEnabledProvider）。App Store 截图用它。
//
// 产物：build/qa/preview/<LABEL>/<宽>x<高>/<身份>-<镜头>.png；带 CROP 时文件名后面
// 多一段区域。渲染时出现的版式异常（溢出等）和步骤上的疑点（一段文字匹配到好几个
// 控件）不会中断，记在同名的 .warnings.txt 里，并在结尾汇总；没有这个文件就是没有。
//
// 新增页面或想固定看某个状态时，在 `_shots` 里加一行。
//
// 和真机、浏览器的差别：
// - 每次都从初始演示数据开始（相当于刚点过「重置演示数据」）；
// - 时间是运行时的真实时间，和时间有关的内容（今日清单、课表）每次可能不同；
// - pubspec 里没有声明的字体显示成方块（保留的首页上资讯卡的 NEW 角标）；
// - 随页工具栏和小画不在图里；
// - 视频、PDF、相机这类依赖原生插件的内容不显示。
// 需要这些的时候用 tool/qa/web_shot.mjs，见 .cursor/skills/ui-partner/eyes.md。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/app/router/app_router.dart';
import 'package:the_road_of_art_flutter/app/router/app_navigator.dart';
import 'package:the_road_of_art_flutter/core/art/photo_rectify.dart';
import 'package:the_road_of_art_flutter/core/audio/recording/recording_capture.dart';
import 'package:the_road_of_art_flutter/core/demo/data/demo_artwork_store.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_clock.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_wallet.dart';
import 'package:the_road_of_art_flutter/core/demo/media/demo_media.dart';
import 'package:the_road_of_art_flutter/core/network/media_url.dart';
import 'package:the_road_of_art_flutter/core/network/chat_socket_service.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/core/widgets/image_viewer_tools.dart';
import 'package:the_road_of_art_flutter/core/widgets/image_ask_layer.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/ui/image_ask_panel.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/ui/viewer/art_viewer_toolkit.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/voice_record_session.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/data/teaching_overview_repository.dart';

// ───────────────────────────── 镜头清单 ─────────────────────────────

const _student = ['student'];
const _everyone = [
  'student',
  'teacher',
  'groupLeader',
  'headTeacher',
  'dormManager',
  'admin',
  'principal',
];

/// 一个镜头：打开 [route]（带 [args]），按 [steps] 点几下，然后截图。
class _Shot {
  const _Shot(
    this.id,
    this.route, {
    this.args,
    this.roles = _student,
    this.steps = const [],
    this.below,
    this.sizes,
    this.balance,
  });

  final String id;
  final String route;

  /// 渲染前把这个身份的算力花到只剩这么多（初始是学生 128、其余 100），
  /// 用来看算力不足和记录很多时的样子。
  final int? balance;

  /// 路由参数，类型按那个页面的约定（多数是 Map，教学报告是 TeachingRequest）。
  final Object? args;
  final List<String> roles;

  /// 依次执行：
  /// - 普通字符串：点击包含这段文字的第一个控件（匹配到好几个时记一条警告）；
  /// - `=全部`：点击文字正好是「全部」的控件；
  /// - `tip:返回`：点击提示文字是「返回」的控件（只有图标的按钮）；
  /// - `label:收藏`：点击读屏名称是「收藏」的控件；
  /// - `scroll:400`：从内容区中部向上滚 400，负数向下；`scroll:400@900,300` 指定
  ///   从哪一点开始拖（整屏坐标），用来滚动侧栏；
  /// - `pinch:2.5@400,380`：在整屏的 (400, 380) 两指张开到 2.5 倍（小于 1 是捏小）；
  /// - `dbl:400,380`：在 (400, 380) 双击；
  /// - `drag:300,200>340,260`：从 (300, 200) 拖到 (340, 260)，用来拖把手；
  /// - `type:素描怎么起形`：在屏幕上最后一个输入框（最上面一层的）里输入这段文字；
  /// - `wait:800`：多等 800 毫秒。
  final List<String> steps;

  /// 先垫在下面的页面，见 BELOW。
  final String? below;

  /// 只在这些尺寸下渲染（`1180x820`），步骤里有按整屏坐标拖动时用。
  final List<String>? sizes;
}

TeachingRequest _report(TeachingReport report) =>
    (report: report, campus: '', parameter: '');

// 工具箱镜头预先载入的画。
const _art = 'http://127.0.0.1/a/assets/demo/art';
const _bustImage = {'imageUrl': '$_art/sketch-bust-1.jpg', 'title': '大卫石膏像'};
const _bust = {'tool': 'value', ..._bustImage};
const _still = {'imageUrl': '$_art/color-still-1.jpg', 'title': '暖调静物'};
const _flower = {
  'tool': 'color',
  'imageUrl': '$_art/color-flower-1.jpg',
  'title': '花卉静物',
};
const _landscape = {
  'tool': 'grid',
  'imageUrl': '$_art/color-landscape-1.jpg',
  'title': '秋日风景',
};

// 上传作品弹窗里选好一张照片。
const _uploadPicked = ['上传作品', '添加照片', 'wait:600'];
const _straightenOpen = [..._uploadPicked, 'label:拉正裁边：第 1 张', 'wait:600'];
const _alignCorners1180 = [
  'drag:200.5,128.4>351.5,186.3',
  'drag:979.5,128.4>849.7,222.9',
  'drag:979.5,712.6>893.4,671.7',
  'drag:200.5,712.6>290.8,640.6',
];
const _alignCorners1024 = [
  'drag:154.4,126.3>293.0,179.4',
  'drag:869.5,126.3>750.4,213.1',
  'drag:869.5,662.7>790.5,625.1',
  'drag:154.4,662.7>237.3,596.6',
];

// 从范画详情打开统一的看图页。
const _viewer = ['大卫石膏像 · 侧转头像', 'label:全屏查看', 'wait:400'];

final _shots = <_Shot>[
  // 今日
  const _Shot('today', '/today', roles: _everyone),

  // 电子书刊
  const _Shot('ebooks', '/ebooks', roles: ['student', 'teacher']),
  const _Shot('ebooks-shelf', '/ebooks', steps: ['我的书架']),
  const _Shot('ebooks-shelf-reading', '/ebooks', steps: ['我的书架', '在读']),
  const _Shot('ebooks-shelf-favorite', '/ebooks', steps: ['我的书架', '收藏']),
  const _Shot('ebooks-sort', '/ebooks', steps: ['=推荐']),
  const _Shot('ebooks-cat-exam', '/ebooks', steps: ['=联考真题解析']),
  const _Shot('ebooks-cat-works', '/ebooks', steps: ['=高分范画集']),
  const _Shot('ebooks-cat-sketch', '/ebooks', steps: ['=素描教程']),
  const _Shot('ebooks-cat-color', '/ebooks', steps: ['=色彩教程']),
  const _Shot('ebooks-cat-speed', '/ebooks', steps: ['=速写教程']),
  const _Shot('ebooks-cat-academy', '/ebooks', steps: ['=美院校考']),
  const _Shot('ebooks-cat-history', '/ebooks', steps: ['=美术史与鉴赏']),
  const _Shot('ebooks-cat-magazine', '/ebooks', steps: ['=期刊']),
  // 详情：在读的一本、书名最长的一本、没开始读的一本。
  const _Shot('ebook-detail', '/ebooks', steps: ['联考素描静物高分解析']),
  const _Shot('ebook-detail-long', '/ebooks', steps: ['联考真题与评分要点']),
  const _Shot('ebook-detail-new', '/ebooks', steps: ['石膏头像结构入门']),
  // 别的模块带 bookId 直接打开详情，下面垫着首页，返回回到首页。
  const _Shot(
    'ebook-deeplink',
    '/ebooks',
    args: {'bookId': 'eb-sketch-still'},
    below: '/',
  ),
  // 阅读器：没读过的从第一页开始，在读的接着上次的页码。
  const _Shot('ebook-reader-first', '/ebooks', steps: ['石膏头像结构入门', '开始阅读']),
  const _Shot('ebook-reader-middle', '/ebooks', steps: ['联考素描静物高分解析', '继续阅读']),
  const _Shot(
    'ebook-reader-toc',
    '/ebooks',
    steps: ['联考素描静物高分解析', '继续阅读', '目录'],
  ),
  const _Shot(
    'ebook-reader-jump',
    '/ebooks',
    steps: ['联考素描静物高分解析', '继续阅读', '跳页'],
  ),

  // 素材中心
  const _Shot(
    'gallery',
    '/gallery',
    roles: ['student', 'teacher', 'principal'],
  ),
  // 从首页的科目卡进来：带科目，下面垫着首页，所以有返回。
  const _Shot(
    'gallery-from-home',
    '/gallery',
    args: {'subject': '素描'},
    below: '/',
  ),
  const _Shot('gallery-subject', '/gallery', steps: ['=素描']),
  const _Shot('gallery-exam', '/gallery', steps: ['=联考高分卷']),
  const _Shot('gallery-sort', '/gallery', steps: ['=最新']),
  const _Shot('gallery-search-empty', '/gallery', args: {'keyword': '油画棒'}),
  const _Shot(
    'gallery-detail',
    '/gallery',
    roles: ['student', 'teacher', 'principal'],
    steps: ['大卫石膏像 · 侧转头像'],
  ),
  const _Shot(
    'gallery-detail-exam',
    '/gallery',
    args: {'category': '联考高分卷'},
    steps: ['素描高分卷'],
  ),
  const _Shot(
    'gallery-detail-landscape',
    '/gallery',
    args: {'keyword': '浅灰调'},
    steps: ['浅灰调静物写生'],
  ),
  const _Shot('gallery-compare', '/gallery', steps: ['大卫石膏像 · 侧转头像', '对比我的原卷']),
  const _Shot(
    'gallery-compare-reveal',
    '/gallery',
    steps: ['大卫石膏像 · 侧转头像', '对比我的原卷', '滑动'],
  ),
  const _Shot(
    'gallery-compare-gray',
    '/gallery',
    steps: ['大卫石膏像 · 侧转头像', '对比我的原卷', '灰度'],
  ),
  // 锁定（默认）时在左边的范画上两指放大，右边跟着放大到同一处；
  // 不锁定时只有左边放大，左边的名称加粗。
  const _Shot(
    'gallery-compare-zoom-locked',
    '/gallery',
    steps: ['大卫石膏像 · 侧转头像', '对比我的原卷', 'pinch:2.5@200,400'],
  ),
  const _Shot(
    'gallery-compare-zoom-unlocked',
    '/gallery',
    steps: ['大卫石膏像 · 侧转头像', '对比我的原卷', 'label:锁定两侧', 'pinch:2.5@200,400'],
  ),
  const _Shot(
    'gallery-compare-overlay',
    '/gallery',
    steps: ['大卫石膏像 · 侧转头像', '对比我的原卷', '=叠加'],
  ),
  const _Shot(
    'gallery-viewer',
    '/gallery',
    steps: ['大卫石膏像 · 侧转头像', 'label:全屏查看', 'wait:600'],
  ),
  const _Shot(
    'gallery-viewer-ask-open',
    '/gallery',
    steps: ['大卫石膏像 · 侧转头像', 'label:全屏查看', 'wait:600', '问小美'],
  ),
  const _Shot(
    'gallery-viewer-ask',
    '/gallery',
    steps: [
      '大卫石膏像 · 侧转头像',
      'label:全屏查看',
      'wait:600',
      '问小美',
      '加强点',
      'wait:6500',
    ],
  ),
  // 看图页的工具。画面上的点击用 `scroll:0@x,y`，坐标在两种尺寸下都落在画上。
  const _Shot('viewer-gray', '/gallery', steps: [..._viewer, 'label:灰度']),
  const _Shot(
    'viewer-levels',
    '/gallery',
    steps: [..._viewer, 'label:明度色阶', 'wait:800'],
  ),
  const _Shot(
    'viewer-levels-5',
    '/gallery',
    steps: [..._viewer, 'label:明度色阶', 'label:5 档', 'wait:800'],
  ),
  const _Shot(
    'viewer-blur',
    '/gallery',
    steps: [..._viewer, 'label:眯眼模糊', 'wait:800'],
  ),
  const _Shot(
    'viewer-temperature',
    '/gallery',
    args: {'subject': '色彩'},
    steps: ['陶罐水果与蓝白衬布', 'label:全屏查看', 'wait:400', 'label:冷暖分布', 'wait:1200'],
  ),
  const _Shot(
    'viewer-perspective',
    '/gallery',
    steps: [..._viewer, 'label:透视辅助', 'label:两点透视', 'scroll:0@640,260'],
  ),
  const _Shot('viewer-mirror', '/gallery', steps: [..._viewer, 'label:镜像']),
  const _Shot(
    'viewer-grid',
    '/gallery',
    steps: [..._viewer, 'label:构图网格', 'label:对角线'],
  ),
  const _Shot(
    'viewer-color',
    '/gallery',
    steps: [..._viewer, 'label:取色', 'scroll:0@560,300', 'wait:600'],
  ),
  const _Shot(
    'viewer-measure',
    '/gallery',
    steps: [
      ..._viewer,
      'label:比例测量',
      'scroll:0@540,190',
      'wait:400',
      'scroll:0@540,330',
      'wait:400',
      'scroll:0@660,200',
      'wait:400',
      'scroll:0@660,470',
      'wait:400',
    ],
  ),

  // 优秀课件
  const _Shot(
    'topics',
    '/micro-lessons',
    roles: ['student', 'teacher', 'principal'],
  ),
  const _Shot('topics-saved', '/micro-lessons', steps: ['我的收藏']),
  const _Shot('topics-mine', '/micro-lessons', steps: ['我的发布']),
  const _Shot('topics-subject', '/micro-lessons', args: {'subject': '色彩'}),
  const _Shot('topics-search', '/micro-lessons', args: {'keyword': '水彩'}),
  // 学情「找学习资料」带着科目和知识点进来：下面垫着首页，所以有返回。
  const _Shot(
    'topics-linked',
    '/micro-lessons',
    args: {'subject': '素描', 'keyword': '体积'},
    below: '/',
  ),
  const _Shot(
    'topic-detail',
    '/micro-lessons',
    roles: ['student', 'teacher'],
    steps: ['把明暗交界线画进体积里'],
  ),
  // 美术常识只有这一份，没有侧栏；说明也最长。
  const _Shot(
    'topic-detail-long',
    '/micro-lessons',
    args: {'topicId': 'topic-8'},
  ),
  const _Shot(
    'topic-reader',
    '/micro-lessons',
    steps: ['一组静物，建立统一的色调', '色彩静物冷暖关系 30 讲（示例） · PDF'],
  ),
  const _Shot('topic-new', '/micro-lessons', steps: ['新增课件']),
  const _Shot('topic-new-errors', '/micro-lessons', steps: ['新增课件', '发布课件']),
  const _Shot(
    'topic-new-picked',
    '/micro-lessons',
    steps: ['新增课件', 'label:选择色彩静物冷暖关系 30 讲（示例） · PDF', 'label:选择石膏头像结构入门（示例）'],
  ),

  // 集市
  const _Shot('market', '/market', roles: ['student', 'principal']),
  const _Shot('market-detail', '/market', steps: ['午后的静物']),
  const _Shot('market-detail-physical', '/market', steps: ['石膏像的光']),
  const _Shot('market-detail-showcase', '/market', steps: ['人物动态研究']),
  const _Shot('market-checkout', '/market', steps: ['午后的静物', '购买使用许可']),
  // 下一张订单：演示交易，每次从初始数据开始，所以先下单。
  const _Shot(
    'market-order',
    '/market',
    steps: ['午后的静物', '购买使用许可', '我已阅读并同意以上交易说明', '创建订单', 'wait:400'],
  ),
  const _Shot(
    'market-orders-filled',
    '/market',
    steps: [
      '午后的静物',
      '购买使用许可',
      '我已阅读并同意以上交易说明',
      '创建订单',
      'wait:400',
      'tip:返回',
      '=我的订单',
    ],
  ),
  const _Shot('market-report', '/market', steps: ['午后的静物', '举报作品或权属问题']),
  const _Shot('market-new', '/market', steps: ['发布作品']),
  const _Shot(
    'market-new-digital',
    '/market',
    steps: ['发布作品', '=数字授权', 'scroll:620'],
  ),
  const _Shot(
    'market-new-physical',
    '/market',
    steps: ['发布作品', '=实物作品', 'scroll:620'],
  ),
  const _Shot('market-orders', '/market', steps: ['我的订单']),
  const _Shot('market-seller', '/market', steps: ['创作者工作台']),
  const _Shot('market-seller-orders', '/market', steps: ['创作者工作台', '卖出的订单']),
  const _Shot(
    'market-moderation',
    '/market',
    roles: ['principal'],
    steps: ['集市审核'],
  ),

  // 学情
  const _Shot(
    'study',
    '/study',
    roles: ['student', 'teacher', 'headTeacher', 'principal'],
  ),
  const _Shot('study-report', '/study', steps: ['查看完整报告']),
  const _Shot('study-exam-other', '/study', steps: ['2026 年 8 月月考']),
  // 各科成绩表整行可点，点科目名打开那一科的原卷。
  const _Shot('study-paper', '/study', steps: ['查看完整报告', '=素描']),
  const _Shot('study-paper-color', '/study', steps: ['查看完整报告', '=色彩']),
  const _Shot(
    'study-paper-compare',
    '/study',
    steps: ['查看完整报告', '=素描', '对照样图'],
  ),
  const _Shot(
    'study-paper-compare-zoom',
    '/study',
    steps: ['查看完整报告', '=素描', '对照样图', 'pinch:2.5@280,420'],
  ),
  const _Shot('study-standard', '/study', steps: ['评分标准']),
  const _Shot('study-growth-exam', '/study', steps: ['成长曲线']),
  const _Shot('study-growth-from-report', '/study', steps: ['查看完整报告', '成长曲线']),
  const _Shot('study-growth-sketch', '/study', steps: ['成长曲线', '=素描']),
  const _Shot('study-growth-color', '/study', steps: ['成长曲线', '=色彩']),
  const _Shot('study-growth-speed', '/study', steps: ['成长曲线', '=速写']),
  const _Shot(
    'study-growth-rank',
    '/study',
    steps: ['成长曲线', '=排名', 'scroll:-800'],
  ),
  const _Shot('study-growth-artwork', '/study', steps: ['作品成长']),

  // 月考讲评：学生在成绩报告里看到「讲评 · 新」，从「听讲评」进讲评；老师在班级学情选了
  // 科目后打开讲评工作台。
  const _Shot('study-report-critique', '/study', steps: ['查看完整报告']),
  const _Shot('study-critique', '/study', steps: ['查看完整报告', '听讲评']),
  const _Shot(
    'study-critique-popover',
    '/study',
    steps: ['查看完整报告', '听讲评', '苹果暗部'],
  ),
  const _Shot('study-critique-band', '/study', steps: ['查看完整报告', '听讲评', '上一档']),
  const _Shot(
    'study-critique-deeplink',
    '/study',
    args: {'examId': '26', 'view': 'critique', 'subjectId': '39'},
  ),
  // 班级学情：考试菜单、选一科后的档位表、点开某位学生的成绩报告和成绩曲线。
  const _Shot(
    'study-staff-exams',
    '/study',
    roles: ['teacher'],
    steps: ['2026 年 9 月月考'],
  ),
  const _Shot(
    'study-staff-table',
    '/study',
    roles: ['teacher'],
    steps: ['=色彩', 'label:档位分布：看数据表'],
  ),
  const _Shot(
    'study-staff-report',
    '/study',
    roles: ['teacher'],
    steps: ['scroll:1000', '林小雨'],
  ),
  const _Shot(
    'study-staff-trend',
    '/study',
    roles: ['teacher'],
    steps: ['scroll:1000', '林小雨', '成绩曲线'],
  ),
  const _Shot(
    'critique-staff-entry',
    '/study',
    roles: ['teacher', 'headTeacher'],
    steps: ['=素描'],
  ),
  const _Shot(
    'critique-workspace',
    '/study',
    roles: ['teacher'],
    steps: ['=素描', '继续讲评'],
  ),
  const _Shot(
    'critique-workspace-editor',
    '/study',
    roles: ['teacher'],
    steps: ['=素描', '继续讲评', '眼窝和眉弓'],
  ),
  // 班主任赵雪教速写：看色彩的讲评只读。
  const _Shot(
    'critique-workspace-readonly',
    '/study',
    roles: ['headTeacher'],
    steps: ['=色彩', '查看讲评', '水果组是画面'],
  ),

  // 新页面里的居中弹窗（AppDialog(plain: true)）。
  const _Shot(
    'dialog-critique-publish',
    '/study',
    roles: ['teacher'],
    steps: ['=素描', '继续讲评', '发布讲评'],
  ),
  const _Shot(
    'dialog-marking-detail',
    '/study',
    roles: ['teacher'],
    steps: ['scroll:1000', '林小雨', '=素描'],
  ),
  const _Shot('dialog-today-add', '/today', steps: ['添加安排']),
  const _Shot(
    'dialog-tag-manager',
    '/artworks',
    roles: ['teacher'],
    steps: ['点评标签'],
  ),
  const _Shot(
    'dialog-review-settings',
    '/artworks',
    roles: ['principal'],
    steps: ['点评设置'],
  ),
  const _Shot(
    'dialog-toolbox-samples',
    '/toolbox',
    args: _bust,
    steps: ['=示例画作'],
  ),

  // 教学报告：校长从全校学情点进去，老师和组长从今日点进去。
  const _Shot(
    'report-classes',
    '/study',
    roles: ['principal'],
    steps: ['班级学情'],
  ),
  const _Shot(
    'report-review-chain',
    '/study',
    roles: ['principal'],
    steps: ['作品点评链'],
  ),
  const _Shot(
    'report-review-chain-overdue',
    '/study',
    roles: ['principal'],
    steps: ['作品点评链', '点一下只看这些'],
  ),
  const _Shot(
    'report-teachers',
    '/study',
    roles: ['principal'],
    steps: ['老师履职'],
  ),
  const _Shot(
    'report-attention',
    '/study',
    roles: ['principal'],
    steps: ['需要关注的学生'],
  ),
  _Shot(
    'report-attendance',
    '/teaching-overview',
    args: _report(TeachingReport.attendance),
    roles: const ['principal'],
  ),
  _Shot(
    'report-my-students',
    '/teaching-overview',
    args: _report(TeachingReport.myStudents),
    roles: const ['teacher'],
  ),
  _Shot(
    'report-my-performance',
    '/teaching-overview',
    args: _report(TeachingReport.myPerformance),
    roles: const ['teacher'],
  ),
  _Shot(
    'report-my-attention',
    '/teaching-overview',
    args: _report(TeachingReport.myAttention),
    roles: const ['teacher'],
  ),
  _Shot(
    'report-group-teachers',
    '/teaching-overview',
    args: _report(TeachingReport.groupTeachers),
    roles: const ['groupLeader'],
  ),
  _Shot(
    'report-group-classes',
    '/teaching-overview',
    args: _report(TeachingReport.groupClasses),
    roles: const ['groupLeader'],
  ),
  const _Shot(
    'report-teacher',
    '/study',
    roles: ['principal'],
    steps: ['老师履职', '李静'],
  ),
  const _Shot(
    'report-classes-students',
    '/study',
    roles: ['principal'],
    steps: ['班级学情', '查看班级学生'],
  ),
  const _Shot(
    'report-attention-student',
    '/study',
    roles: ['principal'],
    steps: ['需要关注的学生', '冯俊熙'],
  ),
  const _Shot(
    'report-follow-up',
    '/study',
    roles: ['principal'],
    steps: ['需要关注的学生', 'tip:记录跟进：冯俊熙'],
  ),
  _Shot(
    'report-attendance-teachers',
    '/teaching-overview',
    args: (
      report: TeachingReport.attendance,
      campus: '',
      parameter: 'teachers',
    ),
    roles: const ['principal'],
  ),
  // 管理员没有教学报表的权限，看到的是无权限状态。
  _Shot(
    'report-admin',
    '/teaching-overview',
    args: _report(TeachingReport.teachers),
    roles: const ['admin'],
  ),

  // 作品
  const _Shot(
    'artworks',
    '/artworks',
    roles: ['student', 'teacher', 'groupLeader', 'principal'],
  ),
  const _Shot('artwork-detail', '/artworks', args: {'artworkId': 'aw-lin-09'}),
  const _Shot(
    'artwork-viewer',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    steps: ['label:查看大图', 'wait:600'],
  ),
  const _Shot(
    'artwork-viewer-levels',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    steps: ['label:查看大图', 'wait:400', 'label:明度色阶', 'label:构图网格', 'wait:800'],
  ),
  const _Shot(
    'artwork-compare',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    steps: ['对比范画'],
  ),
  const _Shot(
    'artwork-compare-overlay',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    steps: ['对比范画', '=叠加'],
  ),
  const _Shot('artwork-upload', '/artworks', steps: ['上传作品']),
  // 拉正裁边：相册替身选中一张歪放在桌上的素描照片（见 _deskPhoto）。
  const _Shot('artwork-upload-picked', '/artworks', steps: _uploadPicked),
  const _Shot('artwork-upload-straighten', '/artworks', steps: _straightenOpen),
  // 把四个角拖到画纸的四个角上（坐标按各自尺寸下照片的位置算），再点「完成」。
  const _Shot(
    'artwork-upload-straighten-aligned',
    '/artworks',
    sizes: ['1180x820'],
    steps: [..._straightenOpen, ..._alignCorners1180],
  ),
  const _Shot(
    'artwork-upload-straighten-aligned',
    '/artworks',
    sizes: ['1024x768'],
    steps: [..._straightenOpen, ..._alignCorners1024],
  ),
  const _Shot(
    'artwork-upload-straightened',
    '/artworks',
    sizes: ['1180x820'],
    steps: [..._straightenOpen, ..._alignCorners1180, '=完成', 'wait:2500'],
  ),
  const _Shot(
    'artwork-upload-straightened',
    '/artworks',
    sizes: ['1024x768'],
    steps: [..._straightenOpen, ..._alignCorners1024, '=完成', 'wait:2500'],
  ),
  const _Shot(
    'artwork-review',
    '/artworks',
    roles: ['teacher'],
    steps: ['开始点评'],
  ),
  const _Shot(
    'artwork-lead-reviews',
    '/artworks/lead-reviews',
    roles: ['groupLeader'],
  ),
  const _Shot('artwork-excellent', '/artworks/excellent'),

  // 定点点评：《石膏头像结构练习》李静留了 3 处，《几何体明暗关系》李静 2 处、赵雪 1 处。
  const _Shot(
    'artwork-marks-review',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    roles: ['teacher', 'groupLeader'],
  ),
  const _Shot(
    'artwork-marks-marking',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    roles: ['teacher'],
    steps: ['继续标记'],
  ),
  const _Shot(
    'artwork-marks-editor',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    roles: ['teacher'],
    steps: ['继续标记', '耳朵偏低'],
  ),
  const _Shot(
    'artwork-marks-popover',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    steps: ['两眼的位置偏高'],
  ),
  const _Shot(
    'artwork-marks-teachers',
    '/artworks',
    args: {'artworkId': 'aw-lin-10'},
    steps: ['立方体右侧'],
  ),
  // 长按画面直接说：整屏的录音画面（按住 3 秒）、上滑到取消键、松手后编号旁边
  // 的语音标签。坐标落在《几何体明暗关系》画面的空白处。
  const _Shot(
    'artwork-voice-guide',
    '/artworks',
    args: {'artworkId': 'aw-lin-10'},
    roles: ['teacher'],
    steps: ['继续标记'],
  ),
  const _Shot(
    'artwork-voice-recording',
    '/artworks',
    args: {'artworkId': 'aw-lin-10'},
    roles: ['teacher'],
    steps: ['继续标记', 'hold:470,300', 'wait:2600'],
  ),
  const _Shot(
    'artwork-voice-cancel',
    '/artworks',
    args: {'artworkId': 'aw-lin-10'},
    roles: ['teacher'],
    steps: ['继续标记', 'hold:470,560', 'wait:1200', 'holdmove:0,-110'],
  ),
  const _Shot(
    'artwork-voice-saved',
    '/artworks',
    args: {'artworkId': 'aw-lin-10'},
    roles: ['teacher'],
    steps: ['继续标记', 'hold:470,300', 'wait:3600', 'release'],
  ),
  const _Shot(
    'artwork-voice-mic',
    '/artworks',
    args: {'artworkId': 'aw-lin-10'},
    roles: ['teacher'],
    steps: ['继续标记', '圆柱的明暗', 'label:按住说话，录制语音评语'],
  ),
  // 点图上的语音标签直接播放：先长按录一段，松手后点标签（标签变紫、倒计时）。
  const _Shot(
    'artwork-voice-play',
    '/artworks',
    args: {'artworkId': 'aw-lin-10'},
    roles: ['teacher'],
    steps: [
      '继续标记',
      'hold:470,300',
      'wait:3600',
      'release',
      '=完成',
      'label:播放第 3 处的语音，4 秒',
    ],
  ),
  // 学生对每一处的回应：《石膏头像结构练习》第 2 处种子里标了「没看懂」。
  const _Shot(
    'artwork-marks-respond',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    steps: ['耳朵偏低'],
  ),
  const _Shot(
    'artwork-marks-teacher-responses',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    roles: ['teacher'],
    steps: ['继续标记'],
  ),
  const _Shot(
    'artwork-marks-teacher-responses-readonly',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    roles: ['groupLeader'],
    steps: ['scroll:560@830,500'],
  ),
  // 《秋日静物色彩写生》第 2 版：上一版刘芳留了 3 处定点点评，第 2 处林小雨标了没看懂。
  const _Shot(
    'artwork-marks-previous',
    '/artworks',
    args: {'artworkId': 'aw-lin-06'},
  ),
  const _Shot(
    'artwork-marks-before-after',
    '/artworks',
    args: {'artworkId': 'aw-lin-06'},
    steps: ['陶罐暗部', 'wait:600'],
  ),
  // 校长打开第 2 版的点评工作台：右栏有上一版的三处和林小雨的回应。
  const _Shot(
    'artwork-marks-teacher-previous',
    '/artworks',
    args: {'artworkId': 'aw-lin-06'},
    roles: ['principal'],
  ),

  // 画室工具箱。图片类工具用路由参数直达并预先载入一张打包的画（imageUrl 的
  // `/a/assets/...` 会直接读资源），前后两次渲染的输入完全相同。画布上的点击用
  // `scroll:0@x,y`（原地按下抬起）。
  const _Shot('toolbox', '/toolbox', roles: ['student', 'teacher']),
  const _Shot('toolbox-image', '/toolbox', steps: ['大卫石膏像', 'scroll:-600']),
  const _Shot('tool-source', '/toolbox', args: {'tool': 'value'}),
  const _Shot('tool-value', '/toolbox', args: _bust),
  const _Shot('tool-value-notan', '/toolbox', args: _bust, steps: ['=剪影']),
  const _Shot(
    'tool-value-compare',
    '/toolbox',
    args: _bust,
    steps: ['与原图并排对比'],
  ),
  const _Shot(
    'tool-value-compare-zoom',
    '/toolbox',
    args: _bust,
    steps: ['与原图并排对比', 'pinch:2.5@340,430'],
  ),
  const _Shot('tool-blur', '/toolbox', args: {..._still, 'tool': 'blur'}),
  const _Shot(
    'tool-simplify',
    '/toolbox',
    args: {..._still, 'tool': 'simplify'},
  ),
  const _Shot(
    'tool-temperature',
    '/toolbox',
    args: {..._still, 'tool': 'temperature'},
  ),
  const _Shot('tool-edges', '/toolbox', args: {..._bustImage, 'tool': 'edges'}),
  const _Shot(
    'tool-mirror',
    '/toolbox',
    args: {..._bustImage, 'tool': 'mirror'},
    steps: ['左右镜像'],
  ),
  const _Shot(
    'tool-mirror-compare',
    '/toolbox',
    args: {..._bustImage, 'tool': 'mirror'},
    steps: ['左右镜像', '与原图并排对比'],
  ),
  const _Shot('tool-color', '/toolbox', args: _flower),
  const _Shot(
    'tool-color-picked',
    '/toolbox',
    args: _flower,
    steps: ['scroll:0@430,400'],
  ),
  // 取色后「调色参考」：在桌面的暖灰处取色，配方要算一会儿。
  const _Shot(
    'tool-color-mix',
    '/toolbox',
    args: _flower,
    steps: ['scroll:0@330,520', 'wait:800'],
  ),
  const _Shot(
    'tool-measure',
    '/toolbox',
    args: {..._bustImage, 'tool': 'measure'},
    steps: [
      'scroll:0@440,250',
      'scroll:0@440,380',
      'scroll:0@380,420',
      'scroll:0@500,420',
    ],
  ),
  const _Shot('tool-grid', '/toolbox', args: _landscape),
  const _Shot(
    'tool-grid-set',
    '/toolbox',
    args: _landscape,
    steps: ['三分法', '八开'],
  ),
  const _Shot(
    'tool-perspective',
    '/toolbox',
    args: {
      'tool': 'perspective',
      'imageUrl': '$_art/sketch-geometry-1.jpg',
      'title': '石膏几何体',
    },
  ),
  const _Shot(
    'tool-portrait',
    '/toolbox',
    args: {
      'tool': 'portrait',
      'imageUrl': '$_art/sketch-portrait-1.jpg',
      'title': '素描头像',
    },
  ),
  const _Shot('tool-sketch', '/toolbox', args: {'tool': 'quickSketch'}),
  const _Shot(
    'tool-sketch-running',
    '/toolbox',
    args: {'tool': 'quickSketch'},
    steps: ['开始练习'],
  ),
  const _Shot(
    'tool-sketch-review',
    '/toolbox',
    args: {'tool': 'quickSketch'},
    steps: ['开始练习', 'wait:1500', '=跳过', '=结束'],
  ),
  const _Shot('tool-figure', '/toolbox', args: {'tool': 'figure'}),
  const _Shot('tool-value-order', '/toolbox', args: {'tool': 'valueOrder'}),
  const _Shot(
    'tool-value-order-check',
    '/toolbox',
    args: {'tool': 'valueOrder'},
    steps: ['检查顺序'],
  ),
  const _Shot('tool-countdown', '/toolbox', args: {'tool': 'countdown'}),
  const _Shot('tool-score', '/toolbox', args: {'tool': 'score'}),
  const _Shot('tool-checklist', '/toolbox', args: {'tool': 'checklist'}),
  const _Shot(
    'tool-checklist-checked',
    '/toolbox',
    args: {'tool': 'checklist'},
    steps: ['=准考证', '=身份证', '=炭笔', '=可塑橡皮', 'scroll:-600'],
  ),

  // 招生：招生老师的工作台、线索详情、新增线索；校长看到的是只读的招生数据。
  const _Shot(
    'admissions',
    '/admissions',
    roles: ['admissionsTeacher', 'principal'],
  ),
  const _Shot(
    'admissions-lead',
    '/admissions',
    roles: ['admissionsTeacher', 'principal'],
    steps: ['顾以宁'],
  ),
  // 三次都用完、进了公共池的一条：没有表单，底部是认领跟进。
  const _Shot(
    'admissions-lead-full',
    '/admissions',
    roles: ['admissionsTeacher'],
    steps: ['全部线索', '季清欢'],
  ),
  const _Shot(
    'admissions-lead-won',
    '/admissions',
    roles: ['admissionsTeacher'],
    steps: ['全部线索', '方亦舟'],
  ),
  // 全部线索：按该什么时候联系分组。
  const _Shot(
    'admissions-all',
    '/admissions',
    roles: ['admissionsTeacher'],
    steps: ['全部线索'],
  ),
  // 从今日的「待跟进」带着阶段进来。
  const _Shot(
    'admissions-due',
    '/admissions',
    roles: ['admissionsTeacher'],
    args: {'stage': 'due'},
  ),
  const _Shot(
    'admissions-new',
    '/admissions',
    roles: ['admissionsTeacher'],
    steps: ['label:新增线索'],
  ),
  const _Shot('today-admissions', '/today', roles: ['admissionsTeacher']),

  // 学生问题：老师提出、学生在今日学习里看到、校长看全校统计。
  const _Shot(
    'issues',
    '/learning-issues',
    roles: ['student', 'teacher', 'principal'],
  ),
  const _Shot(
    'issue-detail',
    '/learning-issues',
    roles: ['student', 'teacher'],
    steps: ['明暗交界线不够稳定'],
  ),
  const _Shot(
    'issue-new',
    '/artworks',
    args: {'artworkId': 'aw-lin-09'},
    roles: ['teacher'],
    steps: ['提出学生问题'],
  ),

  // 算力：顶栏胶囊打开的钱包。学生有兑换和消耗记录，老师只有赠送的一条。
  const _Shot('wallet', '/', roles: ['student', 'teacher'], steps: ['=充值']),
  // 兑换码：填错的、填对的（演示兑换码每个账号能兑一次）。
  const _Shot(
    'wallet-redeem-error',
    '/',
    steps: ['=充值', 'type:meiyuji-2026', '=兑换', 'wait:400'],
  ),
  const _Shot(
    'wallet-redeemed',
    '/',
    steps: ['=充值', 'type:demo-2026-meiy-uj88', '=兑换', 'wait:400'],
  ),
  // 记录很多、算力快用完时；把记录滚到底，接着取下一页。
  const _Shot('wallet-low', '/', balance: 1, steps: ['=充值']),
  _Shot(
    'wallet-low-more',
    '/',
    balance: 1,
    steps: [
      '=充值',
      for (var i = 0; i < 6; i++) ...['scroll:900@590,600', 'wait:500'],
    ],
  ),
  // 算力不够时在小美同学里提问（专业档要 3 算力）：直接打开「我的算力」并说明原因；
  // 兑换到账后提示可以接着问。在问图面板里提问（看图要 5 算力）是面板里的一条提示。
  const _Shot(
    'wallet-insufficient-ai',
    '/personal-Ai',
    balance: 1,
    steps: ['深度思考', 'type:素描起形总是不准怎么办？', 'label:发送', 'wait:600'],
  ),
  const _Shot(
    'wallet-insufficient-redeemed',
    '/personal-Ai',
    balance: 1,
    steps: [
      '深度思考',
      'type:素描起形总是不准怎么办？',
      'label:发送',
      'wait:600',
      'type:demo-2026-meiy-uj88',
      '=兑换',
      'wait:400',
    ],
  ),
  const _Shot(
    'wallet-insufficient-ask',
    '/gallery',
    balance: 1,
    steps: ['大卫石膏像 · 侧转头像', 'label:全屏查看', 'wait:600', '问小美', '加强点', 'wait:800'],
  ),

  // 保留页面，只作对照，不改
  const _Shot('ref-home', '/', roles: ['student', 'teacher']),
  // 群聊里的图片消息全屏查看（统一的看图页，坐标按 1180×820 取）。
  const _Shot(
    'chat-viewer',
    '/smart-campus',
    steps: ['群聊', 'scroll:-450@700,350', 'scroll:0@616,432', 'wait:600'],
  ),
  const _Shot('ref-ai', '/personal-Ai'),
  // 智慧校园管理端（保留页面）：入口网格、教师管理、教师档案。
  const _Shot('campus-admin', '/smart-campus', roles: ['admin', 'principal']),
  const _Shot(
    'campus-teachers',
    '/smart-campus',
    roles: ['admin'],
    steps: ['=教师管理'],
  ),
  const _Shot(
    'campus-teacher-profile',
    '/smart-campus',
    roles: ['admin', 'principal'],
    steps: ['=教师管理', '=李静'],
  ),
  // 教师档案里的「任职设置」：机构端带来的任课老师置灰；宿管马红梅有两栋楼。
  const _Shot(
    'campus-staff-roles',
    '/smart-campus',
    roles: ['admin', 'principal'],
    steps: ['=教师管理', '=李静', '=任职设置'],
  ),
  const _Shot(
    'campus-staff-roles-dorm',
    '/smart-campus',
    roles: ['admin'],
    steps: ['=教师管理', '=马红梅', '=任职设置'],
  ),
  // 管理端「加入申请」：待审批列表、通过（可选分班）、拒绝（必填原因）。
  const _Shot(
    'campus-join-requests',
    '/smart-campus',
    roles: ['admin', 'principal'],
    steps: ['=加入申请'],
  ),
  const _Shot(
    'campus-join-approve',
    '/smart-campus',
    roles: ['admin'],
    steps: ['=加入申请', '=通过'],
  ),
  const _Shot(
    'campus-join-reject',
    '/smart-campus',
    roles: ['admin'],
    steps: ['=加入申请', '=拒绝'],
  ),
  const _Shot(
    'campus-join-approved',
    '/smart-campus',
    roles: ['admin'],
    steps: ['=加入申请', 'label:已通过（9）'],
  ),
  // 个人中心（保留页面）。
  const _Shot(
    'personal-center',
    '/personal-center',
    roles: ['student', 'teacher'],
  ),
  // 学生未实名时的实名表单；提交空表单看本地校验。
  const _Shot('personal-real-name', '/personal-center', steps: ['=实名认证']),
  const _Shot(
    'personal-real-name-errors',
    '/personal-center',
    steps: ['=实名认证', '=提交认证'],
  ),

  // 组件库演示页，最上面一节是新页面的组件
  const _Shot('kit', '/design-system'),
];

// ───────────────────────────── 运行参数 ─────────────────────────────

const _shotsArg = String.fromEnvironment('SHOTS');
const _routeArg = String.fromEnvironment('ROUTE');
const _tapsArg = String.fromEnvironment('TAPS');
const _rolesArg = String.fromEnvironment('ROLES');
const _sizesArg = String.fromEnvironment(
  'SIZES',
  defaultValue: '1180x820,1024x768',
);
const _label = String.fromEnvironment('LABEL', defaultValue: 'current');
const _scaleArg = String.fromEnvironment('SCALE', defaultValue: '2');
const _cropArg = String.fromEnvironment('CROP');
const _belowArg = String.fromEnvironment('BELOW');
const _commerceArg = String.fromEnvironment('COMMERCE');

const _accounts = <String, DemoAccount>{
  'student': DemoAccounts.student,
  'teacher': DemoAccounts.teacher,
  'groupLeader': DemoAccounts.groupLeader,
  'headTeacher': DemoAccounts.headTeacher,
  'dormManager': DemoAccounts.dormManager,
  'admin': DemoAccounts.admin,
  'principal': DemoAccounts.principal,
  'admissionsTeacher': DemoAccounts.admissionsTeacher,
};

List<String> _list(String value, [String separator = ',']) => [
  for (final item in value.split(separator))
    if (item.trim().isNotEmpty) item.trim(),
];

List<_Shot> _selectedShots() {
  if (_routeArg.isNotEmpty) {
    final uri = Uri.parse(_routeArg);
    final steps = _list(_tapsArg, '+');
    // 文件名：路由、查询参数和点击的文字，去掉文件名里不能用的字符。
    final name =
        [uri.path, if (uri.hasQuery) Uri.decodeComponent(uri.query), ...steps]
            .join('-')
            .replaceAll(RegExp(r'[\\/:*?"<>|\s·=&%]+'), '-')
            .replaceAll(RegExp(r'-+'), '-')
            .replaceAll(RegExp(r'^-+|-+$'), '');
    final short = name.length > 80 ? name.substring(0, 80) : name;
    return [
      _Shot(
        'route-${short.isEmpty ? 'home' : short}',
        uri.path,
        args: uri.hasQuery ? uri.queryParameters : null,
        steps: steps,
      ),
    ];
  }
  final wanted = _list(_shotsArg);
  if (wanted.isEmpty) return _shots;
  bool matches(_Shot shot, String id) {
    // 和某个镜头 id 完全相同时只选那一个，否则按前缀。
    if (_shots.any((s) => s.id == id)) return shot.id == id;
    return shot.id.startsWith(id);
  }

  final unknown = [
    for (final id in wanted)
      if (!_shots.any((shot) => matches(shot, id))) id,
  ];
  if (unknown.isNotEmpty) {
    throw ArgumentError(
      '没有这些镜头：${unknown.join('、')}。'
      '可用的有：${_shots.map((s) => s.id).join(' ')}',
    );
  }
  return [
    for (final shot in _shots)
      if (wanted.any((id) => matches(shot, id))) shot,
  ];
}

List<Size> _selectedSizes() => [
  for (final item in _list(_sizesArg))
    Size(
      double.parse(item.toLowerCase().split('x').first),
      double.parse(item.toLowerCase().split('x').last),
    ),
];

Rect? _selectedCrop() {
  final parts = _list(_cropArg).map(double.parse).toList();
  if (parts.isEmpty) return null;
  if (parts.length != 4) {
    throw ArgumentError('CROP 的写法是「左,上,宽,高」，例如 180,430,560,300');
  }
  return Rect.fromLTWH(parts[0], parts[1], parts[2], parts[3]);
}

// ───────────────────────────── 渲染 ─────────────────────────────

/// 按 pubspec 的字体清单加载全部字体（含图标字体）。测试环境默认只有方块字。
Future<void> _loadFonts() async {
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
      // 清单里的路径做过 URL 编码（文件名带空格的字体）。
      final asset = Uri.decodeFull(font['asset'] as String);
      try {
        final bytes = await rootBundle.load(asset);
        loader.addFont(Future<ByteData>.value(bytes));
      } catch (error) {
        debugPrint('[preview] 字体文件 $asset 读取失败：$error');
      }
    }
    await loader.load();
  }
}

late final Directory _cacheDir;

/// 测试环境里没有原生插件。外壳和页面会用到其中几个（网络状态、缓存目录等），
/// 这里给出替身：已知的通道回一个合理的值，其余插件通道一律回「成功、空结果」，
/// 页面按「没有这项能力」继续渲染，而不是抛出 MissingPluginException。
void _mockPlugins() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = StandardMethodCodec();
  _cacheDir = Directory.systemTemp.createTempSync('art_road_preview_');
  messenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => _cacheDir.path,
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/connectivity'),
    (_) async => <String>['wifi'],
  );
  messenger.allMessagesHandler = (channel, handler, message) {
    if (handler != null) return handler(message);
    // 框架自己的通道（资源、文字输入、系统界面等）照常交给引擎。
    if (channel.startsWith('flutter/')) {
      return messenger.delegate.send(channel, message);
    }
    return Future<ByteData?>.value(codec.encodeSuccessEnvelope(null));
  };
}

/// 相册的替身：「添加照片」总是选中一张 [_deskPhoto]。
class _PreviewFilePicker extends FilePicker {
  static Uint8List? _photo;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final bytes = _photo ??= _deskPhoto();
    return FilePickerResult([
      PlatformFile(name: '静物写生.jpg', size: bytes.length, bytes: bytes),
    ]);
  }
}

/// 一张「手机拍的作品照片」：素描静物歪着放在木色桌面上，画纸四个角是
/// [_deskPaper]（1200×900 照片里的像素坐标）。
const _deskPaper = <PhotoPoint>[
  (x: 262, y: 118),
  (x: 968, y: 170),
  (x: 1030, y: 806),
  (x: 176, y: 762),
];

Uint8List _deskPhoto() {
  final art = img.decodeJpg(
    File('assets/demo/art/sketch-still-1.jpg').readAsBytesSync(),
  )!;
  const w = 1200, h = 900;
  final aw = art.width.toDouble(), ah = art.height.toDouble();
  final toArt = solveHomography(_deskPaper, [
    (x: 0, y: 0),
    (x: aw, y: 0),
    (x: aw, y: ah),
    (x: 0, y: ah),
  ]);
  final photo = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = applyHomography(toArt, (x: x + 0.5, y: y + 0.5));
      if (p.x >= 0 && p.x < aw && p.y >= 0 && p.y < ah) {
        photo.setPixel(x, y, art.getPixel(p.x.toInt(), p.y.toInt()));
      } else {
        // 桌面：上暗下亮的木色，带一点横向纹理。
        final grain = ((y * 7 + (x ~/ 40) * 13) % 23) - 11;
        final light = 0.78 + 0.18 * y / h;
        photo.setPixelRgb(
          x,
          y,
          (176 * light + grain).clamp(0, 255).toInt(),
          (132 * light + grain).clamp(0, 255).toInt(),
          (92 * light + grain * 0.6).clamp(0, 255).toInt(),
        );
      }
    }
  }
  return img.encodeJpg(photo, quality: 88);
}

/// 转圈和骨架屏。
final _loading = find.byWidgetPredicate(
  (widget) =>
      widget is CircularProgressIndicator ||
      widget is AppLoadingIndicator ||
      widget is PageInitLoadingShell ||
      widget is AppSkeleton,
);

/// 屏幕里还有东西在加载。滚动区里屏幕以外的不算（组件库演示页下方就有
/// 一直在转的示例）。
bool _busy(WidgetTester tester) {
  final view = tester.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  for (final element in _loading.evaluate()) {
    final box = element.renderObject;
    if (box is RenderBox && box.attached && box.hasSize) {
      if ((box.localToGlobal(Offset.zero) & box.size).overlaps(screen)) {
        return true;
      }
    }
  }
  return false;
}

/// 等页面稳定下来。整个渲染在真实时间里进行（见 [_render]），所以演示接口的
/// 模拟延迟、图片下载和解码、后台线程里的图片处理都按真实速度完成。
/// 至少等 [minMs]；之后连续几帧没有加载指示就结束，最多等 [maxMs]。
Future<bool> _settle(
  WidgetTester tester, {
  int minMs = 900,
  int maxMs = 8000,
}) async {
  final watch = Stopwatch()..start();
  var calm = 0;
  while (watch.elapsedMilliseconds < maxMs) {
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 100));
    calm = _busy(tester) ? 0 : calm + 1;
    if (watch.elapsedMilliseconds >= minMs && calm >= 4) {
      await _loadImages(tester);
      if (!_busy(tester)) return true;
      calm = 0;
    }
  }
  return false;
}

/// 等屏幕上的图片都解码完。加载完一批可能露出下一批，所以多看几轮。
Future<void> _loadImages(WidgetTester tester) async {
  final done = <ImageProvider>{};
  for (var round = 0; round < 4; round++) {
    final pending = [
      for (final element in find.byType(Image).evaluate())
        if (done.add((element.widget as Image).image)) element,
    ];
    if (pending.isEmpty) break;
    await Future.wait([
      for (final element in pending)
        precacheImage(
          (element.widget as Image).image,
          element,
          onError: (_, _) {},
        ).timeout(const Duration(seconds: 6), onTimeout: () {}),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 把 [account] 的算力按平时提问的样子一笔一笔花到只剩 [target]，记录从三天前排到
/// 一小时前。
void _spendDownTo(DemoAccount account, int target) {
  const asks = <(String, int)>[
    ('看图提问', 5),
    ('看图追问', 2),
    ('小美提问 · 专业', 3),
    ('小美提问 · 标准', 1),
  ];
  var left = (demoWalletOverview(account)['balance'] as int) - target;
  final spends = <(String, int)>[];
  for (var i = 0; left > 0; i++) {
    // 剩下的不够这一档时按标准提问（1 算力）记。
    final ask = asks[i % asks.length].$2 > left
        ? asks.last
        : asks[i % asks.length];
    spends.add(ask);
    left -= ask.$2;
  }
  for (final (index, spend) in spends.indexed) {
    final minutesAgo = 60 + (spends.length - 1 - index) * 4260 ~/ spends.length;
    demoWalletSpend(
      account,
      cost: spend.$2,
      title: spend.$1,
      time: DemoClock.ago(Duration(minutes: minutesAgo)),
    );
  }
}

/// `hold:` 步骤按住的那根手指。
TestGesture? _held;

/// 不碰麦克风的录音替身：音量像说话一样起伏，停下时给一个假的文件路径。
class _PreviewCapture implements RecordingCapture {
  final _levels = StreamController<double>.broadcast();
  Timer? _timer;
  var _tick = 0;

  @override
  Stream<double> get amplitudes => _levels.stream;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<void> start({required String path}) async {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      _tick++;
      final wave = math.sin(_tick * 0.9) * 0.5 + 0.5;
      final slow = math.sin(_tick * 0.17) * 0.5 + 0.5;
      if (!_levels.isClosed) _levels.add(0.25 + 0.7 * wave * slow);
    });
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<String?> stop() async {
    _timer?.cancel();
    return 'preview_voice.m4a';
  }

  @override
  Future<void> cancel() async => _timer?.cancel();
  @override
  Future<bool> isRecording() async => _timer?.isActive ?? false;
  @override
  Future<bool> isPaused() async => false;
  @override
  Future<void> dispose() async {
    _timer?.cancel();
    await _levels.close();
  }
}

Future<void> _runStep(
  WidgetTester tester,
  String step,
  List<String> warnings,
) async {
  if (step.startsWith('wait:')) {
    await _settle(tester, minMs: int.parse(step.substring(5)));
    return;
  }
  if (step.startsWith('type:')) {
    final fields = find.byType(EditableText);
    if (fields.evaluate().isEmpty) {
      throw StateError('屏幕上没有输入框');
    }
    await tester.enterText(fields.last, step.substring(5));
    await _settle(tester, minMs: 300);
    return;
  }
  if (step.startsWith('hold:')) {
    // 按住不放（长按说话）：手指留在屏幕上，后面的步骤和截图都在按住的状态下。
    final xy = step.substring(5).split(',').map(double.parse).toList();
    _held = await tester.startGesture(Offset(xy[0], xy[1]), pointer: 904);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    await _settle(tester, minMs: 300);
    return;
  }
  if (step.startsWith('holdmove:')) {
    // 按住的手指移动 (dx, dy)。
    final xy = step.substring(9).split(',').map(double.parse).toList();
    await _held?.moveBy(Offset(xy[0], xy[1]));
    await _settle(tester, minMs: 300);
    return;
  }
  if (step == 'release') {
    await _held?.up();
    _held = null;
    await _settle(tester, minMs: 600);
    return;
  }
  if (step.startsWith('dbl:')) {
    final xy = step.substring(4).split(',').map(double.parse).toList();
    final at = Offset(xy[0], xy[1]);
    await tester.tapAt(at);
    // 双击识别要求两次点击之间隔开一点真实时间。
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await tester.pump();
    await tester.tapAt(at);
    await _settle(tester, minMs: 400);
    return;
  }
  if (step.startsWith('drag:')) {
    final ends = [
      for (final end in step.substring(5).split('>'))
        end.split(',').map(double.parse).toList(),
    ];
    final from = Offset(ends[0][0], ends[0][1]);
    final to = Offset(ends[1][0], ends[1][1]);
    final gesture = await tester.startGesture(from, pointer: 903);
    const moves = 12;
    for (var i = 1; i <= moves; i++) {
      await gesture.moveTo(Offset.lerp(from, to, i / moves)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _settle(tester, minMs: 300);
    return;
  }
  if (step.startsWith('pinch:')) {
    // 两根手指从 (x, y) 两侧各 40 处向外（倍数大于 1）或向内移动。
    final spec = step.substring(6).split('@');
    final factor = double.parse(spec[0]);
    final xy = spec[1].split(',').map(double.parse).toList();
    final center = Offset(xy[0], xy[1]);
    const start = 40.0;
    final a = await tester.startGesture(
      center - const Offset(start, 0),
      pointer: 901,
    );
    final b = await tester.startGesture(
      center + const Offset(start, 0),
      pointer: 902,
    );
    const moves = 12;
    for (var i = 1; i <= moves; i++) {
      final d = start + start * (factor - 1) * i / moves;
      await a.moveTo(center - Offset(d, 0));
      await b.moveTo(center + Offset(d, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await _settle(tester, minMs: 400);
    return;
  }
  if (step.startsWith('scroll:')) {
    // 默认从内容区中部开始拖：两种尺寸下都落在左导航右侧。
    final spec = step.substring(7).split('@');
    var from = const Offset(640, 460);
    if (spec.length == 2) {
      final xy = spec[1].split(',').map(double.parse).toList();
      from = Offset(xy[0], xy[1]);
    }
    await tester.dragFrom(from, Offset(0, -double.parse(spec[0])));
    await _settle(tester, minMs: 400);
    return;
  }
  final Finder finder;
  if (step.startsWith('tip:')) {
    finder = find.byTooltip(step.substring(4));
  } else if (step.startsWith('label:')) {
    finder = find.bySemanticsLabel(step.substring(6));
  } else if (step.startsWith('=')) {
    finder = find.text(step.substring(1));
  } else {
    finder = find.textContaining(step);
  }
  final found = finder.evaluate().length;
  if (found == 0) {
    throw StateError('找不到要点击的「$step」');
  }
  if (found > 1) {
    warnings.add(
      '步骤「$step」匹配到 $found 个控件，点了第一个。'
      '要点别的就换一段更具体的文字，或者用 =文字、tip:、label:。',
    );
  }
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first, warnIfMissed: false);
  await _settle(tester);
}

Future<void> _export(
  RenderRepaintBoundary boundary,
  double scale,
  Rect? crop,
  String path,
) async {
  var image = await boundary.toImage(pixelRatio: scale);
  if (crop != null) {
    final source =
        Rect.fromLTWH(
          crop.left * scale,
          crop.top * scale,
          crop.width * scale,
          crop.height * scale,
        ).intersect(
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        );
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      source,
      Rect.fromLTWH(0, 0, source.width, source.height),
      Paint(),
    );
    final cropped = await recorder.endRecording().toImage(
      source.width.round(),
      source.height.round(),
    );
    image.dispose();
    image = cropped;
  }
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes!.buffer.asUint8List());
}

Future<void> _render(
  WidgetTester tester,
  _Shot shot,
  String role,
  Size size,
  double scale,
  Rect? crop,
  List<String> report,
) async {
  final account = _accounts[role]!;
  final dir =
      'build/qa/preview/$_label/${size.width.round()}x${size.height.round()}';
  final scaleTag = scale == 2 ? '' : '@${_trim(scale)}x';
  final name = crop == null
      ? '$role-${shot.id}$scaleTag'
      : '$role-${shot.id}@${crop.left.round()}-${crop.top.round()}'
            '-${crop.width.round()}x${crop.height.round()}$scaleTag';
  final warnings = <String>[];
  void collect() {
    for (;;) {
      final error = tester.takeException();
      if (error == null) break;
      warnings.add(error.toString().split('\n').take(6).join('\n'));
    }
  }

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': account.token,
    // 首页的新手引导只在第一次进入时弹出，预览里当作已经看过。
    for (final key in _accounts.keys) 'role_guide_seen_v1:$key': true,
  });
  final prefs = await SharedPreferences.getInstance();
  await DemoStore.init();
  await DemoStore.reset();
  DemoArtworkStore.clearCache();
  if (shot.balance != null) _spendDownTo(account, shot.balance!);

  final container = ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(AppStorage(prefs)),
      if (_commerceArg == 'off')
        inAppCommerceEnabledProvider.overrideWithValue(false),
      // 与 lib/main.dart 相同：看图页带看画工具。
      imageViewerToolkitProvider.overrideWithValue(
        const ArtImageViewerToolkit(),
      ),
      imageAskHandlerProvider.overrideWithValue((request) {
        final context = rootNavigatorKey.currentContext;
        if (context == null) {
          request.dispose();
          return;
        }
        unawaited(showImageAskPanel(context, request));
      }),
    ],
  );
  container.read(chatSocketServiceProvider).connect();
  final below = _belowArg.isNotEmpty ? _belowArg : (shot.below ?? '');
  // 打开语义树，`label:` 步骤才能按读屏名称找控件。
  final semantics = tester.ensureSemantics();
  final boundary = GlobalKey();
  final app = RepaintBoundary(
    key: boundary,
    child: UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        title: '美育集',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('zh', 'CN'),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
        // 默认只生成目标页一条路由；要求垫页时先放下面那一页。
        onGenerateInitialRoutes: (_) => [
          if (below.isNotEmpty)
            AppRouter.onGenerateRoute(RouteSettings(name: below)),
          AppRouter.onGenerateRoute(
            RouteSettings(name: shot.route, arguments: shot.args),
          ),
        ],
        onGenerateRoute: AppRouter.onGenerateRoute,
        // 与 lib/app/app.dart 相同的全局文字设置，行高和字距才和应用里一致。
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.noScaling),
          child: DefaultTextHeightBehavior(
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: false,
              applyHeightToLastDescent: false,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    ),
  );

  // 测试环境把阴影画成实心色块，这里要看真实效果；结束前必须改回去。
  debugDisableShadows = false;
  try {
    // 测试默认用假时钟，真实的网络请求和后台线程任务在里面走不完。
    // 把整个渲染放进 runAsync，页面里的延时、下载、解码都按真实时间进行。
    await tester.runAsync(() async {
      try {
        await tester.pumpWidget(app);
        var settled = await _settle(tester, minMs: 1400);
        collect();
        for (final step in shot.steps) {
          try {
            await _runStep(tester, step, warnings);
          } catch (error) {
            warnings.add('步骤「$step」没有执行：$error');
            break;
          }
          collect();
        }
        settled = await _settle(tester, minMs: 300) && settled;
        collect();
        if (!settled) warnings.add('等了 8 秒页面仍在加载，图里可能有转圈或骨架屏');

        final repaint =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await _export(repaint, scale, crop, '$dir/$name.png');
        // 长图另外切成一屏一张。
        if (crop == null && size.height > 1200) {
          const slice = 820.0;
          var index = 1;
          for (var top = 0.0; top < size.height; top += slice, index++) {
            await _export(
              repaint,
              scale,
              Rect.fromLTWH(0, top, size.width, slice),
              '$dir/$name-p$index.png',
            );
          }
        }
        final note = File('$dir/$name.warnings.txt');
        if (warnings.isEmpty) {
          if (note.existsSync()) note.deleteSync();
        } else {
          await note.writeAsString(warnings.join('\n\n'));
        }
        report.add(
          warnings.isEmpty
              ? 'ok    $dir/$name.png'
              : 'warn  $dir/$name.png（${warnings.length} 条，见 $name.warnings.txt）',
        );
      } finally {
        // 卸载页面，等在途的请求回来，再销毁状态，轮询随之停止。
        await tester.pumpWidget(const SizedBox.shrink());
        await Future<void>.delayed(const Duration(milliseconds: 500));
        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
  } finally {
    await tester.pump(const Duration(seconds: 1));
    collect();
    semantics.dispose();
    debugDisableShadows = true;
  }
}

String _trim(double value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';

void main() {
  final shots = _selectedShots();
  final sizes = _selectedSizes();
  final crop = _selectedCrop();
  final scale = double.parse(_scaleArg);
  final roleFilter = _list(_rolesArg);
  for (final role in roleFilter) {
    if (!_accounts.containsKey(role)) {
      throw ArgumentError('没有这个身份：$role。可用的有：${_accounts.keys.join(' ')}');
    }
  }
  final report = <String>[];

  setUpAll(() async {
    _mockPlugins();
    FilePicker.platform = _PreviewFilePicker();
    // ignore: invalid_use_of_visible_for_testing_member
    VoiceRecordSession.debugCreateCapture = _PreviewCapture.new;
    // ignore: invalid_use_of_visible_for_testing_member
    VoiceRecordSession.debugLoadBytes = (_) async => Uint8List(256);
    await _loadFonts();
    // 和应用启动时一样：起本地媒体服务，演示图片按网络地址加载。
    // 测试环境默认把所有 HTTP 请求挡回 400，这里放开，只会访问本机的媒体服务。
    HttpOverrides.global = null;
    await DemoMedia.start();
    MediaUrl.setFileBaseUrl(DemoMedia.fileBaseUrl);
    registerDemoFixtures();
  });

  tearDownAll(() {
    try {
      _cacheDir.deleteSync(recursive: true);
    } catch (_) {
      // 临时目录删不掉不影响结果。
    }
    // ignore: avoid_print
    print('\n页面预览（$_label）：\n${report.join('\n')}');
  });

  for (final size in sizes) {
    final sizeId = '${size.width.round()}x${size.height.round()}';
    for (final shot in shots) {
      if (shot.sizes != null && !shot.sizes!.contains(sizeId)) continue;
      for (final role in roleFilter.isEmpty ? shot.roles : roleFilter) {
        testWidgets(
          '${shot.id} · $role · ${size.width.round()}x${size.height.round()}',
          (tester) => _render(tester, shot, role, size, scale, crop, report),
        );
      }
    }
  }
}
