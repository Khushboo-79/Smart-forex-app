import 'dart:async';
import 'dart:math';

import '../models/ai_models.dart';
import '../models/market_models.dart';
import '../models/trading_models.dart';

/// Clean repository contract so the real `smartforex.online` REST + SSE backend
/// can be plugged in later without changing any UI screens.
abstract class SmartForexRepository {
  Future<UserProfile?> restoreSession();
  Future<UserProfile> signIn({required String email, required String password});
  Future<UserProfile> register({
    required String name,
    required String email,
    String? mobile,
    required String password,
  });
  Future<void> requestPasswordReset(String email);
  Future<void> verifySignupCode(String code);
  Future<void> resendSignupCode();
  Future<void> submitContactMessage({
    required String name,
    required String email,
    required String subject,
    required String message,
  });
  Future<void> signOut();

  Future<UserProfile> fetchAccountProfile();
  Future<UserProfile> updateProfile({required String name, String? phone});
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<String> requestEmailChange({
    required String newEmail,
    required String currentPassword,
  });
  Future<String> confirmEmailChange({required String code});
  Future<bool> setTradeEmails({required bool enabled});

  Future<AiEngineBriefing> fetchEngineBriefing();
  Stream<List<MarketInstrument>> watchMarkets();
  List<MarketInstrument> currentMarketsSnapshot();
  Future<List<CandleBar>> fetchCandles(String symbol, ChartTimeframe timeframe);
  Future<void> toggleFavourite(String symbol);

  Future<AccountSummary> fetchAccountSummary(AccountMode mode);
  Future<List<TradePosition>> fetchPositions(AccountMode mode);
  Future<TradePosition> placeOrder({
    required AccountMode mode,
    required String symbol,
    required OrderSide side,
    required OrderType orderType,
    required double lots,
    double? limitOrStopPrice,
    double? stopLoss,
    double? takeProfit,
    int? trailingStopPips,
  });
  Future<void> closePosition(AccountMode mode, String positionId);
  Future<void> modifyPositionSlTp({
    required AccountMode mode,
    required String positionId,
    double? stopLoss,
    double? takeProfit,
    int? trailingStopPips,
    bool clearStopLoss = false,
    bool clearTakeProfit = false,
    bool clearTrailing = false,
  });
  Future<String> reversePosition(AccountMode mode, String positionId);
  Future<int> closeAllPositions(
    AccountMode mode, {
    String which = 'all',
    String? symbol,
  });
  Future<void> cancelPendingOrder(AccountMode mode, String orderId);
  Future<void> modifyPendingOrder({
    required AccountMode mode,
    required String orderId,
    required double lots,
    required double price,
    double? limitPrice,
    double? stopLoss,
    double? takeProfit,
  });

  Future<TraderSentiment> fetchSentiment(String symbol);
  Future<LiveAiView> fetchAiView();
  Future<List<PriceAlert>> fetchAlerts();
  Future<PriceAlert> createPriceAlert({
    required String symbol,
    required double price,
  });
  Future<void> cancelPriceAlert(String alertId);
  bool isCandleFallback(String symbol, ChartTimeframe timeframe);

  Future<AiSettings> fetchAiSettings();
  Future<AiSettings> updateAiSettings(AiSettings next);
  Future<void> setTradingMode({required bool aiEnabled});
  Future<List<AiDecisionLog>> fetchAiDecisionLogs();

  Future<List<WalletTransaction>> fetchWalletTransactions();
  Future<String> topUpPracticeFunds({required double amountUsd});
  Future<WalletTransaction> requestDeposit({required double amountUsd});
  Future<WalletTransaction> requestWithdrawal({
    required double amountUsd,
    required String trc20Address,
    String? code,
  });
  Future<String> registerDeviceToken({
    required String token,
    required String platform,
  });
  Future<void> unregisterDeviceToken(String token);
  String get sessionDiagnostic;
  void dispose();
}

/// UI-preview repository populated with exact `smartforex.online` market counts,
/// G10 central bank rates, Dual-AI carry logic, and live simulated ticks.
class MockSmartForexRepository implements SmartForexRepository {
  @override
  String get sessionDiagnostic => 'Preview mode';
  MockSmartForexRepository() {
    _markets = build56Markets();
    _startTickTimer();
  }

  final _rng = Random(42);
  final _marketsController =
      StreamController<List<MarketInstrument>>.broadcast();
  Timer? _tickTimer;

  UserProfile? _currentUser;
  late List<MarketInstrument> _markets;

  double _practiceBalance = 10000.0;
  double _realBalance = 2450.0;
  double _practiceClosedPl = 412.80;
  double _realClosedPl = 186.40;

  AiSettings _aiSettings = const AiSettings(
    enabled: true,
    intensity: AiIntensity.balanced,
    leverage: 5,
    tradingBudgetUsd: 5000.0,
    slPreset: AiStopLossPreset.standard,
    closeAuthority: AiCloseAuthority.userOnly,
    valueAlertLossPct: 30,
  );

