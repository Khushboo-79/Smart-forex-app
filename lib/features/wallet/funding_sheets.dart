import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/models/trading_models.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/remote_smart_forex_repository.dart';

void _openWalletSheet(BuildContext context, Widget sheet) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: SFColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => sheet,
  );
}

/// Shared bottom sheet for adding real funds via USDT (TRC-20) deposit invoice.
void openAddFundsSheet(BuildContext context, [WidgetRef? _]) {
  _openWalletSheet(
    context,
    _AddFundsSheet(parentContext: context),
  );
}

/// Shared bottom sheet for adding Practice funds (`POST /api/practice/topup`).
void openPracticeFundsSheet(BuildContext context, [WidgetRef? _]) {
  _openWalletSheet(
    context,
    _PracticeFundsSheet(parentContext: context),
  );
}

/// Shared bottom sheet for requesting USDT (TRC-20) withdrawals.
void openWithdrawFundsSheet(BuildContext context, [WidgetRef? _]) {
  _openWalletSheet(
    context,
    _WithdrawFundsSheet(parentContext: context),
  );
}

void _refreshWalletProviders(WidgetRef ref) {
  ref.read(portfolioRevisionProvider.notifier).bump();
  ref.invalidate(accountSummaryProvider);
  ref.invalidate(positionsProvider);
  ref.invalidate(walletTransactionsProvider);
}

class _WalletSheetFrame extends StatelessWidget {
  const _WalletSheetFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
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
            children: children,
          ),
        ),
      ),
    );
  }
}

class _SheetErrorBanner extends StatelessWidget {
  const _SheetErrorBanner(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: SFColors.critical.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SFColors.critical.withValues(alpha: 0.4)),
      ),
      child: Text(
        message,
        style: SFTypography.caption(color: SFColors.critical),
      ),
    );
  }
}

class _AddFundsSheet extends ConsumerStatefulWidget {
  const _AddFundsSheet({required this.parentContext});

  final BuildContext parentContext;

  @override
  ConsumerState<_AddFundsSheet> createState() => _AddFundsSheetState();
}

