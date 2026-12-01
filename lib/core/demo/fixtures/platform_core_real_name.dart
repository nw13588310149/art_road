/// 学生实名（`POST /app/user/realName`）的演示接口。
///
/// 演示学生林小雨的档案已在示范画室名册里，开始时还没实名，所以个人中心有实名入口；
/// 姓名填对、身份证号格式正确就算通过。身份证号只用来校验，不写进演示数据。
library;

import '../../validation/real_name_rules.dart';
import '../data/demo_campus_data.dart';
import '../demo_accounts.dart';
import '../demo_backend.dart';
import '../demo_clock.dart';
import '../demo_store.dart';

String _key(DemoAccount account) => 'real_name:${account.userId}';

/// 同一账号 10 分钟内最多 5 次（本地校验没过的不算）。
const _window = Duration(minutes: 10);
const _maxAttempts = 5;

Map<String, dynamic> _state(DemoAccount account) =>
    DemoStore.map(_key(account), () => <String, dynamic>{'verified': false});

/// `myInfo.user.realNameVerified`：只有学生会是 true。
bool demoRealNameVerified(DemoAccount account) =>
    account.role == DemoRole.student && _state(account)['verified'] == true;

void registerRealNameFixtures(DemoRouter r) {
  r.post('/app/user/realName', (req) {
    final account = req.account;
    if (account.role != DemoRole.student) {
      throw const DemoApiException('只有学生账号需要实名', code: 403);
    }
    final name = normalizeRealName(req.str('name'));
    if (realNameNameError(name) != null) {
      throw const DemoApiException(realNameNameMessage, code: 400);
    }
    if (realNameIdCardError(req.str('idCard'), today: DemoClock.now()) !=
        null) {
      throw const DemoApiException(realNameIdCardMessage, code: 400);
    }

    final state = _state(account);
    final now = DemoClock.now();
    final recent = [
      for (final raw in (state['attempts'] as List? ?? const []))
        if (DateTime.tryParse('$raw') case final at?
            when now.difference(at) < _window)
          at.toIso8601String(),
    ];
    if (recent.length >= _maxAttempts) {
      state['attempts'] = recent;
      DemoStore.save(_key(account));
      throw const DemoApiException('操作太频繁，请稍后再试', code: 429);
    }
    state['attempts'] = [...recent, now.toIso8601String()];

    if (name != account.name) {
      DemoStore.save(_key(account));
      throw const DemoApiException('姓名与身份证号不匹配', code: 400);
    }
    state['verified'] = true;
    DemoStore.save(_key(account));
    return <String, dynamic>{
      'realNameVerified': true,
      'joined': true,
      'schoolId': DemoCampusData.schoolId,
      'schoolName': DemoCampusData.schoolName,
      'tip': '实名已完成，已加入${DemoCampusData.schoolName}',
    };
  });
}
