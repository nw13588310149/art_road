import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/network/chat_socket_service.dart';
import '../../../core/network/snowflake_id.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/storage/app_storage.dart';
import '../data/shell_repository.dart';
import '../../smart_campus/state/smart_campus_controller.dart';
import '../../ai_chat/state/ai_chat_controller.dart';
import 'school_binding_controller.dart';
import 'shell_state.dart';

final shellControllerProvider =
    StateNotifierProvider<ShellController, ShellState>((ref) {
      final repository = ref.watch(shellRepositoryProvider);
      final storage = ref.watch(appStorageProvider);
      final controller = ShellController(
        repository: repository,
        storage: storage,
        ref: ref,
      );
      return controller;
    });

class ShellController extends StateNotifier<ShellState> {
  ShellController({
    required ShellRepository repository,
    required AppStorage storage,
    required Ref ref,
  }) : _repository = repository,
       _storage = storage,
       _ref = ref,
       super(createInitialShellState(storage)) {
    _init();
  }

  final ShellRepository _repository;
  final AppStorage _storage;
  final Ref _ref;
  String? _profileSession;

  /// Only expose the myInfo account ID for the session that loaded it.
  String get authenticatedUserId =>
      _profileSession == _storage.token ? state.user.id : '';

  Timer? _logoTimer;
  Timer? _noticeTimer;

  /// 为 true 时即使已登录也不启动定时器（认证页 / 登出后）。
  bool _pollingPaused = false;

  /// 应用退到后台（`AppLifecycleState.paused`）期间不轮询。
  bool _backgrounded = false;

  Future<void>? _userAndSchoolInFlight;
  String? _userAndSchoolSession;

