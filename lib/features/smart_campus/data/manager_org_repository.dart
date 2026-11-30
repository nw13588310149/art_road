import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';

/// 管理端的组织接口（`POST /app/school/v2/manager/*`）：教职任职。
///
/// 只有本校管理员、校长能调；权限不够时接口回 403，文案原样给用户看。
final managerOrgRepositoryProvider = Provider<ManagerOrgRepository>((ref) {
  return ManagerOrgRepository(client: ref.watch(apiClientProvider));
});

class ManagerOrgRepository {
  ManagerOrgRepository({required this.client});

  final ApiClient client;

  static const _base = '/app/school/v2/manager';

  /// 一位教职现在的角色、可授予的角色、组长科目与所管宿舍楼。
  Future<ApiResponse> staffRoleDetail({required String teacherId}) {
    return client.post(
      '$_base/staffRoleDetail',
      data: <String, dynamic>{'teacherId': teacherId},
    );
  }

  /// 整体替换角色、组长科目、宿舍楼；返回与 [staffRoleDetail] 相同的结构。
  Future<ApiResponse> staffRoleSave({
    required String teacherId,
    required List<String> roles,
    required List<int> leaderSubjectIds,
    required List<String> dormBuildingIds,
  }) {
    return client.post(
      '$_base/staffRoleSave',
      data: <String, dynamic>{
        'teacherId': teacherId,
        'roles': roles,
        'leaderSubjectIds': leaderSubjectIds,
        'dormBuildingIds': dormBuildingIds,
      },
    );
  }
}
