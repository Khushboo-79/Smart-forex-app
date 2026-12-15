import 'dart:math';

import 'package:flutter/material.dart';
import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../data/models/market_models.dart';

/// 100% Native Flutter candlestick, volume, EMA/SMA/RSI indicators,
/// pinch-to-zoom, pan, touch crosshair, and draggable SL/TP chart widget.
/// Built directly with CustomPainter (zero WebViews or HTML widgets).
class NativeCandlestickChart extends StatefulWidget {
  const NativeCandlestickChart({
    super.key,
    required this.candles,
    required this.decimals,
    this.entryLine,
    this.stopLossLine,
    this.takeProfitLine,
    this.showEma = true,
    this.showSma = false,
    this.showRsi = false,
    this.onStopLossDragEnd,
    this.onTakeProfitDragEnd,
  });

  final List<CandleBar> candles;
  final int decimals;
  final double? entryLine;
  final double? stopLossLine;
  final double? takeProfitLine;
  final bool showEma;
  final bool showSma;
  final bool showRsi;
  final ValueChanged<double>? onStopLossDragEnd;
  final ValueChanged<double>? onTakeProfitDragEnd;

  @override
  State<NativeCandlestickChart> createState() => _NativeCandlestickChartState();
}

class _ChartViewport {
  const _ChartViewport({
    required this.minP,
    required this.maxP,
    required this.priceHeight,
  });

  final double minP;
  final double maxP;
  final double priceHeight;

  double get pRange => max(1e-8, maxP - minP);

  double yForPrice(double p) =>
      priceHeight - ((p - minP) / pRange) * priceHeight;

  double priceForY(double y) {
    final clampedY = y.clamp(0.0, priceHeight);
    return minP + ((priceHeight - clampedY) / priceHeight) * pRange;
  }
}

class _NativeCandlestickChartState extends State<NativeCandlestickChart> {
  int? _crosshairIndex;
  int _visibleCount = 46;
  int _panOffsetFromEnd = 0;

  // Pinch-zoom & pan tracking
  int _scaleStartVisible = 46;
  double _accumulatedPanDx = 0;

  // Interactive SL/TP vertical drag state (locks viewport mid-drag)
  double? _draggingSl;
  double? _draggingTp;
  _ChartViewport? _dragLockedViewport;

  (int start, int end) _sliceBounds() {
    final total = widget.candles.length;
    if (total == 0) return (0, 0);
    final maxAllowed = max(18, total);
    final count = _visibleCount.clamp(min(16, total), maxAllowed).toInt();
    final end = (total - _panOffsetFromEnd).clamp(count, total).toInt();
    final start = (end - count).clamp(0, total).toInt();
    return (start, end);
  }

  void _updateCrosshair(Offset localPos, double plotWidth) {
    final (start, end) = _sliceBounds();
    final len = end - start;
    if (len <= 0 || plotWidth <= 0) return;
    final idx = ((localPos.dx / plotWidth) * len).floor().clamp(0, len - 1);
    setState(() => _crosshairIndex = idx);
  }

  _ChartViewport _computeViewport(
    List<CandleBar> slice,
    double totalHeight, {
    required bool showRsi,
    double? sl,
    double? tp,
  }) {
    final priceHeight = totalHeight * (showRsi ? 0.60 : 0.80);
    if (slice.isEmpty) {
      return _ChartViewport(minP: 0, maxP: 1, priceHeight: priceHeight);
    }
    double minP = slice.map((c) => c.low).reduce(min);
    double maxP = slice.map((c) => c.high).reduce(max);
    final candleSpan = max(1e-6, maxP - minP);
    for (final line in [widget.entryLine, sl, tp]) {
      if (line != null &&
          line >= minP - candleSpan * 0.9 &&
          line <= maxP + candleSpan * 0.9) {
        minP = min(minP, line);
        maxP = max(maxP, line);
      }
    }
    final pad = max(1e-6, (maxP - minP) * 0.08);
    return _ChartViewport(
      minP: minP - pad,
      maxP: maxP + pad,
      priceHeight: priceHeight,
    );
  }

  double _roundToDecimals(double v) =>
      double.parse(v.toStringAsFixed(widget.decimals));

