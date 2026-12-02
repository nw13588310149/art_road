import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/demo/demo_accounts.dart';
import '../../../core/providers/app_providers.dart';
import '../data/wallet_models.dart';
import '../data/wallet_repository.dart';

const _defaultLedgerPageSize = 10;

/// 当前登录会话的令牌；切换账号或退出登录时触发钱包状态重建。
final walletSessionTokenProvider = Provider<String>((ref) {
  try {
    final storage = ref.watch(appStorageProvider);
    final session = storage.sessionToken;
    session.addListener(ref.invalidateSelf);
    ref.onDispose(() => session.removeListener(ref.invalidateSelf));
    return storage.token.trim();
  } on UnimplementedError {
    return '';
  }
});

@immutable
class WalletState {
  const WalletState({
    this.overview,
    this.balance,
    this.loading = false,
    this.errorMessage = '',
    this.redeeming = false,
    this.entries = const <WalletLedgerEntry>[],
    this.ledgerTotal,
    this.ledgerPage = 0,
    this.ledgerPageSize = _defaultLedgerPageSize,
    this.loadingMore = false,
    this.ledgerDirty = false,
  });

  final WalletOverview? overview;

  /// 当前已知余额：概览加载成功或其它模块推送 `applyBalance` 后有值；未知时为 null。
  final int? balance;
  final bool loading;
  final String errorMessage;
  final bool redeeming;
  final List<WalletLedgerEntry> entries;
  final int? ledgerTotal;
  final int ledgerPage;
  final int ledgerPageSize;
  final bool loadingMore;

  /// 外部模块通过 `applyBalance` 更新过余额，打开「我的算力」时需补拉最新流水。
  final bool ledgerDirty;

  bool get hasMoreLedger {
    final total = ledgerTotal;
    if (total != null) {
      return entries.length < total;
    }
    return ledgerPageSize > 0 && entries.length >= ledgerPageSize;
  }

  WalletState copyWith({
    WalletOverview? overview,
    int? balance,
    bool clearBalance = false,
    bool? loading,
    String? errorMessage,
    bool? redeeming,
    List<WalletLedgerEntry>? entries,
    int? ledgerTotal,
    bool clearLedgerTotal = false,
    int? ledgerPage,
    int? ledgerPageSize,
    bool? loadingMore,
    bool? ledgerDirty,
  }) {
    return WalletState(
      overview: overview ?? this.overview,
      balance: clearBalance ? null : (balance ?? this.balance),
      loading: loading ?? this.loading,
      errorMessage: errorMessage ?? this.errorMessage,
      redeeming: redeeming ?? this.redeeming,
      entries: entries ?? this.entries,
      ledgerTotal: clearLedgerTotal ? null : (ledgerTotal ?? this.ledgerTotal),
      ledgerPage: ledgerPage ?? this.ledgerPage,
      ledgerPageSize: ledgerPageSize ?? this.ledgerPageSize,
      loadingMore: loadingMore ?? this.loadingMore,
      ledgerDirty: ledgerDirty ?? this.ledgerDirty,
    );
  }
}

final walletControllerProvider =
    StateNotifierProvider<WalletController, WalletState>((ref) {
      final token = ref.watch(walletSessionTokenProvider);
      final repository = ref.watch(walletRepositoryProvider);
      bool hasStorage = true;
      try {
        ref.read(appStorageProvider);
      } on UnimplementedError {
        hasStorage = false;
      }
      final shouldAutoLoad = hasStorage
          ? (token.isNotEmpty && !isGuestSessionToken(token))
          : repository.isAvailable;
      return WalletController(repository, autoLoad: shouldAutoLoad);
    });

class WalletController extends StateNotifier<WalletState> {
  WalletController(
    this._repository, {
    bool autoLoad = false,
    int pageSize = _defaultLedgerPageSize,
  }) : super(WalletState(loading: autoLoad, ledgerPageSize: pageSize)) {
    if (autoLoad) {
      unawaited(loadOverview());
    }
  }

  final WalletRepository _repository;
  int _requestGeneration = 0;

