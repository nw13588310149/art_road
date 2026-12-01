import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';

/// 管理端「宿舍管理」接口（`POST /app/school/v2/manager/dorm*`）：楼栋、
/// 房间、床位与分床位。宿管管哪几栋楼走 `staffRoleSave`，不在这里。
///
/// 只有本校管理员、校长能调；403 / 404 / 409 的文案原样给用户看。
final dormAdminRepositoryProvider = Provider<DormAdminRepository>((ref) {
  return DormAdminRepository(client: ref.watch(apiClientProvider));
});

class DormAdminRepository {
  DormAdminRepository({required this.client});

  final ApiClient client;

  static const _base = '/app/school/v2/manager';

  Future<ApiResponse> buildingList() =>
      client.post('$_base/dormBuildingList', data: const <String, dynamic>{});

  /// 有 [id] 时改，没有时新建；[gender] 为 '男' / '女' / ''（不限）。
  Future<ApiResponse> buildingSave({
    String? id,
    required String name,
    required String gender,
    int sort = 0,
  }) {
    return client.post(
      '$_base/dormBuildingSave',
      data: <String, dynamic>{
        if (id != null && id.isNotEmpty) 'id': id,
        'name': name,
        'gender': gender,
        'sort': sort,
      },
    );
  }

  Future<ApiResponse> buildingDelete({required String id}) => client.post(
    '$_base/dormBuildingDelete',
    data: <String, dynamic>{'id': id},
  );

  Future<ApiResponse> roomList({required String buildingId}) => client.post(
    '$_base/dormRoomList',
    data: <String, dynamic>{'buildingId': buildingId},
  );

  /// 有 [id] 时改（床数变少只删号码最大的空床），没有时在 [buildingId] 里新建。
  Future<ApiResponse> roomSave({
    String? id,
    String? buildingId,
    required int floorNo,
    required String name,
    required int bedCount,
  }) {
    return client.post(
      '$_base/dormRoomSave',
      data: <String, dynamic>{
        if (id != null && id.isNotEmpty) 'id': id,
        if (buildingId != null && buildingId.isNotEmpty)
          'buildingId': buildingId,
        'floorNo': floorNo,
        'name': name,
        'bedCount': bedCount,
      },
    );
  }

  Future<ApiResponse> roomDelete({required String id}) =>
      client.post('$_base/dormRoomDelete', data: <String, dynamic>{'id': id});

  /// 房号 = 楼层 × 100 + 序号；已有的房号跳过。
  Future<ApiResponse> roomBatchSave({
    required String buildingId,
    required int floorFrom,
    required int floorTo,
    required int roomsPerFloor,
    required int bedCount,
  }) {
    return client.post(
      '$_base/dormRoomBatchSave',
      data: <String, dynamic>{
        'buildingId': buildingId,
        'floorFrom': floorFrom,
        'floorTo': floorTo,
        'roomsPerFloor': roomsPerFloor,
        'bedCount': bedCount,
      },
    );
  }

  /// [studentId] 为空时迁出这张床；返回床所在的房间。
  Future<ApiResponse> bedAssign({
    required String bedId,
    String studentId = '',
  }) {
    return client.post(
      '$_base/dormBedAssign',
      data: <String, dynamic>{'bedId': bedId, 'studentId': studentId},
    );
  }

  /// 在籍且还没有床位的学生。
  Future<ApiResponse> unassignedStudents({
    String keyword = '',
    String gender = '',
    int current = 1,
    int size = 20,
  }) {
    return client.post(
      '$_base/dormUnassignedStudents',
      data: <String, dynamic>{
        if (keyword.isNotEmpty) 'keyword': keyword,
        if (gender.isNotEmpty) 'gender': gender,
        'current': current,
        'size': size,
      },
    );
  }
}
