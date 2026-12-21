import 'dart:async';
import 'dart:math' as math;

// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'common.dart';

/// A value over the last [window], sampled as messages arrive, for a
/// [RosRosLivePlot].
///
/// ```dart
/// final speed = RosTimeSeries('speed');
/// ros.subscribe<Odometry>('/odom').listen((o) => speed.add(o.twist.linear.x));
/// ```
class RosTimeSeries {
  RosTimeSeries(this.name, {this.color = const Color(0xFF338CED)});

  final String name;
  final Color color;
  static const window = Duration(seconds: 30);
  static final _clock = Stopwatch()..start();

  final _times = <double>[];
  final _values = <double>[];

  /// Seconds on a clock shared by every series, so they line up.
  @visibleForTesting
  static double Function() clock = () => _clock.elapsedMicroseconds / 1e6;

  double? get latest => _values.isEmpty ? null : _values.last;

  void add(double value) {
    if (!value.isFinite) return;
    _times.add(clock());
    _values.add(value);
    _trim();
  }

  /// Also before drawing: a series that stopped would otherwise keep its old
  /// line, and its scale, forever.
  void _trim() {
    final oldest = clock() - window.inMicroseconds / 1e6;
    var drop = 0;
    while (drop < _times.length && _times[drop] < oldest) {
      drop++;
    }
    if (drop > 0) {
      _times.removeRange(0, drop);
      _values.removeRange(0, drop);
    }
  }

  void clear() {
    _times.clear();
    _values.clear();
  }

  /// The sample nearest to [time], or null when none is within a second.
  (double, double)? sampleNear(double time) {
    if (_times.isEmpty) return null;
    var best = 0;
    for (var i = 1; i < _times.length; i++) {
      if ((_times[i] - time).abs() < (_times[best] - time).abs()) best = i;
    }
    return (_times[best] - time).abs() > 1
        ? null
        : (_times[best], _values[best]);
  }
}

/// A line chart of the last 30 seconds that keeps moving, with a gap where
/// data stopped, and the values under a finger or pointer.
///
/// One axis only: put series together only when they share a unit.
///
/// `RosMessageView.onNumberTap` says which field of a message was tapped, for
/// plotting it.
class RosLivePlot extends StatefulWidget {
  const RosLivePlot({
    required this.series,
    this.unit = '',
    this.height = 140,
    this.title,
    super.key,
  });

  final List<RosTimeSeries> series;
  final String unit;
  final double height;
  final String? title;

  @override
  State<RosLivePlot> createState() => _RosLivePlotState();
}

class _RosLivePlotState extends State<RosLivePlot> {
  late final Timer _tick;
  double? _probe;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  void _probeAt(Offset local, double width) => setState(() {
        final t = (local.dx - _PlotPainter.left) /
            (width - _PlotPainter.left - _PlotPainter.right);
        _probe = t.clamp(0.0, 1.0);
      });

