import '../../features/admissions/ui/admissions_page.dart';
import '../../features/learning_issues/ui/learning_issues_page.dart';
import '../../features/creative_hub/ui/learning_topics_page.dart';
import '../../features/creative_hub/ui/marketplace_page.dart';
import 'package:flutter/material.dart';

import '../../features/ai_chat/ui/ai_chat_page.dart';
import '../../features/art_toolbox/ui/art_toolbox_page.dart';
import '../../features/ebooks/ui/ebooks_page.dart';
import '../../features/artworks/ui/artworks_page.dart';
import '../../features/artworks/ui/excellent_artworks_page.dart';
import '../../features/artworks/ui/lead_reviews_page.dart';
import '../../features/auth/ui/forget_password_page.dart';
import '../../features/auth/ui/login_page.dart';
import '../../features/auth/ui/register_page.dart';
import '../../features/common/ui/legacy_placeholder_content.dart';
import '../../features/common/ui/terms_page.dart';
import '../../features/courseware/ui/courseware_page.dart';
import '../../features/circle/ui/circle_page.dart';
import '../../features/design_system/design_system_page.dart';
import '../../features/home/ui/home_page.dart';
import '../../features/help_guide/ui/help_guide_page.dart';
import '../../features/my_collection/ui/my_collection_page.dart'
    as my_collection;
import '../../features/my_notes/ui/my_notes_page.dart' as my_notes;
import '../../features/consultation/ui/consultation_detail_page.dart';
import '../../features/consultation/ui/consultation_page.dart';
import '../../features/personal_center/ui/info_page.dart';
import '../../features/personal_center/ui/my_qr_code_page.dart';
import '../../features/personal_center/ui/personal_center_page.dart';
import '../../features/quiz_practice/ui/quiz_practice_page.dart';
import '../../features/quiz_practice/ui/quiz_session_page.dart';
import '../../features/school/ui/school_courseware_page.dart';
import '../../features/school/ui/school_quiz_practice_page.dart';
import '../../features/school/ui/school_video_tutorial_page.dart';
import '../../features/school_website/ui/school_website_page.dart';
import '../../features/shell/ui/shell_scaffold.dart';
import '../../features/feedback/ui/app_feedback_page.dart';
import '../../features/gallery/ui/gallery_page.dart';
import '../../features/smart_campus/ui/smart_campus_page.dart';
import '../../features/study_center/ui/study_center_page.dart';
import '../../features/teaching_overview/ui/teaching_overview_page.dart';
import '../../features/today/ui/today_page.dart';
import '../../features/video_tutorial/ui/video_tutorial_page.dart';
import 'route_paths.dart';

class AppRouter {
  static Route<dynamic> forSession(
    RouteSettings settings, {
    required bool signedIn,
  }) {
    final path = Uri.tryParse(settings.name ?? '')?.path ?? '';
    if (!signedIn && !_isPublicRoute(path)) {
      return onGenerateRoute(const RouteSettings(name: RoutePaths.login));
    }
    return onGenerateRoute(settings);
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final incoming = Uri.tryParse(settings.name ?? '');
    if (incoming?.path == RoutePaths.marketplace && incoming!.hasQuery) {
      settings = RouteSettings(
        name: RoutePaths.marketplace,
        arguments: {
          ...incoming.queryParameters,
          if (settings.arguments is Map)
            ...Map<String, dynamic>.from(settings.arguments as Map),
        },
      );
    }
    final routeName = settings.name ?? RoutePaths.home;

    if (_isPublicRoute(routeName)) {
      return _buildPublicRoute(routeName, settings);
    }

    return _buildProtectedRoute(
      ShellScaffold(
        currentRoute: routeName,
        child: _buildProtectedContent(routeName, settings.arguments),
      ),
      settings,
    );
  }

  /// 登录 / 注册 / 找回密码等无需登录态的认证页。
  static bool isAuthRoute(String routeName) {
    return routeName == RoutePaths.login ||
        routeName == RoutePaths.register ||
        routeName == RoutePaths.forget;
  }

  static bool _isPublicRoute(String routeName) {
    return isAuthRoute(routeName) || routeName == RoutePaths.xieyi2;
  }

  static Route<dynamic> _buildPublicRoute(
    String routeName,
    RouteSettings settings,
  ) {
    switch (routeName) {
      case RoutePaths.login:
        return _buildRoute(const LoginPage(), settings);
      case RoutePaths.register:
        return _buildRoute(const RegisterPage(), settings);
      case RoutePaths.forget:
        return _buildRoute(const ForgetPasswordPage(), settings);
      case RoutePaths.xieyi2:
        return _buildRoute(const TermsPage(), settings);
      default:
        return _buildRoute(const LoginPage(), settings);
    }
  }

