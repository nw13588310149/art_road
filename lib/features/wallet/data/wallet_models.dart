import 'package:flutter/foundation.dart';

/// 算力消耗价目项。
@immutable
class WalletPriceItem {
  const WalletPriceItem({
    required this.key,
    required this.title,
    required this.desc,
    required this.cost,
  });

  factory WalletPriceItem.fromJson(Object? raw) {
    final json = _asMap(raw);
    return WalletPriceItem(
      key: _text(json['key']),
      title: _text(json['title']),
      desc: _text(json['desc']),
      cost: _int(json['cost']),
    );
  }

  final String key;
  final String title;
  final String desc;
  final int cost;
}

/// 算力流水记录。
@immutable
class WalletLedgerEntry {
  const WalletLedgerEntry({
    required this.id,
    required this.delta,
    required this.balance,
    required this.kind,
    required this.title,
    required this.createTime,
  });

  factory WalletLedgerEntry.fromJson(Object? raw) {
    final json = _asMap(raw);
    return WalletLedgerEntry(
      id: _text(json['id']),
      delta: _int(json['delta']),
      balance: _int(json['balance'] ?? json['balanceAfter']),
      kind: _text(json['kind']),
      title: _text(json['title']),
      createTime: _text(json['createTime'] ?? json['createdAt']),
    );
  }

  final String id;

  /// 带正负号的变动值（正数为增加，负数为消耗）。
  final int delta;

  /// 本笔变动后的算力余额。
  final int balance;

  /// 流水类型：`gift` | `redeem` | `grant` | `spend` | `refund` 等。
  final String kind;
  final String title;
  final String createTime;

  String get formattedDelta => delta > 0 ? '+$delta' : '$delta';
}

/// 算力流水分页结果。
@immutable
class WalletLedgerPage {
  const WalletLedgerPage({
    required this.records,
    required this.total,
    required this.current,
    required this.size,
    required this.pages,
  });

  factory WalletLedgerPage.fromJson(Object? raw) {
    if (raw is List) {
      final list = _parseEntries(raw);
      return WalletLedgerPage(
        records: list,
        total: list.length,
        current: 1,
        size: list.isEmpty ? 20 : list.length,
        pages: list.isEmpty ? 0 : 1,
      );
    }
    final json = _asMap(raw);
    final rawRecords = json['records'] ?? json['rows'] ?? json['list'];
    final records = _parseEntries(rawRecords);
    final total = _int(json['total'], records.length);
    final size = _int(json['size'], 20);
    final safeSize = size < 1 ? 20 : size;
    final current = _int(json['current'], 1);
    final pages = _int(
      json['pages'],
      total <= 0 ? 0 : (total + safeSize - 1) ~/ safeSize,
    );
    return WalletLedgerPage(
      records: records,
      total: total < records.length ? records.length : total,
      current: current < 1 ? 1 : current,
      size: safeSize,
      pages: pages < 0 ? 0 : pages,
    );
  }

  final List<WalletLedgerEntry> records;
  final int total;
  final int current;
  final int size;
  final int pages;
}

/// 钱包概览：当前余额、消耗价目、说明与最近流水。
@immutable
class WalletOverview {
  const WalletOverview({
    required this.balance,
    required this.prices,
    required this.notes,
    required this.recent,
  });

  factory WalletOverview.fromJson(Object? raw) {
    final json = _asMap(raw);
    final rawPrices = json['prices'];
    final rawNotes = json['notes'];
    return WalletOverview(
      balance: _int(json['balance']),
      prices: rawPrices is List
          ? [
              for (final item in rawPrices)
                if (item is Map) WalletPriceItem.fromJson(item),
            ]
          : const <WalletPriceItem>[],
      notes: rawNotes is List
          ? [
              for (final item in rawNotes)
                if (_text(item).isNotEmpty) _text(item),
            ]
          : const <String>[],
      recent: _parseEntries(json['recent']),
    );
  }

  final int balance;
  final List<WalletPriceItem> prices;
  final List<String> notes;
  final List<WalletLedgerEntry> recent;

  WalletOverview copyWith({
    int? balance,
    List<WalletPriceItem>? prices,
    List<String>? notes,
    List<WalletLedgerEntry>? recent,
  }) {
    return WalletOverview(
      balance: balance ?? this.balance,
      prices: prices ?? this.prices,
      notes: notes ?? this.notes,
      recent: recent ?? this.recent,
    );
  }
}

/// 兑换码兑换结果：本次到账算力与更新后的概览。
@immutable
class WalletRedeemResult {
  const WalletRedeemResult({required this.granted, required this.overview});

  factory WalletRedeemResult.fromJson(Object? raw) {
    final json = _asMap(raw);
    return WalletRedeemResult(
      granted: _int(json['granted']),
      overview: WalletOverview.fromJson(json),
    );
  }

  final int granted;
  final WalletOverview overview;
}

List<WalletLedgerEntry> _parseEntries(Object? raw) {
  if (raw is! List) {
    return const <WalletLedgerEntry>[];
  }
  return <WalletLedgerEntry>[
    for (final item in raw)
      if (item is Map) WalletLedgerEntry.fromJson(item),
  ];
}

Map<String, dynamic> _asMap(Object? raw) {
  if (raw is Map<String, dynamic>) {
    return raw;
  }
  if (raw is Map) {
    return raw.map((key, value) => MapEntry('$key', value));
  }
  return const <String, dynamic>{};
}

String _text(Object? value, [String fallback = '']) {
  if (value == null) {
    return fallback;
  }
  final text = value.toString().trim();
  return text.isEmpty || text == 'null' ? fallback : text;
}

int _int(Object? value, [int fallback = 0]) {
  if (value == null || value is bool) {
    return fallback;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.isFinite ? value.toInt() : fallback;
  }
  return int.tryParse(value.toString().trim()) ?? fallback;
}
