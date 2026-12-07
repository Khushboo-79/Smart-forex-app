import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_backdrop.dart';
import '../../core/widgets/sf_brand_logo.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/models/ai_models.dart';
import '../../data/models/trading_models.dart';
import '../../data/providers/app_providers.dart';
import '../wallet/funding_sheets.dart';

/// Home / Public Live AI Market Briefing screen matching `https://smartforex.online/`.
class BriefingScreen extends ConsumerWidget {
  const BriefingScreen({super.key, this.embeddedInShell = false});

  final bool embeddedInShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider);
    final briefingAsync = ref.watch(engineBriefingProvider);
    final mode = ref.watch(accountModeProvider);
    final accountAsync = user != null
        ? ref.watch(liveAccountSummaryProvider)
        : null;

    final body = CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            embeddedInShell ? 10 : MediaQuery.paddingOf(context).top + 10,
            16,
            embeddedInShell ? 110 : 36,
          ),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _TopHeader(
                isLoggedIn: user != null,
                mode: mode,
                onSwitchMode: (m) =>
                    ref.read(accountModeProvider.notifier).setMode(m),
              ),
              const SizedBox(height: 18),
              if (user != null && accountAsync != null) ...[
                accountAsync.when(
                  skipLoadingOnReload: true,
                  data: (acc) => _QuickAccountBanner(
                    summary: acc,
                    onSelectTradingMode: (aiOn) async {
                      try {
                        await ref
                            .read(aiSettingsProvider.notifier)
                            .setTradingMode(aiOn);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                aiOn
                                    ? 'AI Trading enabled.'
                                    : 'Manual Trading enabled.',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(
                            context,
                          ).showSnackBar(SnackBar(content: Text(e.toString())));
                        }
                      }
                    },
                    onAddFunds: () => openAddFundsSheet(context, ref),
                    onPracticeFunds: () => openPracticeFundsSheet(context, ref),
                    onWithdraw: () => openWithdrawFundsSheet(context, ref),
                    onSwitchToReal: () => ref
                        .read(accountModeProvider.notifier)
                        .setMode(AccountMode.real),
                    onOpenAi: () => context.go('/ai'),
                    onOpenTrade: () => context.go('/trade'),
                  ),
                  loading: () => const SFGlassCard(
                    child: SizedBox(
                      height: 112,
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  error: (e, _) => SFGlassCard(
                    borderColor: SFColors.riskAmber.withValues(alpha: 0.35),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: SFColors.riskAmber,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            e.toString(),
                            style: SFTypography.caption(
                              color: SFColors.inkSecondary,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(accountSummaryProvider),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ] else ...[
                _HeroSection(
                  onOpenAccount: () => context.push('/register'),
                  onTryPractice: () =>
                      ref.read(authProvider.notifier).enterPracticePreview(),
                ),
                const SizedBox(height: 20),
              ],
              briefingAsync.when(
                skipLoadingOnReload: true,
                data: (b) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AiMarketBriefingCard(briefing: b),
                    const SizedBox(height: 18),
                    _MarketDriversSection(briefing: b),
                    const SizedBox(height: 18),
                    _KpiGrid(briefing: b),
                    const SizedBox(height: 24),
                    _DualAiSection(briefing: b),
                    const SizedBox(height: 24),
                    const _FourStepCycleSection(),
                    const SizedBox(height: 24),
                    _CentralBankCarryCard(rates: b.centralBankRates),
                    const SizedBox(height: 24),
                    const _SafetyControlGrid(),
                    const SizedBox(height: 24),
                    _PricingCard(
                      isLoggedIn: user != null,
                      onOpenAccount: () => context.push('/register'),
                    ),
                    const SizedBox(height: 24),
                    const _FaqSection(),
                    const SizedBox(height: 20),
                    _FooterLinksRow(),
                  ],
                ),
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => SFGlassCard(
                  child: Text(
                    'Unable to load live briefing: $e',
                    style: SFTypography.body(),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ],
    );

    final scrollable = RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(engineBriefingProvider);
        if (user != null) {
          ref.invalidate(accountSummaryProvider);
        }
      },
      child: body,
    );

    if (embeddedInShell) return scrollable;
    return Scaffold(body: SFBackdrop(child: scrollable));
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({
    required this.isLoggedIn,
    required this.mode,
    required this.onSwitchMode,
  });

  final bool isLoggedIn;
  final AccountMode mode;
  final ValueChanged<AccountMode> onSwitchMode;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SFGlassCard(
          radius: 100,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              const SFBrandLogo(iconSize: 28),
              const Spacer(),
              if (!isLoggedIn) ...[
                TextButton(
                  onPressed: () => context.push('/login'),
                  style: TextButton.styleFrom(
                    foregroundColor: SFColors.ink,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text(
                    'Sign in',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 4),
                SFGradientButton(
                  label: 'Open account',
                  height: 36,
                  expand: false,
                  onPressed: () => context.push('/register'),
                ),
              ] else ...[
                _HeaderIconButton(
                  tooltip: 'Account & Profile',
                  icon: Icons.person_outline_rounded,
                  color: SFColors.accentCyan,
                  onTap: () => context.push('/account'),
                ),
                const SizedBox(width: 8),
                _HeaderIconButton(
                  tooltip: 'Guide & Info',
                  icon: Icons.menu_book_rounded,
                  color: SFColors.inkSecondary,
                  onTap: () => context.push('/guide'),
                ),
              ],
            ],
          ),
        ),
        if (isLoggedIn) ...[
          const SizedBox(height: 10),
          _ModeTogglePill(mode: mode, onChanged: onSwitchMode),
        ],
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFF0A0D14),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x28FFFFFF)),
            ),
            child: Icon(icon, size: 22, color: color),
          ),
        ),
      ),
    );
  }
}

