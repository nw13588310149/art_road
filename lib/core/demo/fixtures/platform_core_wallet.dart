import '../demo_accounts.dart';
import '../demo_backend.dart';
import '../demo_clock.dart';
import '../demo_store.dart';
import 'interaction_common.dart';

/// 演示兑换码（每个演示账号可兑换一次，忽略大小写、空格和 `-`）。
const demoWalletRedeemCode = 'DEMO-2026-MEIY-UJ88';
const _normalizedDemoRedeemCode = 'DEMO2026MEIYUJ88';
const demoWalletRedeemPoints = 100;
const _recentLimit = 10;

const List<Map<String, dynamic>> demoWalletPrices = <Map<String, dynamic>>[
  <String, dynamic>{
    'key': 'ai_text',
    'title': '小美提问 · 标准',
    'desc': '文字提问',
    'cost': 1,
  },
  <String, dynamic>{
    'key': 'ai_pro',
    'title': '小美提问 · 专业',
    'desc': '带深度思考',
    'cost': 3,
  },
  <String, dynamic>{
    'key': 'ai_vision',
    'title': '看图提问',
    'desc': '发图片让小美讲评',
    'cost': 5,
  },
  <String, dynamic>{
    'key': 'ai_vision_followup',
    'title': '看图追问',
    'desc': '同一张图接着问',
    'cost': 2,
  },
];

const List<String> demoWalletNotes = <String>[
  '语音转文字不扣算力',
  '回复没有生成成功时，扣掉的算力会自动退回',
];

/// 算力钱包演示夹具：余额、兑换码、消耗说明与流水，状态存于 [DemoStore]。
void registerWalletFixtures(DemoRouter r) {
  r.post('/app/wallet/overview', (req) {
    return demoWalletOverview(req.account);
  });

  r.post('/app/wallet/ledger', (req) {
    final ledger = _ledgerOf(req.account);
    final requestedSize = req.size.clamp(1, 100);
    return demoPage(ledger, req, size: requestedSize);
  });

  r.post('/app/wallet/redeem', (req) {
    final account = req.account;
    final store = _walletState(account);
    _countRedeemAttempt(account, store);
    final normalized = _normalizeCode(req.str('code'));
    if (normalized.isEmpty) {
      throw const DemoApiException('请输入兑换码', code: 400);
    }
    if (normalized != _normalizedDemoRedeemCode) {
      throw const DemoApiException('兑换码无效或已被使用', code: 400);
    }
    final used = _usedCodesOf(store);
    if (used.contains(normalized)) {
      throw const DemoApiException('兑换码无效或已被使用', code: 400);
    }
    used.add(normalized);
    store['usedCodes'] = used;

    final nextBalance = _balanceOf(store) + demoWalletRedeemPoints;
    store['balance'] = nextBalance;
    final ledger = _entriesOf(store);
    ledger.insert(0, <String, dynamic>{
      'id': DemoStore.nextId('wl-'),
      'delta': demoWalletRedeemPoints,
      'balance': nextBalance,
      'kind': 'redeem',
      'title': '兑换码充值',
      'createTime': demoTimeText(DemoClock.now()),
    });
    store['ledger'] = ledger;
    DemoStore.save(_walletKey(account));

    return <String, dynamic>{
      'granted': demoWalletRedeemPoints,
      ...demoWalletOverview(account),
    };
  });
}

/// 组装某演示账号当前的钱包概览。
Map<String, dynamic> demoWalletOverview(DemoAccount account) {
  final store = _walletState(account);
  final ledger = _entriesOf(store);
  return <String, dynamic>{
    'balance': _balanceOf(store),
    'prices': [
      for (final p in demoWalletPrices) Map<String, dynamic>.from(p),
    ],
    'notes': List<String>.from(demoWalletNotes),
    'recent': ledger.length > _recentLimit
        ? ledger.sublist(0, _recentLimit)
        : ledger,
  };
}

/// 判断小美同学一轮提问命中的价目档位。
({String key, String title, int cost}) demoWalletEvaluateAiCost({
  required bool hasImageAttachment,
  required bool sessionHadImageBefore,
  required bool isProOrDeep,
}) {
  if (hasImageAttachment) {
    return (key: 'ai_vision', title: '看图提问', cost: 5);
  }
  if (sessionHadImageBefore) {
    return (key: 'ai_vision_followup', title: '看图追问', cost: 2);
  }
  if (isProOrDeep) {
    return (key: 'ai_pro', title: '小美提问 · 专业', cost: 3);
  }
  return (key: 'ai_text', title: '小美提问 · 标准', cost: 1);
}

