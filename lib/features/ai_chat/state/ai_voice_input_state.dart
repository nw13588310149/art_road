import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../wallet/state/wallet_controller.dart';

/// 服务端回过 503「语音输入暂未开通」后为 true：本次登录不再显示按住说话，
/// 换账号或重新登录时恢复。
final aiVoiceInputClosedProvider = StateProvider<bool>((ref) {
  ref.watch(walletSessionTokenProvider);
  return false;
});
