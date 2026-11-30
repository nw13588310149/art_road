import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';

final admissionsRepositoryProvider = Provider<AdmissionsRepository>((ref) {
  return AdmissionsRepository(ref.watch(apiClientProvider));
});

/// 招生线索接口。写操作都返回更新后的整份概览。
class AdmissionsRepository {
  const AdmissionsRepository(this._client);

  final ApiClient _client;

  Future<ApiResponse> getOverview() => _client.get('/app/admissions/overview');

  /// 采单：录入一条新线索。
  Future<ApiResponse> createLead({
    required String name,
    required String guardian,
    required String mobile,
    required String grade,
    required String school,
    required String subject,
    required String campus,
    required String source,
    required String note,
  }) => _client.post(
    '/app/admissions/leads',
    data: {
      'name': name,
      'guardian': guardian,
      'mobile': mobile,
      'grade': grade,
      'school': school,
      'subject': subject,
      'campus': campus,
      'source': source,
      'note': note,
    },
  );

  Future<ApiResponse> saveCommunication({
    required String leadId,
    required String purpose,
    required String summary,
    required String outcome,
    required String nextAction,
    required String nextFollowUp,
    required String stage,
  }) => _client.post(
    '/app/admissions/leads/$leadId/communications',
    data: {
      'purpose': purpose,
      'summary': summary,
      'outcome': outcome,
      'nextAction': nextAction,
      'nextFollowUp': nextFollowUp,
      'stage': stage,
      'intent': outcome,
    },
  );

  /// 从公共池认领一条线索，开始新的三次沟通。
  Future<ApiResponse> claimLead(String leadId) =>
      _client.post('/app/admissions/leads/$leadId/claim');

  Future<ApiResponse> updateLead({
    required String leadId,
    String? stage,
    String? intent,
    String? nextFollowUp,
    String? nextAction,
    String? note,
  }) => _client.post(
    '/app/admissions/leads/$leadId/update',
    data: {
      'stage': ?stage,
      'intent': ?intent,
      'nextFollowUp': ?nextFollowUp,
      'nextAction': ?nextAction,
      'note': ?note,
    },
  );
}