  final List<TradePosition> _practicePositions = [
    TradePosition(
      id: 'pos-ai-1',
      symbol: 'AUDUSD',
      side: OrderSide.buy,
      orderType: OrderType.market,
      actor: TradeActor.ai,
      lots: 0.25,
      entryPrice: 0.66410,
      currentPrice: 0.66683,
      stopLoss: 0.65980,
      takeProfit: 0.67055,
      openedAt: DateTime.now().subtract(const Duration(hours: 2, minutes: 20)),
      isOpen: true,
      analystReason:
          'AUD leads G10 carry at 4.85% (+0.97% vs USD 3.88%) with softer USD momentum.',
      riskDeskNote:
          'Approved at 0.25 lots (scaled down 15% due to VIX at 26.8; within 4-trade limit).',
    ),
    TradePosition(
      id: 'pos-ai-2',
      symbol: 'USDJPY',
      side: OrderSide.buy,
      orderType: OrderType.market,
      actor: TradeActor.ai,
      lots: 0.15,
      entryPrice: 158.920,
      currentPrice: 159.345,
      stopLoss: 158.180,
      takeProfit: 160.030,
      openedAt: DateTime.now().subtract(const Duration(hours: 5, minutes: 10)),
      isOpen: true,
      analystReason:
          'JPY yields 1.25% (-2.63% vs USD); steady Yen keeps positive carry spread intact.',
      riskDeskNote:
          'Approved at reduced size with 1.5x TP/SL ratio and Crash Shield active.',
    ),
    TradePosition(
      id: 'pos-usr-1',
      symbol: 'XAUUSD',
      side: OrderSide.buy,
      orderType: OrderType.market,
      actor: TradeActor.user,
      lots: 0.05,
      entryPrice: 3684.50,
      currentPrice: 3693.10,
      stopLoss: 3668.00,
      takeProfit: 3715.00,
      openedAt: DateTime.now().subtract(const Duration(minutes: 42)),
      isOpen: true,
    ),
    TradePosition(
      id: 'pos-hist-1',
      symbol: 'GBPUSD',
      side: OrderSide.buy,
      orderType: OrderType.market,
      actor: TradeActor.ai,
      lots: 0.20,
      entryPrice: 1.30650,
      currentPrice: 1.31212,
      stopLoss: 1.30200,
      takeProfit: 1.31325,
      openedAt: DateTime.now().subtract(const Duration(days: 1, hours: 3)),
      closedAt: DateTime.now().subtract(const Duration(hours: 14)),
      isOpen: false,
      realizedPl: 112.40,
      analystReason: 'GBP holds 4.00% (+0.13% vs USD) with firm UK yield support.',
      riskDeskNote: 'Closed near target; correlation within limits.',
    ),
  ];

  final List<TradePosition> _realPositions = [
    TradePosition(
      id: 'real-ai-1',
      symbol: 'AUDUSD',
      side: OrderSide.buy,
      orderType: OrderType.market,
      actor: TradeActor.ai,
      lots: 0.10,
      entryPrice: 0.66510,
      currentPrice: 0.66683,
      stopLoss: 0.66120,
      takeProfit: 0.67095,
      openedAt: DateTime.now().subtract(const Duration(hours: 1, minutes: 45)),
      isOpen: true,
      analystReason: 'Top G10 carry spread (+0.97% AUD vs USD) on 3h cycle.',
      riskDeskNote: 'Approved for \$2,000+ AI real balance at 1.0x Balanced.',
    ),
  ];