  static Widget _buildProtectedContent(String routeName, Object? arguments) {
    switch (routeName) {
      case RoutePaths.home:
        return const HomePage();
      case RoutePaths.today:
        return const TodayPage();
      case RoutePaths.personalAi:
        final args = arguments is Map ? arguments : const <String, dynamic>{};
        return AiChatPage(sessionId: args['sessionId']?.toString());
      case RoutePaths.studyCenter:
        return const StudyCenterPage();
      case RoutePaths.artworks:
        return const ArtworksPage();
      case RoutePaths.excellentArtworks:
        return const ExcellentArtworksPage();
      case RoutePaths.leadReviews:
        return const LeadReviewsPage();
      case RoutePaths.teachingOverview:
        return const TeachingReportPage();
      case RoutePaths.gallery:
        return const GalleryPage();
      case RoutePaths.artToolbox:
        return const ArtToolboxPage();
      case RoutePaths.microLessons:
        return const LearningTopicsPage();
      case RoutePaths.marketplace:
        return const MarketplacePage();
      case RoutePaths.admissions:
        return const AdmissionsPage();
      case RoutePaths.learningIssues:
        return const LearningIssuesPage();
      case RoutePaths.ebooks:
        return const EbooksPage();
      case RoutePaths.school:
        return const SchoolCoursewareV2Page();
      case RoutePaths.circle:
        // 独立路由入口（首页 / 侧栏）：返回时 pop 回发起页面。
        // 智慧校园内部入口不走此路由，而是直接嵌入 CirclePage 并由
        // SmartCampusController.backToDashboard() 处理返回。
        return const CirclePage();
      case RoutePaths.courseware:
        return const MyCloudDrivePage();
      case RoutePaths.videoTutorial:
        return const VideoTutorialV2Page();
      case RoutePaths.smartCampus:
        return const SmartCampusPage();
      case RoutePaths.schoolWebsite:
        return const SchoolWebsitePage();
      case RoutePaths.myNotes:
        return const my_notes.MyNotesPage();
      case RoutePaths.myCollection:
        return const my_collection.MyCollectionPage();
      case RoutePaths.personalCenter:
        return const PersonalCenterPage();
      case RoutePaths.info:
        return const InfoPage();
      case RoutePaths.xieyi:
        return Builder(
          builder: (context) => TermsContent(
            onBack: () {
              final navigator = Navigator.of(context);
              if (navigator.canPop()) {
                navigator.pop();
              } else {
                navigator.pushReplacementNamed(RoutePaths.personalCenter);
              }
            },
          ),
        );
      case RoutePaths.qrcode:
        return const MyQrCodePage();
      case RoutePaths.fankui:
      case RoutePaths.helpFeedback:
        return const AppFeedbackPage();
      case RoutePaths.helpGuide:
        return const HelpGuidePage();
      case RoutePaths.designSystem:
        return const DesignSystemPage();
      case RoutePaths.mock:
        return const StudyCenterPage();
      case RoutePaths.camp:
        return const QuizPracticePage();
      // 校园专属刷题 / 视频页（独立于公开资料，后续接入校园接口）。
      case RoutePaths.schoolCamp:
        return const SchoolQuizPracticePage();
      case RoutePaths.schoolVideo:
        return const SchoolVideoTutorialPage();
      // 刷题三级页：做题界面，由 /camp 入口跳入。
      case RoutePaths.campAnswer:
        return const QuizSessionPage();
      // 1.0 的 camp_over 路由：进入即弹出完成统计弹窗。
      case RoutePaths.campOver:
        return const QuizSessionPage(openCompletion: true);
      case RoutePaths.consultation:
        return const ConsultationPage();
      case RoutePaths.consultationDetail:
        return const ConsultationDetailPage();
      default:
        return LegacyPlaceholderContent(
          routeName: routeName,
          title: _legacyPageTitle(routeName),
        );
    }
  }

  static MaterialPageRoute<dynamic> _buildRoute(
    Widget page,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(builder: (_) => page, settings: settings);
  }

  static PageRouteBuilder<dynamic> _buildProtectedRoute(
    Widget page,
    RouteSettings settings,
  ) {
    return PageRouteBuilder<dynamic>(
      settings: settings,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      opaque: true,
      pageBuilder: (context, animation, secondaryAnimation) => ColoredBox(
        // 与外壳底色一致，换页瞬间也不要露出 Web 画布的未初始化色。
        color: const Color(0xFFEFF3FC),
        child: page,
      ),
    );
  }

  static String _legacyPageTitle(String routeName) {
    const legacyRoutes = <String, String>{
      RoutePaths.smartCampusSignRecords: '签到记录',
      RoutePaths.smartCampusSignApprovals: '签到审批',
      RoutePaths.noteBg: '笔记背景',
      RoutePaths.detail: '课件详情',
      RoutePaths.detail2: '课件详情',
      RoutePaths.chat: '班级聊天',
      RoutePaths.noteDetail: '笔记详情',
      RoutePaths.verifie: '实名认证',
      RoutePaths.set: '设置',
      RoutePaths.email: '邮箱绑定',
    };
    return legacyRoutes[routeName] ?? '该功能';
  }
}
