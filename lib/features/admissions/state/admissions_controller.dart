import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/admissions_models.dart';
import '../data/admissions_repository.dart';

final admissionsControllerProvider =
    StateNotifierProvider.autoDispose<AdmissionsController, AsyncValue<AdmissionsOverview>>((ref) {
  return AdmissionsController(ref.watch(admissionsRepositoryProvider));
});

class AdmissionsController extends StateNotifier<AsyncValue<AdmissionsOverview>> {
  AdmissionsController(this._repository) : super(const AsyncLoading()) {
    load();
  }

  final AdmissionsRepository _repository;

  Future<void> load() async {
    state = const AsyncLoading();
    try {
      final response = await _repository.getOverview();
      if (response.code != 0) {
        state = AsyncError(response.displayMsg, StackTrace.current);
        return;
      }
      state = AsyncData(AdmissionsOverview.fromJson(
        response.data is Map ? Map<String, dynamic>.from(response.data as Map) : const {},
      ));
    } catch (error, stack) {
      state = AsyncError(error, stack);
    }
  }

  Future<String?> saveCommunication({
    required String leadId,
    required String purpose,
    required String summary,
    required String outcome,
    required String nextAction,
    required String stage,
    required String intent,
  }) async {
    final response = await _repository.saveCommunication(
      leadId: leadId,
      purpose: purpose,
      summary: summary,
      outcome: outcome,
      nextAction: nextAction,
      stage: stage,
      intent: intent,
    );
    if (response.code != 0) return response.displayMsg;
    await load();
    return null;
  }
}
