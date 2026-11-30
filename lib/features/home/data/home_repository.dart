import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';
import '../../shell/state/request_province.dart';

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return HomeRepository(
    client: client,
    province: () => ref.read(requestProvinceProvider),
  );
});

class HomeRepository {
  HomeRepository({required this.client, String Function()? province})
    : _province = province ?? (() => '');

  final ApiClient client;
  final String Function() _province;

  Future<ApiResponse> getMyInfo() {
    return client.post('/app/user/myInfo');
  }

  /// 学生首页周课表统计：`/app/school/v2/student/courseList`（按 token 过滤）。
  Future<ApiResponse> getStudentCourseList({
    required String beginDate,
    required String endDate,
  }) {
    return client.post(
      '/app/school/v2/student/courseList',
      data: <String, dynamic>{
        'beginDate': beginDate,
        'endDate': endDate,
      },
    );
  }

  /// 教师首页周课表统计：`/app/school/v2/teacher/courseList`（按 token 过滤）。
  Future<ApiResponse> getTeacherCourseList({
    required String beginDate,
    required String endDate,
  }) {
    return client.post(
      '/app/school/v2/teacher/courseList',
      data: <String, dynamic>{
        'beginDate': beginDate,
        'endDate': endDate,
      },
    );
  }

  /// 管理员、校长首页的全校课表：`/app/school/v2/manager/courseList`，
  /// 按日期返回 `{ 'yyyy-MM-dd': [课程...] }`。
  Future<ApiResponse> getSchoolCourseList({
    required String beginDate,
    required String endDate,
  }) {
    return client.post(
      '/app/school/v2/manager/courseList',
      data: <String, dynamic>{
        'beginDate': beginDate,
        'endDate': endDate,
      },
    );
  }

  Future<ApiResponse> getBannerList() {
    return client.post(
      '/app/user/bannerList',
      data: const <String, dynamic>{'contentType': 0},
    );
  }

  Future<ApiResponse> getLatestInfo() {
    return client.post(
      '/app/user/homeLatestInfo',
      data: provinceBody(_province()),
    );
  }

  Future<ApiResponse> getLearningProgress() {
    return client.post(
      '/app/user/homeLearningProgress',
      data: provinceBody(_province()),
    );
  }

  Future<ApiResponse> getNextSchoolCourse() {
    return client.post('/app/user/nextSchoolCourse');
  }
}