class _ModeTogglePill extends StatelessWidget {
  const _ModeTogglePill({required this.mode, required this.onChanged});

  final AccountMode mode;
  final ValueChanged<AccountMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: SFColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      child: Row(
        children: AccountMode.values.map((m) {
          final active = m == mode;
          final activeColor = m == AccountMode.practice
              ? SFColors.accentCyan
              : SFColors.good;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(m),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? activeColor.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(
                    color: active
                        ? activeColor.withValues(alpha: 0.45)
                        : Colors.transparent,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  m.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: active ? activeColor : SFColors.inkSecondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _QuickAccountBanner extends StatelessWidget {
  const _QuickAccountBanner({
    required this.summary,
    required this.onSelectTradingMode,
    required this.onAddFunds,
    required this.onPracticeFunds,
    required this.onWithdraw,
    required this.onSwitchToReal,
    required this.onOpenAi,
    required this.onOpenTrade,
  });

  final AccountSummary summary;
  final ValueChanged<bool> onSelectTradingMode;
  final VoidCallback onAddFunds;
  final VoidCallback onPracticeFunds;
  final VoidCallback onWithdraw;
  final VoidCallback onSwitchToReal;
  final VoidCallback onOpenAi;
  final VoidCallback onOpenTrade;

  @override
  Widget build(BuildContext context) {
    if (summary.isViewingUnfundedReal) {
      return _buildUnfundedRealCard();
    }
    if (summary.isViewingRetiredPractice) {
      return _buildRetiredPracticeCard();
    }

    final isPractice = summary.mode == AccountMode.practice;
    final accent = isPractice ? SFColors.accentCyan : SFColors.good;
    final plColor = summary.openPl >= 0 ? SFColors.good : SFColors.critical;
    final aiOn = summary.aiTradingEnabled;

    return SFGlassCard(
      borderColor: accent.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: SFBatchPill(
                  label: isPractice
                      ? 'PRACTICE · VIRTUAL MONEY'
                      : 'LIVE REAL ACCOUNT',
                  color: accent,
                  leading: SFLiveDot(color: accent, size: 6),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${summary.activeAiTrades}/4 AI trades',
                style: SFTypography.caption(color: SFColors.actorAi),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPractice ? 'Practice Equity' : 'Real USDT Equity',
                      style: SFTypography.caption(),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '\$${summary.equity.toStringAsFixed(2)}',
                      style: SFTypography.numeric(
                        size: 26,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Open P/L', style: SFTypography.caption()),
                  const SizedBox(height: 2),
                  Text(
                    '${summary.openPl >= 0 ? '+' : '-'}\$${summary.openPl.abs().toStringAsFixed(2)}',
                    style: SFTypography.numeric(
                      size: 18,
                      weight: FontWeight.w700,
                      color: plColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isPractice
                ? 'Risk-free simulated play money · Cannot be withdrawn'
                : 'Withdrawable: \$${summary.withdrawable.toStringAsFixed(2)} USDT (TRC-20)',
            style: SFTypography.caption(
              color: isPractice ? SFColors.muted : SFColors.good,
            ),
          ),
          const SizedBox(height: 12),
          Text('TRADING MODE', style: SFTypography.eyebrow()),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ModeChoiceButton(
                  label: 'AI Trading',
                  icon: Icons.auto_awesome_rounded,
                  active: aiOn,
                  activeColor: SFColors.actorAi,
                  onTap: () => onSelectTradingMode(true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ModeChoiceButton(
                  label: 'Manual Trading',
                  icon: Icons.candlestick_chart_rounded,
                  active: !aiOn,
                  activeColor: SFColors.accentCyan,
                  onTap: () => onSelectTradingMode(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isPractice)
            Row(
              children: [
                Expanded(
                  child: SFGradientButton(
                    label: 'Add Funds',
                    icon: Icons.add_card_rounded,
                    height: 40,
                    onPressed: onAddFunds,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SFGhostButton(
                    label: 'Practice Funds',
                    icon: Icons.science_outlined,
                    height: 40,
                    onPressed: onPracticeFunds,
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: SFGradientButton(
                    label: 'Add Funds',
                    icon: Icons.add_card_rounded,
                    height: 40,
                    onPressed: onAddFunds,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SFGhostButton(
                    label: 'Withdraw USDT',
                    icon: Icons.north_east_rounded,
                    height: 40,
                    onPressed: onWithdraw,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SFGhostButton(
                  label: 'AI Controls',
                  icon: Icons.tune_rounded,
                  height: 38,
                  onPressed: onOpenAi,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SFGhostButton(
                  label: 'Trade Terminal',
                  icon: Icons.show_chart_rounded,
                  height: 38,
                  onPressed: onOpenTrade,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUnfundedRealCard() {
    return SFGlassCard(
      borderColor: SFColors.good.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              SFBatchPill(
                label: 'REAL ACCOUNT · USDT (TRC-20)',
                color: SFColors.good,
              ),
              SFBatchPill(label: 'NOT FUNDED', color: SFColors.riskAmber),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Real USDT Balance', style: SFTypography.caption()),
                    const SizedBox(height: 2),
                    Text(
                      '\$${summary.balance.toStringAsFixed(2)}',
                      style: SFTypography.numeric(
                        size: 26,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Withdrawable', style: SFTypography.caption()),
                  const SizedBox(height: 2),
                  Text(
                    '\$0.00',
                    style: SFTypography.numeric(
                      size: 18,
                      weight: FontWeight.w700,
                      color: SFColors.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: SFColors.good.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: SFColors.good.withValues(alpha: 0.25)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ModeFactRow(
                  icon: Icons.verified_outlined,
                  text: 'Real USDT trading — profits can be withdrawn anytime',
                ),
                SizedBox(height: 6),
                _ModeFactRow(
                  icon: Icons.payments_outlined,
                  text: '\$100 min Manual Trading · \$2,000 min Dual-AI Engine',
                ),
                SizedBox(height: 6),
                _ModeFactRow(
                  icon: Icons.swap_horiz_rounded,
                  text: 'Depositing Real USDT permanently retires Practice play money',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SFGradientButton(
            label: 'Add Real Funds (USDT)',
            icon: Icons.add_card_rounded,
            height: 42,
            expand: true,
            onPressed: onAddFunds,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SFGhostButton(
                  label: 'AI Controls',
                  icon: Icons.tune_rounded,
                  height: 38,
                  onPressed: onOpenAi,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SFGhostButton(
                  label: 'Trade Terminal',
                  icon: Icons.show_chart_rounded,
                  height: 38,
                  onPressed: onOpenTrade,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRetiredPracticeCard() {
    return SFGlassCard(
      borderColor: SFColors.muted.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SFBatchPill(
            label: 'PRACTICE MODE CLOSED',
            color: SFColors.muted,
          ),
          const SizedBox(height: 10),
          Text(
            'Real USDT funds active (\$${summary.realCash.toStringAsFixed(2)})',
            style: SFTypography.h3(),
          ),
          const SizedBox(height: 6),
          Text(
            'Practice play money is retired once an account holds Real USDT so virtual and real balances never mix.',
            style: SFTypography.caption(color: SFColors.inkSecondary),
          ),
          const SizedBox(height: 12),
          SFGradientButton(
            label: 'Switch to Live Real Account',
            icon: Icons.verified_user_rounded,
            height: 42,
            expand: true,
            onPressed: onSwitchToReal,
          ),
        ],
      ),
    );
  }
}

class _ModeFactRow extends StatelessWidget {
  const _ModeFactRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: SFColors.good),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: SFTypography.caption(color: SFColors.inkSecondary),
          ),
        ),
      ],
    );
  }
}

class _ModeChoiceButton extends StatelessWidget {
  const _ModeChoiceButton({
    required this.label,
    required this.icon,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? activeColor.withValues(alpha: 0.22)
          : const Color(0x0AFFFFFF),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? activeColor : SFColors.glassBorder,
              width: active ? 1.3 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? activeColor : SFColors.inkSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: active ? SFColors.ink : SFColors.inkSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroSection extends StatelessWidget {
  const _HeroSection({
    required this.onOpenAccount,
    required this.onTryPractice,
  });

  final VoidCallback onOpenAccount;
  final VoidCallback onTryPractice;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SFBatchPill(
          label: 'WORLD-CLASS TRADING · AI BUILT IN',
          color: SFColors.good,
          leading: SFLiveDot(size: 7),
        ),
        const SizedBox(height: 14),
        ShaderMask(
          shaderCallback: (bounds) =>
              SFColors.heroHeadlineGradient.createShader(bounds),
          child: Text(
            'Trade smarter.\nWith AI on your side.',
            style: SFTypography.h1().copyWith(
              fontSize: 34,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '56 global markets across Forex, Gold, Oil, Indices & Crypto. Let our Dual-AI carry engine trade for you—or execute manually on native charts.',
          style: SFTypography.body(),
        ),
        const SizedBox(height: 14),
        const Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _HeroCheck('No commission'),
            _HeroCheck('No subscription'),
            _HeroCheck('Practice with \$1,000+'),
            _HeroCheck('20% negative balance guard'),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: SFGradientButton(
                label: 'Open account',
                onPressed: onOpenAccount,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SFGhostButton(
                label: 'Try Practice UI',
                icon: Icons.play_arrow_rounded,
                onPressed: onTryPractice,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Free to open · Try it with practice money first',
          style: SFTypography.caption(),
        ),
      ],
    );
  }
}

class _HeroCheck extends StatelessWidget {
  const _HeroCheck(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle_rounded, size: 15, color: SFColors.good),
        const SizedBox(width: 6),
        Text(text, style: SFTypography.caption(color: SFColors.inkSecondary)),
      ],
    );
  }
}

class _AiMarketBriefingCard extends StatelessWidget {
  const _AiMarketBriefingCard({required this.briefing});

  final AiEngineBriefing briefing;

  @override
  Widget build(BuildContext context) {
    return SFGlassCard(
      borderColor: SFColors.accent.withValues(alpha: 0.32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'AI MARKET BRIEFING',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SFTypography.eyebrow(),
                ),
              ),
              const SizedBox(width: 8),
              const SFBatchPill(
                label: 'LIVE ENGINE',
                color: SFColors.good,
                leading: SFLiveDot(size: 6),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(briefing.regimeHeadline, style: SFTypography.h2()),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: briefing.drivers
                .map((d) => SFBatchPill(label: d, color: SFColors.accent))
                .toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'AI confidence',
                style: SFTypography.caption(color: SFColors.inkSecondary),
              ),
              const Spacer(),
              Text(
                '${briefing.confidencePct}%',
                style: SFTypography.numeric(
                  size: 13,
                  weight: FontWeight.w700,
                  color: SFColors.accentCyan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: briefing.confidencePct / 100.0,
              minHeight: 7,
              backgroundColor: SFColors.hairline,
              valueColor: const AlwaysStoppedAnimation(SFColors.accentCyan),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: SFColors.riskAmber.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: SFColors.riskAmber.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 18,
                  color: SFColors.riskAmber,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    briefing.riskWatchNote,
                    style: SFTypography.caption(color: SFColors.riskAmberLight),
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

class _MarketDriversSection extends StatelessWidget {
  const _MarketDriversSection({required this.briefing});

  final AiEngineBriefing briefing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SFSectionHeader(
          eyebrow: 'Market drivers',
          title: "What's moving markets, read by our AI",
          trailing: Text(
            '${briefing.newsReportsRead} news · ${briefing.eventsRead} event',
            style: SFTypography.caption(),
          ),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: briefing.moodTiles.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.35,
          ),
          itemBuilder: (context, index) {
            final tile = briefing.moodTiles[index];
            final color = tile.isNeutral
                ? SFColors.accentCyan
                : tile.isPositive
                ? SFColors.good
                : SFColors.critical;
            return SFGlassCard(
              radius: 15,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    tile.asset,
                    style: SFTypography.caption(color: SFColors.inkSecondary),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tile.mood,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: color,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.briefing});
  final AiEngineBriefing briefing;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('${briefing.totalMarkets}', 'Markets', SFColors.accentCyan),
      ('${briefing.interestRatesTracked}', 'Interest rates', SFColors.accent),
      ('${briefing.fearIndexVix}', 'Elevated fear index', SFColors.riskAmber),
      ('${briefing.cycleIntervalHours}h', 'AI checks every', SFColors.actorAi),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.05,
      ),
      itemBuilder: (context, i) {
        final (val, label, color) = items[i];
        return SFGlassCard(
          radius: 15,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                val,
                style: SFTypography.numeric(
                  size: 22,
                  weight: FontWeight.w700,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(label, style: SFTypography.caption()),
            ],
          ),
        );
      },
    );
  }
}

class _DualAiSection extends StatelessWidget {
  const _DualAiSection({required this.briefing});
  final AiEngineBriefing briefing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SFSectionHeader(
          eyebrow: 'Why SmartForex',
          title: 'Two AI traders. One is paid to say no.',
        ),
        const SizedBox(height: 12),
        SFGlassCard(
          borderColor: SFColors.accent.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.analytics_outlined,
                    color: SFColors.accentCyan,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'ANALYST AI',
                    style: SFTypography.eyebrow(color: SFColors.accentCyan),
                  ),
                  const Spacer(),
                  SFBatchPill(
                    label: briefing.analystOnDuty ? 'on duty' : 'paused',
                    color: SFColors.good,
                    leading: const SFLiveDot(size: 6),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Finds the trade', style: SFTypography.h3()),
              const SizedBox(height: 4),
              Text(
                'Reads 8 central bank rates, 7 major pairs (60-day history), gold, oil, indices, Bitcoin & 40+ news reports—proposing setups with a plain-English reason.',
                style: SFTypography.body(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SFGlassCard(
          borderColor: SFColors.riskAmber.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    color: SFColors.riskAmber,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'RISK DESK AI',
                    style: SFTypography.eyebrow(color: SFColors.riskAmber),
                  ),
                  const Spacer(),
                  SFBatchPill(
                    label: briefing.riskDeskOnDuty ? 'on duty' : 'paused',
                    color: SFColors.good,
                    leading: const SFLiveDot(size: 6),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Tries to reject it', style: SFTypography.h3()),
              const SizedBox(height: 4),
              Text(
                'Audits the Analyst reason against live market data, checks existing correlation & VIX fear level, scales lot size down—or blocks the trade completely.',
                style: SFTypography.body(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FourStepCycleSection extends StatelessWidget {
  const _FourStepCycleSection();

  @override
  Widget build(BuildContext context) {
    const steps = [
      ('01', 'Read', 'Tracks live interest rates of 8 major central banks.'),
      ('02', 'Rank', 'Ranks carry yields high-to-low every 3 hours.'),
      ('03', 'Size', 'Sizes lots via budget, leverage, intensity & VIX.'),
      ('04', 'Trade', 'Places order with auto SL & 1.5x Take-Profit.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SFSectionHeader(
          eyebrow: 'What the AI does',
          title: 'Four-step carry cycle',
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: steps.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
          ),
          itemBuilder: (context, i) {
            final (numStr, title, desc) = steps[i];
            return SFGlassCard(
              radius: 15,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    numStr,
                    style: SFTypography.numeric(
                      size: 13,
                      weight: FontWeight.w700,
                      color: SFColors.accentCyan,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(title, style: SFTypography.h3()),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Text(
                      desc,
                      style: SFTypography.caption(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _CentralBankCarryCard extends StatelessWidget {
  const _CentralBankCarryCard({required this.rates});

  final List<CentralBankRate> rates;

  @override
  Widget build(BuildContext context) {
    return SFGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SFSectionHeader(
            eyebrow: 'Live data · Carry ranking',
            title: 'What each currency pays today',
          ),
          const SizedBox(height: 6),
          Text(
            'Blue bars pay more than USD (3.88%). Burnt orange bars pay less.',
            style: SFTypography.caption(),
          ),
          const SizedBox(height: 14),
          ...rates.map((r) {
            final isUsd = r.currency == 'USD';
            final color = isUsd
                ? SFColors.accentCyan
                : r.diffVsUsd >= 0
                ? SFColors.held
                : SFColors.borrowed;
            final ratio = (r.ratePct / 5.5).clamp(0.03, 1.0);
            final diffText = isUsd
                ? 'Base'
                : '${r.diffVsUsd >= 0 ? '+' : ''}${r.diffVsUsd.toStringAsFixed(2)}%';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  SFCurrencyFlagBadge(code: r.currency, size: 24),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 38,
                    child: Text(
                      r.currency,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 8,
                        backgroundColor: SFColors.hairline,
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 50,
                    child: Text(
                      '${r.ratePct.toStringAsFixed(2)}%',
                      textAlign: TextAlign.right,
                      style: SFTypography.numeric(size: 13),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 54,
                    child: Text(
                      diffText,
                      textAlign: TextAlign.right,
                      style: SFTypography.numeric(size: 11, color: color),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _SafetyControlGrid extends StatelessWidget {
  const _SafetyControlGrid();

  @override
  Widget build(BuildContext context) {
    const cards = [
      ('Your stop-loss', 'Tight, Standard, Wide, or Off; TP = 1.5x SL.'),
      ('Crash shield', 'Closes AI trades if VIX >= 35 for 15 minutes.'),
      ('Trading budget', 'Cap how much balance the AI can allocate.'),
      ('Max 4 AI trades', 'Hard ceiling on concurrent AI positions.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SFSectionHeader(
          eyebrow: 'Risk & control',
          title: 'You stay in control',
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.7,
          ),
          itemBuilder: (context, i) {
            final (title, desc) = cards[i];
            return SFGlassCard(
              radius: 15,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: SFTypography.h3()),
                  const SizedBox(height: 4),
                  Expanded(child: Text(desc, style: SFTypography.caption())),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _PricingCard extends StatelessWidget {
  const _PricingCard({required this.isLoggedIn, required this.onOpenAccount});

  final bool isLoggedIn;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    return SFGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SFSectionHeader(eyebrow: 'Pricing', title: 'Simple pricing'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '\$100',
                      style: SFTypography.numeric(
                        size: 24,
                        weight: FontWeight.w700,
                        color: SFColors.accentCyan,
                      ),
                    ),
                    Text('to trade it yourself', style: SFTypography.caption()),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '\$2,000',
                      style: SFTypography.numeric(
                        size: 24,
                        weight: FontWeight.w700,
                        color: SFColors.actorAi,
                      ),
                    ),
                    Text(
                      'for AI to trade for you',
                      style: SFTypography.caption(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SFBatchPill(label: 'No commission', color: SFColors.good),
              SFBatchPill(label: 'No monthly fee', color: SFColors.good),
              SFBatchPill(label: 'No subscription', color: SFColors.good),
              SFBatchPill(
                label: 'Withdrawals on request',
                color: SFColors.accent,
              ),
            ],
          ),
          if (!isLoggedIn) ...[
            const SizedBox(height: 14),
            SFGradientButton(
              label: 'Ready to start? Open account',
              onPressed: onOpenAccount,
            ),
          ],
        ],
      ),
    );
  }
}

class _FaqSection extends StatelessWidget {
  const _FaqSection();

  static const _faqs = [
    (
      'Can I switch between AI and manual trading anytime?',
      'Yes. Turning AI Off leaves existing trades running and lets you trade manually whenever you want.',
    ),
    (
      'Can I try SmartForex without real money?',
      'Yes. Every new account starts in free Practice mode with \$1,000+ virtual money usable for both AI and manual trading.',
    ),
    (
      'How do deposits and withdrawals work?',
      'Real-money deposits and withdrawals use USDT on the Tron (TRC-20) network, with withdrawals processed on request.',
    ),
    (
      'Who operates SmartForex?',
      'SmartForex Inc., established in the Dubai International Financial Centre (DIFC), supervised by the DFSA.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SFGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('QUESTIONS', style: SFTypography.eyebrow()),
          ),
          ..._faqs.map(
            (item) => ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                item.$1,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: SFColors.ink,
                ),
              ),
              childrenPadding: const EdgeInsets.only(bottom: 10),
              children: [Text(item.$2, style: SFTypography.body())],
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterLinksRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            _LinkChip('How it works', () => context.push('/guide')),
            _LinkChip('About us', () => context.push('/about')),
            _LinkChip('Contact us', () => context.push('/contact')),
            _LinkChip('Privacy policy', () => context.push('/privacy')),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Risk warning: Forex & CFD trading carries risk. Past performance does not predict future results. Negative-balance protection stops accounts below zero.',
          style: SFTypography.caption(),
        ),
        const SizedBox(height: 6),
        Text(
          '© 2026 SmartForex Inc. · hello@smartforex.online',
          style: SFTypography.caption(),
        ),
      ],
    );
  }
}

class _LinkChip extends StatelessWidget {
  const _LinkChip(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: SFColors.accentCyan,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
