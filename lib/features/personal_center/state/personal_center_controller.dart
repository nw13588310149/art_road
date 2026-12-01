import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/upload_result.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/storage/app_storage.dart';
import '../../../core/validation/real_name_rules.dart';
import '../../shell/state/school_binding_controller.dart';
import '../../shell/state/shell_controller.dart';
import '../data/personal_center_repository.dart';
import 'personal_center_state.dart';

const passwordChangedReloginMessage = '密码已修改，请重新登录';

final personalCenterControllerProvider =
    StateNotifierProvider.autoDispose<
      PersonalCenterController,
      PersonalCenterState
    >((ref) {
      final repository = ref.watch(personalCenterRepositoryProvider);
      final storage = ref.watch(appStorageProvider);
      return PersonalCenterController(
        repository: repository,
        storage: storage,
        ref: ref,
      );
    });

class PersonalCenterController extends StateNotifier<PersonalCenterState> {
  PersonalCenterController({
    required PersonalCenterRepository repository,
    required AppStorage storage,
    required Ref ref,
  }) : _repository = repository,
       _storage = storage,
       _ref = ref,
       super(
         PersonalCenterState(checkStatusEnabled: storage.showMemberContent),
       ) {
    refresh();
  }

  final PersonalCenterRepository _repository;
  final AppStorage _storage;
  final Ref _ref;

  Future<void> refresh() async {
    state = state.copyWith(
      loading: true,
      clearError: true,
      checkStatusEnabled: _storage.showMemberContent,
    );

    final info = await _repository.getMyInfo();
    if (info.code != 0) {
      state = state.copyWith(loading: false, errorMessage: info.msg);
      return;
    }

    final userMap = _parseUserMap(info.data);
    final packages = _storage.isAppUnderReview
        ? const <VipPackageRow>[]
        : _parseVipList((await _repository.vipList()).data);

    state = state.copyWith(
      loading: false,
      clearError: true,
      user: userMap,
      vipPackages: packages,
      checkStatusEnabled: _storage.showMemberContent,
      walletText: _walletFromUser(userMap),
      pointsText: _pointsFromUser(userMap),
    );
  }

  /// 仅刷新用户资料（不重新拉取 VIP 套餐），用于个人信息页编辑后回写。
  Future<void> refreshUserOnly() async {
    final info = await _repository.getMyInfo();
    if (info.code != 0) {
      return;
    }
    final userMap = _parseUserMap(info.data);
    state = state.copyWith(
      user: userMap,
      walletText: _walletFromUser(userMap),
      pointsText: _pointsFromUser(userMap),
    );
  }

  Map<String, dynamic> _parseUserMap(dynamic data) {
    if (data is Map<String, dynamic> && data['user'] is Map) {
      return Map<String, dynamic>.from(data['user'] as Map);
    }
    return const <String, dynamic>{};
  }

  List<VipPackageRow> _parseVipList(dynamic data) {
    if (data is! List<dynamic>) {
      return const <VipPackageRow>[];
    }
    final out = <VipPackageRow>[];
    for (final item in data) {
      if (item is! Map) {
        continue;
      }
      final m = Map<String, dynamic>.from(item);
      final benefits = m['benefits'];
      out.add(
        VipPackageRow(
          name: m['name']?.toString() ?? '',
          description: m['description']?.toString() ?? '',
          days: int.tryParse('${m['days'] ?? ''}'),
          benefits: benefits is List
              ? benefits.map((e) => e.toString()).toList(growable: false)
              : const <String>[],
        ),
      );
    }
    return out;
  }

  String _walletFromUser(Map<String, dynamic> u) {
    final v = u['wallet'] ?? u['balance'];
    if (v == null) {
      return '0.00';
    }
    return v.toString();
  }

  String _pointsFromUser(Map<String, dynamic> u) {
    final v = u['points'] ?? u['integral'];
    if (v == null) {
      return '0';
    }
    return v.toString();
  }

  /// 与 1.0 一致：将到期时间转为「剩余天数」整数；无法解析时返回 null。
  int? vipDaysRemaining() {
    final raw = state.user['vipExpireDate'];
    if (raw == null) {
      return null;
    }
    if (raw is int) {
      return raw;
    }
    if (raw is double) {
      return raw.round();
    }
    final s = raw.toString();
    final d = DateTime.tryParse(s);
    if (d != null) {
      return d.difference(DateTime.now()).inDays;
    }
    return int.tryParse(s);
  }