  @override
  Widget build(BuildContext context) {
    final several = widget.series.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.title != null || several)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Wrap(
              spacing: 16,
              children: [
                if (widget.title case final title?)
                  Text(title, style: const TextStyle(fontSize: 13)),
                // A single series is named by the title, so only several get
                // a legend.
                if (several)
                  for (final s in widget.series)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: s.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.name,
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) => MouseRegion(
            onHover: (e) => _probeAt(e.localPosition, constraints.maxWidth),
            onExit: (_) => setState(() => _probe = null),
            child: GestureDetector(
              onHorizontalDragUpdate: (d) =>
                  _probeAt(d.localPosition, constraints.maxWidth),
              onHorizontalDragEnd: (_) => setState(() => _probe = null),
              onTapDown: (d) => _probeAt(d.localPosition, constraints.maxWidth),
              onTapUp: (_) => setState(() => _probe = null),
              onTapCancel: () => setState(() => _probe = null),
              onHorizontalDragCancel: () => setState(() => _probe = null),
              child: CustomPaint(
                size: Size(constraints.maxWidth, widget.height),
                painter: _PlotPainter(
                  widget.series,
                  widget.unit,
                  _probe,
                  Theme.of(context).colorScheme,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PlotPainter extends CustomPainter {
  _PlotPainter(this.series, this.unit, this.probe, this.scheme);

  final List<RosTimeSeries> series;
  final String unit;

  /// 0..1 across the plot while a finger or pointer is on it.
  final double? probe;
  final ColorScheme scheme;

  static const left = 48.0, right = 64.0, top = 8.0, bottom = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    final now = RosTimeSeries.clock();
    final span = RosTimeSeries.window.inMicroseconds / 1e6;
    final start = now - span;

    var low = double.infinity, high = double.negativeInfinity;
    for (final s in series) {
      s._trim();
      for (final v in s._values) {
        low = math.min(low, v);
        high = math.max(high, v);
      }
    }
    final grid = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;
    if (!low.isFinite) {
      canvas.drawLine(plot.bottomLeft, plot.bottomRight, grid);
      _text(canvas, 'Waiting for values', plot.center, center: true);
      return;
    }
    // Three tidy gridlines around the data.
    final step = _niceStep(math.max(high - low, high.abs() * 0.1 + 1e-3) / 3);
    low = (low / step).floor() * step;
    high = math.max(low + step, (high / step).ceil() * step);
    double y(double v) => plot.bottom - (v - low) / (high - low) * plot.height;
    double x(double t) => plot.left + (t - start) / span * plot.width;

    for (var v = low; v <= high + step / 2; v += step) {
      canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), grid);
      _text(
        canvas,
        _format(v, step),
        Offset(plot.left - 6, y(v)),
        alignRight: true,
      );
    }
    if (unit.isNotEmpty) {
      _text(canvas, unit, Offset(4, plot.top + 2), above: false);
    }
    for (final (t, label) in [
      (start, '−30 s'),
      (start + span / 2, '−15 s'),
      (now, 'now'),
    ]) {
      _text(canvas, label, Offset(x(t), plot.bottom + 10), center: true);
    }

    final placed = <double>[];
    for (final s in series) {
      final path = Path();
      for (var i = 0; i < s._times.length; i++) {
        final p = Offset(x(s._times[i]), y(s._values[i]));
        // A pause in the data is a gap, not a straight line across it.
        final gap = i > 0 && s._times[i] - s._times[i - 1] > 1;
        i == 0 || gap ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = s.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      if (s._times.isEmpty) continue;
      final end = Offset(x(s._times.last), y(s._values.last));
      canvas
        ..drawCircle(end, 6, Paint()..color = scheme.surface)
        ..drawCircle(end, 4, Paint()..color = s.color);
      // The newest value at the end of its line, nudged off another label.
      var labelY = end.dy;
      for (final other in placed) {
        if ((labelY - other).abs() < 14) {
          labelY = other + (labelY < other ? -14 : 14);
        }
      }
      placed.add(labelY);
      _text(
        canvas,
        _format(s._values.last, step / 10),
        Offset(plot.right + 8, labelY),
        style: TextStyle(color: scheme.onSurface, fontSize: 12),
      );
    }

    if (probe case final p?) {
      final t = start + p * span;
      final px = x(t);
      canvas.drawLine(
        Offset(px, plot.top),
        Offset(px, plot.bottom),
        Paint()
          ..color = scheme.onSurfaceVariant
          ..strokeWidth = 1,
      );
      final lines = <String>['${(now - t).toStringAsFixed(1)} s ago'];
      for (final s in series) {
        final sample = s.sampleNear(t);
        if (sample == null) continue;
        canvas.drawCircle(
          Offset(x(sample.$1), y(sample.$2)),
          4,
          Paint()..color = s.color,
        );
        lines.add(
          '${series.length > 1 ? '${s.name}: ' : ''}'
          '${_format(sample.$2, step / 10)} $unit',
        );
      }
      _tooltip(canvas, lines, Offset(px, plot.top), plot);
    }
  }

  static double _niceStep(double raw) {
    final magnitude =
        math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final f in [1, 2, 2.5, 5, 10]) {
      if (raw <= f * magnitude) return f * magnitude;
    }
    return 10 * magnitude;
  }

  /// [v] with as many decimals as [resolution] has, up to four.
  static String _format(double v, double resolution) {
    var digits = 0;
    for (var r = resolution;
        digits < 4 && (r - r.roundToDouble()).abs() > 1e-6 * r;
        r *= 10) {
      digits++;
    }
    return v.toStringAsFixed(digits);
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at, {
    bool alignRight = false,
    bool center = false,
    bool above = true,
    TextStyle? style,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: rosTabularFigures.merge(
          style ?? TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignRight
        ? -painter.width
        : center
            ? -painter.width / 2
            : 0.0;
    painter.paint(canvas, at + Offset(dx, above ? -painter.height / 2 : 0));
    painter.dispose();
  }

  void _tooltip(Canvas canvas, List<String> lines, Offset at, Rect plot) {
    final painter = TextPainter(
      text: TextSpan(
        text: lines.join('\n'),
        style: rosTabularFigures.copyWith(
          color: scheme.onSurface,
          fontSize: 12,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromLTWH(0, 0, painter.width + 16, painter.height + 10);
    var dx = at.dx + 8;
    if (dx + box.width > plot.right + right) dx = at.dx - 8 - box.width;
    final placed = box.shift(Offset(dx, at.dy));
    canvas.drawRect(placed, Paint()..color = scheme.surfaceContainerHighest);
    painter.paint(canvas, placed.topLeft + const Offset(8, 5));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_PlotPainter old) => true;
}
