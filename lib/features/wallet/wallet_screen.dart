import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/models/trading_models.dart';
import '../../data/providers/app_providers.dart';
import 'funding_sheets.dart';

/// Wallet & Account screen supporting Practice ($1,000+) vs Real USDT (TRC-20).
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider);
    final mode = ref.watch(accountModeProvider);
    final accountAsync = ref.watch(liveAccountSummaryProvider);
    final txAsync = ref.watch(walletTransactionsProvider);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            ref.refresh(accountSummaryProvider.future),
            ref.refresh(positionsProvider.future),
            ref.refresh(walletTransactionsProvider.future),
          ]);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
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
                          Text(
                            'FUNDS & ACCOUNT',
                            style: SFTypography.eyebrow(),
                          ),
                          const SizedBox(height: 2),
                          Text('Wallet', style: SFTypography.h2()),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(100),
                            onTap: () => context.push('/account'),
                            child: SFBatchPill(
                              label: (user?.email ?? '').isNotEmpty
                                  ? user!.email
                                  : 'Account',
                              color: SFColors.accentCyan,
                              leading: const Icon(
                                Icons.person_outline_rounded,
                                size: 14,
                                color: SFColors.accentCyan,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: AccountMode.values.map((m) {
                      final active = m == mode;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: m == AccountMode.practice ? 8 : 0,
                          ),
                          child: SFGlassCard(
                            radius: 16,
                            padding: const EdgeInsets.all(12),
                            borderColor: active
                                ? (m == AccountMode.practice
                                      ? SFColors.accentCyan
                                      : SFColors.good)
                                : SFColors.glassBorder,
                            onTap: () => ref
                                .read(accountModeProvider.notifier)
                                .setMode(m),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.label,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? SFColors.ink
                                        : SFColors.inkSecondary,
                                  ),
                                ),
                                Text(m.subtitle, style: SFTypography.caption()),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  accountAsync.when(
                    skipLoadingOnReload: true,
                    data: (acc) => _AccountMetricsCard(
                      summary: acc,
                      onDeposit: () => openAddFundsSheet(context, ref),
                      onPracticeFunds: () =>
                          openPracticeFundsSheet(context, ref),
                      onWithdraw: () => openWithdrawFundsSheet(context, ref),
                      onSwitchToReal: () => ref
                          .read(accountModeProvider.notifier)
                          .setMode(AccountMode.real),
                    ),
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) =>
                        Text('Account error: $e', style: SFTypography.body()),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    mode == AccountMode.practice
                        ? 'PRACTICE ACTIVITY LEDGER'
                        : 'USDT (TRC-20) LEDGER',
                    style: SFTypography.eyebrow(),
                  ),
                  const SizedBox(height: 8),
                  txAsync.when(
                    skipLoadingOnReload: true,
                    data: (txs) {
                      final filtered = txs.where((tx) {
                        final isPrac = tx.network.toLowerCase().contains(
                          'practice',
                        );
                        return mode == AccountMode.practice ? isPrac : !isPrac;
                      }).toList();
                      if (filtered.isEmpty) {
                        return SFGlassCard(
                          radius: 16,
                          child: Center(
                            child: Text(
                              mode == AccountMode.practice
                                  ? 'No practice ledger activity yet. Add practice funds above to get started.'
                                  : 'No USDT (TRC-20) ledger activity yet.',
                              style: SFTypography.caption(
                                color: SFColors.inkSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      return Column(
                        children: filtered.map((tx) {
                          final isDep = tx.type == WalletTxType.deposit;
                          final color = isDep
                              ? SFColors.good
                              : SFColors.accentCyan;
                          final isPnlEntry = tx.network.contains('P/L');
                          final title = isPnlEntry
                              ? tx.network
                              : '${isDep ? 'Deposit' : 'Withdrawal'} · ${tx.network}';
                          final subtitle = tx.txHash.isNotEmpty
                              ? tx.txHash
                              : (tx.address.isNotEmpty ? tx.address : tx.id);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: SFGlassCard(
                              radius: 16,
                              padding: const EdgeInsets.all(13),
                              child: Row(
                                children: [
                                  Icon(
                                    isDep
                                        ? Icons.south_west_rounded
                                        : Icons.north_east_rounded,
                                    color: color,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        Text(
                                          subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: SFTypography.caption(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${isDep ? '+' : '-'}\$${tx.amountUsd.toStringAsFixed(2)}',
                                        style: SFTypography.numeric(
                                          size: 14,
                                          color: color,
                                        ),
                                      ),
                                      Text(
                                        tx.status.name.toUpperCase(),
                                        style: SFTypography.caption(),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) =>
                        Text('Ledger error: $e', style: SFTypography.body()),
                  ),
                  const SizedBox(height: 14),
                  SFGlassCard(
                    radius: 16,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        _NavRow(
                          Icons.person_outline_rounded,
                          'Account & Security',
                          () => context.push('/account'),
                        ),
                        const Divider(height: 1),
                        _NavRow(
                          Icons.menu_book_rounded,
                          'How SmartForex works',
                          () => context.push('/guide'),
                        ),
                        const Divider(height: 1),
                        _NavRow(
                          Icons.business_rounded,
                          'About SmartForex (DIFC)',
                          () => context.push('/about'),
                        ),
                        const Divider(height: 1),
                        _NavRow(
                          Icons.support_agent_rounded,
                          'Contact support',
                          () => context.push('/contact'),
                        ),
                        const Divider(height: 1),
                        _NavRow(
                          Icons.privacy_tip_outlined,
                          'Privacy policy',
                          () => context.push('/privacy'),
                        ),
                        const Divider(height: 1),
                        _NavRow(Icons.logout_rounded, 'Sign out', () async {
                          await ref.read(authProvider.notifier).signOut();
                          if (context.mounted) context.go('/login');
                        }, color: SFColors.critical),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountMetricsCard extends StatelessWidget {
  const _AccountMetricsCard({
    required this.summary,
    required this.onDeposit,
    required this.onPracticeFunds,
    required this.onWithdraw,
    required this.onSwitchToReal,
  });

  final AccountSummary summary;
  final VoidCallback onDeposit;
  final VoidCallback onPracticeFunds;
  final VoidCallback onWithdraw;
  final VoidCallback onSwitchToReal;

  @override
  Widget build(BuildContext context) {
    if (summary.isViewingUnfundedReal) {
      return SFGlassCard(
        borderColor: SFColors.good.withValues(alpha: 0.4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('REAL USDT BALANCE', style: SFTypography.eyebrow()),
                const Flexible(
                  child: SFBatchPill(
                    label: 'NOT FUNDED',
                    color: SFColors.riskAmber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '\$${summary.balance.toStringAsFixed(2)}',
              style: SFTypography.numeric(size: 28, weight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: SFColors.good.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: SFColors.good.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                'Deposit USDT (TRC-20) to activate live real-money trading and withdrawals. Minimum \$100 Manual · \$2,000 Dual-AI · 0% platform fee. Real funding retires Practice money.',
                style: SFTypography.caption(color: SFColors.inkSecondary),
              ),
            ),
            const SizedBox(height: 14),
            SFGradientButton(
              label: 'Add Real Funds (USDT)',
              icon: Icons.add_rounded,
              height: 42,
              expand: true,
              onPressed: onDeposit,
            ),
          ],
        ),
      );
    }

    if (summary.isViewingRetiredPractice) {
      return SFGlassCard(
        borderColor: SFColors.muted.withValues(alpha: 0.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('PRACTICE LEDGER', style: SFTypography.eyebrow()),
                const Flexible(
                  child: SFBatchPill(
                    label: 'CLOSED · REAL ACTIVE',
                    color: SFColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Practice mode is disabled because your account holds active Real USDT (\$${summary.realCash.toStringAsFixed(2)}). Real and virtual balances never mix.',
              style: SFTypography.caption(color: SFColors.inkSecondary),
            ),
            const SizedBox(height: 14),
            SFGradientButton(
              label: 'Switch to Live Real Wallet',
              icon: Icons.verified_user_rounded,
              height: 42,
              expand: true,
              onPressed: onSwitchToReal,
            ),
          ],
        ),
      );
    }

    final isPractice = summary.mode == AccountMode.practice;
    final openColor = summary.openPl >= 0 ? SFColors.good : SFColors.critical;
    final closedColor = summary.closedPl >= 0
        ? SFColors.good
        : SFColors.critical;

    return SFGlassCard(
      borderColor: (isPractice ? SFColors.accentCyan : SFColors.good)
          .withValues(alpha: 0.32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isPractice ? 'PRACTICE BALANCE' : 'REAL USDT BALANCE',
                style: SFTypography.eyebrow(),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: SFBatchPill(
                  label: isPractice
                      ? 'VIRTUAL · NO WITHDRAW'
                      : '20% NEGATIVE BALANCE GUARD',
                  color: isPractice ? SFColors.accentCyan : SFColors.good,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '\$${summary.balance.toStringAsFixed(2)}',
            style: SFTypography.numeric(size: 28, weight: FontWeight.w700),
          ),
          if (!isPractice) ...[
            const SizedBox(height: 2),
            Text(
              'Withdrawable: \$${summary.withdrawable.toStringAsFixed(2)} USDT · TRC-20',
              style: SFTypography.caption(color: SFColors.good),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  'Equity',
                  '\$${summary.equity.toStringAsFixed(2)}',
                ),
              ),
              Expanded(
                child: _StatCell(
                  'Open P/L',
                  '${summary.openPl >= 0 ? '+' : '-'}\$${summary.openPl.abs().toStringAsFixed(2)}',
                  color: openColor,
                ),
              ),
              Expanded(
                child: _StatCell(
                  'Closed P/L',
                  '${summary.closedPl >= 0 ? '+' : '-'}\$${summary.closedPl.abs().toStringAsFixed(2)}',
                  color: closedColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StatCell(
                  'Free Margin',
                  '\$${summary.freeMargin.toStringAsFixed(2)}',
                ),
              ),
              Expanded(
                child: _StatCell(
                  'Margin Level',
                  '${summary.marginLevelPct.toStringAsFixed(0)}%',
                ),
              ),
              const Expanded(child: _StatCell('Fees', '\$0.00')),
            ],
          ),
          const SizedBox(height: 14),
          if (isPractice) ...[
            Row(
              children: [
                Expanded(
                  child: SFGradientButton(
                    label: 'Add Funds',
                    icon: Icons.add_rounded,
                    height: 42,
                    onPressed: onDeposit,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SFGhostButton(
                    label: 'Practice Funds',
                    icon: Icons.science_outlined,
                    height: 42,
                    onPressed: onPracticeFunds,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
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
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: SFColors.muted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Virtual practice money cannot be withdrawn. Deposit Real USDT (\$100+) to unlock withdrawals.',
                      style: SFTypography.caption(color: SFColors.muted),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: SFGradientButton(
                    label: 'Add Funds',
                    icon: Icons.add_rounded,
                    height: 42,
                    onPressed: onDeposit,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SFGhostButton(
                    label: 'Withdraw USDT',
                    icon: Icons.north_east_rounded,
                    height: 42,
                    onPressed: onWithdraw,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell(this.label, this.value, {this.color = SFColors.ink});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: SFTypography.caption()),
        const SizedBox(height: 2),
        Text(value, style: SFTypography.numeric(size: 13.5, color: color)),
      ],
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow(this.icon, this.title, this.onTap, {this.color = SFColors.ink});
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 20, color: color),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: SFColors.muted),
      onTap: onTap,
    );
  }
}