  List<double> _computeEma(List<CandleBar> all, int period) {
    if (all.isEmpty) return const [];
    final k = 2.0 / (period + 1);
    final out = List<double>.filled(all.length, all.first.close);
    var ema = all.first.close;
    for (int i = 0; i < all.length; i++) {
      ema = all[i].close * k + ema * (1 - k);
      out[i] = ema;
    }
    return out;
  }

  List<double?> _computeSma(List<CandleBar> all, int period) {
    final out = List<double?>.filled(all.length, null);
    if (all.isEmpty) return out;
    double rolling = 0;
    for (int i = 0; i < all.length; i++) {
      rolling += all[i].close;
      if (i >= period) {
        rolling -= all[i - period].close;
      }
      if (i >= period - 1) {
        out[i] = rolling / period;
      }
    }
    return out;
  }

  List<double?> _computeRsi(List<CandleBar> all, {int period = 14}) {
    final out = List<double?>.filled(all.length, null);
    if (all.length <= period) return out;
    double gainSum = 0;
    double lossSum = 0;
    for (int i = 1; i <= period; i++) {
      final delta = all[i].close - all[i - 1].close;
      if (delta >= 0) {
        gainSum += delta;
      } else {
        lossSum -= delta;
      }
    }
    var avgGain = gainSum / period;
    var avgLoss = lossSum / period;
    out[period] = avgLoss == 0 ? 100 : 100 - (100 / (1 + avgGain / avgLoss));
    for (int i = period + 1; i < all.length; i++) {
      final delta = all[i].close - all[i - 1].close;
      final gain = delta > 0 ? delta : 0.0;
      final loss = delta < 0 ? -delta : 0.0;
      avgGain = (avgGain * (period - 1) + gain) / period;
      avgLoss = (avgLoss * (period - 1) + loss) / period;
      out[i] = avgLoss == 0 ? 100 : 100 - (100 / (1 + avgGain / avgLoss));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final (start, end) = _sliceBounds();
    final slice = widget.candles.sublist(start, end);
    final activeBar = (_crosshairIndex != null &&
            _crosshairIndex! >= 0 &&
            _crosshairIndex! < slice.length)
        ? slice[_crosshairIndex!]
        : (slice.isNotEmpty ? slice.last : null);

    final effectiveSl = _draggingSl ?? widget.stopLossLine;
    final effectiveTp = _draggingTp ?? widget.takeProfitLine;

    final emaSlice = widget.showEma
        ? _computeEma(widget.candles, 20).sublist(start, end)
        : const <double>[];
    final smaSlice = widget.showSma
        ? _computeSma(widget.candles, 50).sublist(start, end)
        : const <double?>[];
    final rsiSlice = widget.showRsi
        ? _computeRsi(widget.candles, period: 14).sublist(start, end)
        : const <double?>[];

    final dragHint = _draggingSl != null
        ? 'Release to update SL: ${_draggingSl!.toStringAsFixed(widget.decimals)}'
        : _draggingTp != null
            ? 'Release to update TP: ${_draggingTp!.toStringAsFixed(widget.decimals)}'
            : null;

    return Column(
      children: [
        if (activeBar != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _OhlcChip('O', activeBar.open, widget.decimals),
                        const SizedBox(width: 8),
                        _OhlcChip('H', activeBar.high, widget.decimals,
                            color: SFColors.good),
                        const SizedBox(width: 8),
                        _OhlcChip('L', activeBar.low, widget.decimals,
                            color: SFColors.critical),
                        const SizedBox(width: 8),
                        _OhlcChip('C', activeBar.close, widget.decimals,
                            color: activeBar.isBullish
                                ? SFColors.good
                                : SFColors.critical),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Zoom in',
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () {
                    final maxCount = max(18, widget.candles.length);
                    setState(() {
                      _visibleCount = (_visibleCount - 8).clamp(16, maxCount);
                    });
                  },
                  icon: const Icon(Icons.zoom_in_rounded,
                      size: 18, color: SFColors.inkSecondary),
                ),
                IconButton(
                  tooltip: 'Zoom out',
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () {
                    final maxCount = max(18, widget.candles.length);
                    setState(() {
                      _visibleCount = (_visibleCount + 8).clamp(16, maxCount);
                    });
                  },
                  icon: const Icon(Icons.zoom_out_rounded,
                      size: 18, color: SFColors.inkSecondary),
                ),
              ],
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const axisWidth = 68.0;
              final plotWidth = max(40.0, constraints.maxWidth - axisWidth);
              final viewport = _dragLockedViewport ??
                  _computeViewport(
                    slice,
                    constraints.maxHeight,
                    showRsi: widget.showRsi,
                    sl: effectiveSl,
                    tp: effectiveTp,
                  );

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  GestureDetector(
                    onLongPressStart: (d) =>
                        _updateCrosshair(d.localPosition, plotWidth),
                    onLongPressMoveUpdate: (d) =>
                        _updateCrosshair(d.localPosition, plotWidth),
                    onLongPressEnd: (_) =>
                        setState(() => _crosshairIndex = null),
                    onTapDown: (d) =>
                        _updateCrosshair(d.localPosition, plotWidth),
                    onScaleStart: (d) {
                      _scaleStartVisible = _visibleCount;
                      _accumulatedPanDx = 0;
                    },
                    onScaleUpdate: (d) {
                      final total = widget.candles.length;
                      if (total <= 16) return;
                      var nextVisible = _visibleCount;
                      if (d.pointerCount >= 2 || (d.scale - 1.0).abs() > 0.03) {
                        nextVisible = (_scaleStartVisible / d.scale)
                            .round()
                            .clamp(16, total);
                      }
                      _accumulatedPanDx += d.focalPointDelta.dx;
                      final step = (-_accumulatedPanDx / 7.5).round();
                      var nextPan = _panOffsetFromEnd;
                      if (step != 0) {
                        _accumulatedPanDx = 0;
                        nextPan = (_panOffsetFromEnd + step)
                            .clamp(0, max(0, total - nextVisible));
                      } else {
                        nextPan = nextPan.clamp(0, max(0, total - nextVisible));
                      }
                      if (nextVisible != _visibleCount ||
                          nextPan != _panOffsetFromEnd) {
                        setState(() {
                          _visibleCount = nextVisible;
                          _panOffsetFromEnd = nextPan;
                          _crosshairIndex = null;
                        });
                      }
                    },
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: Size(constraints.maxWidth, constraints.maxHeight),
                        painter: _CandlestickPainter(
                        candles: slice,
                        decimals: widget.decimals,
                        axisWidth: axisWidth,
                        viewport: viewport,
                        crosshairIndex: _crosshairIndex,
                        entryLine: widget.entryLine,
                        stopLossLine: effectiveSl,
                        takeProfitLine: effectiveTp,
                        hideSlTag: widget.onStopLossDragEnd != null &&
                            effectiveSl != null,
                        hideTpTag: widget.onTakeProfitDragEnd != null &&
                            effectiveTp != null,
                        emaValues: emaSlice,
                        smaValues: smaSlice,
                        rsiValues: rsiSlice,
                        showRsi: widget.showRsi,
                      ),
                    ),
                    ),
                  ),
                  if (effectiveSl != null && widget.onStopLossDragEnd != null)
                    _buildDraggableAxisHandle(
                      viewport: viewport,
                      plotWidth: plotWidth,
                      axisWidth: axisWidth,
                      price: effectiveSl,
                      tagPrefix: 'SL',
                      color: SFColors.critical,
                      onStart: () => setState(() {
                        _dragLockedViewport = viewport;
                        _draggingSl = effectiveSl;
                      }),
                      onUpdateY: (dy) {
                        final curY = viewport.yForPrice(_draggingSl ?? effectiveSl);
                        final nextPrice =
                            _roundToDecimals(viewport.priceForY(curY + dy));
                        setState(() => _draggingSl = nextPrice);
                      },
                      onEnd: () {
                        final committed = _draggingSl;
                        setState(() {
                          _draggingSl = null;
                          _dragLockedViewport = null;
                        });
                        if (committed != null) {
                          widget.onStopLossDragEnd!(committed);
                        }
                      },
                    ),
                  if (effectiveTp != null && widget.onTakeProfitDragEnd != null)
                    _buildDraggableAxisHandle(
                      viewport: viewport,
                      plotWidth: plotWidth,
                      axisWidth: axisWidth,
                      price: effectiveTp,
                      tagPrefix: 'TP',
                      color: SFColors.good,
                      onStart: () => setState(() {
                        _dragLockedViewport = viewport;
                        _draggingTp = effectiveTp;
                      }),
                      onUpdateY: (dy) {
                        final curY = viewport.yForPrice(_draggingTp ?? effectiveTp);
                        final nextPrice =
                            _roundToDecimals(viewport.priceForY(curY + dy));
                        setState(() => _draggingTp = nextPrice);
                      },
                      onEnd: () {
                        final committed = _draggingTp;
                        setState(() {
                          _draggingTp = null;
                          _dragLockedViewport = null;
                        });
                        if (committed != null) {
                          widget.onTakeProfitDragEnd!(committed);
                        }
                      },
                    ),
                  if (dragHint != null)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: SFColors.surfaceElevated.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(
                            color: SFColors.accentCyan.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          dragHint,
                          style: SFTypography.numeric(
                            size: 11,
                            color: SFColors.accentCyan,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDraggableAxisHandle({
    required _ChartViewport viewport,
    required double plotWidth,
    required double axisWidth,
    required double price,
    required String tagPrefix,
    required Color color,
    required VoidCallback onStart,
    required ValueChanged<double> onUpdateY,
    required VoidCallback onEnd,
  }) {
    final y = viewport.yForPrice(price);
    if (y < -4 || y > viewport.priceHeight + 4) {
      return const SizedBox.shrink();
    }
    final top =
        (y - 12).clamp(0.0, max(0.0, viewport.priceHeight - 24)).toDouble();
    return Positioned(
      left: plotWidth + 1,
      top: top,
      width: axisWidth - 2,
      height: 24,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => onStart(),
        onVerticalDragUpdate: (d) => onUpdateY(d.delta.dy),
        onVerticalDragEnd: (_) => onEnd(),
        onVerticalDragCancel: () => setState(() {
          _draggingSl = null;
          _draggingTp = null;
          _dragLockedViewport = null;
        }),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.45),
                blurRadius: 6,
              ),
            ],
          ),
          child: Text(
            '$tagPrefix ↕',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _OhlcChip extends StatelessWidget {
  const _OhlcChip(this.label, this.value, this.decimals,
      {this.color = SFColors.inkSecondary});

  final String label;
  final double value;
  final int decimals;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: const TextStyle(fontSize: 11, color: SFColors.muted),
          ),
          TextSpan(
            text: value.toStringAsFixed(decimals),
            style: SFTypography.numeric(size: 11.5, color: color),
          ),
        ],
      ),
    );
  }
}

