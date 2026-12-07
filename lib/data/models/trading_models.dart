import 'market_models.dart';

/// Practice ($1,000+ free) vs Real money ($100 manual / $2,000 AI min).
enum AccountMode {
  practice('Practice', 'Virtual funds'),
  real('Real', 'USDT TRC-20');

  const AccountMode(this.label, this.subtitle);
  final String label;
  final String subtitle;
}

enum OrderSide {
  buy('Buy'),
  sell('Sell');

  const OrderSide(this.label);
  final String label;
}

enum OrderType {
  market('Market'),
  limit('Limit'),
  stop('Stop'),
  stopLimit('Stop Limit');

  const OrderType(this.label);
  final String label;
}

enum TradeActor {
  user('You'),
  ai('AI');

  const TradeActor(this.label);
  final String label;
}

/// Authenticated user profile.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    this.mobile,
    required this.emailVerified,
    this.memberSince,
    this.tradeEmails = true,
  });

  final String id;
  final String name;
  final String email;
  final String? mobile;
  final bool emailVerified;
  final DateTime? memberSince;
  final bool tradeEmails;

  UserProfile copyWith({
    String? id,
    String? name,
    String? email,
    String? mobile,
    bool? emailVerified,
    DateTime? memberSince,
    bool? tradeEmails,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      mobile: mobile ?? this.mobile,
      emailVerified: emailVerified ?? this.emailVerified,
      memberSince: memberSince ?? this.memberSince,
      tradeEmails: tradeEmails ?? this.tradeEmails,
    );
  }
}

/// Account equity & margin summary for Practice or Real mode.
class AccountSummary {
  const AccountSummary({
    required this.mode,
    required this.balance,
    required this.usedMargin,
    required this.closedPl,
    required this.openPl,
    required this.activeAiTrades,
    this.aiTradingEnabled = false,
    this.serverIsLive = false,
    this.realCash = 0.0,
    this.withdrawable = 0.0,
  });

  final AccountMode mode;
  final double balance;
  final double usedMargin;
  final double closedPl;
  final double openPl;
  final int activeAiTrades;
  final bool aiTradingEnabled;
  /// True when the backend account has graduated permanently to real-money live mode.
  final bool serverIsLive;
  /// Confirmed real USDT balance on the backend (0 while unfunded on practice).
  final double realCash;
  /// Withdrawable real USDT amount reported by the backend.
  final double withdrawable;

  bool get isViewingUnfundedReal =>
      mode == AccountMode.real && !serverIsLive && realCash <= 0;

  bool get isViewingRetiredPractice =>
      mode == AccountMode.practice && serverIsLive;

  double get equity => balance + openPl;
  double get freeMargin => (equity - usedMargin).clamp(0, double.infinity);
  double get marginLevelPct =>
      usedMargin <= 0 ? 999.0 : (equity / usedMargin) * 100.0;
  bool get isNearNegativeBalanceProtection =>
      balance > 0 && equity <= balance * 0.25;
}

/// Open, pending, or closed position shown across Trade, Portfolio, and AI tabs.
class TradePosition {
  const TradePosition({
    required this.id,
    required this.symbol,
    required this.side,
    required this.orderType,
    required this.actor,
    required this.lots,
    required this.entryPrice,
    required this.currentPrice,
    required this.openedAt,
    required this.isOpen,
    this.isPending = false,
    this.limitPrice,
    this.stopLoss,
    this.takeProfit,
    this.trailingStopPips,
    this.closedAt,
    this.realizedPl,
    this.analystReason,
    this.riskDeskNote,
  });

  final String id;
  final String symbol;
  final OrderSide side;
  final OrderType orderType;
  final TradeActor actor;
  final double lots;
  final double entryPrice;
  final double currentPrice;
  final DateTime openedAt;
  final bool isOpen;
  final bool isPending;
  final double? limitPrice;
  final double? stopLoss;
  final double? takeProfit;
  final int? trailingStopPips;
  final DateTime? closedAt;
  final double? realizedPl;
  final String? analystReason;
  final String? riskDeskNote;

  double floatingPl(double livePrice, int decimals) {
    if (!isOpen) return realizedPl ?? 0;
    final diff = side == OrderSide.buy
        ? (livePrice - entryPrice)
        : (entryPrice - livePrice);
    // Approximate USD pip/point multiplier per symbol class for UI preview.
    final multiplier = symbol.contains('JPY')
        ? 650.0
        : symbol.contains('XAU')
            ? 100.0
            : symbol.contains('OIL')
                ? 100.0
                : symbol.contains('BTC')
                    ? 1.0
                    : symbol.contains('SPX') || symbol.contains('NDX')
                        ? 10.0
                        : 100000.0;
    return diff * lots * multiplier;
  }

