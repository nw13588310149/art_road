import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import 'help_guide_state.dart';

final helpGuideControllerProvider =
    NotifierProvider.autoDispose<HelpGuideController, HelpGuideState>(
      HelpGuideController.new,
    );

class HelpGuideController extends AutoDisposeNotifier<HelpGuideState> {
  @override
  HelpGuideState build() {
    return const HelpGuideState(
      selectedCategoryId: HelpGuideState.allCategoryId,
      categories: _categories,
      items: _items,
    );
  }

  void selectCategory(String categoryId) {
    if (categoryId == state.selectedCategoryId) return;
    if (!state.categories.any((category) => category.id == categoryId)) return;
    state = state.copyWith(selectedCategoryId: categoryId);
  }
}

const _categories = <HelpGuideCategory>[
  HelpGuideCategory(id: HelpGuideState.allCategoryId, label: '全部'),
  HelpGuideCategory(id: 'start', label: '快速上手'),
  HelpGuideCategory(id: 'study', label: '学情'),
  HelpGuideCategory(id: 'artworks', label: '作品档案与点评'),
  HelpGuideCategory(id: 'gallery', label: '范画库'),
  HelpGuideCategory(id: 'ebooks', label: '美术书刊'),
  HelpGuideCategory(id: 'toolbox', label: '画室工具箱'),
  HelpGuideCategory(id: 'video', label: '视频中心'),
  HelpGuideCategory(id: 'campus', label: '智慧校园'),
  HelpGuideCategory(id: 'ai', label: '小美同学'),
  HelpGuideCategory(id: 'notes', label: '笔记与收藏'),
];

