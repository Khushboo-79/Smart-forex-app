import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/models/market_models.dart';
import '../../data/models/trading_models.dart';
import '../../data/providers/app_providers.dart';

/// Opens bottom sheet to edit or clear SL/TP & trailing stop on an open trade.
void openModifySlTpSheet(
  BuildContext context,
  WidgetRef ref,
  TradePosition pos,
  MarketInstrument inst,
) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: SFColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ModifySlTpSheet(
      parentContext: context,
      ref: ref,
      position: pos,
      instrument: inst,
    ),
  );
}

/// Opens bottom sheet to modify lots, trigger price, or SL/TP on a pending order.
void openModifyPendingOrderSheet(
  BuildContext context,
  WidgetRef ref,
  TradePosition order,
  MarketInstrument inst,
) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: SFColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ModifyPendingOrderSheet(
      parentContext: context,
      ref: ref,
      order: order,
      instrument: inst,
    ),
  );
}

/// Opens bottom sheet to view, add, or cancel price alerts.
void openPriceAlertsSheet(
  BuildContext context,
  WidgetRef ref,
  MarketInstrument inst,
) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: SFColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _PriceAlertsSheet(
      parentContext: context,
      ref: ref,
      instrument: inst,
    ),
  );
}

class _SheetErrorBox extends StatelessWidget {
  const _SheetErrorBox(this.message);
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

void _refreshTradingState(WidgetRef ref) {
  ref.read(portfolioRevisionProvider.notifier).bump();
  ref.invalidate(accountSummaryProvider);
  ref.invalidate(positionsProvider);
  ref.invalidate(priceAlertsProvider);
}

class _ModifySlTpSheet extends StatefulWidget {
  const _ModifySlTpSheet({
    required this.parentContext,
    required this.ref,
    required this.position,
    required this.instrument,
  });

  final BuildContext parentContext;
  final WidgetRef ref;
  final TradePosition position;
  final MarketInstrument instrument;

  @override
  State<_ModifySlTpSheet> createState() => _ModifySlTpSheetState();
}

class _ModifySlTpSheetState extends State<_ModifySlTpSheet> {
  late final TextEditingController _slCtrl;
  late final TextEditingController _tpCtrl;
  late bool _enableTrailing;
  late int _trailingPips;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final inst = widget.instrument;
    _slCtrl = TextEditingController(
      text: widget.position.stopLoss != null
          ? inst.formatPrice(widget.position.stopLoss!)
          : '',
    );
    _tpCtrl = TextEditingController(
      text: widget.position.takeProfit != null
          ? inst.formatPrice(widget.position.takeProfit!)
          : '',
    );
    _enableTrailing = widget.position.trailingStopPips != null;
    _trailingPips = (widget.position.trailingStopPips ?? 25).clamp(5, 150);
  }

