import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/models/market_models.dart';
import '../../data/models/trading_models.dart';
import '../../data/providers/app_providers.dart';
import '../charting/native_candlestick_chart.dart';
import 'position_sheets.dart';

/// Native Trading Terminal matching `/trade`: Chart (M1-W1), Order Ticket, Sentiment, & Positions.
class TradeTerminalScreen extends ConsumerStatefulWidget {
  const TradeTerminalScreen({super.key});

  @override
  ConsumerState<TradeTerminalScreen> createState() =>
      _TradeTerminalScreenState();
}

class _TradeTerminalScreenState extends ConsumerState<TradeTerminalScreen> {
  int _positionsTab = 0; // 0 = Open, 1 = Pending, 2 = History
  bool _showEma = true;
  bool _showSma = false;
  bool _showRsi = false;

  Future<void> _updateChartBracket(
    TradePosition pos,
    MarketInstrument inst, {
    double? stopLoss,
    double? takeProfit,
  }) async {
    final mode = ref.read(accountModeProvider);
    try {
      await ref.read(smartForexRepositoryProvider).modifyPositionSlTp(
            mode: mode,
            positionId: pos.id,
            stopLoss: stopLoss,
            takeProfit: takeProfit,
          );
      ref.read(portfolioRevisionProvider.notifier).bump();
      ref.invalidate(accountSummaryProvider);
      ref.invalidate(positionsProvider);
      if (mounted) {
        final msg = stopLoss != null
            ? 'Updated ${pos.symbol} SL to ${inst.formatPrice(stopLoss)}'
            : 'Updated ${pos.symbol} TP to ${inst.formatPrice(takeProfit!)}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  List<CandleBar> _withLiveLastBar(List<CandleBar> bars, double livePrice) {
    if (bars.isEmpty) return bars;
    final last = bars.last;
    final updatedLast = CandleBar(
      time: last.time,
      open: last.open,
      high: livePrice > last.high ? livePrice : last.high,
      low: livePrice < last.low ? livePrice : last.low,
      close: livePrice,
      volume: last.volume,
    );
    return [...bars.sublist(0, bars.length - 1), updatedLast];
  }

  void _openOrderSheet(MarketInstrument inst, OrderSide initialSide) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: SFColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _OrderTicketSheet(
        parentContext: context,
        instrument: inst,
        initialSide: initialSide,
      ),
    );
  }

