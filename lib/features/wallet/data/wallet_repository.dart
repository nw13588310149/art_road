import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  try {
    return WalletRepository(ref.watch(apiClientProvider));
  } on UnimplementedError {
    // 组件测试未注入 AppStorage 时降级为空实现，顶栏保持未加载占位而不抛异常。
    return const WalletRepository.unavailable();
  }
});

/// 算力钱包平台接口仓库。
class WalletRepository {
  const WalletRepository(ApiClient client) : _client = client;

  const WalletRepository.unavailable() : _client = null;

  final ApiClient? _client;

  bool get isAvailable => _client != null;

  Future<ApiResponse> getOverview() {
    final client = _client;
    if (client == null) {
      return Future<ApiResponse>.value(
        ApiResponse.failure('服务暂不可用，请稍后重试'),
      );
    }
    return client.post('/app/wallet/overview');
  }

  Future<ApiResponse> getLedger({int current = 1, int size = 20}) {
    final client = _client;
    if (client == null) {
      return Future<ApiResponse>.value(
        ApiResponse.failure('服务暂不可用，请稍后重试'),
      );
    }
    return client.post(
      '/app/wallet/ledger',
      data: <String, dynamic>{'current': current, 'size': size},
    );
  }

  Future<ApiResponse> redeem(String code) {
    final client = _client;
    if (client == null) {
      return Future<ApiResponse>.value(
        ApiResponse.failure('服务暂不可用，请稍后重试'),
      );
    }
    return client.post(
      '/app/wallet/redeem',
      data: <String, dynamic>{'code': code},
    );
  }
}
