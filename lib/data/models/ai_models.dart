/// AI intensity presets ("How hard it trades").
enum AiIntensity {
  conservative('Conservative', '0.6x', 0.6),
  balanced('Balanced', '1.0x', 1.0),
  dynamicMode('Dynamic', '1.25x', 1.25);

  const AiIntensity(this.label, this.multiplierLabel, this.multiplier);
  final String label;
  final String multiplierLabel;
  final double multiplier;
}

/// Stop-loss presets on new AI trades (TP is automatically 1.5x SL distance).
enum AiStopLossPreset {
  tight('Tight', '0.8x ATR'),
  standard('Standard', '1.2x ATR'),
  wide('Wide', '1.8x ATR'),
  off('Off', 'Manual SL');

  const AiStopLossPreset(this.label, this.detail);
  final String label;
  final String detail;
}

/// Controls whether only the user or AI as well may close AI-opened trades.
enum AiCloseAuthority {
  userOnly('You (Default)', 'AI only opens trades; you close manually or via SL/TP'),
  aiAsWell('AI as well', 'AI may close or scale down positions when macro shifts');

  const AiCloseAuthority(this.label, this.description);
  final String label;
  final String description;
}

/// Central bank interest rate entry for G10 carry ranking.
class CentralBankRate {
  const CentralBankRate({
    required this.currency,
    required this.bankName,
    required this.ratePct,
    required this.diffVsUsd,
  });

  final String currency;
  final String bankName;
  final double ratePct;
  final double diffVsUsd;
}

/// Market mood tile shown in "What's moving markets, read by our AI".
class AssetMoodTile {
  const AssetMoodTile({
    required this.asset,
    required this.mood,
    required this.isPositive,
    required this.isNeutral,
  });

  final String asset;
  final String mood;
  final bool isPositive;
  final bool isNeutral;
}

/// Live AI briefing payload corresponding to `GET /api/engine/live`.
class AiEngineBriefing {
  const AiEngineBriefing({
    required this.regimeHeadline,
    required this.drivers,
    required this.confidencePct,
    required this.riskWatchNote,
    required this.newsReportsRead,
    required this.eventsRead,
    required this.totalMarkets,
    required this.interestRatesTracked,
    required this.fearIndexVix,
    required this.cycleIntervalHours,
    required this.nextCycleRemaining,
    required this.analystOnDuty,
    required this.riskDeskOnDuty,
    required this.moodTiles,
    required this.centralBankRates,
  });

  final String regimeHeadline;
  final List<String> drivers;
  final int confidencePct;
  final String riskWatchNote;
  final int newsReportsRead;
  final int eventsRead;
  final int totalMarkets;
  final int interestRatesTracked;
  final double fearIndexVix;
  final int cycleIntervalHours;
  final Duration nextCycleRemaining;
  final bool analystOnDuty;
  final bool riskDeskOnDuty;
  final List<AssetMoodTile> moodTiles;
  final List<CentralBankRate> centralBankRates;
}

/// User-configurable Dual-AI trading settings matching `/guide` and dashboard.
class AiSettings {
  const AiSettings({
    required this.enabled,
    required this.intensity,
    required this.leverage,
    required this.tradingBudgetUsd,
    required this.slPreset,
    required this.closeAuthority,
    required this.valueAlertLossPct,
    this.maxConcurrentTrades = 4,
    this.crashShieldTriggerVix = 35.0,
    this.crashShieldResumeVix = 30.0,
  });

  final bool enabled;
  final AiIntensity intensity;
  final int leverage;
  final double tradingBudgetUsd;
  final AiStopLossPreset slPreset;
  final AiCloseAuthority closeAuthority;
  final int valueAlertLossPct;
  final int maxConcurrentTrades;
  final double crashShieldTriggerVix;
  final double crashShieldResumeVix;

  AiSettings copyWith({
    bool? enabled,
    AiIntensity? intensity,
    int? leverage,
    double? tradingBudgetUsd,
    AiStopLossPreset? slPreset,
    AiCloseAuthority? closeAuthority,
    int? valueAlertLossPct,
  }) {
    return AiSettings(
      enabled: enabled ?? this.enabled,
      intensity: intensity ?? this.intensity,
      leverage: leverage ?? this.leverage,
      tradingBudgetUsd: tradingBudgetUsd ?? this.tradingBudgetUsd,
      slPreset: slPreset ?? this.slPreset,
      closeAuthority: closeAuthority ?? this.closeAuthority,
      valueAlertLossPct: valueAlertLossPct ?? this.valueAlertLossPct,
      maxConcurrentTrades: maxConcurrentTrades,
      crashShieldTriggerVix: crashShieldTriggerVix,
      crashShieldResumeVix: crashShieldResumeVix,
    );
  }
}

/// Recent decision from Analyst AI + Risk Desk AI audit log.
class AiDecisionLog {
  const AiDecisionLog({
    required this.id,
    required this.symbol,
    required this.action,
    required this.approved,
    required this.analystReason,
    required this.riskDeskReview,
    required this.timestamp,
  });

  final String id;
  final String symbol;
  final String action;
  final bool approved;
  final String analystReason;
  final String riskDeskReview;
  final DateTime timestamp;
}