class _AddFundsSheetState extends ConsumerState<_AddFundsSheet> {
  final _amountCtrl = TextEditingController(text: '2000');
  int _selectedPreset = 2000;
  bool _loading = false;
  bool _copied = false;
  String? _error;
  WalletTransaction? _invoice;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _createInvoice() async {
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amt < 100) {
      setState(() => _error = 'Minimum deposit is \$100.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final tx = await ref
          .read(smartForexRepositoryProvider)
          .requestDeposit(amountUsd: amt);
      _refreshWalletProviders(ref);
      if (mounted) {
        setState(() {
          _invoice = tx;
          _loading = false;
          _copied = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoice = _invoice;
    return _WalletSheetFrame(
      children: [
        Text('Add Funds · Deposit USDT', style: SFTypography.h2()),
        const SizedBox(height: 6),
        Text(
          'Minimum \$100 for manual trading · \$2,000 minimum balance for AI trading.',
          style: SFTypography.caption(color: SFColors.inkSecondary),
        ),
        const SizedBox(height: 14),
        if (_error != null) _SheetErrorBanner(_error!),
        if (invoice != null) ...[
          SFGlassCard(
            radius: 16,
            borderColor: SFColors.good.withValues(alpha: 0.4),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DEPOSIT INVOICE CREATED · ${invoice.txHash}',
                  style: SFTypography.eyebrow(color: SFColors.good),
                ),
                const SizedBox(height: 8),
                if (invoice.address.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          invoice.address,
                          style: SFTypography.numeric(size: 13),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy address',
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: invoice.address),
                          );
                          setState(() => _copied = true);
                        },
                        icon: Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 18,
                          color: _copied ? SFColors.good : SFColors.accentCyan,
                        ),
                      ),
                    ],
                  ),
                  if (_copied)
                    Text(
                      'TRC-20 address copied to clipboard.',
                      style: SFTypography.caption(color: SFColors.good),
                    ),
                ] else
                  Text(
                    'Invoice recorded. Complete payment using the reference above.',
                    style: SFTypography.caption(color: SFColors.inkSecondary),
                  ),
                const SizedBox(height: 6),
                Text(
                  'Send \$${invoice.amountUsd.toStringAsFixed(2)} ${invoice.network}. Balance credits automatically on confirmation.',
                  style: SFTypography.caption(color: SFColors.riskAmberLight),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SFGradientButton(
            label: 'Done',
            onPressed: () => Navigator.pop(context),
          ),
        ] else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [100, 500, 2000, 5000].map((amt) {
              return ChoiceChip(
                label: Text('\$$amt'),
                selected: _selectedPreset == amt,
                onSelected: (_) {
                  setState(() {
                    _selectedPreset = amt;
                    _amountCtrl.text = '$amt';
                    _error = null;
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            onChanged: (v) {
              setState(() {
                _selectedPreset = int.tryParse(v.trim()) ?? -1;
                _error = null;
              });
            },
            decoration: const InputDecoration(
              labelText: 'Deposit Amount (USD / USDT)',
            ),
          ),
          const SizedBox(height: 14),
          SFGradientButton(
            label: 'Create Deposit Invoice',
            icon: Icons.add_rounded,
            loading: _loading,
            onPressed: _createInvoice,
          ),
        ],
      ],
    );
  }
}

class _PracticeFundsSheet extends ConsumerStatefulWidget {
  const _PracticeFundsSheet({required this.parentContext});

  final BuildContext parentContext;

  @override
  ConsumerState<_PracticeFundsSheet> createState() =>
      _PracticeFundsSheetState();
}

class _PracticeFundsSheetState extends ConsumerState<_PracticeFundsSheet> {
  final _amountCtrl = TextEditingController(text: '2500');
  int _selectedPreset = 2500;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitTopup() async {
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amt < 1000) {
      setState(() => _error = 'Minimum practice top-up is \$1,000.');
      return;
    }
    if (amt > 100000) {
      setState(() => _error = 'Maximum single practice top-up is \$100,000.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final msg = await ref
          .read(smartForexRepositoryProvider)
          .topUpPracticeFunds(amountUsd: amt);
      _refreshWalletProviders(ref);
      if (mounted) Navigator.pop(context);
      if (widget.parentContext.mounted) {
        ScaffoldMessenger.maybeOf(widget.parentContext)
            ?.showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _WalletSheetFrame(
      children: [
        Text('Add Practice Funds', style: SFTypography.h2()),
        const SizedBox(height: 6),
        Text(
          'Add virtual money (\$1,000 min) to test AI or manual trading risk-free. Practice funds cannot be withdrawn.',
          style: SFTypography.caption(color: SFColors.inkSecondary),
        ),
        const SizedBox(height: 12),
        if (_error != null) _SheetErrorBanner(_error!),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [1000, 2500, 5000, 10000].map((amt) {
            return ChoiceChip(
              label: Text('+\$$amt'),
              selected: _selectedPreset == amt,
              onSelected: (_) {
                setState(() {
                  _selectedPreset = amt;
                  _amountCtrl.text = '$amt';
                  _error = null;
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amountCtrl,
          keyboardType: TextInputType.number,
          onChanged: (v) {
            setState(() {
              _selectedPreset = int.tryParse(v.trim()) ?? -1;
              _error = null;
            });
          },
          decoration: const InputDecoration(
            labelText: 'Practice Amount (USD)',
          ),
        ),
        const SizedBox(height: 14),
        SFGradientButton(
          label: 'Add Practice Funds',
          icon: Icons.science_outlined,
          loading: _loading,
          onPressed: _submitTopup,
        ),
      ],
    );
  }
}

class _WithdrawFundsSheet extends ConsumerStatefulWidget {
  const _WithdrawFundsSheet({required this.parentContext});

  final BuildContext parentContext;

  @override
  ConsumerState<_WithdrawFundsSheet> createState() =>
      _WithdrawFundsSheetState();
}

class _WithdrawFundsSheetState extends ConsumerState<_WithdrawFundsSheet> {
  final _amountCtrl = TextEditingController(text: '200');
  final _addrCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  bool _submitting = false;
  bool _awaitingCode = false;
  String? _codePrompt;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _addrCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _resetCodeStep() {
    if (!_awaitingCode && _codePrompt == null) return;
    _awaitingCode = false;
    _codePrompt = null;
    _codeCtrl.clear();
  }

  Future<void> _submit(
    AccountSummary? summary, {
    bool forceRequestCode = false,
  }) async {
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final addr = _addrCtrl.text.trim();
    if (addr.isEmpty || !addr.startsWith('T') || addr.length < 30) {
      setState(
        () => _error = 'Enter a valid USDT (TRC-20) wallet address starting with T.',
      );
      return;
    }
    if (amt <= 0) {
      setState(() => _error = 'Enter a withdrawal amount greater than \$0.');
      return;
    }
    if (summary != null && amt > summary.withdrawable + 1e-6) {
      setState(
        () => _error =
            'Amount exceeds withdrawable balance (\$${summary.withdrawable.toStringAsFixed(2)}).',
      );
      return;
    }
    final code = forceRequestCode ? '' : _codeCtrl.text.trim();
    if (_awaitingCode && !forceRequestCode && code.isEmpty) {
      setState(
        () => _error = 'Enter the 6-digit verification code sent to your email.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(smartForexRepositoryProvider).requestWithdrawal(
            amountUsd: amt,
            trc20Address: addr,
            code: code.isEmpty ? null : code,
          );
      _refreshWalletProviders(ref);
      if (mounted) Navigator.pop(context);
      if (widget.parentContext.mounted) {
        ScaffoldMessenger.maybeOf(widget.parentContext)?.showSnackBar(
          const SnackBar(content: Text('Withdrawal request submitted.')),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.needCode) {
        setState(() {
          _submitting = false;
          _awaitingCode = true;
          if (e.statusCode == 409) {
            _codePrompt = e.message;
            _error = null;
            _codeCtrl.clear();
          } else {
            _error = e.message;
          }
        });
      } else {
        setState(() {
          _submitting = false;
          _error = e.message;
        });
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
    final summary = ref.watch(liveAccountSummaryProvider).asData?.value;
    final withdrawable = summary?.withdrawable ?? 0.0;

    return _WalletSheetFrame(
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Withdraw USDT (TRC-20)', style: SFTypography.h2()),
            ),
            if (summary != null)
              SFBatchPill(
                label: 'Avail \$${withdrawable.toStringAsFixed(2)}',
                color: withdrawable > 0 ? SFColors.good : SFColors.muted,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Withdrawals on request. Processed within 1 business day.',
          style: SFTypography.caption(color: SFColors.inkSecondary),
        ),
        const SizedBox(height: 14),
        if (_error != null) _SheetErrorBanner(_error!),
        if (_awaitingCode && _codePrompt != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: SFColors.accentCyan.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: SFColors.accentCyan.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              _codePrompt!,
              style: SFTypography.caption(color: SFColors.accentCyan),
            ),
          ),
        TextField(
          controller: _addrCtrl,
          onChanged: (_) => setState(() {
            _error = null;
            _resetCodeStep();
          }),
          decoration: const InputDecoration(
            labelText: 'Your USDT (TRC-20) Wallet Address',
            hintText: 'T...',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amountCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {
            _error = null;
            _resetCodeStep();
          }),
          decoration: InputDecoration(
            labelText: 'Withdrawal Amount (USD / USDT)',
            suffixIcon: withdrawable > 0
                ? TextButton(
                    onPressed: () => setState(() {
                      _amountCtrl.text = withdrawable.toStringAsFixed(2);
                      _error = null;
                      _resetCodeStep();
                    }),
                    child: const Text('MAX'),
                  )
                : null,
          ),
        ),
        if (_awaitingCode) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _codeCtrl,
            keyboardType: TextInputType.number,
            maxLength: 10,
            decoration: InputDecoration(
              labelText: 'Email Verification Code',
              hintText: '6-digit code',
              counterText: '',
              suffixIcon: TextButton(
                onPressed: _submitting
                    ? null
                    : () => _submit(summary, forceRequestCode: true),
                child: const Text('Resend'),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        SFGradientButton(
          label: _awaitingCode
              ? 'Confirm Withdrawal'
              : 'Submit Withdrawal Request',
          loading: _submitting,
          onPressed: () => _submit(summary),
        ),
      ],
    );
  }
}