  final List<WalletTransaction> _transactions = [
    WalletTransaction(
      id: 'tx-1',
      type: WalletTxType.deposit,
      amountUsd: 2450.00,
      network: 'USDT (TRC-20)',
      address: 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
      txHash: '8a4e91f7...c03d92b1',
      status: WalletTxStatus.confirmed,
      createdAt: DateTime.now().subtract(const Duration(days: 4)),
    ),
    WalletTransaction(
      id: 'tx-2',
      type: WalletTxType.withdrawal,
      amountUsd: 350.00,
      network: 'USDT (TRC-20)',
      address: 'TXYZopYRdj2D9XRtbG411XZZ3kM5VkAeBf',
      txHash: '4c12d8aa...91e07f12',
      status: WalletTxStatus.completed,
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
  ];

  void _startTickTimer() {
    _tickTimer = Timer.periodic(const Duration(milliseconds: 1100), (_) {
      _markets = _markets.map((m) {
        final stepScale = m.decimals >= 4
            ? 0.00018
            : m.decimals == 2
                ? 0.08
                : 0.65;
        final delta = (_rng.nextDouble() - 0.49) * stepScale;
        final nextBid = max(0.0001, m.bid + delta);
        final baseSpread = max(1e-5, m.ask - m.bid);
        final nextSpread = baseSpread * (0.8 + _rng.nextDouble() * 0.45);
        final nextAsk = nextBid + nextSpread;
        final updatedSpark = [...m.sparkline.skip(1), nextBid];
        return m.copyWith(
          bid: nextBid,
          ask: nextAsk,
          changePct: (m.changePct + (_rng.nextDouble() - 0.5) * 0.06)
              .clamp(-6.5, 6.5),
          sparkline: updatedSpark,
          lastTickUp: delta >= 0,
        );
      }).toList(growable: false);

      if (!_marketsController.isClosed) {
        _marketsController.add(_markets);
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _marketsController.close();
  }

  @override
  Future<UserProfile?> restoreSession() async => _currentUser;

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    await Future.delayed(const Duration(milliseconds: 350));
    _currentUser = UserProfile(
      id: 'usr-001',
      name: email.split('@').first.isEmpty ? 'Trader' : email.split('@').first,
      email: email,
      emailVerified: true,
    );
    return _currentUser!;
  }

  @override
  Future<UserProfile> register({
    required String name,
    required String email,
    String? mobile,
    required String password,
  }) async {
    await Future.delayed(const Duration(milliseconds: 400));
    _currentUser = UserProfile(
      id: 'usr-002',
      name: name,
      email: email,
      mobile: mobile,
      emailVerified: true,
    );
    return _currentUser!;
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    await Future.delayed(const Duration(milliseconds: 300));
  }

  @override
  Future<void> verifySignupCode(String code) async {
    if (code.trim().length < 4) {
      throw Exception('Enter the verification code sent to your email.');
    }
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(emailVerified: true);
    }
  }

  @override
  Future<void> resendSignupCode() async {}

  @override
  Future<void> submitContactMessage({
    required String name,
    required String email,
    required String subject,
    required String message,
  }) async {
    if (name.trim().isEmpty || !email.contains('@')) {
      throw Exception('Enter your name and a valid email address.');
    }
    if (message.trim().length < 10) {
      throw Exception('Please write at least 10 characters so we can help.');
    }
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
  }

  @override
  Future<UserProfile> fetchAccountProfile() async {
    return _currentUser ??
        const UserProfile(
          id: 'usr-practice',
          name: 'Trader',
          email: 'practice@smartforex.online',
          emailVerified: true,
        );
  }

  @override
  Future<UserProfile> updateProfile({
    required String name,
    String? phone,
  }) async {
    final base = await fetchAccountProfile();
    _currentUser = base.copyWith(name: name, mobile: phone ?? '');
    return _currentUser!;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
  }

  @override
  Future<String> requestEmailChange({
    required String newEmail,
    required String currentPassword,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    return newEmail;
  }

  @override
  Future<String> confirmEmailChange({required String code}) async {
    final base = await fetchAccountProfile();
    return base.email;
  }

  @override
  Future<bool> setTradeEmails({required bool enabled}) async {
    final base = await fetchAccountProfile();
    _currentUser = base.copyWith(tradeEmails: enabled);
    return enabled;
  }

  @override
  Future<AiEngineBriefing> fetchEngineBriefing() async {
    return const AiEngineBriefing(
      regimeHeadline: 'Dollar falling, markets uneasy',
      drivers: ['Yield spread widening', 'VIX elevated', 'Gold bid'],
      confidencePct: 85,
      riskWatchNote:
          'Risk Desk scaling FX position size conservatively while VIX sits near 26.8.',
      newsReportsRead: 40,
      eventsRead: 1,
      totalMarkets: 56,
      interestRatesTracked: 8,
      fearIndexVix: 26.8,
      cycleIntervalHours: 3,
      nextCycleRemaining: Duration(hours: 1, minutes: 42),
      analystOnDuty: true,
      riskDeskOnDuty: true,
      moodTiles: [
        AssetMoodTile(
            asset: 'US dollar', mood: 'SOFTER', isPositive: false, isNeutral: false),
        AssetMoodTile(
            asset: 'Stock markets', mood: 'MIXED', isPositive: false, isNeutral: true),
        AssetMoodTile(
            asset: 'Oil', mood: 'FIRMER', isPositive: true, isNeutral: false),
        AssetMoodTile(
            asset: 'Crypto', mood: 'SOFTER', isPositive: false, isNeutral: false),
        AssetMoodTile(
            asset: 'Japanese yen', mood: 'STEADY', isPositive: true, isNeutral: true),
        AssetMoodTile(
            asset: 'Euro', mood: 'MIXED', isPositive: false, isNeutral: true),
      ],
      centralBankRates: [
        CentralBankRate(
            currency: 'AUD', bankName: 'RBA Australia', ratePct: 4.85, diffVsUsd: 0.97),
        CentralBankRate(
            currency: 'GBP', bankName: 'Bank of England', ratePct: 4.00, diffVsUsd: 0.13),
        CentralBankRate(
            currency: 'USD', bankName: 'Federal Reserve', ratePct: 3.88, diffVsUsd: 0.00),
        CentralBankRate(
            currency: 'NZD', bankName: 'RBNZ New Zealand', ratePct: 2.75, diffVsUsd: -1.13),
        CentralBankRate(
            currency: 'CAD', bankName: 'Bank of Canada', ratePct: 2.50, diffVsUsd: -1.38),
        CentralBankRate(
            currency: 'EUR', bankName: 'ECB Eurozone', ratePct: 2.50, diffVsUsd: -1.38),
        CentralBankRate(
            currency: 'JPY', bankName: 'Bank of Japan', ratePct: 1.25, diffVsUsd: -2.63),
        CentralBankRate(
            currency: 'CHF', bankName: 'Swiss National Bank', ratePct: 0.00, diffVsUsd: -3.88),
      ],
    );
  }

  @override
  Stream<List<MarketInstrument>> watchMarkets() => _marketsController.stream;

  @override
  List<MarketInstrument> currentMarketsSnapshot() => _markets;

  @override
  Future<List<CandleBar>> fetchCandles(
    String symbol,
    ChartTimeframe timeframe,
  ) async {
    final inst = _markets.firstWhere(
      (e) => e.symbol == symbol,
      orElse: () => _markets.first,
    );
    final seed = symbol.codeUnits.fold<int>(0, (a, b) => a + b);
    final r = Random(seed + timeframe.index * 17);
    const count = 72;
    final now = DateTime.now();

    // Scale per-candle range proportionally to price & timeframe so candles
    // always fill the chart cleanly across Forex, Gold, Oil, Indices & Crypto.
    final tfScale =
        sqrt(max(1, timeframe.duration.inMinutes) / 60.0).clamp(0.45, 3.0);
    final stepVol = max(1e-5, inst.bid * 0.0022 * tfScale);

    // Build backwards from live `inst.bid` so there is no discontinuity jump.
    final reversed = <CandleBar>[];
    var nextClose = inst.bid;
    for (int i = 0; i < count; i++) {
      final t = now.subtract(timeframe.duration * i);
      final delta = (r.nextDouble() - 0.47) * stepVol;
      final open = max(0.0001, nextClose - delta);
      final close = nextClose;
      final wickUp = (0.15 + r.nextDouble() * 0.55) * stepVol;
      final wickDown = (0.15 + r.nextDouble() * 0.55) * stepVol;
      final high = max(open, close) + wickUp;
      final low = max(0.0001, min(open, close) - wickDown);
      final vol = 180 + r.nextDouble() * 820;
      reversed.add(CandleBar(
        time: t,
        open: open,
        high: high,
        low: low,
        close: close,
        volume: vol,
      ));
      nextClose = open;
    }
    return reversed.reversed.toList(growable: false);
  }

  @override
  Future<void> toggleFavourite(String symbol) async {
    _markets = _markets
        .map((m) =>
            m.symbol == symbol ? m.copyWith(isFavourite: !m.isFavourite) : m)
        .toList(growable: false);
    _marketsController.add(_markets);
  }

  @override
  Future<AccountSummary> fetchAccountSummary(AccountMode mode) async {
    final positions = await fetchPositions(mode);
    final open = positions.where((p) => p.isOpen && !p.isPending);
    double openPl = 0;
    double usedMargin = 0;
    int aiCount = 0;
    for (final p in open) {
      final m = _markets.firstWhere(
        (x) => x.symbol == p.symbol,
        orElse: () => _markets.first,
      );
      openPl += p.floatingPl(m.bid, m.decimals);
      usedMargin += p.lots * 220.0;
      if (p.actor == TradeActor.ai) aiCount++;
    }
    return AccountSummary(
      mode: mode,
      balance: mode == AccountMode.practice ? _practiceBalance : _realBalance,
      usedMargin: usedMargin,
      closedPl:
          mode == AccountMode.practice ? _practiceClosedPl : _realClosedPl,
      openPl: openPl,
      activeAiTrades: aiCount,
      aiTradingEnabled: _aiSettings.enabled,
      serverIsLive: mode == AccountMode.real,
      realCash: _realBalance,
      withdrawable: mode == AccountMode.real ? _realBalance : 0.0,
    );
  }

  @override
  Future<List<TradePosition>> fetchPositions(AccountMode mode) async {
    return List.unmodifiable(
        mode == AccountMode.practice ? _practicePositions : _realPositions);
  }

  @override
  Future<TradePosition> placeOrder({
    required AccountMode mode,
    required String symbol,
    required OrderSide side,
    required OrderType orderType,
    required double lots,
    double? limitOrStopPrice,
    double? stopLoss,
    double? takeProfit,
    int? trailingStopPips,
  }) async {
    final m = _markets.firstWhere((e) => e.symbol == symbol);
    final price = orderType == OrderType.market
        ? (side == OrderSide.buy ? m.ask : m.bid)
        : (limitOrStopPrice ?? m.bid);

    final pos = TradePosition(
      id: 'ord-${DateTime.now().millisecondsSinceEpoch}',
      symbol: symbol,
      side: side,
      orderType: orderType,
      actor: TradeActor.user,
      lots: lots,
      entryPrice: price,
      currentPrice: price,
      stopLoss: stopLoss,
      takeProfit: takeProfit,
      trailingStopPips: trailingStopPips,
      openedAt: DateTime.now(),
      isOpen: orderType == OrderType.market,
      isPending: orderType != OrderType.market,
    );

    if (mode == AccountMode.practice) {
      _practicePositions.insert(0, pos);
    } else {
      _realPositions.insert(0, pos);
    }
    return pos;
  }

  @override
  Future<void> closePosition(AccountMode mode, String positionId) async {
    final list =
        mode == AccountMode.practice ? _practicePositions : _realPositions;
    final idx = list.indexWhere((e) => e.id == positionId);
    if (idx == -1) return;
    final p = list[idx];
    final m = _markets.firstWhere(
      (x) => x.symbol == p.symbol,
      orElse: () => _markets.first,
    );
    final pl = p.floatingPl(m.bid, m.decimals);
    list[idx] = p.copyWith(
      isOpen: false,
      isPending: false,
      closedAt: DateTime.now(),
      realizedPl: pl,
      currentPrice: m.bid,
    );
    if (mode == AccountMode.practice) {
      _practiceBalance += pl;
      _practiceClosedPl += pl;
    } else {
      _realBalance += pl;
      _realClosedPl += pl;
    }
  }

  @override
  Future<void> modifyPositionSlTp({
    required AccountMode mode,
    required String positionId,
    double? stopLoss,
    double? takeProfit,
    int? trailingStopPips,
    bool clearStopLoss = false,
    bool clearTakeProfit = false,
    bool clearTrailing = false,
  }) async {
    final list =
        mode == AccountMode.practice ? _practicePositions : _realPositions;
    final idx = list.indexWhere((e) => e.id == positionId);
    if (idx == -1) return;
    list[idx] = list[idx].copyWith(
      stopLoss: stopLoss,
      takeProfit: takeProfit,
      trailingStopPips: clearTrailing ? null : trailingStopPips,
      clearStopLoss: clearStopLoss,
      clearTakeProfit: clearTakeProfit,
    );
  }

  @override
  Future<String> reversePosition(AccountMode mode, String positionId) async {
    final list =
        mode == AccountMode.practice ? _practicePositions : _realPositions;
    final idx = list.indexWhere((e) => e.id == positionId);
    if (idx == -1) return 'Position not found.';
    final orig = list[idx];
    await closePosition(mode, positionId);
    final newSide =
        orig.side == OrderSide.buy ? OrderSide.sell : OrderSide.buy;
    await placeOrder(
      mode: mode,
      symbol: orig.symbol,
      side: newSide,
      orderType: OrderType.market,
      lots: orig.lots,
    );
    return 'Reversed ${orig.symbol} to ${newSide.label.toUpperCase()} ${orig.lots.toStringAsFixed(2)} lots.';
  }

  @override
  Future<int> closeAllPositions(
    AccountMode mode, {
    String which = 'all',
    String? symbol,
  }) async {
    final list =
        mode == AccountMode.practice ? _practicePositions : _realPositions;
    final openIds = list
        .where(
          (p) =>
              p.isOpen &&
              !p.isPending &&
              (symbol == null || p.symbol == symbol),
        )
        .map((p) => p.id)
        .toList();
    for (final id in openIds) {
      await closePosition(mode, id);
    }
    return openIds.length;
  }

  @override
  Future<void> cancelPendingOrder(AccountMode mode, String orderId) async {
    final list =
        mode == AccountMode.practice ? _practicePositions : _realPositions;
    list.removeWhere((e) => e.id == orderId && e.isPending);
  }

  @override
  Future<void> modifyPendingOrder({
    required AccountMode mode,
    required String orderId,
    required double lots,
    required double price,
    double? limitPrice,
    double? stopLoss,
    double? takeProfit,
  }) async {
    final list =
        mode == AccountMode.practice ? _practicePositions : _realPositions;
    final idx = list.indexWhere((e) => e.id == orderId && e.isPending);
    if (idx == -1) return;
    list[idx] = list[idx].copyWith(
      lots: lots,
      entryPrice: price,
      currentPrice: price,
      limitPrice: limitPrice,
      stopLoss: stopLoss,
      takeProfit: takeProfit,
      clearStopLoss: stopLoss == null,
      clearTakeProfit: takeProfit == null,
    );
  }

  @override
  Future<TraderSentiment> fetchSentiment(String symbol) async {
    final inst = _markets.where((m) => m.symbol == symbol).firstOrNull;
    final buyPct = (inst?.sentimentBuyPct ?? 56).round().clamp(1, 99);
    return TraderSentiment(
      symbol: symbol,
      available: true,
      longPct: buyPct,
      shortPct: 100 - buyPct,
      traders: 14,
    );
  }

  @override
  Future<LiveAiView> fetchAiView() async {
    return LiveAiView(
      acting: _aiSettings.enabled,
      decided: true,
      stance: _aiSettings.enabled ? 'Long USD & High Carry' : 'Market Brief',
      note:
          'Dual-AI scans G10 rate differentials every 3 hours while keeping VIX risk caps active.',
      confidence: 85,
      marketRegime: 'Dollar rising, markets calm',
      marketSummary: 'AUD, USD and GBP lead carry yields while JPY trails.',
      legs: const [
        AiViewLeg(
          symbol: 'AUDUSD',
          side: 'BUY',
          weight: 0.35,
          reason: 'Top G10 yield differential (+0.97% vs USD).',
        ),
        AiViewLeg(
          symbol: 'USDJPY',
          side: 'BUY',
          weight: 0.25,
          reason: '+2.63% USD policy rate advantage over BoJ.',
        ),
      ],
    );
  }

  final List<PriceAlert> _mockAlerts = [];

  @override
  Future<List<PriceAlert>> fetchAlerts() async =>
      List.unmodifiable(_mockAlerts);

  @override
  Future<PriceAlert> createPriceAlert({
    required String symbol,
    required double price,
  }) async {
    final inst = _markets.where((m) => m.symbol == symbol).firstOrNull;
    final ref = inst?.bid ?? price;
    final alert = PriceAlert(
      id: 'alrt-${DateTime.now().millisecondsSinceEpoch}',
      symbol: symbol,
      direction: price >= ref ? 'ABOVE' : 'BELOW',
      price: price,
      status: 'ACTIVE',
      createdAt: DateTime.now(),
      decimals: inst?.decimals ?? 5,
    );
    _mockAlerts.insert(0, alert);
    return alert;
  }

  @override
  Future<void> cancelPriceAlert(String alertId) async {
    _mockAlerts.removeWhere((a) => a.id == alertId);
  }

  @override
  bool isCandleFallback(String symbol, ChartTimeframe timeframe) => false;

  @override
  Future<AiSettings> fetchAiSettings() async => _aiSettings;

  @override
  Future<AiSettings> updateAiSettings(AiSettings next) async {
    _aiSettings = next;
    return _aiSettings;
  }

  @override
  Future<void> setTradingMode({required bool aiEnabled}) async {
    _aiSettings = _aiSettings.copyWith(enabled: aiEnabled);
  }

  @override
  Future<List<AiDecisionLog>> fetchAiDecisionLogs() async {
    final now = DateTime.now();
    return [
      AiDecisionLog(
        id: 'log-1',
        symbol: 'AUDUSD',
        action: 'OPEN BUY 0.25 LOTS',
        approved: true,
        analystReason:
            'AUD holds highest G10 rate (4.85% vs USD 3.88%) with softer USD macro drivers.',
        riskDeskReview:
            'Approved after 15% volatility cut (VIX 26.8). Portfolio exposure within 4-trade cap.',
        timestamp: now.subtract(const Duration(hours: 2, minutes: 20)),
      ),
      AiDecisionLog(
        id: 'log-2',
        symbol: 'EURUSD',
        action: 'BUY 0.20 LOTS (SKIPPED)',
        approved: false,
        analystReason:
            'Short-term Euro stabilization flagged against softer US dollar.',
        riskDeskReview:
            'Rejected by Risk Desk: EUR rate (2.50%) pays -1.38% below USD; carry alignment unfavorable.',
        timestamp: now.subtract(const Duration(hours: 3, minutes: 5)),
      ),
      AiDecisionLog(
        id: 'log-3',
        symbol: 'USDJPY',
        action: 'OPEN BUY 0.15 LOTS',
        approved: true,
        analystReason:
            'Wide +2.63% USD/JPY rate differential with steady Yen structure.',
        riskDeskReview:
            'Approved with Tight/Standard volatility SL and 1.5x automatic Take-Profit.',
        timestamp: now.subtract(const Duration(hours: 5, minutes: 10)),
      ),
    ];
  }

  @override
  Future<List<WalletTransaction>> fetchWalletTransactions() async =>
      List.unmodifiable(_transactions);

  @override
  Future<String> topUpPracticeFunds({required double amountUsd}) async {
    _practiceBalance += amountUsd;
    final tx = WalletTransaction(
      id: 'tx-prac-${DateTime.now().millisecondsSinceEpoch}',
      type: WalletTxType.deposit,
      amountUsd: amountUsd,
      network: 'Practice Funds',
      address: 'Virtual Demo Ledger',
      txHash: 'Instant virtual credit',
      status: WalletTxStatus.confirmed,
      createdAt: DateTime.now(),
    );
    _transactions.insert(0, tx);
    return '\$${amountUsd.toStringAsFixed(0)} practice money added.';
  }

  @override
  Future<WalletTransaction> requestDeposit({required double amountUsd}) async {
    final tx = WalletTransaction(
      id: 'tx-${DateTime.now().millisecondsSinceEpoch}',
      type: WalletTxType.deposit,
      amountUsd: amountUsd,
      network: 'USDT (TRC-20)',
      address: 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
      txHash: 'Pending Tron confirmation...',
      status: WalletTxStatus.pending,
      createdAt: DateTime.now(),
    );
    _transactions.insert(0, tx);
    return tx;
  }

  @override
  Future<WalletTransaction> requestWithdrawal({
    required double amountUsd,
    required String trc20Address,
    String? code,
  }) async {
    final tx = WalletTransaction(
      id: 'tx-${DateTime.now().millisecondsSinceEpoch}',
      type: WalletTxType.withdrawal,
      amountUsd: amountUsd,
      network: 'USDT (TRC-20)',
      address: trc20Address,
      txHash: 'Queued for processing',
      status: WalletTxStatus.pending,
      createdAt: DateTime.now(),
    );
    _transactions.insert(0, tx);
    _realBalance = max(0, _realBalance - amountUsd);
    return tx;
  }

  @override
  Future<String> registerDeviceToken({
    required String token,
    required String platform,
  }) async => '200 ok';

  @override
  Future<void> unregisterDeviceToken(String token) async {}

  static List<MarketInstrument> build56Markets() {
    List<double> spark(double base, double step) => List.generate(
          16,
          (i) => base + sin(i * 0.55) * step + (i - 8) * step * 0.08,
        );

    MarketInstrument item(
      String sym,
      String name,
      MarketCategory cat,
      double bid,
      double spread,
      double chg,
      int dec, {
      bool fav = false,
      double sent = 56,
      String bias = 'Bullish',
      String note = 'Aligned with macro carry & momentum filters.',
    }) {
      return MarketInstrument(
        symbol: sym,
        displayName: name,
        category: cat,
        bid: bid,
        ask: bid + spread,
        changePct: chg,
        decimals: dec,
        isFavourite: fav,
        sentimentBuyPct: sent,
        aiBias: bias,
        aiSummary: note,
        sparkline: spark(bid, spread * 4),
      );
    }

    // 56 markets across Forex (28), Metals (6), Energy (4), Indices (10), Crypto (8)
    return [
      // 7 Major USD Forex Pairs + 21 Crosses = 28 Forex
      item('EURUSD', 'Euro / US Dollar', MarketCategory.forex, 1.09763, 0.00009, 0.34, 5, fav: true, sent: 61, bias: 'Mixed', note: 'ECB 2.50% vs Fed 3.88% (-1.38% carry); Risk Desk cautious.'),
      item('GBPUSD', 'British Pound / US Dollar', MarketCategory.forex, 1.31212, 0.00012, 0.42, 5, fav: true, sent: 64, bias: 'Bullish', note: 'BoE 4.00% (+0.13% vs USD) supports carry bid.'),
      item('AUDUSD', 'Australian Dollar / US Dollar', MarketCategory.forex, 0.66683, 0.00011, 0.68, 5, fav: true, sent: 72, bias: 'Bullish', note: 'Top G10 carry currency at 4.85% (+0.97% vs USD).'),
      item('NZDUSD', 'New Zealand Dollar / US Dollar', MarketCategory.forex, 0.54862, 0.00015, -0.18, 5, sent: 48, bias: 'Bearish', note: 'RBNZ at 2.75% trails USD by -1.13%.'),
      item('USDJPY', 'US Dollar / Japanese Yen', MarketCategory.forex, 159.345, 0.014, 0.51, 3, fav: true, sent: 69, bias: 'Bullish', note: 'Wide +2.63% USD yield edge over BoJ 1.25%.'),
      item('USDCHF', 'US Dollar / Swiss Franc', MarketCategory.forex, 0.83459, 0.00013, 0.21, 5, sent: 58, bias: 'Bullish', note: 'SNB 0.00% leaves largest +3.88% USD carry gap.'),
      item('USDCAD', 'US Dollar / Canadian Dollar', MarketCategory.forex, 1.42352, 0.00014, -0.14, 5, sent: 53, bias: 'Neutral', note: 'Firm oil prices temper USD carry strength vs CAD 2.50%.'),
      item('EURGBP', 'Euro / British Pound', MarketCategory.forex, 0.83651, 0.00012, -0.19, 5),
      item('EURJPY', 'Euro / Japanese Yen', MarketCategory.forex, 174.912, 0.018, 0.44, 3),
      item('GBPJPY', 'British Pound / Japanese Yen', MarketCategory.forex, 209.084, 0.024, 0.77, 3),
      item('AUDJPY', 'Australian Dollar / Japanese Yen', MarketCategory.forex, 106.256, 0.016, 0.89, 3),
      item('NZDJPY', 'New Zealand Dollar / Japanese Yen', MarketCategory.forex, 87.420, 0.019, 0.12, 3),
      item('CADJPY', 'Canadian Dollar / Japanese Yen', MarketCategory.forex, 111.930, 0.017, 0.35, 3),
      item('CHFJPY', 'Swiss Franc / Japanese Yen', MarketCategory.forex, 190.915, 0.022, 0.28, 3),
      item('EURAUD', 'Euro / Australian Dollar', MarketCategory.forex, 1.64602, 0.00021, -0.31, 5),
      item('EURNZD', 'Euro / New Zealand Dollar', MarketCategory.forex, 2.00068, 0.00025, 0.29, 5),
      item('EURCAD', 'Euro / Canadian Dollar', MarketCategory.forex, 1.56248, 0.00019, 0.11, 5),
      item('EURCHF', 'Euro / Swiss Franc', MarketCategory.forex, 0.91605, 0.00014, 0.16, 5),
      item('GBPAUD', 'British Pound / Australian Dollar', MarketCategory.forex, 1.96765, 0.00024, -0.22, 5),
      item('GBPNZD', 'British Pound / New Zealand Dollar', MarketCategory.forex, 2.39162, 0.00028, 0.38, 5),
      item('GBPCAD', 'British Pound / Canadian Dollar', MarketCategory.forex, 1.86780, 0.00022, 0.26, 5),
      item('GBPCHF', 'British Pound / Swiss Franc', MarketCategory.forex, 1.09508, 0.00018, 0.33, 5),
      item('AUDNZD', 'Australian Dollar / New Zealand Dollar', MarketCategory.forex, 1.21545, 0.00017, 0.54, 5),
      item('AUDCAD', 'Australian Dollar / Canadian Dollar', MarketCategory.forex, 0.94922, 0.00016, 0.41, 5),
      item('AUDCHF', 'Australian Dollar / Swiss Franc', MarketCategory.forex, 0.55652, 0.00015, 0.47, 5),
      item('NZDCAD', 'New Zealand Dollar / Canadian Dollar', MarketCategory.forex, 0.78095, 0.00018, -0.09, 5),
      item('NZDCHF', 'New Zealand Dollar / Swiss Franc', MarketCategory.forex, 0.45785, 0.00016, -0.05, 5),
      item('CADCHF', 'Canadian Dollar / Swiss Franc', MarketCategory.forex, 0.58625, 0.00015, 0.14, 5),

      // Metals (6)
      item('XAUUSD', 'Gold / US Dollar', MarketCategory.metals, 3693.10, 0.45, 1.12, 2, fav: true, sent: 74, bias: 'Bullish', note: 'Safe-haven demand + softer USD underpins Gold strength.'),
      item('XAGUSD', 'Silver / US Dollar', MarketCategory.metals, 41.84, 0.03, 0.95, 2),
      item('XPTUSD', 'Platinum / US Dollar', MarketCategory.metals, 1042.50, 1.40, 0.42, 2),
      item('XPDUSD', 'Palladium / US Dollar', MarketCategory.metals, 1128.20, 2.10, -0.35, 2),
      item('XAUEUR', 'Gold / Euro', MarketCategory.metals, 3364.60, 0.60, 0.88, 2),
      item('XCUUSD', 'Copper / US Dollar', MarketCategory.metals, 4.62, 0.01, 0.54, 2),

      // Energy (4)
      item('USOIL', 'WTI Crude Oil', MarketCategory.energy, 86.24, 0.04, 1.45, 2, fav: true, sent: 66, bias: 'Bullish', note: 'Supply tightness keeps Oil firmer on AI mood radar.'),
      item('UKOIL', 'Brent Crude Oil', MarketCategory.energy, 89.78, 0.05, 1.32, 2),
      item('NATGAS', 'Natural Gas', MarketCategory.energy, 3.18, 0.01, -0.62, 2),
      item('GASOIL', 'Low Sulphur Gasoil', MarketCategory.energy, 784.50, 0.90, 0.74, 2),

      // Indices (10)
      item('SPX', 'S&P 500 Index', MarketCategory.indices, 7182.78, 0.80, -0.24, 2, fav: true, sent: 52, bias: 'Mixed', note: 'Equities mixed as VIX fear index reads 26.8.'),
      item('NDX', 'Nasdaq 100 Index', MarketCategory.indices, 24185.40, 1.90, -0.41, 2),
      item('US30', 'Dow Jones 30', MarketCategory.indices, 46910.20, 2.50, 0.11, 2),
      item('GER40', 'DAX 40 Germany', MarketCategory.indices, 22480.60, 1.60, 0.19, 2),
      item('UK100', 'FTSE 100 UK', MarketCategory.indices, 8742.30, 1.10, 0.27, 2),
      item('JP225', 'Nikkei 225 Japan', MarketCategory.indices, 41260.00, 5.00, 0.36, 2),
      item('FRA40', 'CAC 40 France', MarketCategory.indices, 8190.40, 1.20, -0.12, 2),
      item('AUS200', 'ASX 200 Australia', MarketCategory.indices, 8455.80, 1.30, 0.48, 2),
      item('HK50', 'Hang Seng 50', MarketCategory.indices, 21430.50, 4.00, -0.58, 2),
      item('EU50', 'Euro Stoxx 50', MarketCategory.indices, 5342.10, 1.00, 0.08, 2),

      // Crypto (8)
      item('BTCUSD', 'Bitcoin / US Dollar', MarketCategory.crypto, 94210.00, 32.00, -1.24, 2, fav: true, sent: 59, bias: 'Mixed', note: 'Crypto softer alongside elevated macro caution.'),
      item('ETHUSD', 'Ethereum / US Dollar', MarketCategory.crypto, 3184.50, 2.40, -1.48, 2),
      item('SOLUSD', 'Solana / US Dollar', MarketCategory.crypto, 184.20, 0.25, -2.10, 2),
      item('XRPUSD', 'Ripple / US Dollar', MarketCategory.crypto, 2.14, 0.01, 0.85, 2),
      item('BNBUSD', 'BNB / US Dollar', MarketCategory.crypto, 642.80, 0.80, -0.62, 2),
      item('ADAUSD', 'Cardano / US Dollar', MarketCategory.crypto, 0.89, 0.01, -1.15, 2),
      item('DOGEUSD', 'Dogecoin / US Dollar', MarketCategory.crypto, 0.24, 0.01, -1.90, 2),
      item('LTCUSD', 'Litecoin / US Dollar', MarketCategory.crypto, 112.40, 0.20, -0.45, 2),
    ];
  }
}
