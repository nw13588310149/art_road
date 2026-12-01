enum SmartCampusRole {
  student,
  teacher,
  headTeacher,
  dormManager,
  admin,
  principal,
}

enum SmartCampusMainView {
  dashboard,
  principalMailbox,
  myClass,
  mySchedule,
  classWorkbench,
  checkIn,
  myHomework,
  myGrades,
  groupChat,
  schoolCircle,
  leaveManagement,
  leaveApproval,
  myTeacherLeave,
  dormCheck,
  dormDynamic,
  dormHistory,
  // 宿管端「按宿舍查寝」：banner + 日期 + 4 张统计卡 + 每个宿舍 1 张卡
  // （房号 + 一键打卡 + 学生格子）+ 底部最近查寝历史。
  dormCheckByRoom,
  // 宿管端「打卡管理」：banner + 大圆形上/下班打卡按钮 + 责任区/定位状态 +
  // 「我的打卡记录」2 列卡片网格（紫白渐变 + 状态徽章 + 打卡时间/位置）。
  dormCheckInManagement,
  dormMakeupAudit,
  homeSchool,
  classAttendance,
  studentRoster,
  homeworkReview,
  examReview,
  studentManagement,
  teacherManagement,
  classManagement,
  scheduleManagement,
  dormLeaveApproval,
  faceLibrary,
  notificationManagement,
  signManagement,
  // 管理端「加入申请」：审批申请加入本校的学生。
  joinRequests,
  // 管理端「宿舍管理」：楼栋 / 房间 / 床位 / 分床位 / 批量建房。
  dormManagement,
}

enum TeacherScheduleMode { view, edit }

/// 任课老师首页「今日课表 / 当前课程」点击进入授课课表页时的定位目标。
class TeacherScheduleFocusTarget {
  const TeacherScheduleFocusTarget({
    required this.courseDate,
    required this.lineNum,
  });

  final DateTime courseDate;
  final int lineNum;
}

/// 宿管首页待办点击「补卡 / 查寝」进入查寝动态页时的初始 tab。
enum TeacherDormDynamicInitialTab { classRoster, punchAudit }

enum PrincipalMailboxMessageType { report, suggestion, other }

extension SmartCampusRoleX on SmartCampusRole {
  String get label {
    switch (this) {
      case SmartCampusRole.student:
        return '学生端';
      case SmartCampusRole.teacher:
        return '任课老师';
      case SmartCampusRole.headTeacher:
        return '班主任';
      case SmartCampusRole.dormManager:
        return '宿管';
      case SmartCampusRole.admin:
        return '教务老师';
      case SmartCampusRole.principal:
        return '校长';
    }
  }

  String get shortLabel {
    switch (this) {
      case SmartCampusRole.student:
        return '学生';
      case SmartCampusRole.teacher:
        return '任课';
      case SmartCampusRole.headTeacher:
        return '班主任';
      case SmartCampusRole.dormManager:
        return '宿管';
      case SmartCampusRole.admin:
        return '教务';
      case SmartCampusRole.principal:
        return '校长';
    }
  }

  /// 校长端暂时复用管理员控制台页面与子路由。
  bool get usesAdminConsole =>
      this == SmartCampusRole.admin || this == SmartCampusRole.principal;
}

/// 把后端 `myInfo` 接口返回的 `role` / `identity` 字段映射到智慧校园
/// 当前支持的五种身份。`role` 为英文标识符（优先级更高），`identity`
/// 为中文身份名（用作兜底）。
///
/// 已知后端取值示例：
/// - role: `student` / `teacher` / `headTeacher` / `head_teacher` /
///   `class_teacher` / `dorm` / `dormManager` / `admin` / `principal` 等
/// - identity: 「学生 / 老师 / 班主任 / 宿管 / 教务老师 / 校长」等
SmartCampusRole mapBackendRoleToCampus(String role, [String identity = '']) {
  final r = role.trim().toLowerCase();
  // 1. 通过 role 标识符精确匹配（去掉下划线/连字符方便对齐）
  final normalized = r.replaceAll(RegExp(r'[_\-]'), '');
  switch (normalized) {
    case 'student':
    case 'stu':
    case 'pupil':
      return SmartCampusRole.student;
    case 'headteacher':
    case 'classteacher':
    case 'classmaster':
    case 'banzhuren':
      return SmartCampusRole.headTeacher;
    case 'teacher':
    case 'subjectteacher':
    case 'instructor':
      return SmartCampusRole.teacher;
    case 'dormmanager':
    case 'dorm':
    case 'dormitory':
    case 'sushe':
      return SmartCampusRole.dormManager;
    case 'admin':
    case 'administrator':
    case 'manager':
    case 'super':
    case 'superadmin':
    case 'schooladmin':
      return SmartCampusRole.admin;
    case 'principal':
    case 'headmaster':
      return SmartCampusRole.principal;
  }

  // 2. 中文 identity 兜底（注意：班主任要先于「老师」，校长/教务要分开识别）
  if (identity.contains('班主任')) {
    return SmartCampusRole.headTeacher;
  }
  if (identity.contains('校长')) {
    return SmartCampusRole.principal;
  }
  if (identity.contains('教务老师') ||
      identity.contains('管理员') ||
      identity.contains('管理')) {
    return SmartCampusRole.admin;
  }
  if (identity.contains('宿管') || identity.contains('宿舍')) {
    return SmartCampusRole.dormManager;
  }
  if (identity.contains('老师') || identity.contains('教师')) {
    return SmartCampusRole.teacher;
  }
  if (identity.contains('学生') || identity.contains('同学')) {
    return SmartCampusRole.student;
  }

  // 3. 兜底：未识别身份按学生处理（功能最完整、最安全的视图）
  return SmartCampusRole.student;
}