  @override
  void dispose() {
    _slCtrl.dispose();
    _tpCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final slRaw = _slCtrl.text.trim();
    final tpRaw = _tpCtrl.text.trim();
    final sl = slRaw.isEmpty ? null : double.tryParse(slRaw);
    final tp = tpRaw.isEmpty ? null : double.tryParse(tpRaw);
    if (slRaw.isNotEmpty && sl == null) {
      setState(() => _error = 'Enter a valid Stop-Loss number or clear it.');
      return;
    }
    if (tpRaw.isNotEmpty && tp == null) {
      setState(() => _error = 'Enter a valid Take-Profit number or clear it.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final mode = widget.ref.read(accountModeProvider);
    try {
      await widget.ref.read(smartForexRepositoryProvider).modifyPositionSlTp(
            mode: mode,
            positionId: widget.position.id,
            stopLoss: sl,
            takeProfit: tp,
            trailingStopPips: _enableTrailing ? _trailingPips : null,
            clearStopLoss: sl == null,
            clearTakeProfit: tp == null,
            clearTrailing: !_enableTrailing,
          );
      _refreshTradingState(widget.ref);
      if (mounted) Navigator.pop(context);
      if (widget.parentContext.mounted) {
        ScaffoldMessenger.of(widget.parentContext).showSnackBar(
          SnackBar(content: Text('Updated brackets for ${widget.position.symbol}.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final inst = widget.instrument;
    final pos = widget.position;
    final livePx = pos.side == OrderSide.buy ? inst.bid : inst.ask;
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
                      'Edit ${pos.symbol} Brackets',
                      style: SFTypography.h2(),
                    ),
                  ),
                  Text(
                    'Now ${inst.formatPrice(livePx)}',
                    style: SFTypography.numeric(
                      size: 13.5,
                      color: SFColors.accentCyan,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${pos.side.label.toUpperCase()} ${pos.lots.toStringAsFixed(2)} lots · Entry ${inst.formatPrice(pos.entryPrice)}. Leave blank to remove.',
                style: SFTypography.caption(color: SFColors.inkSecondary),
              ),
              const SizedBox(height: 14),
              if (_error != null) _SheetErrorBox(_error!),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _slCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Stop Loss',
                        suffixIcon: IconButton(
                          tooltip: 'Clear SL',
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () => _slCtrl.clear(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _tpCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Take Profit',
                        suffixIcon: IconButton(
                          tooltip: 'Clear TP',
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () => _tpCtrl.clear(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Trailing Stop',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                subtitle: _enableTrailing
                    ? Text(
                        'Trail distance: $_trailingPips pips',
                        style: SFTypography.caption(),
                      )
                    : null,
                value: _enableTrailing,
                onChanged: (v) => setState(() => _enableTrailing = v),
              ),
              if (_enableTrailing)
                Slider(
                  value: _trailingPips.toDouble(),
                  min: 5,
                  max: 150,
                  divisions: 29,
                  label: '$_trailingPips pips',
                  onChanged: (v) => setState(() => _trailingPips = v.round()),
                ),
              const SizedBox(height: 12),
              SFGradientButton(
                label: 'Save SL / TP',
                icon: Icons.check_rounded,
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModifyPendingOrderSheet extends StatefulWidget {
  const _ModifyPendingOrderSheet({
    required this.parentContext,
    required this.ref,
    required this.order,
    required this.instrument,
  });

  final BuildContext parentContext;
  final WidgetRef ref;
  final TradePosition order;
  final MarketInstrument instrument;

  @override
  State<_ModifyPendingOrderSheet> createState() =>
      _ModifyPendingOrderSheetState();
}

class _ModifyPendingOrderSheetState extends State<_ModifyPendingOrderSheet> {
  late double _lots;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _limitCtrl;
  late final TextEditingController _slCtrl;
  late final TextEditingController _tpCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final inst = widget.instrument;
    final o = widget.order;
    _lots = o.lots;
    _priceCtrl = TextEditingController(text: inst.formatPrice(o.entryPrice));
    _limitCtrl = TextEditingController(
      text: o.limitPrice != null ? inst.formatPrice(o.limitPrice!) : '',
    );
    _slCtrl = TextEditingController(
      text: o.stopLoss != null ? inst.formatPrice(o.stopLoss!) : '',
    );
    _tpCtrl = TextEditingController(
      text: o.takeProfit != null ? inst.formatPrice(o.takeProfit!) : '',
    );
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _limitCtrl.dispose();
    _slCtrl.dispose();
    _tpCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final price = double.tryParse(_priceCtrl.text.trim());
    if (price == null || price <= 0) {
      setState(() => _error = 'Enter a valid order price.');
      return;
    }
    final limitPrice = _limitCtrl.text.trim().isEmpty
        ? null
        : double.tryParse(_limitCtrl.text.trim());
    final sl = _slCtrl.text.trim().isEmpty
        ? null
        : double.tryParse(_slCtrl.text.trim());
    final tp = _tpCtrl.text.trim().isEmpty
        ? null
        : double.tryParse(_tpCtrl.text.trim());
    setState(() {
      _saving = true;
      _error = null;
    });
    final mode = widget.ref.read(accountModeProvider);
    try {
      await widget.ref.read(smartForexRepositoryProvider).modifyPendingOrder(
            mode: mode,
            orderId: widget.order.id,
            lots: double.parse(_lots.toStringAsFixed(2)),
            price: price,
            limitPrice: limitPrice,
            stopLoss: sl,
            takeProfit: tp,
          );
      _refreshTradingState(widget.ref);
      if (mounted) Navigator.pop(context);
      if (widget.parentContext.mounted) {
        ScaffoldMessenger.of(widget.parentContext).showSnackBar(
          SnackBar(content: Text('Updated pending ${widget.order.symbol} order.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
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
              Text(
                'Modify ${o.symbol} ${o.orderType.label} Order',
                style: SFTypography.h2(),
              ),
              const SizedBox(height: 12),
              if (_error != null) _SheetErrorBox(_error!),
              Row(
                children: [
                  Text('Lots', style: SFTypography.caption()),
                  const Spacer(),
                  IconButton(
                    onPressed: () => setState(() {
                      _lots = double.parse(
                        (_lots - 0.01).clamp(0.01, 50.0).toStringAsFixed(2),
                      );
                    }),
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                  ),
                  Text(
                    _lots.toStringAsFixed(2),
                    style: SFTypography.numeric(size: 15, weight: FontWeight.w700),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      _lots = double.parse(
                        (_lots + 0.01).clamp(0.01, 50.0).toStringAsFixed(2),
                      );
                    }),
                    icon: const Icon(Icons.add_circle_outline_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _priceCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '${o.orderType.label} Trigger Price',
                ),
              ),
              if (o.orderType == OrderType.stopLimit) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _limitCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Limit Price'),
                ),
              ],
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
              const SizedBox(height: 14),
              SFGradientButton(
                label: 'Update Order',
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriceAlertsSheet extends ConsumerStatefulWidget {
  const _PriceAlertsSheet({
    required this.parentContext,
    required this.ref,
    required this.instrument,
  });

  final BuildContext parentContext;
  final WidgetRef ref;
  final MarketInstrument instrument;

  @override
  ConsumerState<_PriceAlertsSheet> createState() => _PriceAlertsSheetState();
}

class _PriceAlertsSheetState extends ConsumerState<_PriceAlertsSheet> {
  late final TextEditingController _priceCtrl;
  bool _creating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final step = widget.instrument.decimals <= 2 ? 1.0 : 0.0050;
    _priceCtrl = TextEditingController(
      text: widget.instrument.formatPrice(widget.instrument.bid + step),
    );
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _addAlert() async {
    final px = double.tryParse(_priceCtrl.text.trim());
    if (px == null || px <= 0) {
      setState(() => _error = 'Enter a valid target price.');
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      await widget.ref.read(smartForexRepositoryProvider).createPriceAlert(
            symbol: widget.instrument.symbol,
            price: px,
          );
      _refreshTradingState(widget.ref);
      if (mounted) {
        setState(() => _creating = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _creating = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _cancelAlert(String id) async {
    try {
      await widget.ref.read(smartForexRepositoryProvider).cancelPriceAlert(id);
      _refreshTradingState(widget.ref);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final alertsAsync = ref.watch(priceAlertsProvider);
    final inst = widget.instrument;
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
                      '${inst.symbol} Price Alerts',
                      style: SFTypography.h2(),
                    ),
                  ),
                  Text(
                    'Now ${inst.formatPrice(inst.bid)}',
                    style: SFTypography.numeric(
                      size: 13.5,
                      color: SFColors.accentCyan,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Get alerted when ${inst.symbol} crosses above or below your target price.',
                style: SFTypography.caption(color: SFColors.inkSecondary),
              ),
              const SizedBox(height: 12),
              if (_error != null) _SheetErrorBox(_error!),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Target Price',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 110,
                    child: SFGradientButton(
                      label: 'Set Alert',
                      height: 46,
                      loading: _creating,
                      onPressed: _addAlert,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('YOUR ALERTS', style: SFTypography.eyebrow()),
              const SizedBox(height: 8),
              alertsAsync.when(
                skipLoadingOnReload: true,
                data: (alerts) {
                  if (alerts.isEmpty) {
                    return Text(
                      'No active alerts yet.',
                      style: SFTypography.caption(),
                    );
                  }
                  return Column(
                    children: alerts.take(8).map((a) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x0AFFFFFF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: SFColors.glassBorder),
                        ),
                        child: Row(
                          children: [
                            SFBatchPill(
                              label: a.direction,
                              color: a.direction == 'ABOVE'
                                  ? SFColors.good
                                  : SFColors.riskAmber,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${a.symbol} @ ${a.price.toStringAsFixed(a.decimals)}',
                                style: SFTypography.numeric(size: 13.5),
                              ),
                            ),
                            if (a.isActive)
                              TextButton(
                                onPressed: () => _cancelAlert(a.id),
                                child: const Text('Cancel'),
                              )
                            else
                              Text(
                                a.status,
                                style: SFTypography.caption(
                                  color: SFColors.good,
                                ),
                              ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text('Alerts error: $e'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