/// 扣减算力并追加一条消耗流水；余额不足时抛业务码 402。
int demoWalletSpend(
  DemoAccount account, {
  required int cost,
  required String title,
  DateTime? time,
}) {
  final store = _walletState(account);
  final current = _balanceOf(store);
  if (current < cost) {
    throw const DemoApiException('算力不足，请先充值', code: 402);
  }
  if (cost <= 0) {
    return current;
  }
  final nextBalance = current - cost;
  store['balance'] = nextBalance;
  final ledger = _entriesOf(store);
  ledger.insert(0, <String, dynamic>{
    'id': DemoStore.nextId('wl-'),
    'delta': -cost,
    'balance': nextBalance,
    'kind': 'spend',
    'title': title,
    'createTime': demoTimeText(time ?? DemoClock.now()),
  });
  store['ledger'] = ledger;
  DemoStore.save(_walletKey(account));
  return nextBalance;
}

String _walletKey(DemoAccount account) => 'wallet:v1:${account.userId}';

/// 同一个人 10 分钟内最多兑换 5 次，成功和失败都算；第 6 次回 429。
const _redeemWindow = Duration(minutes: 10);
const _redeemLimit = 5;

void _countRedeemAttempt(DemoAccount account, Map<String, dynamic> store) {
  final now = DemoClock.now();
  final raw = store['redeemAttempts'];
  final recent = <int>[
    if (raw is List)
      for (final item in raw)
        if (item is num &&
            now.millisecondsSinceEpoch - item.toInt() <
                _redeemWindow.inMilliseconds)
          item.toInt(),
  ];
  if (recent.length >= _redeemLimit) {
    store['redeemAttempts'] = recent;
    DemoStore.save(_walletKey(account));
    throw const DemoApiException('操作太频繁，请稍后再试', code: 429);
  }
  recent.add(now.millisecondsSinceEpoch);
  store['redeemAttempts'] = recent;
  DemoStore.save(_walletKey(account));
}

String _normalizeCode(String raw) =>
    raw.replaceAll(RegExp(r'[\s\-]+'), '').toUpperCase();

Map<String, dynamic> _walletState(DemoAccount account) =>
    DemoStore.map(_walletKey(account), () => _seedWallet(account));

int _balanceOf(Map<String, dynamic> store) {
  final raw = store['balance'];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse('$raw') ?? 0;
}

List<Map<String, dynamic>> _entriesOf(Map<String, dynamic> store) {
  final raw = store['ledger'];
  if (raw is! List) {
    return <Map<String, dynamic>>[];
  }
  return <Map<String, dynamic>>[
    for (final item in raw)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

List<Map<String, dynamic>> _ledgerOf(DemoAccount account) =>
    _entriesOf(_walletState(account));

List<String> _usedCodesOf(Map<String, dynamic> store) {
  final raw = store['usedCodes'];
  if (raw is! List) {
    return <String>[];
  }
  return <String>[for (final item in raw) '$item'];
}

Map<String, dynamic> _seedWallet(DemoAccount account) {
  // 按从早到晚累计余额，最后反转为「新的在前」，保证每笔后的余额与总和严格一致。
  final chronological =
      <({String id, int delta, String kind, String title, DateTime at})>[
        (
          id: 'wl-${account.userId}-1',
          delta: 100,
          kind: 'gift',
          title: '新用户赠送',
          at: DemoClock.ago(const Duration(days: 15, hours: 1, minutes: 20)),
        ),
        if (account.role == DemoRole.student) ...[
          (
            id: 'wl-${account.userId}-2',
            delta: -1,
            kind: 'spend',
            title: '小美提问 · 标准',
            at: DemoClock.ago(const Duration(days: 12, hours: 3, minutes: 7)),
          ),
          (
            id: 'wl-${account.userId}-3',
            delta: 35,
            kind: 'redeem',
            title: '兑换码充值',
            at: DemoClock.ago(const Duration(days: 7, hours: 2, minutes: 15)),
          ),
          (
            id: 'wl-${account.userId}-4',
            delta: -3,
            kind: 'spend',
            title: '小美提问 · 专业',
            at: DemoClock.ago(const Duration(days: 3, hours: 5, minutes: 41)),
          ),
          (
            id: 'wl-${account.userId}-5',
            delta: -3,
            kind: 'spend',
            title: '小美提问 · 专业',
            at: DemoClock.ago(const Duration(hours: 2, minutes: 13)),
          ),
        ],
      ];

  var runningBalance = 0;
  final ascending = <Map<String, dynamic>>[];
  for (final item in chronological) {
    runningBalance += item.delta;
    ascending.add(<String, dynamic>{
      'id': item.id,
      'delta': item.delta,
      'balance': runningBalance,
      'kind': item.kind,
      'title': item.title,
      'createTime': demoTimeText(item.at),
    });
  }

  return <String, dynamic>{
    'balance': runningBalance,
    'usedCodes': <String>[],
    'ledger': ascending.reversed.toList(),
  };
}