  TradePosition copyWith({
    double? lots,
    double? entryPrice,
    double? currentPrice,
    double? limitPrice,
    double? stopLoss,
    double? takeProfit,
    int? trailingStopPips,
    bool clearStopLoss = false,
    bool clearTakeProfit = false,
    bool? isOpen,
    bool? isPending,
    DateTime? closedAt,
    double? realizedPl,
  }) {
    return TradePosition(
      id: id,
      symbol: symbol,
      side: side,
      orderType: orderType,
      actor: actor,
      lots: lots ?? this.lots,
      entryPrice: entryPrice ?? this.entryPrice,
      currentPrice: currentPrice ?? this.currentPrice,
      openedAt: openedAt,
      isOpen: isOpen ?? this.isOpen,
      isPending: isPending ?? this.isPending,
      limitPrice: limitPrice ?? this.limitPrice,
      stopLoss: clearStopLoss ? null : (stopLoss ?? this.stopLoss),
      takeProfit: clearTakeProfit ? null : (takeProfit ?? this.takeProfit),
      trailingStopPips: trailingStopPips ?? this.trailingStopPips,
      closedAt: closedAt ?? this.closedAt,
      realizedPl: realizedPl ?? this.realizedPl,
      analystReason: analystReason,
      riskDeskNote: riskDeskNote,
    );
  }
}

/// Server-computed buy vs sell trader sentiment for an instrument.
class TraderSentiment {
  const TraderSentiment({
    required this.symbol,
    required this.available,
    this.longPct = 50,
    this.shortPct = 50,
    this.traders = 0,
    this.reason,
  });

  final String symbol;
  final bool available;
  final int longPct;
  final int shortPct;
  final int traders;
  final String? reason;
}

/// Individual trade leg in Dual-AI's current book (`/api/trade/ai-view`).
class AiViewLeg {
  const AiViewLeg({
    required this.symbol,
    required this.side,
    required this.reason,
    this.weight,
  });

  final String symbol;
  final String side;
  final double? weight;
  final String reason;
}

/// Live AI assessment from `/api/trade/ai-view`.
class LiveAiView {
  const LiveAiView({
    required this.acting,
    required this.decided,
    required this.stance,
    required this.note,
    this.confidence,
    this.marketRegime,
    this.marketSummary,
    this.legs = const [],
    this.aiNeeds = 0.0,
    this.aiMin = 2000.0,
  });

  final bool acting;
  final bool decided;
  final String stance;
  final String note;
  final double? confidence;
  final String? marketRegime;
  final String? marketSummary;
  final List<AiViewLeg> legs;
  final double aiNeeds;
  final double aiMin;
}

/// User-configured target price alert (`ABOVE` or `BELOW`).
class PriceAlert {
  const PriceAlert({
    required this.id,
    required this.symbol,
    required this.direction,
    required this.price,
    required this.status,
    required this.createdAt,
    this.hitPrice,
    this.decimals = 5,
  });

  final String id;
  final String symbol;
  final String direction;
  final double price;
  final String status;
  final DateTime createdAt;
  final double? hitPrice;
  final int decimals;

  bool get isActive => status == 'ACTIVE';
  bool get isTriggered => status == 'TRIGGERED';
}

enum WalletTxType { deposit, withdrawal }

enum WalletTxStatus { completed, pending, confirmed }

/// USDT TRC-20 deposit or withdrawal ledger item.
class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.type,
    required this.amountUsd,
    required this.network,
    required this.address,
    required this.txHash,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final WalletTxType type;
  final double amountUsd;
  final String network;
  final String address;
  final String txHash;
  final WalletTxStatus status;
  final DateTime createdAt;
}

/// Computes live USD floating P/L for an open position from live market ticks,
/// matching the backend's `mark_price` (bid for Buy, ask for Sell) and currency conversion.
double computePositionFloatingPl(
  TradePosition pos,
  List<MarketInstrument> markets,
) {
  if (!pos.isOpen) return pos.realizedPl ?? 0.0;
  final inst = markets.where((m) => m.symbol == pos.symbol).firstOrNull;
  if (inst == null) return pos.realizedPl ?? 0.0;
  final markPrice = pos.side == OrderSide.buy ? inst.bid : inst.ask;
  if (pos.entryPrice <= 0 || markPrice <= 0) {
    return pos.realizedPl ?? 0.0;
  }

  final move = pos.side == OrderSide.buy
      ? (markPrice - pos.entryPrice)
      : (pos.entryPrice - markPrice);
  final contract = inst.contractSize ?? _fallbackContractSize(pos.symbol);
  final inQuote = pos.lots * contract * move;
  final converted = _convertQuoteAmountToUsd(
    inQuote: inQuote,
    symbol: pos.symbol,
    category: inst.category,
    quoteCurrency: inst.quoteCurrency,
    refPrice: markPrice,
    markets: markets,
  );
  return converted ?? pos.floatingPl(markPrice, inst.decimals);
}