extension PrincipalMailboxMessageTypeX on PrincipalMailboxMessageType {
  String get label {
    switch (this) {
      case PrincipalMailboxMessageType.report:
        return '举报';
      case PrincipalMailboxMessageType.suggestion:
        return '建议';
      case PrincipalMailboxMessageType.other:
        return '其他';
    }
  }
}

class SmartCampusState {
  const SmartCampusState({
    this.selectedRole = SmartCampusRole.student,
    this.hasUserSelectedRole = false,
    this.identityResolved = false,
    this.mainView = SmartCampusMainView.dashboard,
    this.returnMainView,
    this.selectedMailboxMessageType = PrincipalMailboxMessageType.suggestion,
    this.isMailboxAnonymous = true,
    this.teacherScheduleMode = TeacherScheduleMode.view,
    this.teacherScheduleFocus,
    this.teacherDormDynamicInitialTab,
    this.availableRoles = const [
      SmartCampusRole.student,
      SmartCampusRole.teacher,
      SmartCampusRole.headTeacher,
      SmartCampusRole.dormManager,
      SmartCampusRole.admin,
      SmartCampusRole.principal,
    ],
    this.dashboardRefreshEpoch = 0,
  });

  final SmartCampusRole selectedRole;

  /// 用户是否手动通过 `selectRole` 切换过身份。
  ///
  /// - `false`：仅由后端 `applyBackendRole` 推下来的自动值。管理员重新进入
  ///   智慧校园时，每次都根据后端 `mapped` 角色（即 admin）作为默认视图。
  /// - `true`：用户已经在 dashboard 上选过身份（例如 admin 切到「班主任」）。
  ///   这之后 `applyBackendRole` 不会再覆盖 `selectedRole`，避免进入「班级
  ///   工作台 / 学生名册 / 作品批改 / 考评管理」等子页再返回时被打回默认。
  final bool hasUserSelectedRole;

  /// 当前登录态下的身份是否已判定完毕（`myInfo` 映射 + 必要时
  /// `teacherRole` 接口）。为 `false` 时智慧校园入口页应显示 loading，
  /// 子 dashboard 不得提前发起业务接口。
  final bool identityResolved;
  final SmartCampusMainView mainView;

  /// 子页返回目标：从「班级工作台」等中间页进入子路由时记录来源，
  /// `backToDashboard()` 优先回到此处而非 dashboard。
  final SmartCampusMainView? returnMainView;

  final PrincipalMailboxMessageType selectedMailboxMessageType;
  final bool isMailboxAnonymous;
  final TeacherScheduleMode teacherScheduleMode;

  /// 进入 [SmartCampusMainView.mySchedule] 后滚动定位到指定日期 / 节次；
  /// 定位完成后由 controller 清空。
  final TeacherScheduleFocusTarget? teacherScheduleFocus;

  /// 进入 [SmartCampusMainView.dormDynamic] 后切换到指定 tab；
  /// 应用完成后由 controller 清空。
  final TeacherDormDynamicInitialTab? teacherDormDynamicInitialTab;

  final List<SmartCampusRole> availableRoles;

  /// 从子页返回 dashboard 时递增；各端首页监听此值以重新拉取角标 / 统计。
  final int dashboardRefreshEpoch;

  SmartCampusState copyWith({
    SmartCampusRole? selectedRole,
    bool? hasUserSelectedRole,
    bool? identityResolved,
    SmartCampusMainView? mainView,
    SmartCampusMainView? returnMainView,
    bool clearReturnMainView = false,
    PrincipalMailboxMessageType? selectedMailboxMessageType,
    bool? isMailboxAnonymous,
    TeacherScheduleMode? teacherScheduleMode,
    TeacherScheduleFocusTarget? teacherScheduleFocus,
    bool clearTeacherScheduleFocus = false,
    TeacherDormDynamicInitialTab? teacherDormDynamicInitialTab,
    bool clearTeacherDormDynamicInitialTab = false,
    List<SmartCampusRole>? availableRoles,
    int? dashboardRefreshEpoch,
  }) {
    return SmartCampusState(
      selectedRole: selectedRole ?? this.selectedRole,
      hasUserSelectedRole: hasUserSelectedRole ?? this.hasUserSelectedRole,
      identityResolved: identityResolved ?? this.identityResolved,
      mainView: mainView ?? this.mainView,
      returnMainView: clearReturnMainView
          ? null
          : (returnMainView ?? this.returnMainView),
      selectedMailboxMessageType:
          selectedMailboxMessageType ?? this.selectedMailboxMessageType,
      isMailboxAnonymous: isMailboxAnonymous ?? this.isMailboxAnonymous,
      teacherScheduleMode: teacherScheduleMode ?? this.teacherScheduleMode,
      teacherScheduleFocus: clearTeacherScheduleFocus
          ? null
          : (teacherScheduleFocus ?? this.teacherScheduleFocus),
      teacherDormDynamicInitialTab: clearTeacherDormDynamicInitialTab
          ? null
          : (teacherDormDynamicInitialTab ?? this.teacherDormDynamicInitialTab),
      availableRoles: availableRoles ?? this.availableRoles,
      dashboardRefreshEpoch:
          dashboardRefreshEpoch ?? this.dashboardRefreshEpoch,
    );
  }
}
