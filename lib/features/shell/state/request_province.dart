import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import 'shell_controller.dart';

/// 演示账号沿用 1.0 写死的省份。
const demoDefaultProvince = '甘肃';

/// 内容接口要带的省份：用户在资料里设置了就用它；没设置时只有演示账号
/// 落到 [demoDefaultProvince]，真实账号返回空串，由后端按学校决定。
String resolveRequestProvince(String province, {required bool demo}) {
  final value = province.trim();
  if (value.isNotEmpty) return value;
  return demo ? demoDefaultProvince : '';
}

/// 请求体里的省份字段；为空时不带，避免把空串当成一个省份。
Map<String, dynamic> provinceBody(String province) => province.isEmpty
    ? <String, dynamic>{}
    : <String, dynamic>{'province': province};

final requestProvinceProvider = Provider<String>((ref) {
  return resolveRequestProvince(
    ref.watch(shellControllerProvider.select((s) => s.user.province)),
    demo: ref.watch(demoSessionProvider),
  );
});