  void _openSymbolPicker(List<MarketInstrument> markets) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: SFColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: markets.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (ctx, i) {
            final m = markets[i];
            return ListTile(
              title: Text(m.symbol,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: SFColors.ink)),
              subtitle: Text(m.displayName, style: SFTypography.caption()),
              trailing: Text(m.formatPrice(m.bid),
                  style: SFTypography.numeric(size: 14)),
              onTap: () {
                ref.read(selectedSymbolProvider.notifier).select(m.symbol);
                Navigator.pop(ctx);
              },
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final symbol = ref.watch(selectedSymbolProvider);
    final timeframe = ref.watch(selectedTimeframeProvider);
    final marketsAsync = ref.watch(marketsStreamProvider);
    final candlesAsync = ref.watch(chartCandlesProvider);
    final accountAsync = ref.watch(liveAccountSummaryProvider);
    final positionsAsync = ref.watch(positionsProvider);
    final alerts = ref.watch(priceAlertsProvider).asData?.value ?? const [];
    final isSimulatedCandles = ref
        .watch(smartForexRepositoryProvider)
        .isCandleFallback(symbol, timeframe);

    return SafeArea(
      bottom: false,
      child: marketsAsync.when(
        data: (markets) {
          final inst = markets.firstWhere(
            (m) => m.symbol == symbol,
            orElse: () => markets.first,
          );
          final positions = positionsAsync.asData?.value ?? const [];
          final symbolOpenPos = positions
              .where((p) => p.symbol == inst.symbol && p.isOpen && !p.isPending)
              .firstOrNull;

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _TerminalHeader(
                      instrument: inst,
                      account: accountAsync.asData?.value,
                      activeAlertsCount:
                          alerts.where((a) => a.isActive).length,
                      onPickSymbol: () => _openSymbolPicker(markets),
                      onOpenAlerts: () =>
                          openPriceAlertsSheet(context, ref, inst),
                    ),
                    const SizedBox(height: 10),
                    _TimeframeRow(
                      selected: timeframe,
                      showEma: _showEma,
                      showSma: _showSma,
                      showRsi: _showRsi,
                      onSelect: (tf) =>
                          ref.read(selectedTimeframeProvider.notifier).select(tf),
                      onToggleEma: () => setState(() => _showEma = !_showEma),
                      onToggleSma: () => setState(() => _showSma = !_showSma),
                      onToggleRsi: () => setState(() => _showRsi = !_showRsi),
                    ),
                    const SizedBox(height: 10),
                    SFGlassCard(
                      radius: 18,
                      padding: const EdgeInsets.fromLTRB(10, 10, 8, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isSimulatedCandles)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: SFBatchPill(
                                label: 'Simulated candle preview',
                                color: SFColors.riskAmber,
                              ),
                            ),
                          SizedBox(
                            height: _showRsi ? 310 : 270,
                            child: candlesAsync.when(
                              data: (bars) {
                                final liveBars =
                                    _withLiveLastBar(bars, inst.bid);
                                return NativeCandlestickChart(
                                  candles: liveBars,
                                  decimals: inst.decimals,
                                  showEma: _showEma,
                                  showSma: _showSma,
                                  showRsi: _showRsi,
                                  entryLine: symbolOpenPos?.entryPrice,
                                  stopLossLine: symbolOpenPos?.stopLoss,
                                  takeProfitLine: symbolOpenPos?.takeProfit,
                                  onStopLossDragEnd: symbolOpenPos == null
                                      ? null
                                      : (sl) => _updateChartBracket(
                                            symbolOpenPos,
                                            inst,
                                            stopLoss: sl,
                                          ),
                                  onTakeProfitDragEnd: symbolOpenPos == null
                                      ? null
                                      : (tp) => _updateChartBracket(
                                            symbolOpenPos,
                                            inst,
                                            takeProfit: tp,
                                          ),
                                );
                              },
                              loading: () => const Center(
                                child: CircularProgressIndicator(),
                              ),
                              error: (e, _) => Center(
                                child: Text(
                                  'Chart error: $e',
                                  style: SFTypography.caption(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _QuickBuySellBar(
                      instrument: inst,
                      onSell: () => _openOrderSheet(inst, OrderSide.sell),
                      onBuy: () => _openOrderSheet(inst, OrderSide.buy),
                    ),
                    const SizedBox(height: 10),
                    _SentimentAndAiViewCard(instrument: inst),
                    const SizedBox(height: 14),
                    _PositionsSection(
                      selectedTab: _positionsTab,
                      onTabChanged: (t) => setState(() => _positionsTab = t),
                      positions: positions,
                      markets: markets,
                    ),
                  ]),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text('Terminal error: $e', style: SFTypography.body()),
        ),
      ),
    );
  }
}

class _TerminalHeader extends StatelessWidget {
  const _TerminalHeader({
    required this.instrument,
    required this.account,
    required this.activeAlertsCount,
    required this.onPickSymbol,
    required this.onOpenAlerts,
  });

  final MarketInstrument instrument;
  final AccountSummary? account;
  final int activeAlertsCount;
  final VoidCallback onPickSymbol;
  final VoidCallback onOpenAlerts;

  @override
  Widget build(BuildContext context) {
    final isUp = instrument.changePct >= 0;
    final chgColor = isUp ? SFColors.good : SFColors.critical;
    return Row(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPickSymbol,
          child: SFGlassCard(
            radius: 14,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  instrument.symbol,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: SFColors.ink,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 20, color: SFColors.inkSecondary),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    instrument.formatPrice(instrument.bid),
                    style: SFTypography.numeric(
                        size: 16, weight: FontWeight.w700),
                  ),
                  Text(
                    '${isUp ? '+' : ''}${instrument.changePct.toStringAsFixed(2)}% · Sp ${instrument.spreadPips.toStringAsFixed(1)}',
                    style: SFTypography.numeric(size: 11.5, color: chgColor),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: 'Price Alerts',
          child: InkWell(
            borderRadius: BorderRadius.circular(100),
            onTap: onOpenAlerts,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SFColors.surface,
                    border: Border.all(color: SFColors.glassBorder),
                  ),
                  child: const Icon(
                    Icons.notifications_none_rounded,
                    size: 19,
                    color: SFColors.accentCyan,
                  ),
                ),
                if (activeAlertsCount > 0)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: SFColors.good,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(
                        '$activeAlertsCount',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (account != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SFBatchPill(
                label: account!.mode.label,
                color: account!.mode == AccountMode.practice
                    ? SFColors.accentCyan
                    : SFColors.good,
              ),
              const SizedBox(height: 3),
              Text(
                '\$${account!.equity.toStringAsFixed(2)}',
                style: SFTypography.numeric(size: 12.5),
              ),
            ],
          ),
      ],
    );
  }
}

class _TimeframeRow extends StatelessWidget {
  const _TimeframeRow({
    required this.selected,
    required this.showEma,
    required this.showSma,
    required this.showRsi,
    required this.onSelect,
    required this.onToggleEma,
    required this.onToggleSma,
    required this.onToggleRsi,
  });

