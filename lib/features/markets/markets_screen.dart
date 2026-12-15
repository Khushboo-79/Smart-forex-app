import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/models/market_models.dart';
import '../../data/providers/app_providers.dart';

/// 56-Market Watchlist with 7 category tabs, search, sparklines, and live ticks.
class MarketsScreen extends ConsumerWidget {
  const MarketsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marketsAsync = ref.watch(marketsStreamProvider);
    final selectedCategory = ref.watch(selectedCategoryProvider);
    final searchQuery = ref.watch(marketSearchProvider).trim().toLowerCase();

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('56 GLOBAL MARKETS',
                            style: SFTypography.eyebrow()),
                        const SizedBox(height: 2),
                        Text('Markets', style: SFTypography.h2()),
                      ],
                    ),
                    const Spacer(),
                    const SFBatchPill(
                      label: 'LIVE STREAM',
                      color: SFColors.good,
                      leading: SFLiveDot(size: 6),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) =>
                      ref.read(marketSearchProvider.notifier).setQuery(v),
                  decoration: const InputDecoration(
                    hintText: 'Search EURUSD, XAUUSD, Oil, SPX, BTC...',
                    prefixIcon: Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: MarketCategory.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = MarketCategory.values[index];
                      final active = cat == selectedCategory;
                      return GestureDetector(
                        onTap: () => ref
                            .read(selectedCategoryProvider.notifier)
                            .select(cat),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            gradient:
                                active ? SFColors.primaryButtonGradient : null,
                            color: active ? null : SFColors.surface,
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: active
                                  ? Colors.transparent
                                  : SFColors.glassBorder,
                            ),
                          ),
                          child: Text(
                            cat.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color:
                                  active ? Colors.white : SFColors.inkSecondary,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: marketsAsync.when(
              data: (all) {
                final filtered = all.where((m) {
                  final catMatch = switch (selectedCategory) {
                    MarketCategory.all => true,
                    MarketCategory.favourites => m.isFavourite,
                    _ => m.category == selectedCategory,
                  };
                  if (!catMatch) return false;
                  if (searchQuery.isEmpty) return true;
                  return m.symbol.toLowerCase().contains(searchQuery) ||
                      m.displayName.toLowerCase().contains(searchQuery);
                }).toList(growable: false);

                if (filtered.isEmpty) {
                  return Center(
                    child: Text('No markets match your filter.',
                        style: SFTypography.body()),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final inst = filtered[idx];
                    return RepaintBoundary(
                      child: _MarketRowCard(
                        key: ValueKey(inst.symbol),
                        instrument: inst,
                        onToggleFav: () => ref
                            .read(smartForexRepositoryProvider)
                            .toggleFavourite(inst.symbol),
                        onTap: () {
                          ref
                              .read(selectedSymbolProvider.notifier)
                              .select(inst.symbol);
                          context.go('/trade');
                        },
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text('Stream error: $e', style: SFTypography.body()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketRowCard extends StatelessWidget {
  const _MarketRowCard({
    super.key,
    required this.instrument,
    required this.onToggleFav,
    required this.onTap,
  });

  final MarketInstrument instrument;
  final VoidCallback onToggleFav;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isUp = instrument.changePct >= 0;
    final chgColor = isUp ? SFColors.good : SFColors.critical;
    final tickColor = instrument.lastTickUp ? SFColors.good : SFColors.critical;

    return SFGlassCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      onTap: onTap,
      child: Row(
        children: [
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: onToggleFav,
            icon: Icon(
              instrument.isFavourite
                  ? Icons.star_rounded
                  : Icons.star_border_rounded,
              size: 20,
              color: instrument.isFavourite
                  ? SFColors.riskAmber
                  : SFColors.muted,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        instrument.symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: SFColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0x0DFFFFFF),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        instrument.category.label,
                        style: const TextStyle(
                            fontSize: 10, color: SFColors.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  instrument.displayName,
                  style: SFTypography.caption(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          RepaintBoundary(
            child: SizedBox(
              width: 44,
              height: 26,
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: instrument.sparkline,
                  color: chgColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    instrument.formatPrice(instrument.bid),
                    style: SFTypography.numeric(
                      size: 14.5,
                      weight: FontWeight.w700,
                      color: tickColor,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${isUp ? '+' : ''}${instrument.changePct.toStringAsFixed(2)}%',
                        style: SFTypography.numeric(
                            size: 11.5, color: chgColor),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Sp ${instrument.spreadPips.toStringAsFixed(1)}',
                        style: SFTypography.numeric(
                            size: 10.5, color: SFColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minV = values.reduce(min);
    final maxV = values.reduce(max);
    final span = max(1e-9, maxV - minV);

    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final y = size.height - ((values[i] - minV) / span) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}
