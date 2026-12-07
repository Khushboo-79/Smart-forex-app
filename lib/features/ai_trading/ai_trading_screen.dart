import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/models/ai_models.dart';
import '../../data/models/trading_models.dart';
import '../../data/providers/app_providers.dart';

/// Dual-AI Trading Control Plane matching `/guide` and smartforex.online's AI dashboard.
class AiTradingScreen extends ConsumerWidget {
  const AiTradingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(aiSettingsProvider);
    final briefingAsync = ref.watch(engineBriefingProvider);
    final accountAsync = ref.watch(liveAccountSummaryProvider);
    final logsAsync = ref.watch(aiDecisionLogsProvider);
    final positionsAsync = ref.watch(positionsProvider);

    return SafeArea(
      bottom: false,
      child: settingsAsync.when(
        data: (settings) {
          final account = accountAsync.asData?.value;
          final briefing = briefingAsync.asData?.value;
          final needsRealMin = account != null &&
              account.mode == AccountMode.real &&
              account.balance < 2000;

          final openAiTrades = (positionsAsync.asData?.value ?? const [])
              .where((p) => p.isOpen && !p.isPending && p.actor == TradeActor.ai)
              .toList();

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Row(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('DUAL-AI CARRY ENGINE',
                                style: SFTypography.eyebrow(
                                    color: SFColors.actorAi)),
                            const SizedBox(height: 2),
                            Text('AI Trading', style: SFTypography.h2()),
                          ],
                        ),
                        const Spacer(),
                        SFBatchPill(
                          label: settings.enabled ? 'AI ON' : 'AI OFF',
                          color: settings.enabled
                              ? SFColors.good
                              : SFColors.muted,
                          leading: SFLiveDot(
                            color: settings.enabled
                                ? SFColors.good
                                : SFColors.muted,
                            size: 6,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _MasterSwitchCard(
                      settings: settings,
                      needsRealMin: needsRealMin,
                      activeAiCount: openAiTrades.length,
                      onToggle: (v) => ref
                          .read(aiSettingsProvider.notifier)
                          .updateSettings(settings.copyWith(enabled: v)),
                    ),
                    const SizedBox(height: 12),
                    if (briefing != null) _DualAiDutyCard(briefing: briefing),
                    const SizedBox(height: 12),
                    _AiConfigCard(
                      settings: settings,
                      onChanged: (next) => ref
                          .read(aiSettingsProvider.notifier)
                          .updateSettings(next),
                    ),
                    const SizedBox(height: 12),
                    _CrashShieldAndGuardsCard(
                      settings: settings,
                      vix: briefing?.fearIndexVix ?? 26.8,
                      onAlertPctChanged: (pct) => ref
                          .read(aiSettingsProvider.notifier)
                          .updateSettings(
                              settings.copyWith(valueAlertLossPct: pct)),
                    ),
                    const SizedBox(height: 14),
                    Text('ANALYST & RISK DESK AUDIT LOG',
                        style: SFTypography.eyebrow()),
                    const SizedBox(height: 8),
                    logsAsync.when(
                      data: (logs) => Column(
                        children: logs
                            .map((l) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _DecisionLogCard(log: l),
                                ))
                            .toList(),
                      ),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) =>
                          Text('Log error: $e', style: SFTypography.body()),
                    ),
                  ]),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text('Unable to load AI settings: $e',
              style: SFTypography.body()),
        ),
      ),
    );
  }
}

class _MasterSwitchCard extends StatelessWidget {
  const _MasterSwitchCard({
    required this.settings,
    required this.needsRealMin,
    required this.activeAiCount,
    required this.onToggle,
  });