class _CandlestickPainter extends CustomPainter {
  _CandlestickPainter({
    required this.candles,
    required this.decimals,
    required this.axisWidth,
    required this.viewport,
    required this.crosshairIndex,
    required this.entryLine,
    required this.stopLossLine,
    required this.takeProfitLine,
    required this.hideSlTag,
    required this.hideTpTag,
    required this.emaValues,
    required this.smaValues,
    required this.rsiValues,
    required this.showRsi,
  });

  final List<CandleBar> candles;
  final int decimals;
  final double axisWidth;
  final _ChartViewport viewport;
  final int? crosshairIndex;
  final double? entryLine;
  final double? stopLossLine;
  final double? takeProfitLine;
  final bool hideSlTag;
  final bool hideTpTag;
  final List<double> emaValues;
  final List<double?> smaValues;
  final List<double?> rsiValues;
  final bool showRsi;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty) return;

    final plotWidth = size.width - axisWidth;
    final priceHeight = viewport.priceHeight;
    final volTop = priceHeight + 4;
    final volBottom = showRsi ? size.height * 0.74 : size.height - 4;
    final volHeight = max(8.0, volBottom - volTop);
    final rsiTop = volBottom + 8;
    final rsiHeight = max(12.0, size.height - rsiTop - 4);

    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // 1. Price Grid + Right Axis Labels
    final gridPaint = Paint()
      ..color = SFColors.chartGrid
      ..strokeWidth = 1;
    const rows = 4;
    for (int r = 0; r <= rows; r++) {
      final y = (priceHeight / rows) * r;
      canvas.drawLine(Offset(0, y), Offset(plotWidth, y), gridPaint);
      final priceVal = viewport.maxP - (viewport.pRange / rows) * r;
      final tp = TextPainter(
        text: TextSpan(
          text: priceVal.toStringAsFixed(decimals),
          style: SFTypography.numeric(size: 10.5, color: SFColors.muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plotWidth + 6, y - tp.height / 2));
    }

    // 2. Volume Bars
    final maxVol = candles.map((c) => c.volume).reduce(max);
    final slotW = plotWidth / candles.length;
    final bodyW = (slotW * 0.68).clamp(2.5, 12.0);

    for (int i = 0; i < candles.length; i++) {
      final c = candles[i];
      final cx = i * slotW + slotW / 2;
      final vh = (c.volume / max(1, maxVol)) * volHeight;
      final vColor = (c.isBullish ? SFColors.good : SFColors.critical)
          .withValues(alpha: 0.28);
      canvas.drawRect(
        Rect.fromLTWH(cx - bodyW / 2, volBottom - vh, bodyW, vh),
        Paint()..color = vColor,
      );
    }

    // 3. Candlesticks
    for (int i = 0; i < candles.length; i++) {
      final c = candles[i];
      final cx = i * slotW + slotW / 2;
      final color = c.isBullish ? SFColors.good : SFColors.critical;
      final wickPaint = Paint()
        ..color = color
        ..strokeWidth = 1.5;

      canvas.drawLine(
        Offset(cx, viewport.yForPrice(c.high)),
        Offset(cx, viewport.yForPrice(c.low)),
        wickPaint,
      );

      final yOpen = viewport.yForPrice(c.open);
      final yClose = viewport.yForPrice(c.close);
      final top = min(yOpen, yClose);
      final height = max(2.5, (yOpen - yClose).abs());
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - bodyW / 2, top, bodyW, height),
          const Radius.circular(1.5),
        ),
        Paint()..color = color,
      );
    }

    // 4. EMA-20 & SMA-50 Overlays
    if (emaValues.length == candles.length && candles.length > 2) {
      final emaPath = Path();
      for (int i = 0; i < candles.length; i++) {
        final cx = i * slotW + slotW / 2;
        final cy = viewport.yForPrice(emaValues[i]);
        if (i == 0) {
          emaPath.moveTo(cx, cy);
        } else {
          emaPath.lineTo(cx, cy);
        }
      }
      canvas.drawPath(
        emaPath,
        Paint()
          ..color = SFColors.accentCyan.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }

    if (smaValues.length == candles.length && candles.length > 2) {
      final smaPath = Path();
      var started = false;
      for (int i = 0; i < candles.length; i++) {
        final v = smaValues[i];
        if (v == null) continue;
        final cx = i * slotW + slotW / 2;
        final cy = viewport.yForPrice(v);
        if (!started) {
          smaPath.moveTo(cx, cy);
          started = true;
        } else {
          smaPath.lineTo(cx, cy);
        }
      }
      if (started) {
        canvas.drawPath(
          smaPath,
          Paint()
            ..color = SFColors.riskAmber.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }

    // 5. Optional RSI-14 Sub-Panel
    if (showRsi && rsiHeight >= 18) {
      double yForRsi(double r) =>
          rsiTop + rsiHeight - (r.clamp(0.0, 100.0) / 100.0) * rsiHeight;
      canvas.drawLine(
        Offset(0, rsiTop - 3),
        Offset(plotWidth, rsiTop - 3),
        gridPaint,
      );
      _drawDashedLine(
        canvas,
        Offset(0, yForRsi(70)),
        Offset(plotWidth, yForRsi(70)),
        SFColors.critical.withValues(alpha: 0.35),
      );
      _drawDashedLine(
        canvas,
        Offset(0, yForRsi(30)),
        Offset(plotWidth, yForRsi(30)),
        SFColors.good.withValues(alpha: 0.35),
      );

      final rsiPath = Path();
      var started = false;
      double? latestRsi;
      for (int i = 0; i < candles.length && i < rsiValues.length; i++) {
        final r = rsiValues[i];
        if (r == null) continue;
        latestRsi = r;
        final cx = i * slotW + slotW / 2;
        final cy = yForRsi(r);
        if (!started) {
          rsiPath.moveTo(cx, cy);
          started = true;
        } else {
          rsiPath.lineTo(cx, cy);
        }
      }
      if (started) {
        canvas.drawPath(
          rsiPath,
          Paint()
            ..color = SFColors.actorAi
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
      final rsiLabel = TextPainter(
        text: TextSpan(
          text:
              'RSI ${latestRsi != null ? latestRsi.toStringAsFixed(0) : '--'}',
          style: SFTypography.numeric(size: 10, color: SFColors.actorAi),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      rsiLabel.paint(canvas, Offset(plotWidth + 6, rsiTop + 2));
    }

    // 6. Horizontal Entry / SL / TP Lines
    _drawPriceTagLine(
      canvas,
      plotWidth,
      priceHeight,
      entryLine,
      SFColors.accent,
      'ENTRY',
      drawTag: true,
    );
    _drawPriceTagLine(
      canvas,
      plotWidth,
      priceHeight,
      stopLossLine,
      SFColors.critical,
      'SL',
      drawTag: !hideSlTag,
    );
    _drawPriceTagLine(
      canvas,
      plotWidth,
      priceHeight,
      takeProfitLine,
      SFColors.good,
      'TP',
      drawTag: !hideTpTag,
    );

    // 7. Live Close Price Dashed Line & Badge
    final last = candles.last;
    final lastY = viewport.yForPrice(last.close);
    final lastColor = last.isBullish ? SFColors.good : SFColors.critical;
    _drawDashedLine(
      canvas,
      Offset(0, lastY),
      Offset(plotWidth, lastY),
      lastColor.withValues(alpha: 0.6),
    );
    _drawAxisTag(
      canvas,
      x: plotWidth + 2,
      y: lastY,
      width: axisWidth - 4,
      label: last.close.toStringAsFixed(decimals),
      color: lastColor,
    );

    // 8. Touch Crosshair
    if (crosshairIndex != null &&
        crosshairIndex! >= 0 &&
        crosshairIndex! < candles.length) {
      final bar = candles[crosshairIndex!];
      final cx = crosshairIndex! * slotW + slotW / 2;
      final cy = viewport.yForPrice(bar.close);
      final crossPaint = Paint()
        ..color = SFColors.accentCyan.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), crossPaint);
      canvas.drawLine(Offset(0, cy), Offset(plotWidth, cy), crossPaint);
      canvas.drawCircle(Offset(cx, cy), 4, Paint()..color = SFColors.accentCyan);
    }
    canvas.restore();
  }

  void _drawPriceTagLine(
    Canvas canvas,
    double plotWidth,
    double priceHeight,
    double? value,
    Color color,
    String tag, {
    required bool drawTag,
  }) {
    if (value == null) return;
    final y = viewport.yForPrice(value);
    if (y < 0 || y > priceHeight) return;
    _drawDashedLine(canvas, Offset(0, y), Offset(plotWidth, y), color);
    if (drawTag) {
      _drawAxisTag(
        canvas,
        x: plotWidth + 2,
        y: y,
        width: axisWidth - 4,
        label: tag,
        color: color,
      );
    }
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1;
    const dash = 5.0;
    const gap = 4.0;
    double x = start.dx;
    while (x < end.dx) {
      final x2 = min(x + dash, end.dx);
      canvas.drawLine(Offset(x, start.dy), Offset(x2, start.dy), paint);
      x += dash + gap;
    }
  }

  void _drawAxisTag(
    Canvas canvas, {
    required double x,
    required double y,
    required double width,
    required String label,
    required Color color,
  }) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y - 9, width, 18),
      const Radius.circular(5),
    );
    canvas.drawRRect(rect, Paint()..color = color);
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width - 4);
    tp.paint(canvas, Offset(x + (width - tp.width) / 2, y - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _CandlestickPainter oldDelegate) =>
      oldDelegate.candles != candles ||
      oldDelegate.crosshairIndex != crosshairIndex ||
      oldDelegate.entryLine != entryLine ||
      oldDelegate.stopLossLine != stopLossLine ||
      oldDelegate.takeProfitLine != takeProfitLine ||
      oldDelegate.emaValues != emaValues ||
      oldDelegate.smaValues != smaValues ||
      oldDelegate.rsiValues != rsiValues ||
      oldDelegate.showRsi != showRsi ||
      oldDelegate.viewport.minP != viewport.minP ||
      oldDelegate.viewport.maxP != viewport.maxP;
}