  /// myInfo 失败后的快速重试间隔；用完后交给 30 秒轮询和网络恢复时的刷新。
  static const identityRetryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];
  Timer? _identityRetryTimer;
  int _identityRetryAttempt = 0;

  /// 轮询回包和当前一致时不通知监听者，外壳和各页面不随 30 秒轮询重建。
  @override
  bool updateShouldNotify(ShellState old, ShellState current) =>
      old != current;

  List<String> _cachedProvinces = const <String>[];

  void toggleCollapse() {
    state = state.copyWith(collapsed: !state.collapsed);
  }

  void toggleFloatingMenu() {
    state = state.copyWith(showFloatingMenu: !state.showFloatingMenu);
  }

  void closeFloatingMenu() {
    state = state.copyWith(showFloatingMenu: false);
  }

  /// [notifyServer] 为 false 时只清本地会话：后端已作废令牌（如改密成功），
  /// 再调退出接口只会回 401，触发全局「账号未登录」提示。
  Future<void> logout({bool notifyServer = true}) async {
    final session = _storage.token;
    if (notifyServer) {
      try {
        await _repository.logout();
      } catch (_) {
        // 网络失败时仍必须清本地会话，否则顶栏退出无法回到登录页。
      }
    }
    if (!mounted || _storage.token != session) return;
    // 主动断开全局 WS（不再自动重连），并在下次登录成功后由 AuthController
    // 触发 reconnect 重新握手。否则旧 token 的 WS 会持续在后台尝试重连，
    // 不仅浪费连接，还可能让后端误把已登出用户当作在线状态。
    _ref.read(chatSocketServiceProvider).disconnect();
    // 清空本地用户态，特别是 vipExpireDate。否则下一次登录瞬间，
    // ShellScaffold 在 myInfo 回包前会先看到上个账号的过期会员信息，
    // 命中 VIP 网关把新用户错误地踢回 /personal-center。
    state = state.copyWith(
      user: const ShellUser(),
      unreadCount: 0,
      noticeItems: const [],
      logoUrl: '',
      isSchoolReady: false,
    );
    // 销毁「绑定学校」轮询单例，下次重新登录时由 ShellScaffold 重新观察
    // 时再创建一个全新实例（带新 token），避免旧 session 的轮询线程或
    // 已经为 true 的 hasSchool 把新账号挡在外面。
    // 走容器作废：这几个 provider 监听外壳，经外壳自己的 ref 作废在调试
    // 构建里会被判成循环依赖而抛错，退出就停在清 token 之前。
    final container = _ref.container;
    container.invalidate(schoolBindingControllerProvider);
    // 智慧校园身份/子页状态常驻内存，登出时必须销毁，避免下一账号
    // 继承上一账号的 availableRoles / selectedRole / mainView。
    container.invalidate(smartCampusControllerProvider);
    // AI 助手历史会话同样常驻内存，登出时必须销毁，避免切换账号后
    // 左侧仍展示上一账号的缓存列表。
    container.invalidate(aiChatControllerProvider);
    _cancelIdentityRetry();
    pausePolling();
    await _storage.clearToken();
  }

  /// 进入登录 / 注册等认证页时调用，停止 myInfo / schoolList / 未读轮询。
  void pausePolling() {
    _pollingPaused = true;
    _stopPollingTimers();
  }

  /// 登录成功或离开认证页后恢复轮询（无 token 时忽略）。
  void resumePolling() {
    if (_storage.token.isEmpty) {
      return;
    }
    _pollingPaused = false;
    _ensurePollingTimersStarted();
  }

  /// 应用退到后台时停掉 myInfo / schoolList / 未读轮询。
  void pauseForBackground() {
    _backgrounded = true;
    _stopPollingTimers();
  }

  /// 回到前台：恢复轮询，并立刻拉一次未读，补上后台期间漏掉的消息。
  void resumeFromBackground() {
    if (!_backgrounded) return;
    _backgrounded = false;
    if (_pollingPaused || _storage.token.isEmpty) return;
    _ensurePollingTimersStarted();
    unawaited(refreshNoticeData());
    if (authenticatedUserId.isEmpty) unawaited(refreshUserAndSchool());
  }

  Future<void> markAllNoticeRead() async {
    final ids = [
      for (final item in state.noticeItems)
        if (!item.read) item.id,
    ];
    if (ids.isEmpty) {
      return;
    }
    final response = await _repository.markRead(ids);
    if (response.code == 0 && mounted) {
      state = state.copyWith(
        unreadCount: 0,
        noticeItems: [
          for (final item in state.noticeItems) item.copyWith(read: true),
        ],
      );
    }
  }

  /// 点开一条消息时标为已读：先改本地状态，接口失败时由下一次轮询纠正。
  Future<void> markNoticeRead(int id) async {
    final index = state.noticeItems.indexWhere((item) => item.id == id);
    if (index < 0 || state.noticeItems[index].read) {
      return;
    }
    state = state.copyWith(
      unreadCount: state.unreadCount > 0 ? state.unreadCount - 1 : 0,
      noticeItems: [
        for (final item in state.noticeItems)
          item.id == id ? item.copyWith(read: true) : item,
      ],
    );
    await _repository.markRead(<int>[id]);
  }

  /// 未读数决定铃铛角标；列表含已读消息（置灰显示），没有未读时也照常拉取。
  Future<void> refreshNoticeData() async {
    final session = _storage.token;
    if (session.isEmpty) {
      return;
    }
    final responses = await Future.wait([
      _repository.getUnreadCount(),
      _repository.getMessageList(),
    ]);
    final countResponse = responses[0];
    final listResponse = responses[1];
    if (countResponse.code != 0 || !mounted || _storage.token != session) {
      return;
    }
    final count = _readUnreadCount(countResponse.data);
    state = state.copyWith(
      unreadCount: count,
      noticeItems: listResponse.code == 0
          ? _parseNoticeList(listResponse.data)
          : state.noticeItems,
    );
    _syncCampusBadge(count);
  }

  /// 同一会话里已有一次 myInfo + schoolList 在路上时直接复用它，登录页、
  /// 外壳初始化、首页和智慧校园同时要数据也只发一轮请求。
  Future<void> refreshUserAndSchool() {
    final session = _storage.token;
    final inFlight = _userAndSchoolInFlight;
    if (inFlight != null && _userAndSchoolSession == session) return inFlight;
    _userAndSchoolSession = session;
    late final Future<void> request;
    request = _loadUserAndSchool().whenComplete(() {
      if (identical(_userAndSchoolInFlight, request)) {
        _userAndSchoolInFlight = null;
      }
    });
    return _userAndSchoolInFlight = request;
  }

  /// 不发请求就能拿到的身份：本会话 myInfo 已回包时取它，否则取上次缓存的身份
  /// （换账号时随身份缓存一起清空）。
  String get knownRole =>
      authenticatedUserId.isNotEmpty ? state.user.role : _storage.role;

  /// 当前会话的身份；myInfo 还没回包时等外壳这一轮（或新发一轮）拿到再返回。
  Future<String> ensureUserRole() async {
    if (authenticatedUserId.isEmpty) {
      await refreshUserAndSchool();
    }
    return mounted ? state.user.role : '';
  }

  /// 外壳这一轮 schoolList 是否已拿到学校；正在请求时等它回包。
  Future<bool> schoolReadyFromProfile() async {
    final inFlight = _userAndSchoolInFlight;
    if (inFlight != null) await inFlight;
    return mounted && state.isSchoolReady;
  }

  Future<void> _loadUserAndSchool() async {
    final session = _storage.token;
    if (session.isEmpty) {
      return;
    }
    // 并行请求用户信息与学校信息，总耗时降为单次 RTT
    final responses = await Future.wait([
      _repository.getMyInfo(),
      _repository.getSchoolInfo(),
    ]);
    if (!mounted || _storage.token != session) return;
    final myInfoResponse = responses[0];
    final schoolResponse = responses[1];

    if (myInfoResponse.code == 0) {
      _cancelIdentityRetry();
    } else if (authenticatedUserId.isEmpty) {
      _scheduleIdentityRetry(session);
    }

    if (myInfoResponse.code == 0) {
      _profileSession = session;
      final userMap = _extractUser(myInfoResponse.data);
      final role = userMap['role']?.toString() ?? '';
      final avatarUrl = userMap['headUrl']?.toString() ?? '';
      final nickname = userMap['nickname']?.toString() ?? '';
      state = state.copyWith(
        user: ShellUser(
          id: userMap['id']?.toString() ?? '',
          nickname: nickname,
          realname: userMap['realname']?.toString() ?? '',
          avatarUrl: avatarUrl,
          province: userMap['province']?.toString() ?? '',
          role: role,
          identity: userMap['identity']?.toString() ?? '',
          gender: userMap['gender']?.toString() ?? '',
          primary: userMap['primary']?.toString() ?? '',
          secondary: userMap['secondary']?.toString() ?? '',
          school: userMap['school']?.toString() ?? '',
          targetSchool: userMap['targetSchool']?.toString() ?? '',
          groupLeaderSubjects: _parseGroupLeaderSubjects(
            userMap['groupLeader'],
          ),
          vipExpireDate: _parseVipExpireDate(userMap['vipExpireDate']),
        ),
        navItems: buildDefaultNavItems(
          schoolCoursewareEnabled: state.schoolCoursewareEnabled,
          isStaff: isStaffRole(role),
          role: role,
        ),
      );
      // 持久化头像与昵称，供下次启动/重新登录时在 API 回包前立刻渲染。
      unawaited(_storage.saveAvatarUrl(avatarUrl));
      unawaited(_storage.saveNickname(nickname));
      unawaited(_storage.saveRole(role));
    }

    if (schoolResponse.code == 0) {
      // v2 接口返回的是学校列表，旧版接口返回单 Map；两种结构都兜住，
      // 取首项作为「当前学校」用于顶部 logo 与导航开关判定。
      final data = _firstSchool(schoolResponse.data);
      final rawId = data['id'];
      final schoolId = rawId is String
          ? rawId.trim()
          : (readSnowflakeId(rawId) ?? rawId?.toString() ?? '');
      if (schoolId.isNotEmpty && schoolId != '0') {
        await _storage.saveSchoolId(schoolId);
      }
      if (!mounted || _storage.token != session) return;
      if (data.isNotEmpty) {
        final logo = _readSchoolLogo(data);
        final schoolName = data['name']?.toString().trim() ?? '';
        final switchFlag = data['coursewareSwitch'];
        final schoolCoursewareEnabled = switchFlag == true || switchFlag == 1;
        state = state.copyWith(
          logoUrl: logo,
          schoolName: schoolName,
          schoolCoursewareEnabled: schoolCoursewareEnabled,
          isSchoolReady: true,
          navItems: buildDefaultNavItems(
            schoolCoursewareEnabled: schoolCoursewareEnabled,
            isStaff: isStaffRole(state.user.role),
            role: state.user.role,
          ),
        );
        _syncCampusBadge(state.unreadCount);
      } else {
        state = state.copyWith(isSchoolReady: false);
      }
    } else {
      state = state.copyWith(isSchoolReady: false);
    }
  }

  /// 把 v2 `schoolList` 响应（List）或旧版 `mySchool` 响应（Map）规整成
  /// 同一种形态：当前学校信息的 Map（找不到时返回空 Map）。
  /// 解析 schoolList 首条学校记录中的 logo 字段（兼容多种命名）。
  String _readSchoolLogo(Map<String, dynamic> data) {
    for (final key in ['logo', 'logoUrl', 'schoolLogo', 'school_logo']) {
      final value = data[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) {
        return value;
      }
    }
    return '';
  }

  Map<String, dynamic> _firstSchool(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is List && data.isNotEmpty) {
      final first = data.first;
      if (first is Map<String, dynamic>) {
        return first;
      }
      if (first is Map) {
        return first.map((k, v) => MapEntry(k.toString(), v));
      }
    }
    return const <String, dynamic>{};
  }

  /// 拉取省份列表（懒加载缓存），与 1.0 `getCity` 行为一致。
  /// 失败时 [error] 为接口返回的 msg。
  Future<({List<String> provinces, String? error})> loadProvinces() async {
    if (_cachedProvinces.isNotEmpty) {
      return (provinces: _cachedProvinces, error: null);
    }
    final response = await _repository.provinceCityList();
    if (response.code != 0) {
      return (provinces: const <String>[], error: response.displayMsg);
    }
    final raw = response.data;
    if (raw is! List<dynamic>) {
      return (provinces: const <String>[], error: response.displayMsg);
    }
    final names = <String>[];
    for (final item in raw) {
      if (item is Map) {
        final name = item['name']?.toString();
        if (name != null && name.isNotEmpty) {
          names.add(name);
        }
      }
    }
    _cachedProvinces = names;
    return (provinces: names, error: null);
  }

  /// 切换所在地区；成功返回 null，失败返回错误信息。
  /// 与 1.0 `TopNav.vue` 中的 `onConfirmRegion` 一致：
  /// 调用 `editMyInfo({province})` 后立即刷新当前用户信息。
  Future<String?> updateProvince(String province) async {
    final response = await _repository.updateProvince(province);
    if (response.code != 0) {
      return response.displayMsg;
    }
    // 改完地区要拿改后的资料，不复用改之前已经发出的那一轮。
    await _loadUserAndSchool();
    return null;
  }

  /// 将 `/myInfo` 用户资料回写到 shell 顶栏（头像 / 昵称等），避免资料页
  /// 编辑后顶栏仍显示旧值，需等待 30s 轮询才刷新。
  void applyUserProfile(Map<String, dynamic> userMap) {
    if (userMap.isEmpty) {
      return;
    }
    final avatarUrl = userMap['headUrl']?.toString() ?? state.user.avatarUrl;
    final nickname = userMap['nickname']?.toString() ?? state.user.nickname;
    state = state.copyWith(
      user: state.user.copyWith(
        nickname: nickname,
        realname: userMap['realname']?.toString() ?? state.user.realname,
        avatarUrl: avatarUrl,
        province: userMap['province']?.toString() ?? state.user.province,
        gender: userMap['gender']?.toString() ?? state.user.gender,
        primary: userMap['primary']?.toString() ?? state.user.primary,
        secondary: userMap['secondary']?.toString() ?? state.user.secondary,
        school: userMap['school']?.toString() ?? state.user.school,
        targetSchool:
            userMap['targetSchool']?.toString() ?? state.user.targetSchool,
      ),
    );
    unawaited(_storage.saveAvatarUrl(avatarUrl));
    unawaited(_storage.saveNickname(nickname));
  }

  /// 本会话还没拿到身份时按 [identityRetryDelays] 自动再取一次 myInfo，
  /// 依赖身份的页面（作品、学情）不用等人点「重试」。
  void _scheduleIdentityRetry(String session) {
    if (_identityRetryTimer != null ||
        _identityRetryAttempt >= identityRetryDelays.length) {
      return;
    }
    final delay = identityRetryDelays[_identityRetryAttempt++];
    _identityRetryTimer = Timer(delay, () {
      _identityRetryTimer = null;
      if (!mounted || _pollingPaused || _storage.token != session) return;
      unawaited(refreshUserAndSchool());
    });
  }

  void _cancelIdentityRetry() {
    _identityRetryTimer?.cancel();
    _identityRetryTimer = null;
    _identityRetryAttempt = 0;
  }

  @override
  void dispose() {
    _stopPollingTimers();
    _cancelIdentityRetry();
    super.dispose();
  }

  Future<void> _init() async {
    if (_storage.token.isEmpty) {
      return;
    }
    // 用户+学校数据优先到位（菜单/头像依赖它），消息数据后台并行，不阻塞首帧
    await refreshUserAndSchool();
    unawaited(refreshNoticeData());
    _ensurePollingTimersStarted();
  }

  void _stopPollingTimers() {
    _logoTimer?.cancel();
    _logoTimer = null;
    _noticeTimer?.cancel();
    _noticeTimer = null;
  }

  void _ensurePollingTimersStarted() {
    if (_pollingPaused || _backgrounded || _storage.token.isEmpty) {
      return;
    }
    _logoTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(refreshUserAndSchool());
    });
    _noticeTimer ??= Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(refreshNoticeData());
    });
  }

  int _readUnreadCount(dynamic data) {
    if (data is Map<String, dynamic>) {
      final value = data['unReadMsgCount'];
      if (value is int) {
        return value;
      }
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }
    return 0;
  }

  /// 兼容直接数组与分页结构 `{records: [...]}`；已读字段兼容 `read` / `isRead` / `readStatus`。
  List<ShellNoticeItem> _parseNoticeList(dynamic data) {
    final list = data is Map ? data['records'] : data;
    if (list is! List) {
      return const [];
    }

    bool isRead(Map item) {
      for (final key in const ['read', 'isRead', 'readStatus']) {
        final value = item[key];
        if (value is bool) return value;
        if (value is num) return value == 1;
      }
      return false;
    }

    final result = <ShellNoticeItem>[];
    for (final item in list) {
      if (item is! Map) {
        continue;
      }
      final targetId = item['targetId']?.toString().trim() ?? '';
      result.add(
        ShellNoticeItem(
          id: _toInt(item['id']),
          targetType: _toInt(item['targetType']),
          targetId: targetId == 'null' ? '' : targetId,
          content: item['content']?.toString() ?? '',
          createTime: item['createTime']?.toString() ?? '',
          read: isRead(item),
        ),
      );
    }
    return result;
  }

  int _toInt(dynamic value) {
    if (value is int) {
      return value;
    }
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  Map<String, dynamic> _extractUser(dynamic data) {
    if (data is Map<String, dynamic> && data['user'] is Map<String, dynamic>) {
      return data['user'] as Map<String, dynamic>;
    }
    return const {};
  }

  /// 解析 `myInfo.user.groupLeader`：`{subjects: [...]}`，也兼容直接下发
  /// 科目数组或以逗号分隔的字符串。不是组长时返回空列表。
  static List<String> _parseGroupLeaderSubjects(dynamic raw) {
    final source = raw is Map ? raw['subjects'] : raw;
    final Iterable<dynamic> values;
    if (source is List) {
      values = source;
    } else if (source is String) {
      values = source.split(RegExp('[,，、]'));
    } else {
      return const <String>[];
    }
    return [
      for (final value in values)
        if ('$value'.trim().isNotEmpty) '$value'.trim(),
    ];
  }

  /// 将 `myInfo.user.vipExpireDate` 字段（可能是 `null` / 时间字符串 /
  /// 毫秒数）规整成 [DateTime?]。字符串遵循后端常见的 `yyyy-MM-dd HH:mm:ss`
  /// 形式；解析失败时返回 `null`，由 [ShellUser.isVipActive] 一并视作未
  /// 开通会员。
  static DateTime? _parseVipExpireDate(dynamic raw) {
    if (raw == null) {
      return null;
    }
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw);
    }
    final text = raw.toString().trim();
    if (text.isEmpty || text.toLowerCase() == 'null') {
      return null;
    }
    return DateTime.tryParse(text.replaceFirst(' ', 'T'));
  }

  /// 「未开通会员 / 会员已过期」状态下仍允许访问的路由白名单。
  ///
  /// 设计目标：把用户限制在「个人中心 + 账号管理类页面」之内，让 ta
  /// 能够查看资料、改资料、看协议、退出登录或前往开通会员，但**不能**
  /// 进入首页、校园课件、视频中心等付费内容。
  ///
  /// 公共路由（login / register / forget）不在保护层，无需在此声明。
  static const _vipExemptRoutes = <String>{
    RoutePaths.personalCenter,
    RoutePaths.info,
    RoutePaths.set,
    RoutePaths.helpFeedback,
    RoutePaths.helpGuide,
    RoutePaths.fankui,
    RoutePaths.qrcode,
    RoutePaths.email,
    RoutePaths.verifie,
    RoutePaths.xieyi,
    RoutePaths.xieyi2,
  };

  /// 路由是否在 VIP 失效时仍可访问。供 [ShellScaffold] 在入口拦截与
  /// 自动跳转判定共用。
  static bool isRouteAllowedWithoutVip(String route) {
    return _vipExemptRoutes.contains(route);
  }

  void _syncCampusBadge(int _) {
    final updated = state.navItems.map((item) {
      if (item.route == RoutePaths.smartCampus) {
        return item.copyWith(badge: 0);
      }
      return item;
    }).toList();
    state = state.copyWith(navItems: updated);
  }
}