  final AiSettings settings;
  final bool needsRealMin;
  final int activeAiCount;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    return SFGlassCard(
      borderColor: settings.enabled
          ? SFColors.actorAi.withValues(alpha: 0.45)
          : SFColors.glassBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Let AI open trades for you',
                        style: SFTypography.h3()),
                    const SizedBox(height: 3),
                    Text(
                      'Turning AI Off keeps existing trades open so you can trade manually anytime.',
                      style: SFTypography.caption(),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: settings.enabled,
                activeTrackColor: SFColors.actorAi,
                onChanged: onToggle,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onToggle(true),
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: settings.enabled
                          ? SFColors.actorAi.withValues(alpha: 0.22)
                          : SFColors.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: settings.enabled
                            ? SFColors.actorAi
                            : SFColors.glassBorder,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'AI Trading',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: settings.enabled
                            ? SFColors.ink
                            : SFColors.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onToggle(false),
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: !settings.enabled
                          ? SFColors.accentCyan.withValues(alpha: 0.2)
                          : SFColors.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: !settings.enabled
                            ? SFColors.accentCyan
                            : SFColors.glassBorder,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'Manual Trading',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: !settings.enabled
                            ? SFColors.ink
                            : SFColors.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SFBatchPill(
                label: '$activeAiCount / ${settings.maxConcurrentTrades} Max AI trades',
                color: SFColors.actorAi,
              ),
              SFBatchPill(
                label: 'Budget \$${settings.tradingBudgetUsd.toStringAsFixed(0)}',
                color: SFColors.accentCyan,
              ),
            ],
          ),
          if (needsRealMin) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: SFColors.riskAmber.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: SFColors.riskAmber.withValues(alpha: 0.3)),
              ),
              child: Text(
                'Real-money AI trading requires a minimum balance of \$2,000. Practice mode supports AI trading immediately.',
                style: SFTypography.caption(color: SFColors.riskAmberLight),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DualAiDutyCard extends StatelessWidget {
  const _DualAiDutyCard({required this.briefing});
  final AiEngineBriefing briefing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SFGlassCard(
            radius: 16,
            padding: const EdgeInsets.all(12),
            borderColor: SFColors.accent.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ANALYST AI',
                    style: SFTypography.eyebrow(color: SFColors.accentCyan)),
                const SizedBox(height: 4),
                Text('On duty · ${briefing.interestRatesTracked} banks',
                    style: SFTypography.body(color: SFColors.ink)),
                Text('Next 3h check: ${briefing.nextCycleRemaining.inMinutes}m',
                    style: SFTypography.caption()),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SFGlassCard(
            radius: 16,
            padding: const EdgeInsets.all(12),
            borderColor: SFColors.riskAmber.withValues(alpha: 0.35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('RISK DESK AI',
                    style: SFTypography.eyebrow(color: SFColors.riskAmber)),
                const SizedBox(height: 4),
                Text('On duty · Audits trades',
                    style: SFTypography.body(color: SFColors.ink)),
                Text('Confidence ${briefing.confidencePct}%',
                    style: SFTypography.caption()),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AiConfigCard extends StatelessWidget {
  const _AiConfigCard({
    required this.settings,
    required this.onChanged,
  });

  final AiSettings settings;
  final ValueChanged<AiSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    return SFGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('AI SETTINGS & SIZING', style: SFTypography.eyebrow()),
          const SizedBox(height: 12),
          Text('How hard it trades (Intensity)',
              style: SFTypography.caption(color: SFColors.inkSecondary)),
          const SizedBox(height: 8),
          Row(
            children: AiIntensity.values.map((tier) {
              final active = tier == settings.intensity;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                      right: tier != AiIntensity.dynamicMode ? 8 : 0),
                  child: GestureDetector(
                    onTap: () => onChanged(settings.copyWith(intensity: tier)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: active
                            ? SFColors.actorAi.withValues(alpha: 0.22)
                            : SFColors.bg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              active ? SFColors.actorAi : SFColors.glassBorder,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(tier.label,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: active
                                      ? SFColors.ink
                                      : SFColors.inkSecondary)),
                          Text(tier.multiplierLabel,
                              style: SFTypography.numeric(
                                  size: 11, color: SFColors.actorAi)),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Your Leverage',
                  style: SFTypography.caption(color: SFColors.inkSecondary)),
              const Spacer(),
              Text('${settings.leverage}x',
                  style: SFTypography.numeric(
                      size: 14,
                      weight: FontWeight.w700,
                      color: SFColors.accentCyan)),
            ],
          ),
          Slider(
            value: settings.leverage.toDouble(),
            min: 1,
            max: 20,
            divisions: 19,
            onChanged: (v) =>
                onChanged(settings.copyWith(leverage: v.round())),
          ),
          Row(
            children: [
              Text('Trading Budget',
                  style: SFTypography.caption(color: SFColors.inkSecondary)),
              const Spacer(),
              Text('\$${settings.tradingBudgetUsd.toStringAsFixed(0)}',
                  style: SFTypography.numeric(
                      size: 14,
                      weight: FontWeight.w700,
                      color: SFColors.accentCyan)),
            ],
          ),
          Slider(
            value: settings.tradingBudgetUsd.clamp(500, 20000),
            min: 500,
            max: 20000,
            divisions: 39,
            onChanged: (v) => onChanged(
                settings.copyWith(tradingBudgetUsd: (v / 500).round() * 500)),
          ),
          const SizedBox(height: 8),
          Text('Stop-Loss on new AI trades (TP = 1.5x SL)',
              style: SFTypography.caption(color: SFColors.inkSecondary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: AiStopLossPreset.values.map((preset) {
              return ChoiceChip(
                label: Text('${preset.label} (${preset.detail})'),
                selected: preset == settings.slPreset,
                onSelected: (_) =>
                    onChanged(settings.copyWith(slPreset: preset)),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text('Who closes my AI trades',
              style: SFTypography.caption(color: SFColors.inkSecondary)),
          const SizedBox(height: 6),
          ...AiCloseAuthority.values.map((auth) {
            final selected = auth == settings.closeAuthority;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onChanged(settings.copyWith(closeAuthority: auth)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 20,
                      color: selected ? SFColors.accentCyan : SFColors.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            auth.label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: SFColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(auth.description, style: SFTypography.caption()),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _CrashShieldAndGuardsCard extends StatelessWidget {
  const _CrashShieldAndGuardsCard({
    required this.settings,
    required this.vix,
    required this.onAlertPctChanged,
  });

  final AiSettings settings;
  final double vix;
  final ValueChanged<int> onAlertPctChanged;

  @override
  Widget build(BuildContext context) {
    final triggered = vix >= settings.crashShieldTriggerVix;
    return SFGlassCard(
      borderColor: SFColors.riskAmber.withValues(alpha: 0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('CRASH SHIELD & PROTECTIONS',
                  style: SFTypography.eyebrow(color: SFColors.riskAmber)),
              const Spacer(),
              SFBatchPill(
                label: triggered ? 'TRIGGERED' : 'ARMED · VIX $vix',
                color: triggered ? SFColors.critical : SFColors.good,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Closes AI trades if VIX >= ${settings.crashShieldTriggerVix.toStringAsFixed(0)} for 15 min, and pauses new AI trades until VIX < ${settings.crashShieldResumeVix.toStringAsFixed(0)} for 15 min.',
            style: SFTypography.caption(color: SFColors.inkSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text('Value Alert (Drawdown email + push)',
                  style: SFTypography.caption(color: SFColors.inkSecondary)),
              const Spacer(),
              Text('-${settings.valueAlertLossPct}% budget',
                  style: SFTypography.numeric(
                      size: 13, color: SFColors.riskAmber)),
            ],
          ),
          Slider(
            value: settings.valueAlertLossPct.toDouble(),
            min: 10,
            max: 60,
            divisions: 10,
            onChanged: (v) => onAlertPctChanged(v.round()),
          ),
          Text(
            'Negative Balance Protection: Automatic margin closeout of all trades if equity drops to 20% of balance.',
            style: SFTypography.caption(),
          ),
        ],
      ),
    );
  }
}

class _DecisionLogCard extends StatelessWidget {
  const _DecisionLogCard({required this.log});
  final AiDecisionLog log;

  @override
  Widget build(BuildContext context) {
    final badgeColor = log.approved ? SFColors.good : SFColors.critical;
    return SFGlassCard(
      radius: 16,
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(log.symbol,
                  style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: SFColors.ink)),
              const SizedBox(width: 8),
              SFBatchPill(
                label: log.approved ? 'APPROVED' : 'REJECTED',
                color: badgeColor,
              ),
              const Spacer(),
              Text(log.action, style: SFTypography.caption()),
            ],
          ),
          const SizedBox(height: 8),
          Text('Analyst AI: ${log.analystReason}',
              style: SFTypography.caption(color: SFColors.inkSecondary)),
          const SizedBox(height: 4),
          Text('Risk Desk: ${log.riskDeskReview}',
              style: SFTypography.caption(color: SFColors.riskAmberLight)),
        ],
      ),
    );
  }
}