  final ChartTimeframe selected;
  final bool showEma;
  final bool showSma;
  final bool showRsi;
  final ValueChanged<ChartTimeframe> onSelect;
  final VoidCallback onToggleEma;
  final VoidCallback onToggleSma;
  final VoidCallback onToggleRsi;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 32,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: ChartTimeframe.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, idx) {
              final tf = ChartTimeframe.values[idx];
              final active = tf == selected;
              return GestureDetector(
                onTap: () => onSelect(tf),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: active
                        ? SFColors.accent.withValues(alpha: 0.22)
                        : SFColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: active ? SFColors.accent : SFColors.glassBorder,
                    ),
                  ),
                  child: Text(
                    tf.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color:
                          active ? SFColors.accentCyan : SFColors.inkSecondary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _IndicatorChip(
              label: 'EMA 20',
              active: showEma,
              activeColor: SFColors.accentCyan,
              onTap: onToggleEma,
            ),
            const SizedBox(width: 6),
            _IndicatorChip(
              label: 'SMA 50',
              active: showSma,
              activeColor: SFColors.riskAmber,
              onTap: onToggleSma,
            ),
            const SizedBox(width: 6),
            _IndicatorChip(
              label: 'RSI 14',
              active: showRsi,
              activeColor: SFColors.actorAi,
              onTap: onToggleRsi,
            ),
          ],
        ),
      ],
    );
  }
}

class _IndicatorChip extends StatelessWidget {
  const _IndicatorChip({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? activeColor.withValues(alpha: 0.16)
              : SFColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? activeColor : SFColors.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? activeColor : SFColors.muted,
          ),
        ),
      ),
    );
  }
}

class _QuickBuySellBar extends StatelessWidget {
  const _QuickBuySellBar({
    required this.instrument,
    required this.onSell,
    required this.onBuy,
  });

  final MarketInstrument instrument;
  final VoidCallback onSell;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _SideButton(
            label: 'SELL',
            price: instrument.formatPrice(instrument.bid),
            color: SFColors.critical,
            onTap: onSell,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _SideButton(
            label: 'BUY',
            price: instrument.formatPrice(instrument.ask),
            color: SFColors.good,
            onTap: onBuy,
          ),
        ),
      ],
    );
  }
}

