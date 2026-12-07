/// Market categories matching the 7 tabs in smartforex.online's terminal.
enum MarketCategory {
  all('All'),
  favourites('Favourites'),
  forex('Forex'),
  metals('Metals'),
  energy('Energy'),
  indices('Indices'),
  crypto('Crypto');

  const MarketCategory(this.label);
  final String label;
}

/// Supported chart timeframes in the native terminal.
enum ChartTimeframe {
  m1('M1', Duration(minutes: 1)),
  m5('M5', Duration(minutes: 5)),
  m15('M15', Duration(minutes: 15)),
  m30('M30', Duration(minutes: 30)),
  h1('H1', Duration(hours: 1)),
  h4('H4', Duration(hours: 4)),
  d1('D1', Duration(days: 1)),
  w1('W1', Duration(days: 7));

  const ChartTimeframe(this.label, this.duration);
  final String label;
  final Duration duration;
}

/// Live tradable instrument across Forex, Metals, Energy, Indices, and Crypto.
class MarketInstrument {
  const MarketInstrument({
    required this.symbol,
    required this.displayName,
    required this.category,
    required this.bid,
    required this.ask,
    required this.changePct,
    required this.decimals,
    required this.isFavourite,
    required this.sentimentBuyPct,
    required this.aiBias,
    required this.aiSummary,
    required this.sparkline,
    this.dayOpen,
    this.pipSize,
    this.liveSpreadPips,
    this.contractSize,
    this.quoteCurrency,
    this.minLot = 0.01,
    this.maxLot = 50.0,
    this.lotStep = 0.01,
    this.lastTickUp = true,
  });

  final String symbol;
  final String displayName;
  final MarketCategory category;
  final double bid;
  final double ask;
  final double changePct;
  final int decimals;
  final bool isFavourite;
  final double sentimentBuyPct;
  final String aiBias; // Bullish / Bearish / Neutral
  final String aiSummary;
  final List<double> sparkline;
  final double? dayOpen;
  final double? pipSize;
  final double? liveSpreadPips;
  final double? contractSize;
  final String? quoteCurrency;
  final double minLot;
  final double maxLot;
  final double lotStep;
  final bool lastTickUp;

  double get spreadPips {
    if (liveSpreadPips != null) return liveSpreadPips!;
    if (pipSize != null && pipSize! > 0) return (ask - bid) / pipSize!;
    final factor = decimals >= 4
        ? 10000.0
        : decimals >= 2
            ? 100.0
            : 10.0;
    return (ask - bid) * factor;
  }

  String formatPrice(double price) => price.toStringAsFixed(decimals);

  MarketInstrument copyWith({
    double? bid,
    double? ask,
    double? changePct,
    bool? isFavourite,
    double? sentimentBuyPct,
    List<double>? sparkline,
    double? dayOpen,
    double? pipSize,
    double? liveSpreadPips,
    double? contractSize,
    String? quoteCurrency,
    bool? lastTickUp,
  }) {
    return MarketInstrument(
      symbol: symbol,
      displayName: displayName,
      category: category,
      bid: bid ?? this.bid,
      ask: ask ?? this.ask,
      changePct: changePct ?? this.changePct,
      decimals: decimals,
      isFavourite: isFavourite ?? this.isFavourite,
      sentimentBuyPct: sentimentBuyPct ?? this.sentimentBuyPct,
      aiBias: aiBias,
      aiSummary: aiSummary,
      sparkline: sparkline ?? this.sparkline,
      dayOpen: dayOpen ?? this.dayOpen,
      pipSize: pipSize ?? this.pipSize,
      liveSpreadPips: liveSpreadPips ?? this.liveSpreadPips,
      contractSize: contractSize ?? this.contractSize,
      quoteCurrency: quoteCurrency ?? this.quoteCurrency,
      minLot: minLot,
      maxLot: maxLot,
      lotStep: lotStep,
      lastTickUp: lastTickUp ?? this.lastTickUp,
    );
  }
}

/// Single OHLCV bar rendered on the native candlestick chart.
class CandleBar {
  const CandleBar({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  final DateTime time;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  bool get isBullish => close >= open;
}
