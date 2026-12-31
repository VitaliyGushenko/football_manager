import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';
import 'motion_kit.dart';

/// Линия тренда без сторонних пакетов: форма/результаты/рейтинг за N матчей.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.color,
    this.width = 72,
    this.height = 24,
    this.strokeWidth = 1.8,
    this.fill = true,
    this.showLastDot = true,
  });

  final List<double> values;
  final Color? color;
  final double width;
  final double height;
  final double strokeWidth;
  final bool fill;
  final bool showLastDot;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) return SizedBox(width: width, height: height);
    final tint = color ?? AppColors.accent;
    final reduce = MotionScope.reduceMotionOf(context);
    final label = values.map((v) => v.round()).join(' ');
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: reduce ? Duration.zero : MotionTokens.slow,
          curve: MotionTokens.enter,
          builder: (context, progress, _) => CustomPaint(
            painter: _SparklinePainter(
              values: values,
              color: tint,
              strokeWidth: strokeWidth,
              fill: fill,
              showLastDot: showLastDot,
              progress: progress,
            ),
          ),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({
    required this.values,
    required this.color,
    required this.strokeWidth,
    required this.fill,
    required this.showLastDot,
    required this.progress,
  });

  final List<double> values;
  final Color color;
  final double strokeWidth;
  final bool fill;
  final bool showLastDot;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.width <= 0 || size.height <= 0) return;
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    if ((hi - lo).abs() < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    final pad = strokeWidth + 1;
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = pad + (size.width - pad * 2) * (i / (values.length - 1));
      final y = pad + (size.height - pad * 2) * (1 - (values[i] - lo) / (hi - lo));
      points.add(Offset(x, y));
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    if (fill) {
      final fillPath = Path.from(path)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
        ..close();
      final rect = Offset.zero & size;
      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0)],
          ).createShader(rect),
      );
    }
    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0));
    canvas.drawPath(
      drawn,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    if (showLastDot && progress > 0.98) {
      canvas.drawCircle(points.last, strokeWidth + 0.8, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) =>
      old.values != values ||
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.fill != fill ||
      old.showLastDot != showLastDot ||
      old.progress != progress;
}

/// Дуэльная полоса: сравнение двух команд/игроков с анимированной долей.
class DualBar extends StatelessWidget {
  const DualBar({
    super.key,
    required this.leftValue,
    required this.rightValue,
    this.leftLabel,
    this.rightLabel,
    this.leftColor,
    this.rightColor,
    this.height = 8,
    this.showLabels = true,
  });

  final double leftValue;
  final double rightValue;
  final String? leftLabel;
  final String? rightLabel;
  final Color? leftColor;
  final Color? rightColor;
  final double height;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    final total = leftValue.abs() + rightValue.abs();
    final share = total <= 0 ? 0.5 : (leftValue.abs() / total).clamp(0.0, 1.0);
    final lc = leftColor ?? AppColors.accent;
    final rc = rightColor ?? AppColors.info;
    final reduce = MotionScope.reduceMotionOf(context);
    return Semantics(
      label: '${leftLabel ?? ''} ${leftValue.round()} : ${rightValue.round()} ${rightLabel ?? ''}'.trim(),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showLabels && (leftLabel != null || rightLabel != null)) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    leftLabel ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: lc),
                  ),
                ),
                Expanded(
                  child: Text(
                    rightLabel ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: rc),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
          ],
          ClipRRect(
            borderRadius: BorderRadius.circular(height),
            child: SizedBox(
              height: height,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: share),
                duration: reduce ? Duration.zero : MotionTokens.slow,
                curve: MotionTokens.enter,
                builder: (context, value, _) => Row(
                  children: [
                    Expanded(flex: math.max(1, (value * 1000).round()), child: ColoredBox(color: lc)),
                    const SizedBox(width: 2),
                    Expanded(
                      flex: math.max(1, ((1 - value) * 1000).round()),
                      child: ColoredBox(color: rc),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Радар 6–8 атрибутов; можно наложить второго игрока.
class RadarChart extends StatelessWidget {
  const RadarChart({
    super.key,
    required this.attributes,
    this.compare,
    this.color,
    this.compareColor,
    this.size = 150,
    this.maxValue = 100,
    this.showLabels = true,
  });

  final Map<String, double> attributes;
  final Map<String, double>? compare;
  final Color? color;
  final Color? compareColor;
  final double size;
  final double maxValue;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    if (attributes.length < 3) return SizedBox.square(dimension: size);
    final reduce = MotionScope.reduceMotionOf(context);
    final primary = color ?? AppColors.accent;
    final secondary = compareColor ?? AppColors.info;
    return Semantics(
      label: attributes.entries.map((e) => '${e.key} ${e.value.round()}').join(', '),
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: reduce ? Duration.zero : MotionTokens.slow,
          curve: MotionTokens.enter,
          builder: (context, progress, _) => CustomPaint(
            painter: _RadarPainter(
              attributes: attributes,
              compare: compare,
              primary: primary,
              secondary: secondary,
              maxValue: maxValue,
              progress: progress,
              labels: showLabels,
            ),
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter({
    required this.attributes,
    required this.compare,
    required this.primary,
    required this.secondary,
    required this.maxValue,
    required this.progress,
    required this.labels,
  });

  final Map<String, double> attributes;
  final Map<String, double>? compare;
  final Color primary;
  final Color secondary;
  final double maxValue;
  final double progress;
  final bool labels;

  @override
  void paint(Canvas canvas, Size size) {
    final keys = attributes.keys.toList(growable: false);
    final count = keys.length;
    if (count < 3) return;
    final center = Offset(size.width / 2, size.height / 2);
    final labelPad = labels ? 18.0 : 4.0;
    final radius = math.max(1.0, math.min(size.width, size.height) / 2 - labelPad);
    Offset point(int i, double ratio) {
      final angle = -math.pi / 2 + (math.pi * 2 * i / count);
      return center + Offset(math.cos(angle), math.sin(angle)) * (radius * ratio);
    }

    final grid = Paint()
      ..color = AppColors.border.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var ring = 1; ring <= 3; ring++) {
      final path = Path();
      for (var i = 0; i < count; i++) {
        final p = point(i, ring / 3);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, grid);
    }
    for (var i = 0; i < count; i++) {
      canvas.drawLine(center, point(i, 1), grid);
    }

    void drawData(Map<String, double> data, Color color, {required double alpha}) {
      final path = Path();
      var started = false;
      for (var i = 0; i < count; i++) {
        final raw = (data[keys[i]] ?? 0) / (maxValue <= 0 ? 1 : maxValue);
        final ratio = raw.clamp(0.0, 1.0) * progress;
        final p = point(i, ratio);
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round,
      );
    }

    if (compare != null && compare!.isNotEmpty) {
      drawData(compare!, secondary, alpha: 0.14);
    }
    drawData(attributes, primary, alpha: 0.22);

    if (labels) {
      for (var i = 0; i < count; i++) {
        final anchor = point(i, 1.12);
        final tp = TextPainter(
          text: TextSpan(
            text: keys[i],
            style: TextStyle(
              fontFamily: AppTypography.bodyFamily,
              fontSize: 8,
              fontWeight: FontWeight.w700,
              color: AppColors.textMuted,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: 48);
        tp.paint(canvas, anchor - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) =>
      old.attributes != attributes ||
      old.compare != compare ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.maxValue != maxValue ||
      old.progress != progress ||
      old.labels != labels;
}

/// Кольцевой индикатор прогресса (доверие совета, цель сезона, тренировка).
class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.value,
    this.size = 64,
    this.strokeWidth = 6,
    this.color,
    this.backgroundColor,
    this.center,
    this.label,
  });

  final double value;
  final double size;
  final double strokeWidth;
  final Color? color;
  final Color? backgroundColor;
  final Widget? center;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    final tint = color ?? AppColors.accent;
    final reduce = MotionScope.reduceMotionOf(context);
    return Semantics(
      label: '${(clamped * 100).round()}%',
      value: label,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: clamped),
          duration: reduce ? Duration.zero : MotionTokens.slow,
          curve: MotionTokens.enter,
          builder: (context, animated, child) => CustomPaint(
            painter: _RingPainter(
              value: animated,
              color: tint,
              track: backgroundColor ?? AppColors.surfaceHigher,
              strokeWidth: strokeWidth,
            ),
            child: child,
          ),
          child: Center(
            child: center ??
                Text(
                  label ?? '${(clamped * 100).round()}%',
                  style: AppTypography.title(size: math.max(10, size * 0.24), color: AppColors.text),
                ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.color,
    required this.track,
    required this.strokeWidth,
  });

  final double value;
  final Color color;
  final Color track;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset(strokeWidth / 2, strokeWidth / 2) &
        Size(size.width - strokeWidth, size.height - strokeWidth);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (value <= 0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value.clamp(0.0, 1.0), false, paint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color || old.track != track || old.strokeWidth != strokeWidth;
}

/// График импульса матча / xG-гонки: положительные значения над осью,
/// отрицательные — под ней.
class MomentumChart extends StatelessWidget {
  const MomentumChart({
    super.key,
    required this.values,
    this.width = 220,
    this.height = 56,
    this.positiveColor,
    this.negativeColor,
  });

  final List<double> values;
  final double width;
  final double height;
  final Color? positiveColor;
  final Color? negativeColor;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) return SizedBox(width: width, height: height);
    final reduce = MotionScope.reduceMotionOf(context);
    return Semantics(
      label: values.map((v) => v.toStringAsFixed(1)).join(' '),
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: reduce ? Duration.zero : MotionTokens.slow,
          curve: MotionTokens.enter,
          builder: (context, progress, _) => CustomPaint(
            painter: _MomentumPainter(
              values: values,
              positive: positiveColor ?? AppColors.accent,
              negative: negativeColor ?? AppColors.danger,
              progress: progress,
            ),
          ),
        ),
      ),
    );
  }
}

class _MomentumPainter extends CustomPainter {
  const _MomentumPainter({
    required this.values,
    required this.positive,
    required this.negative,
    required this.progress,
  });

  final List<double> values;
  final Color positive;
  final Color negative;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxAbs = values.map((v) => v.abs()).reduce(math.max);
    final scale = maxAbs <= 0 ? 1.0 : maxAbs;
    final mid = size.height / 2;
    canvas.drawLine(
      Offset(0, mid),
      Offset(size.width, mid),
      Paint()
        ..color = AppColors.border
        ..strokeWidth = 1,
    );
    final step = size.width / (values.length - 1);
    final visible = progress.clamp(0.0, 1.0);
    for (var i = 0; i < values.length - 1; i++) {
      final t0 = i / (values.length - 1);
      final t1 = (i + 1) / (values.length - 1);
      if (t0 > visible) break;
      final v = values[i];
      final x = step * i;
      final barW = math.max(1.0, step * 0.62);
      final barH = (v.abs() / scale) * (mid - 2);
      if (barH <= 0) continue;
      final color = v >= 0 ? positive : negative;
      final top = v >= 0 ? mid - barH : mid;
      final localEnd = math.min(1.0, (visible - t0) / math.max(1e-6, t1 - t0));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + (step - barW) / 2, top, barW, barH * localEnd),
          const Radius.circular(1.5),
        ),
        Paint()..color = color.withValues(alpha: 0.82),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MomentumPainter old) =>
      old.values != values ||
      old.positive != positive ||
      old.negative != negative ||
      old.progress != progress;
}

/// Стрелка движения в таблице: `+2`, `-1` или `—`.
class PositionDelta extends StatelessWidget {
  const PositionDelta({super.key, required this.delta, this.size = 11});

  final int delta;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (delta == 0) {
      return SizedBox(
        width: size + 6,
        child: Text(
          '—',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: size, color: AppColors.textDim, fontWeight: FontWeight.w700),
        ),
      );
    }
    final up = delta > 0;
    final color = up ? AppColors.accent : AppColors.danger;
    return Semantics(
      label: up ? '+$delta' : '$delta',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            up ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
            size: size + 6,
            color: color,
          ),
          Text(
            up ? '+$delta' : '$delta',
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }
}