class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.label,
    required this.price,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String price;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Column(
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: color)),
              const SizedBox(height: 2),
              Text(price,
                  style: SFTypography.numeric(
                      size: 16, weight: FontWeight.w700, color: SFColors.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SentimentAndAiViewCard extends ConsumerWidget {
  const _SentimentAndAiViewCard({required this.instrument});
  final MarketInstrument instrument;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final senti = ref.watch(symbolSentimentProvider).asData?.value;
    final aiView = ref.watch(liveAiViewProvider).asData?.value;

    final hasLiveSentiment = senti != null && senti.available;
    final buyPct = hasLiveSentiment
        ? senti.longPct.clamp(1, 99)
        : instrument.sentimentBuyPct.round().clamp(5, 95);
    final sellPct = 100 - buyPct;

    final pairLeg = aiView?.legs
        .where((l) => l.symbol == instrument.symbol)
        .firstOrNull;
    final aiLabel = pairLeg != null
        ? 'AI VIEW · ${pairLeg.side.toUpperCase()}'
        : (aiView != null && aiView.stance.isNotEmpty)
            ? 'AI VIEW · ${aiView.stance.toUpperCase()}'
            : 'AI VIEW · ${instrument.aiBias.toUpperCase()}';
    final aiText = pairLeg != null && pairLeg.reason.isNotEmpty
        ? pairLeg.reason
        : (aiView != null && (aiView.marketSummary ?? '').isNotEmpty)
            ? aiView.marketSummary!
            : (aiView != null && aiView.note.isNotEmpty)
                ? aiView.note
                : instrument.aiSummary;

    return SFGlassCard(
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'TRADER SENTIMENT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SFTypography.eyebrow(),
                ),
              ),
              const SizedBox(width: 8),
              if (senti == null || hasLiveSentiment)
                Text(
                  '$buyPct% Buy · $sellPct% Sell${hasLiveSentiment && senti.traders > 0 ? ' (${senti.traders})' : ''}',
                  style: SFTypography.numeric(size: 11.5),
                )
              else
                Text(
                  'Low volume',
                  style: SFTypography.caption(color: SFColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (senti != null && !senti.available && (senti.reason ?? '').isNotEmpty)
            Text(
              senti.reason!,
              style: SFTypography.caption(color: SFColors.inkSecondary),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: Row(
                children: [
                  Expanded(
                    flex: buyPct,
                    child: Container(height: 6, color: SFColors.good),
                  ),
                  Expanded(
                    flex: sellPct,
                    child: Container(height: 6, color: SFColors.critical),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          SFBatchPill(
            label: aiLabel,
            color: SFColors.actorAi,
          ),
          if (aiText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              aiText,
              style: SFTypography.caption(color: SFColors.inkSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _PositionsSection extends ConsumerWidget {
  const _PositionsSection({
    required this.selectedTab,
    required this.onTabChanged,
    required this.positions,
    required this.markets,
  });

  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final List<TradePosition> positions;
  final List<MarketInstrument> markets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(accountModeProvider);
    final openList =
        positions.where((p) => p.isOpen && !p.isPending).toList();
    final pendingList = positions.where((p) => p.isPending).toList();
    final historyList =
        positions.where((p) => !p.isOpen && !p.isPending).toList();

    final activeList = switch (selectedTab) {
      0 => openList,
      1 => pendingList,
      _ => historyList,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _PosTabChip('Open (${openList.length})', selectedTab == 0,
                        () => onTabChanged(0)),
                    const SizedBox(width: 8),
                    _PosTabChip(
                        'Pending (${pendingList.length})',
                        selectedTab == 1,
                        () => onTabChanged(1)),
                    const SizedBox(width: 8),
                    _PosTabChip(
                        'History (${historyList.length})',
                        selectedTab == 2,
                        () => onTabChanged(2)),
                  ],
                ),
              ),
            ),
            if (selectedTab == 0 && openList.length >= 2) ...[
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(100),
                onTap: () => _confirmCloseAll(context, ref, mode, openList.length),
                child: const SFBatchPill(
                  label: 'Close All',
                  color: SFColors.critical,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (activeList.isEmpty)
          SFGlassCard(
            radius: 16,
            child: Center(
              child: Text('No positions in this tab yet.',
                  style: SFTypography.body()),
            ),
          )
        else
          ...activeList.map((pos) {
            final inst = markets.firstWhere(
              (m) => m.symbol == pos.symbol,
              orElse: () => markets.first,
            );
            final pl = computePositionFloatingPl(pos, markets);
            final plColor = pl >= 0 ? SFColors.good : SFColors.critical;
            final actorColor = pos.actor == TradeActor.ai
                ? SFColors.actorAi
                : SFColors.actorUser;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SFGlassCard(
                radius: 16,
                padding: const EdgeInsets.all(13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(pos.symbol,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: SFColors.ink)),
                              SFBatchPill(
                                label: pos.side.label.toUpperCase(),
                                color: pos.side == OrderSide.buy
                                    ? SFColors.good
                                    : SFColors.critical,
                              ),
                              SFBatchPill(
                                label: pos.actor.label,
                                color: actorColor,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${pl >= 0 ? '+' : '-'}\$${pl.abs().toStringAsFixed(2)}',
                          style: SFTypography.numeric(
                            size: 15,
                            weight: FontWeight.w700,
                            color: plColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      pos.isPending
                          ? '${pos.orderType.label} ${pos.lots.toStringAsFixed(2)} lots @ ${inst.formatPrice(pos.entryPrice)}${pos.limitPrice != null ? ' -> Limit ${inst.formatPrice(pos.limitPrice!)}' : ''} · Now ${inst.formatPrice(inst.bid)}'
                          : '${pos.lots.toStringAsFixed(2)} lots · Entry ${inst.formatPrice(pos.entryPrice)} · Now ${inst.formatPrice(inst.bid)}',
                      style: SFTypography.numeric(
                          size: 12, color: SFColors.inkSecondary),
                    ),
                    if (pos.stopLoss != null ||
                        pos.takeProfit != null ||
                        pos.trailingStopPips != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'SL: ${pos.stopLoss != null ? inst.formatPrice(pos.stopLoss!) : '—'}   TP: ${pos.takeProfit != null ? inst.formatPrice(pos.takeProfit!) : '—'}${pos.trailingStopPips != null ? '   Trail: ${pos.trailingStopPips}p' : ''}',
                        style: SFTypography.numeric(
                            size: 11.5, color: SFColors.muted),
                      ),
                    ],
                    if (pos.analystReason != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Analyst AI: ${pos.analystReason}',
                        style: SFTypography.caption(color: SFColors.inkSecondary),
                      ),
                    ],
                    if (pos.isOpen) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: SFGhostButton(
                              label: 'Edit SL/TP',
                              height: 34,
                              onPressed: () => openModifySlTpSheet(
                                context,
                                ref,
                                pos,
                                inst,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SFGhostButton(
                              label: 'Reverse',
                              height: 34,
                              onPressed: () =>
                                  _confirmReverse(context, ref, mode, pos),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SFGhostButton(
                              label: 'Close',
                              height: 34,
                              onPressed: () =>
                                  _closeSingle(context, ref, mode, pos.id),
                            ),
                          ),
                        ],
                      ),
                    ] else if (pos.isPending) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: SFGhostButton(
                              label: 'Modify',
                              height: 34,
                              onPressed: () => openModifyPendingOrderSheet(
                                context,
                                ref,
                                pos,
                                inst,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SFGhostButton(
                              label: 'Cancel',
                              height: 34,
                              onPressed: () =>
                                  _cancelPending(context, ref, mode, pos.id),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _closeSingle(
    BuildContext context,
    WidgetRef ref,
    AccountMode mode,
    String id,
  ) async {
    try {
      await ref.read(smartForexRepositoryProvider).closePosition(mode, id);
      ref.read(portfolioRevisionProvider.notifier).bump();
      ref.invalidate(accountSummaryProvider);
      ref.invalidate(positionsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _cancelPending(
    BuildContext context,
    WidgetRef ref,
    AccountMode mode,
    String id,
  ) async {
    try {
      await ref.read(smartForexRepositoryProvider).cancelPendingOrder(mode, id);
      ref.read(portfolioRevisionProvider.notifier).bump();
      ref.invalidate(accountSummaryProvider);
      ref.invalidate(positionsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _confirmReverse(
    BuildContext context,
    WidgetRef ref,
    AccountMode mode,
    TradePosition pos,
  ) async {
    final nextSide = pos.side == OrderSide.buy ? 'SELL' : 'BUY';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reverse ${pos.symbol}?'),
        content: Text(
          'Close ${pos.side.label.toUpperCase()} ${pos.lots.toStringAsFixed(2)} lots and immediately open $nextSide ${pos.lots.toStringAsFixed(2)} lots at market.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reverse'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final msg = await ref
          .read(smartForexRepositoryProvider)
          .reversePosition(mode, pos.id);
      ref.read(portfolioRevisionProvider.notifier).bump();
      ref.invalidate(accountSummaryProvider);
      ref.invalidate(positionsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _confirmCloseAll(
    BuildContext context,
    WidgetRef ref,
    AccountMode mode,
    int count,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Close all open positions?'),
        content: Text(
          'This closes all $count open positions at current market prices.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Close All',
              style: TextStyle(color: SFColors.critical),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final closed = await ref
          .read(smartForexRepositoryProvider)
          .closeAllPositions(mode);
      ref.read(portfolioRevisionProvider.notifier).bump();
      ref.invalidate(accountSummaryProvider);
      ref.invalidate(positionsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Closed $closed position(s).')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}

class _PosTabChip extends StatelessWidget {
  const _PosTabChip(this.label, this.active, this.onTap);
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? SFColors.accent.withValues(alpha: 0.22)
              : SFColors.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: active ? SFColors.accent : SFColors.glassBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? SFColors.accentCyan : SFColors.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _OrderTicketSheet extends ConsumerStatefulWidget {
  const _OrderTicketSheet({
    required this.parentContext,
    required this.instrument,
    required this.initialSide,
  });

  final BuildContext parentContext;
  final MarketInstrument instrument;
  final OrderSide initialSide;

  @override
  ConsumerState<_OrderTicketSheet> createState() => _OrderTicketSheetState();
}

class _OrderTicketSheetState extends ConsumerState<_OrderTicketSheet> {
  late OrderSide _side = widget.initialSide;
  OrderType _orderType = OrderType.market;
  double _lots = 0.10;
  bool _enableTrailing = false;
  int _trailingPips = 25;
  final _slCtrl = TextEditingController();
  final _tpCtrl = TextEditingController();
  final _limitPriceCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _limitPriceCtrl.text = widget.instrument.formatPrice(widget.instrument.bid);
  }

  @override
  void dispose() {
    _slCtrl.dispose();
    _tpCtrl.dispose();
    _limitPriceCtrl.dispose();
    super.dispose();
  }

  bool get _isModeRestrictionError {
    final msg = (_error ?? '').toLowerCase();
    return msg.contains('manual') ||
        msg.contains('ai is trading') ||
        msg.contains('choose how you want to trade');
  }

  Future<void> _switchToManualAndRetry() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(aiSettingsProvider.notifier).setTradingMode(false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.toString();
        });
      }
      return;
    }
    await _submitOrder();
  }

  Future<void> _submitOrder() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final mode = ref.read(accountModeProvider);
    final cleanLots = double.parse(_lots.toStringAsFixed(2));
    try {
      await ref.read(smartForexRepositoryProvider).placeOrder(
            mode: mode,
            symbol: widget.instrument.symbol,
            side: _side,
            orderType: _orderType,
            lots: cleanLots,
            limitOrStopPrice: _orderType == OrderType.market
                ? null
                : double.tryParse(_limitPriceCtrl.text),
            stopLoss: double.tryParse(_slCtrl.text),
            takeProfit: double.tryParse(_tpCtrl.text),
            trailingStopPips: _enableTrailing ? _trailingPips : null,
          );
      ref.read(portfolioRevisionProvider.notifier).bump();
      ref.invalidate(accountSummaryProvider);
      ref.invalidate(positionsProvider);
      if (mounted) Navigator.pop(context);
      if (widget.parentContext.mounted) {
        ScaffoldMessenger.of(widget.parentContext).showSnackBar(
          SnackBar(
            content: Text(
              '${_orderType.label} ${_side.label} ${cleanLots.toStringAsFixed(2)} ${widget.instrument.symbol} placed.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.instrument;
    final price = _side == OrderSide.buy ? m.ask : m.bid;
    final markets = ref.watch(marketsStreamProvider).asData?.value ?? [m];
    final leverage = ref.watch(aiSettingsProvider).asData?.value.leverage ?? 5;
    final reqMargin = estimateRequiredMarginUsd(
      m,
      _lots,
      price,
      leverage,
      markets,
    );
    final usdPerPip = estimateUsdPerPip(m, _lots, markets);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          16,
          18,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${m.symbol} Order Ticket',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SFTypography.h2(),
                  ),
                ),
                const SizedBox(width: 8),
                Text(m.formatPrice(price),
                    style: SFTypography.numeric(
                        size: 16,
                        weight: FontWeight.w700,
                        color: SFColors.accentCyan)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: OrderSide.values.map((s) {
                final active = s == _side;
                final color = s == OrderSide.buy
                    ? SFColors.good
                    : SFColors.critical;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: s == OrderSide.buy ? 8 : 0),
                    child: GestureDetector(
                      onTap: () => setState(() => _side = s),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: active
                              ? color.withValues(alpha: 0.22)
                              : SFColors.bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: active ? color : SFColors.glassBorder),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          s.label.toUpperCase(),
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: color),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: OrderType.values.map((t) {
                final active = t == _orderType;
                return ChoiceChip(
                  label: Text(t.label),
                  selected: active,
                  onSelected: (_) => setState(() => _orderType = t),
                );
              }).toList(),
            ),
            if (_orderType != OrderType.market) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _limitPriceCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '${_orderType.label} Price',
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Text('Lots (0.01 – 50.0)',
                    style: SFTypography.caption(color: SFColors.inkSecondary)),
                const Spacer(),
                IconButton(
                  onPressed: () => setState(() {
                    _lots = double.parse(
                        (_lots - 0.01).clamp(0.01, 50.0).toStringAsFixed(2));
                  }),
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text(_lots.toStringAsFixed(2),
                    style: SFTypography.numeric(
                        size: 16, weight: FontWeight.w700)),
                IconButton(
                  onPressed: () => setState(() {
                    _lots = double.parse(
                        (_lots + 0.01).clamp(0.01, 50.0).toStringAsFixed(2));
                  }),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [0.01, 0.10, 0.50, 1.00, 5.00].map((preset) {
                return ActionChip(
                  label: Text(preset.toStringAsFixed(2)),
                  onPressed: () => setState(() => _lots = preset),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _slCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Stop Loss',
                      hintText: 'Optional',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _tpCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Take Profit',
                      hintText: 'Optional',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Trailing Stop',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: _enableTrailing
                  ? Text('Trail distance: $_trailingPips pips',
                      style: SFTypography.caption())
                  : null,
              value: _enableTrailing,
              onChanged: (v) => setState(() => _enableTrailing = v),
            ),
            if (_enableTrailing)
              Slider(
                value: _trailingPips.toDouble(),
                min: 10,
                max: 150,
                divisions: 14,
                label: '$_trailingPips pips',
                onChanged: (v) => setState(() => _trailingPips = v.round()),
              ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0x0AFFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: SFColors.glassBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Est. Margin (${leverage}x)',
                            style: SFTypography.caption()),
                        Text('\$${reqMargin.toStringAsFixed(2)}',
                            style: SFTypography.numeric(size: 13.5)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Pip Value', style: SFTypography.caption()),
                        Text('\$${usdPerPip.toStringAsFixed(2)}/pip',
                            style: SFTypography.numeric(size: 13.5)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Spread', style: SFTypography.caption()),
                      Text('${m.spreadPips.toStringAsFixed(1)}p',
                          style: SFTypography.numeric(size: 13.5)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_error != null) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: SFColors.critical.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: SFColors.critical.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _error!,
                      style: SFTypography.caption(color: SFColors.critical),
                    ),
                    if (_isModeRestrictionError) ...[
                      const SizedBox(height: 8),
                      SFGhostButton(
                        label: 'Switch to Manual & Place Order',
                        icon: Icons.swap_horiz_rounded,
                        height: 36,
                        expand: true,
                        onPressed:
                            _submitting ? null : _switchToManualAndRetry,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            SFGradientButton(
              label:
                  'Confirm ${_side.label} ${_lots.toStringAsFixed(2)} ${m.symbol}',
              loading: _submitting,
              onPressed: _submitOrder,
            ),
          ],
        ),
      ),
      ),
    );
  }
}
