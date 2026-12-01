/// 加入示范画室的申请：学生端 `schoolJoin` / `schoolJoinList` 与管理端
/// `joinRequestList` / `joinRequestAudit` 共用这一份记录。
///
/// 种子里八个演示账号各有一条三个月前已通过的申请；另有几位刚注册、还没加入的
/// 学生在等审批（刚注册的学生账号上没有姓名，只能看打码手机号）。
library;

import '../demo_accounts.dart';
import '../demo_clock.dart';
import '../demo_store.dart';
import 'demo_campus_data.dart';

abstract final class DemoJoinRequests {
  static const _key = 'org:join_requests';

  static Map<String, dynamic> _record({
    required String id,
    required String userId,
    required String name,
    required String mobile,
    required DateTime createTime,
    int status = 0,
    DateTime? reviewTime,
    String rejectReason = '',
    String className = '',
  }) => <String, dynamic>{
    'id': id,
    'userId': userId,
    'name': name,
    'mobile': mobile,
    'createTime': stamp(createTime),
    'status': status,
    'rejectReason': rejectReason,
    'reviewTime': reviewTime == null ? '' : stamp(reviewTime),
    'className': className,
  };

  static List<Map<String, dynamic>> _seed() {
    final joined = DemoClock.ago(const Duration(days: 92));
    return [
      for (final account in DemoAccounts.all)
        _record(
          id: 'join-${account.userId}',
          userId: account.userId,
          name: account.name,
          mobile: account.mobile,
          createTime: joined,
          status: 1,
          reviewTime: joined.add(const Duration(hours: 2)),
        ),
      _record(
        id: 'jr-5',
        userId: '1880000000000000205',
        name: '',
        mobile: '13919310025',
        createTime: DemoClock.ago(const Duration(days: 4, hours: 3)),
        status: 2,
        reviewTime: DemoClock.ago(const Duration(days: 4, hours: 1)),
        rejectReason: '画室还没有收到这位同学的报名登记，请先到前台登记后再申请。',
      ),
      _record(
        id: 'jr-4',
        userId: '1880000000000000204',
        name: '苏念',
        mobile: '13919310024',
        createTime: DemoClock.ago(const Duration(days: 2, hours: 5)),
        status: 1,
        reviewTime: DemoClock.ago(const Duration(days: 2, hours: 2)),
        className: '联考冲刺1班',
      ),
      _record(
        id: 'jr-3',
        userId: '1880000000000000203',
        name: '',
        mobile: '13919310023',
        createTime: DemoClock.ago(const Duration(hours: 20)),
      ),
      _record(
        id: 'jr-2',
        userId: '1880000000000000202',
        name: '韩雨桐',
        mobile: '13919310022',
        createTime: DemoClock.ago(const Duration(hours: 5)),
      ),
      _record(
        id: 'jr-1',
        userId: '1880000000000000201',
        name: '',
        mobile: '13919310021',
        createTime: DemoClock.ago(const Duration(hours: 1, minutes: 30)),
      ),
    ];
  }

  static String stamp(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  /// 全部申请，先提交的在前。
  static List<Map<String, dynamic>> all() => DemoStore.list(_key, _seed);

  static void save() => DemoStore.save(_key);

  static Map<String, dynamic>? byId(String id) {
    for (final record in all()) {
      if ('${record['id']}' == id) return record;
    }
    return null;
  }

  static int get pendingCount =>
      all().where((record) => record['status'] == 0).length;

  /// 中间四位打码：`139****0001`。
  static String maskMobile(String mobile) => mobile.length == 11
      ? '${mobile.substring(0, 3)}****${mobile.substring(7)}'
      : mobile;

  /// 学生端提交一条待审批的申请。
  static Map<String, dynamic> submit(DemoAccount account) {
    final record = _record(
      id: DemoStore.nextId('jr-'),
      userId: account.userId,
      name: account.name,
      mobile: account.mobile,
      createTime: DemoClock.now(),
    );
    all().add(record);
    save();
    return record;
  }

  /// 一个账号自己的申请（`schoolJoinList` 的形状），新的在前。
  static List<Map<String, dynamic>> ofAccount(
    DemoAccount account, {
    required String schoolCode,
    required String campus,
  }) => [
    for (final record in all().reversed)
      if (record['userId'] == account.userId)
        <String, dynamic>{
          'id': record['id'],
          'userId': account.userId,
          'realname': account.name,
          'mobile': account.mobile,
          'role': account.roleKey,
          'schoolId': DemoCampusData.schoolId,
          'schoolName': DemoCampusData.schoolName,
          'schoolCode': schoolCode,
          'campus': campus,
          'status': record['status'],
          'rejectReason': record['rejectReason'],
          'createTime': record['createTime'],
          'auditTime': record['reviewTime'],
          if ('${record['className']}'.isNotEmpty)
            'className': record['className'],
        },
  ];
}