  /// 成功时 `error` 为 null 且 `url` 非空。
  Future<({String? url, String? error})> fetchQrImageUrl() async {
    final r = await _repository.myQrcode();
    if (r.code != 0) {
      return (url: null, error: r.msg);
    }
    final url = r.data?.toString() ?? '';
    if (url.isEmpty) {
      return (url: null, error: '二维码为空');
    }
    return (url: url, error: null);
  }

  /// 兑换成功返回 null，失败返回错误信息。
  Future<String?> redeemVip(String card) async {
    final trimmed = card.trim();
    if (trimmed.isEmpty) {
      return '请输入兑换码';
    }
    final r = await _repository.vipCardRedeem(trimmed);
    if (r.code != 0) {
      return r.msg;
    }
    await refresh();
    return null;
  }

  // ────────────────── 个人信息页编辑相关 ──────────────────

  /// 通用：更新若干字段；成功返回 null，失败返回错误信息。
  Future<String?> updateProfileFields(Map<String, dynamic> changes) async {
    if (changes.isEmpty) {
      return null;
    }
    final r = await _repository.editMyInfo(changes);
    if (r.code != 0) {
      return r.displayMsg;
    }
    await refreshUserOnly();
    _syncShellUserProfile();
    return null;
  }

  /// 资料页编辑成功后，立即同步 shell 顶栏头像 / 昵称等展示字段。
  void _syncShellUserProfile() {
    if (!_ref.exists(shellControllerProvider)) {
      return;
    }
    _ref.read(shellControllerProvider.notifier).applyUserProfile(state.user);
  }

  /// 上传头像图片。成功时同时返回：
  ///   - `path`：写入个人资料 (`headUrl`) 时使用的相对路径；
  ///   - `url` ：用于本地即时预览的可访问地址。
  /// 失败返回错误信息。
  Future<({String? path, String? url, String? error})> uploadAvatar({
    required Uint8List bytes,
    required String filename,
  }) async {
    final r = await _repository.uploadFile(bytes: bytes, filename: filename);
    if (r.code != 0) {
      return (path: null, url: null, error: r.displayMsg);
    }
    final result = parseUploadResult(r.data);
    if (result.isEmpty) {
      return (path: null, url: null, error: r.displayMsg);
    }
    return (path: result.savable, url: result.displayable, error: null);
  }

  /// 拉取省份列表；只在首次需要时调用。
  Future<({List<String> provinces, String? error})> ensureProvinces() async {
    if (state.provinces.isNotEmpty) {
      return (provinces: state.provinces, error: null);
    }
    final r = await _repository.provinceCityList();
    if (r.code != 0) {
      return (provinces: const <String>[], error: r.displayMsg);
    }
    final raw = r.data;
    if (raw is! List<dynamic>) {
      return (provinces: const <String>[], error: r.displayMsg);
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
    state = state.copyWith(provinces: names);
    return (provinces: names, error: null);
  }

  /// 学生实名。成功时 [message] 是接口给的提示，随后重新拉资料和学校列表；
  /// 失败时是接口原话（含 429 / 503）。身份证号只经手这一次请求。
  Future<({bool ok, String message})> submitRealName({
    required String name,
    required String idCard,
  }) async {
    final r = await _repository.realName(
      name: normalizeRealName(name),
      idCard: normalizeIdCard(idCard),
    );
    if (r.code != 0) {
      return (ok: false, message: r.displayMsg);
    }
    final data = r.data is Map ? r.data as Map : const <String, dynamic>{};
    final tip = '${data['tip'] ?? ''}'.trim();
    await refreshUserOnly();
    if (data['realNameVerified'] == true &&
        state.user['realNameVerified'] != true) {
      state = state.copyWith(
        user: <String, dynamic>{...state.user, 'realNameVerified': true},
      );
    }
    if (_ref.exists(shellControllerProvider)) {
      await _ref.read(shellControllerProvider.notifier).refreshUserAndSchool();
    }
    if (_ref.exists(schoolBindingControllerProvider)) {
      _ref.read(schoolBindingControllerProvider.notifier).refresh();
    }
    return (ok: true, message: tip.isEmpty ? '实名已完成' : tip);
  }

  /// 修改密码，成功返回 null，失败返回错误信息。
  ///
  /// 后端改密成功后会作废这个账号的全部令牌（回包 `relogin: true`），
  /// 所以成功后一律清掉本地会话，由页面回到登录页重新登录。
  Future<String?> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final r = await _repository.updatePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
    if (r.code != 0) {
      return r.displayMsg;
    }
    final shell = _ref.read(shellControllerProvider.notifier);
    await shell.logout(notifyServer: false);
    return null;
  }
}