const _items = <HelpGuideItem>[
  HelpGuideItem(
    id: 'start-login',
    categoryId: 'start',
    title: '登录与身份说明',
    subtitle: '快速上手',
    summary: '使用画室登记的手机号登录，系统会按学生、老师等身份展示对应的功能。',
    steps: [
      '打开美育集，输入画室登记的手机号和密码，勾选「服务协议与隐私政策」后登录。',
      '首次登录后，建议进入「个人中心」点击「编辑资料」，在「账号安全 · 修改密码」中设置新密码。',
      '学生在首页快捷入口打开「学情」，任课老师、班主任等教职身份从左侧导航打开「班级学情」。作品从首页「作业」进入，范画从左侧导航「素材中心」进入。',
      '忘记密码时，在登录页点击「忘记密码」，通过短信验证码重新设置。',
    ],
    tip: '身份由画室教务老师统一配置，如发现身份或班级有误，请联系教务老师调整。',
  ),
  HelpGuideItem(
    id: 'start-profile',
    categoryId: 'start',
    title: '完善个人资料',
    subtitle: '快速上手',
    summary: '完善专业方向、擅长科目和目标院校，方便老师了解你的备考目标。',
    steps: [
      '点击左侧导航「个人中心」，再点击「编辑资料」进入「个人信息」。',
      '依次设置头像、姓名、专业方向、擅长科目、所在地区和目标院校。',
      '在「个人简介」里写下当前阶段的目标，例如「联考素描 90 分以上」。',
    ],
    route: RoutePaths.info,
  ),
  HelpGuideItem(
    id: 'study-scores',
    categoryId: 'study',
    title: '查看月考成绩与排名',
    subtitle: '学情',
    summary: '每次月考阅卷完成后，成绩会自动同步到「学情」。',
    steps: [
      '在首页点击「学情」，选择要查看的考试。',
      '查看总分、素描 / 色彩 / 速写各科分数与档位，以及在画室和校区内的排名。',
      '打开成长曲线，对比历次考试的分数变化，找到进步明显和需要加强的科目。',
    ],
    tip: '阅卷进行中的考试会显示「阅卷中」，出分后会收到消息通知。',
    route: RoutePaths.studyCenter,
  ),
  HelpGuideItem(
    id: 'study-paper',
    categoryId: 'study',
    title: '查看原卷与评分标准',
    subtitle: '学情',
    summary: '对照原卷、阅卷老师评语和档位样卷，找到失分的具体原因。',
    steps: [
      '在「学情」的各科成绩表里点一科，直接打开这一科的原卷。',
      '双指缩放或双击放大原卷，观察画面细节；右侧写着本科分数、档位和档位区间。',
      '点「评分标准」阅读 A–E 档位说明，或切到「对照样图」和同档样卷并排对比，明确下一次的提升方向。',
    ],
    route: RoutePaths.studyCenter,
  ),
  HelpGuideItem(
    id: 'study-estimate',
    categoryId: 'study',
    title: '估算艺术类综合分',
    subtitle: '学情',
    summary: '用最近一次月考的专业成绩和自己填写的文化课预估分，估算综合分和距离目标的差距。',
    steps: [
      '在「学情」找到「综合分预估」，专业成绩自动取最近一次已出分考试的总分。',
      '选择省份，填写文化课预估分，即可看到综合分和计算过程；再填目标综合分，会显示还差多少分。',
      '填写的分数保存在本机，下次打开自动回填；点击「完整计算器」可以选择更多省份、自定义权重或填写政策加分。',
    ],
    tip: '估算结果仅供参考，以当年省教育考试院公布的规则为准。',
    route: RoutePaths.studyCenter,
  ),
  HelpGuideItem(
    id: 'study-quiz',
    categoryId: 'study',
    title: '美术常识题库练习',
    subtitle: '题库',
    summary: '首页「题库」提供美术史、名作鉴赏、色彩理论等题目，支持顺序练习、随机练习、高频考点和错题本四种方式。',
    steps: [
      '在首页点击「题库」，选择一种练习方式开始答题。',
      '选择答案后会立即显示正误和题目解析；打开右上角「自动下一题」，答完会自动进入下一题。',
      '做错的题目会自动收进「错题本」，在错题本中答对后会自动移出。',
    ],
    route: RoutePaths.camp,
  ),
  HelpGuideItem(
    id: 'artworks-upload',
    categoryId: 'artworks',
    title: '上传日常作品',
    subtitle: '作品档案',
    summary: '把每天的作品拍照上传，作品会按时间和科目自动归档，形成个人成长档案。',
    steps: [
      '在首页点击「作业」，选择上传作品。',
      '拍照或从相册选择作品照片，拍摄时尽量正对画面、光线均匀、避免反光。',
      '选择科目并填写作品名称，提交后等待任课老师点评。',
    ],
    tip: '老师点评后会收到消息提醒，可以在作品详情中查看点评意见。',
    route: RoutePaths.artworks,
  ),
  HelpGuideItem(
    id: 'artworks-review',
    categoryId: 'artworks',
    title: '老师在线点评作品',
    subtitle: '作品点评',
    summary: '任课老师在「作品点评」中查看学生上传的作品，给出文字点评和评分。',
    steps: [
      '以老师身份登录后，在「今日工作」点击「开始点评」，或在首页点击「作业」，查看待点评的作品。',
      '打开作品写下点评意见，可以参照联考标准给出档位和分数。',
      '提交后学生会收到通知，点评记录会保存在学生的作品档案中。',
    ],
    route: RoutePaths.artworks,
  ),
  HelpGuideItem(
    id: 'gallery-browse',
    categoryId: 'gallery',
    title: '浏览与收藏范画',
    subtitle: '范画库',
    summary: '范画库按素描、色彩、速写和高分卷分类，适合临摹和对比学习。',
    steps: [
      '在左侧导航点击「素材中心」，切换科目分类浏览范画。',
      '点击范画查看大图，双指缩放观察局部的笔触和处理方法。',
      '点击收藏后，范画会出现在「我的收藏」中，方便反复临摹。',
    ],
    route: RoutePaths.gallery,
  ),
  HelpGuideItem(
    id: 'ebooks-read',
    categoryId: 'ebooks',
    title: '阅读美术书刊',
    subtitle: '美术书刊',
    summary: '联考真题解析、高分范画集、各科教程、美院校考和画室期刊，都可以在线翻阅。',
    steps: [
      '从左侧导航「电子书刊」打开书库，按分类浏览，也可以在顶部搜索框直接搜索书名。',
      '打开书刊查看简介和目录，点击「开始阅读」进入阅读页，左右翻页浏览。',
      '阅读时打开「目录与书签」可以跳到章节，或把当前页加入书签。',
      '阅读进度自动保存，下次在左侧导航「电子书刊」或书刊详情里从上次的页码接着看。',
    ],
    tip: '演示版中的书刊均为画室自制的示例内容。',
    route: RoutePaths.ebooks,
  ),
  HelpGuideItem(
    id: 'toolbox-check',
    categoryId: 'toolbox',
    title: '看画分析：检查自己的作品',
    subtitle: '画室工具箱',
    summary: '拍下作品或选一张范画，用 11 个看画工具从明暗、色彩、结构几个角度找问题。',
    steps: [
      '在首页点击「工具」，在「看画分析」中选择工具，拍照、从相册导入或使用示例画作。',
      '看明暗：「明度检查」去色并分色阶，「眯眼模糊」去掉细节只看大的形和色块。',
      '看色彩：「色块简化」归纳色块分布，「冷暖分布」标出冷暖区域，「取色与色卡」吸取颜色并生成配色。',
      '看造型：「镜像翻转」「轮廓线稿」「比例测量」「透视辅助」「头像比例」检查形体、比例与透视，「构图网格」检查主体位置。',
    ],
    tip: '拍摄时尽量正对画面、光线均匀、避免反光，检查结果会更准确。',
    route: RoutePaths.artToolbox,
  ),
  HelpGuideItem(
    id: 'toolbox-practice',
    categoryId: 'toolbox',
    title: '练习训练：速写计时与基本功',
    subtitle: '画室工具箱',
    summary: '按考试节奏做限时速写，再用小练习巩固人体比例和明度判断。',
    steps: [
      '在「练习训练」中选择「速写计时练习」，设置每张时长、张数和参考图，例如 2 分钟动态或 10 分钟慢写。',
      '开始后时间到会自动换下一张，结束时显示按时完成的张数和平均每张用时。',
      '「人体比例参考」按站、坐、蹲等姿态展示以头长为单位的比例；「明度排序训练」把打乱的灰色块从暗到亮排好。',
    ],
    route: RoutePaths.artToolbox,
  ),
  HelpGuideItem(
    id: 'toolbox-exam',
    categoryId: 'toolbox',
    title: '备考助手：倒计时、综合分与物品清单',
    subtitle: '画室工具箱',
    summary: '集中查看考试日程，估算综合分，考前逐项检查要带的证件和画具。',
    steps: [
      '「考试倒计时」显示距离联考、校考的天数，点一行可以修改考试名称和日期。',
      '「综合分计算器」选择省份，输入文化课和专业成绩，查看计算公式和过程。',
      '「考场物品清单」逐项勾选证件和画具，可以添加自己的物品，勾选状态保存在本机。',
    ],
    tip: '默认考试日期仅为示例，请以准考证和招生简章为准；综合分以当年省教育考试院公布的规则为准。',
    route: RoutePaths.artToolbox,
  ),
  HelpGuideItem(
    id: 'video-course',
    categoryId: 'video',
    title: '观看专项课程',
    subtitle: '视频中心',
    summary: '视频中心提供排线、起形、铺色、速写动态等专项课程和老师示范。',
    steps: [
      '点击左侧导航「视频中心」，按分类选择课程。',
      '播放时可以调整倍速、拖动进度，或全屏观看示范细节。',
      '喜欢的课程可以收藏，之后在「我的收藏」中继续学习。',
    ],
    route: RoutePaths.videoTutorial,
  ),
  HelpGuideItem(
    id: 'campus-daily',
    categoryId: 'campus',
    title: '课表、考勤与宿舍',
    subtitle: '智慧校园',
    summary: '智慧校园集中展示课表、考勤签到、宿舍等画室日常信息。',
    steps: [
      '点击左侧导航「智慧校园」，首页显示今天的课程安排。',
      '在考勤中查看自己的签到记录，异常记录可以联系班主任处理。',
      '住校学生可以查看宿舍和床位信息，宿管老师在宿管端完成查寝。',
    ],
    tip: '不同身份看到的智慧校园首页不同，班主任和管理员还可以查看班级与校区的统计数据。',
    route: RoutePaths.smartCampus,
  ),
  HelpGuideItem(
    id: 'campus-circle',
    categoryId: 'campus',
    title: '班级群聊与校圈',
    subtitle: '智慧校园',
    summary: '班级群聊用于接收通知和交流，校圈用来分享作品、写生日记和画室日常。',
    steps: [
      '在「智慧校园」进入班级群聊，查看老师发布的通知并参与讨论。',
      '在首页点击「校圈」，可以在「卡片」和「大图」两种浏览方式之间切换。',
      '点击页头的「发布动态」分享图片或视频，还可以点赞、评论和收藏。',
    ],
    route: RoutePaths.circle,
  ),
  HelpGuideItem(
    id: 'ai-ask',
    categoryId: 'ai',
    title: '向小美同学提问',
    subtitle: '小美同学',
    summary: '小美同学是美术答疑助手，可以回答素描、色彩、速写和备考安排等美术常识问题。',
    steps: [
      '点击左侧导航「小美同学」，选择推荐问题或直接输入你的问题。',
      '可以选「小美 · 标准」或「小美 · 专业」：专业档会先思考再回答，更有条理，消耗的算力也多一些。',
      '不想打字时按住麦克风说话，松开后文字会填进输入框，确认后再发送。',
      '历史对话保存在左侧列表中，可以随时继续追问或删除。',
    ],
    tip: '回答由模型生成，仅供学习参考，作品评价请以任课老师的意见为准。',
    route: RoutePaths.personalAi,
  ),
  HelpGuideItem(
    id: 'ai-image',
    categoryId: 'ai',
    title: '长按图片问小美',
    subtitle: '小美同学',
    summary: '在一张画上按住不放，就能针对这张图向小美同学提问。',
    steps: [
      '在素材中心、作品、电子书刊等页面的图片上按住约半秒，右侧会打开「问小美」；全屏看图时也可以点顶栏的「问小美」。',
      '点「技法解读」「加强点」等快捷问题，或者自己输入、按住麦克风说出问题。',
      '想接着聊，点「在小美同学中继续」，这次对话会出现在小美同学的历史列表里。',
    ],
    tip: '看图提问消耗的算力比文字提问多，数量显示在回答下方；头像、证件照等图片不能提问。',
    route: RoutePaths.gallery,
  ),
  HelpGuideItem(
    id: 'ai-credits',
    categoryId: 'ai',
    title: '算力与兑换码',
    subtitle: '小美同学',
    summary: '向小美同学提问会消耗算力，顶栏可以随时看到余额。',
    steps: [
      '点顶栏的「算力」打开「我的算力」，查看余额和最近的记录。',
      '在「我的算力」里输入画室发放的兑换码，算力马上到账。',
      '标准提问、专业提问和看图提问消耗的算力不同，具体数量见「我的算力」里的消耗说明。',
    ],
    tip: '回答没有生成成功时，算力会自动退回。',
  ),
  HelpGuideItem(
    id: 'ai-tips',
    categoryId: 'ai',
    title: '把问题问具体',
    subtitle: '小美同学',
    summary: '说明科目、题材和遇到的困难，小美同学的回答会更贴近你的问题。',
    steps: [
      '写明科目和题材，例如「色彩静物里白色衬布的暗部怎么画」。',
      '补充当前遇到的困难，例如「画面总是发灰」「结构总是画歪」。',
      '想请老师看作品时，把作品上传到「作品档案」，由任课老师点评。',
    ],
    route: RoutePaths.personalAi,
  ),
  HelpGuideItem(
    id: 'notes-write',
    categoryId: 'notes',
    title: '记录手写笔记',
    subtitle: '我的笔记',
    summary: '用手写笔记记录老师讲评的要点、构图小稿和自己的改进方法，方便考前复习。',
    steps: [
      '在个人中心点击「我的笔记」，先新建一个笔记分类，例如「素描讲评」。',
      '新建笔记时选择白纸或网格纸样式，用手指或触控笔直接书写、画草图。',
      '书写时可以撤销、清空或放大画布，完成后点击保存；笔记支持重命名和删除。',
    ],
    route: RoutePaths.myNotes,
  ),
  HelpGuideItem(
    id: 'notes-collection',
    categoryId: 'notes',
    title: '管理我的收藏',
    subtitle: '我的收藏',
    summary: '范画、视频、资讯和书刊都可以收藏，统一在「我的收藏」中查看。',
    steps: [
      '在范画库、视频中心、资讯或美术书刊页面点击收藏按钮。',
      '在个人中心点击「我的收藏」，按全部、范画、视频、资讯、书刊分类查看。',
      '再次点击收藏按钮即可取消收藏。',
    ],
    route: RoutePaths.myCollection,
  ),
];
