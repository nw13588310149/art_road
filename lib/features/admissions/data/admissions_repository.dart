import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';

final admissionsRepositoryProvider = Provider<AdmissionsRepository>((ref) {
  return AdmissionsRepository(ref.watch(apiClientProvider));
});

class AdmissionsRepository {
  const AdmissionsRepository(this._client);

  final ApiClient _client;

  Future<ApiResponse> getOverview() => _client.get('/app/admissions/overview');

  Future<ApiResponse> saveCommunication({
    required String leadId,
    required String purpose,
    required String summary,
    required String outcome,
    required String nextAction,
    required String stage,
    required String intent,
  }) =>
      _client.post(
        '/app/admissions/leads/$leadId/communications',
        data: {
          'purpose': purpose,
          'summary': summary,
          'outcome': outcome,
          'nextAction': nextAction,
          'stage': stage,
          'intent': intent,
        },
      );

  Future<ApiResponse> updateLead({
    required String leadId,
    String? stage,
    String? intent,
    String? nextFollowUp,
    String? note,
  }) =>
      _client.post(
        '/app/admissions/leads/$leadId/update',
        data: {
          'stage': ?stage,
          'intent': ?intent,
          'nextFollowUp': ?nextFollowUp,
          'note': ?note,
        },
      );
}