  /// 拉取钱包概览；[silent] 为 true 且已有概览数据时不置 loading、不覆盖旧数据。
  Future<void> loadOverview({bool silent = false}) async {
    final generation = ++_requestGeneration;
    final hasExisting = state.overview != null;
    if (!silent || !hasExisting) {
      state = state.copyWith(loading: true, errorMessage: '');
    }
    try {
      final response = await _repository.getOverview();
      if (!mounted || generation != _requestGeneration) {
        return;
      }
      if (!response.isSuccess || response.data is! Map) {
        final msg = response.displayMsg.isEmpty
            ? '算力信息加载失败，请稍后重试'
            : response.displayMsg;
        if (hasExisting && silent) {
          state = state.copyWith(loading: false);
        } else {
          state = state.copyWith(
            loading: false,
            errorMessage: msg,
            clearBalance: !hasExisting,
          );
        }
        return;
      }
      final overview = WalletOverview.fromJson(response.data);
      final pageSize = overview.recent.length > state.ledgerPageSize
          ? overview.recent.length
          : state.ledgerPageSize;
      final mergedEntries = hasExisting && state.entries.length > overview.recent.length
          ? _mergeEntries(overview.recent, state.entries)
          : overview.recent;
      state = state.copyWith(
        overview: overview,
        balance: overview.balance,
        loading: false,
        errorMessage: '',
        entries: mergedEntries,
        ledgerPage: mergedEntries.isEmpty
            ? 0
            : (state.ledgerPage > 1 ? state.ledgerPage : 1),
        ledgerPageSize: pageSize,
        clearLedgerTotal: !hasExisting,
        ledgerDirty: false,
      );
    } catch (_) {
      if (!mounted || generation != _requestGeneration) {
        return;
      }
      if (hasExisting && silent) {
        state = state.copyWith(loading: false);
      } else {
        state = state.copyWith(
          loading: false,
          errorMessage: '网络异常，请稍后重试',
          clearBalance: !hasExisting,
        );
      }
    }
  }

  /// 打开「我的算力」时调用：补齐首屏概览或静默同步最新流水及总条数。
  Future<void> refreshOnOpen() async {
    if (state.overview == null) {
      if (!state.loading) {
        await loadOverview();
      } else {
        return;
      }
    } else if (state.ledgerDirty) {
      await loadOverview(silent: true);
    }
    if (!mounted || state.overview == null) {
      return;
    }
    if (state.ledgerTotal == null || state.ledgerDirty) {
      await _syncFirstLedgerPage();
    }
  }

  Future<void> _syncFirstLedgerPage() async {
    try {
      final response = await _repository.getLedger(
        current: 1,
        size: state.ledgerPageSize,
      );
      if (!mounted || !response.isSuccess) {
        return;
      }
      final page = WalletLedgerPage.fromJson(response.data);
      final merged = state.entries.length > page.records.length
          ? _mergeEntries(page.records, state.entries)
          : page.records;
      state = state.copyWith(
        entries: merged,
        ledgerTotal: page.total,
        ledgerPage: state.ledgerPage > 1
            ? state.ledgerPage
            : (merged.isEmpty ? 0 : 1),
        ledgerDirty: false,
      );
    } catch (_) {
      // 界面已有 recent 兜底，分页首屏校准失败时不打断阅读。
    }
  }