/// Converts a quote-currency amount to USD using live market crosses.
double? _convertQuoteAmountToUsd({
  required double inQuote,
  required String symbol,
  required MarketCategory category,
  required String? quoteCurrency,
  required double refPrice,
  required List<MarketInstrument> markets,
}) {
  final quoteCcy =
      (quoteCurrency ?? _fallbackQuoteCurrency(symbol)).toUpperCase();
  if (quoteCcy == 'USD') return inQuote;
  if (symbol.startsWith('USD') && category == MarketCategory.forex && refPrice > 0) {
    return inQuote / refPrice;
  }
  final direct = markets.where((m) => m.symbol == '${quoteCcy}USD').firstOrNull;
  if (direct != null && direct.bid > 0) {
    return inQuote * ((direct.bid + direct.ask) / 2.0);
  }
  final inverse =
      markets.where((m) => m.symbol == 'USD$quoteCcy').firstOrNull;
  if (inverse != null && inverse.bid > 0) {
    return inQuote / ((inverse.bid + inverse.ask) / 2.0);
  }
  return null;
}

/// Estimates USD value per 1 pip movement for [lots] of [inst].
double estimateUsdPerPip(
  MarketInstrument inst,
  double lots,
  List<MarketInstrument> markets,
) {
  final contract = inst.contractSize ?? _fallbackContractSize(inst.symbol);
  final pip = inst.pipSize ??
      (inst.symbol.contains('JPY')
          ? 0.01
          : inst.decimals <= 2
              ? 0.01
              : 0.0001);
  final inQuote = lots * contract * pip;
  final converted = _convertQuoteAmountToUsd(
    inQuote: inQuote,
    symbol: inst.symbol,
    category: inst.category,
    quoteCurrency: inst.quoteCurrency,
    refPrice: inst.bid,
    markets: markets,
  );
  return (converted ?? inQuote).abs();
}

/// Estimates required USD margin for [lots] at [leverage].
double estimateRequiredMarginUsd(
  MarketInstrument inst,
  double lots,
  double price,
  int leverage,
  List<MarketInstrument> markets,
) {
  final lev = leverage <= 0 ? 5 : leverage;
  final contract = inst.contractSize ?? _fallbackContractSize(inst.symbol);
  final notionalInQuote = lots * contract * price;
  final usdNotional = _convertQuoteAmountToUsd(
        inQuote: notionalInQuote,
        symbol: inst.symbol,
        category: inst.category,
        quoteCurrency: inst.quoteCurrency,
        refPrice: price,
        markets: markets,
      ) ??
      notionalInQuote;
  return (usdNotional.abs() / lev).clamp(0.0, double.infinity);
}

double _fallbackContractSize(String symbol) {
  if (symbol.contains('XAU') || symbol.contains('XPT') || symbol.contains('XPD')) {
    return 100.0;
  }
  if (symbol.contains('XAG')) return 5000.0;
  if (symbol.contains('XCU')) return 25000.0;
  if (symbol.contains('OIL')) return 1000.0;
  if (symbol.contains('NATGAS')) return 10000.0;
  if (symbol.contains('GASOIL')) return 100.0;
  if (symbol.startsWith('BTC') ||
      symbol.startsWith('ETH') ||
      symbol.startsWith('SOL') ||
      symbol.startsWith('XRP') ||
      symbol.startsWith('BNB') ||
      symbol.startsWith('ADA') ||
      symbol.startsWith('DOGE') ||
      symbol.startsWith('LTC')) {
    return 1.0;
  }
  if (symbol == 'SPX' ||
      symbol == 'NDX' ||
      symbol == 'US30' ||
      symbol.contains('40') ||
      symbol.contains('100') ||
      symbol.contains('200') ||
      symbol.contains('225') ||
      symbol.contains('50')) {
    return 1.0;
  }
  return 100000.0;
}

String _fallbackQuoteCurrency(String symbol) {
  if (symbol.length == 6) return symbol.substring(3);
  if (symbol == 'GER40' || symbol == 'FRA40' || symbol == 'EU50') return 'EUR';
  if (symbol == 'UK100') return 'GBP';
  if (symbol == 'JP225') return 'JPY';
  if (symbol == 'AUS200') return 'AUD';
  if (symbol == 'HK50') return 'HKD';
  return 'USD';
}
