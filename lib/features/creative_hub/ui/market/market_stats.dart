import '../../data/creative_models.dart';
import '../../state/market_controller.dart';

/// 发现作品页头图和数字卡的统计，全部从已加载的作品和订单算出。
class MarketStats {
  MarketStats._(this.state, this._published);

  factory MarketStats.of(MarketState state) => MarketStats._(state, [
    for (final l in state.listings)
      if (l.status == MarketPublication.published) l,
  ]);

  final MarketState state;
  final List<MarketListing> _published;

  bool get loaded => state.loaded;
  int get published => _published.length;
  int get forSale => _published.where((l) => l.forSale).length;
  int get digital =>
      _published.where((l) => l.kind == MarketKind.digital).length;
  int get physical =>
      _published.where((l) => l.kind == MarketKind.physical).length;
  int get favorites => _published.where((l) => l.favorite).length;
  int get authors => {for (final l in _published) l.author}.length;

  Map<String, int> get bySubject {
    final counts = <String, int>{};
    for (final l in _published) {
      counts[l.subject] = (counts[l.subject] ?? 0) + 1;
    }
    return counts;
  }

  Map<String, Set<String>> get authorsBySubject {
    final names = <String, Set<String>>{};
    for (final l in _published) {
      (names[l.subject] ??= <String>{}).add(l.author);
    }
    return names;
  }

  int get buyerOrders => state.orders.where((o) => o.buyer).length;
  List<MarketOrder> get pendingPayment => [
    for (final o in state.orders)
      if (o.buyer && o.status == MarketOrderStatus.pendingPayment) o,
  ];
  List<MarketOrder> get awaitingShipment => [
    for (final o in state.orders)
      if (o.seller && o.status == MarketOrderStatus.awaitingShipment) o,
  ];

  int get mine => state.listings.where((l) => l.mine).length;
  int get minePending => state.listings
      .where((l) => l.mine && l.status == MarketPublication.pending)
      .length;
  int get minePublished => state.listings
      .where((l) => l.mine && l.status == MarketPublication.published)
      .length;

  /// 最新上架的一幅；[subject] 不为空时只在该科目里找。
  MarketListing? latest({String subject = ''}) {
    MarketListing? best;
    for (final l in _published) {
      if (subject.isNotEmpty && l.subject != subject) continue;
      if (best == null || l.createdAt.compareTo(best.createdAt) > 0) best = l;
    }
    return best;
  }
}