  /// 翻页追加流水；失败时返回错误文案。
  Future<String?> loadMoreLedger() async {
    if (state.loadingMore) {
      return null;
    }
    final pageSize = state.ledgerPageSize < 1
        ? _defaultLedgerPageSize
        : state.ledgerPageSize;
    state = state.copyWith(loadingMore: true);
    try {
      var targetPage = state.ledgerPage < 1 ? 1 : state.ledgerPage + 1;
      // 若之前仅加载过缩略 recent（未满一页且未知总数），先补齐第 1 页再按需翻页。
      if (state.ledgerTotal == null &&
          state.ledgerPage == 1 &&
          state.entries.length < pageSize) {
        targetPage = 1;
      }

      final response = await _repository.getLedger(
        current: targetPage,
        size: pageSize,
      );
      if (!mounted) {
        return null;
      }
      if (!response.isSuccess) {
        state = state.copyWith(loadingMore: false);
        return response.displayMsg.isEmpty
            ? '加载记录失败，请稍后重试'
            : response.displayMsg;
      }
      var page = WalletLedgerPage.fromJson(response.data);
      var merged = _mergeEntries(state.entries, page.records);
      var resolvedPage = targetPage;

      // 第 1 页全部与 recent 重合且服务端还有后续页时，继续拉第 2 页以实际追加。
      if (targetPage == 1 &&
          merged.length == state.entries.length &&
          merged.length < page.total) {
        final nextResp = await _repository.getLedger(
          current: 2,
          size: pageSize,
        );
        if (!mounted) {
          return null;
        }
        if (nextResp.isSuccess) {
          page = WalletLedgerPage.fromJson(nextResp.data);
          merged = _mergeEntries(merged, page.records);
          resolvedPage = 2;
        }
      }

      state = state.copyWith(
        entries: merged,
        ledgerTotal: page.total < merged.length ? merged.length : page.total,
        ledgerPage: resolvedPage,
        loadingMore: false,
      );
      return null;
    } catch (_) {
      if (mounted) {
        state = state.copyWith(loadingMore: false);
      }
      return '网络异常，请稍后重试';
    }
  }

  /// 提交兑换码；成功时立即更新余额与流水并返回到账算力。
  Future<({int? granted, String? error})> redeem(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty || state.redeeming) {
      return (granted: null, error: null);
    }
    state = state.copyWith(redeeming: true);
    try {
      final response = await _repository.redeem(code);
      if (!mounted) {
        return (granted: null, error: null);
      }
      if (!response.isSuccess || response.data is! Map) {
        final msg = response.displayMsg.isEmpty
            ? '兑换失败，请稍后重试'
            : response.displayMsg;
        state = state.copyWith(redeeming: false);
        return (granted: null, error: msg);
      }
      final result = WalletRedeemResult.fromJson(response.data);
      final overview = result.overview;
      final previousIds = state.entries.map((e) => e.id).toSet();
      final addedCount = overview.recent
          .where((e) => e.id.isNotEmpty && !previousIds.contains(e.id))
          .length;
      final merged = _mergeEntries(overview.recent, state.entries);
      final nextTotal = state.ledgerTotal == null
          ? null
          : state.ledgerTotal! + (addedCount > 0 ? addedCount : 1);
      state = state.copyWith(
        overview: overview,
        balance: overview.balance,
        redeeming: false,
        errorMessage: '',
        entries: merged,
        ledgerTotal: nextTotal,
        ledgerPage: state.ledgerPage < 1 && merged.isNotEmpty
            ? 1
            : state.ledgerPage,
        ledgerDirty: false,
      );
      return (granted: result.granted, error: null);
    } catch (_) {
      if (mounted) {
        state = state.copyWith(redeeming: false);
      }
      return (granted: null, error: '网络异常，请稍后重试');
    }
  }

  /// 其它模块（如小美同学 `send` 或 10005 帧）收到服务端最新余额时直接同步。
  void applyBalance(int balance) {
    if (balance < 0) {
      return;
    }
    final currentOverview = state.overview;
    state = state.copyWith(
      balance: balance,
      overview: currentOverview?.copyWith(balance: balance),
      ledgerDirty: true,
    );
  }

  static List<WalletLedgerEntry> _mergeEntries(
    List<WalletLedgerEntry> head,
    List<WalletLedgerEntry> tail,
  ) {
    final seen = <String>{};
    final result = <WalletLedgerEntry>[];
    for (final item in [...head, ...tail]) {
      final key = item.id.isEmpty
          ? '${item.createTime}|${item.kind}|${item.delta}|${item.balance}'
          : item.id;
      if (seen.add(key)) {
        result.add(item);
      }
    }
    return result;
  }
}
