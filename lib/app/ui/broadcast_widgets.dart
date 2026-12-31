import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'motion_kit.dart';
import 'premium_ui.dart';

/// Нижняя треть эфира: карточка события, выезжающая снизу.
class LowerThird extends StatelessWidget {
  const LowerThird({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.color,
    this.onTap,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.accent;
    final reduce = MotionScope.reduceMotionOf(context);
    final content = Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color.lerp(AppColors.surface, tint, AppColors.isLight ? 0.14 : 0.22)!,
            Color.lerp(AppColors.surface, AppColors.bg, 0.25)!,
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: tint.withValues(alpha: 0.5)),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(AppRadii.sm),
            ),
            child: Icon(icon ?? Icons.campaign_rounded, size: 18, color: tint),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title(size: 13, color: AppColors.text),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption(size: 10, color: AppColors.textMuted),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    final tappable = onTap == null
        ? content
        : PressableScale(
            borderRadius: BorderRadius.circular(AppRadii.md),
            onTap: onTap,
            child: content,
          );
    if (reduce) return tappable;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: MotionTokens.normal,
      curve: MotionTokens.enter,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 18), child: child),
      ),
      child: tappable,
    );
  }
}

/// Свайп-жест для карточек/плашек: сдвиг по горизонтали, при превышении
/// порога — [onDismissed], иначе плавный возврат (конечная анимация).
class SwipeDismissible extends StatefulWidget {
  const SwipeDismissible({
    super.key,
    required this.child,
    required this.onDismissed,
    this.threshold = 72,
    this.direction = Axis.horizontal,
  });

  final Widget child;
  final VoidCallback onDismissed;
  final double threshold;
  final Axis direction;

  @override
  State<SwipeDismissible> createState() => _SwipeDismissibleState();
}

class _SwipeDismissibleState extends State<SwipeDismissible> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _dx = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: MotionTokens.fast);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onUpdate(DragUpdateDetails details) {
    final delta = widget.direction == Axis.horizontal ? details.delta.dx : details.delta.dy;
    setState(() => _dx += delta);
  }

  void _onEnd(DragEndDetails details) {
    if (_dx.abs() >= widget.threshold) {
      final dismissed = widget.onDismissed;
      setState(() => _dx = 0);
      _controller.value = 0;
      dismissed();
      return;
    }
    if (MotionScope.reduceMotionOf(context)) {
      setState(() => _dx = 0);
      return;
    }
    final start = _dx;
    _controller.reset();
    _controller.addListener(() {
      if (!mounted) return;
      setState(() => _dx = start * (1 - Curves.easeOutCubic.transform(_controller.value)));
    });
    _controller.forward().whenComplete(() {
      if (mounted) setState(() => _dx = 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: widget.direction == Axis.horizontal ? _onUpdate : null,
      onHorizontalDragEnd: widget.direction == Axis.horizontal ? _onEnd : null,
      onVerticalDragUpdate: widget.direction == Axis.vertical ? _onUpdate : null,
      onVerticalDragEnd: widget.direction == Axis.vertical ? _onEnd : null,
      child: Transform.translate(
        offset: widget.direction == Axis.horizontal ? Offset(_dx, 0) : Offset(0, _dx),
        child: widget.child,
      ),
    );
  }
}

/// Бегущая строка эфира. Конечна по требованию: при `reduceMotion`,
/// выключенном [TickerMode] или [animate] == false показывает статичный ряд.
class BroadcastTicker extends StatefulWidget {
  const BroadcastTicker({
    super.key,
    required this.items,
    this.height = 22,
    this.speed = 34,
    this.color,
    this.animate = true,
  });

  final List<String> items;
  final double height;
  final double speed;
  final Color? color;
  final bool animate;

  @override
  State<BroadcastTicker> createState() => _BroadcastTickerState();
}

class _BroadcastTickerState extends State<BroadcastTicker> {
  Timer? _timer;
  double _offset = 0;
  double _contentWidth = 0;
  bool _running = false;

  static const double _gap = 26;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant BroadcastTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate || oldWidget.items != widget.items) {
      _timer?.cancel();
      _timer = null;
      _offset = 0;
      _running = false;
      _sync();
    }
  }

  void _sync() {
    final reduce = MotionScope.reduceMotionOf(context);
    final tickerOn = TickerMode.valuesOf(context).enabled;
    final shouldRun = widget.animate && !reduce && tickerOn && widget.items.isNotEmpty;
    if (!shouldRun) {
      _timer?.cancel();
      _timer = null;
      _running = false;
      return;
    }
    if (_running) return;
    _running = true;
    _timer = Timer.periodic(const Duration(milliseconds: 32), (_) {
      if (!mounted) return;
      final width = _contentWidth;
      if (width <= 1) return;
      setState(() {
        _offset += widget.speed * 0.032;
        if (_offset >= width) _offset -= width;
      });
    });
  }

  double _measure(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items.where((item) => item.trim().isNotEmpty).toList(growable: false);
    if (items.isEmpty) return SizedBox(height: widget.height);
    final style = TextStyle(
      fontFamily: AppTypography.bodyFamily,
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.3,
      color: widget.color ?? AppColors.textMuted,
    );
    final widths = [for (final item in items) _measure(item, style)];
    _contentWidth = widths.fold<double>(0, (sum, w) => sum + w + _gap);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: _gap),
          Text(items[i], maxLines: 1, style: style),
        ],
      ],
    );
    final reduce = MotionScope.reduceMotionOf(context);
    return SizedBox(
      height: widget.height,
      child: ClipRect(
        child: reduce || !widget.animate
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: row,
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final viewport = constraints.maxWidth;
                  final content = SizedBox(
                    width: _contentWidth * 2,
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      maxWidth: _contentWidth * 2,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          row,
                          const SizedBox(width: _gap),
                          row,
                        ],
                      ),
                    ),
                  );
                  final dx = _contentWidth <= 0 ? 0.0 : -(_offset % _contentWidth);
                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Transform.translate(offset: Offset(dx, 0), child: content),
                      if (_contentWidth < viewport)
                        Align(
                          alignment: Alignment.centerRight,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [AppColors.bg.withValues(alpha: 0), AppColors.bg],
                              ),
                            ),
                            child: const SizedBox(width: 28, height: 22),
                          ),
                        ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}

/// Печать сделки/статуса с пружинистым появлением (DONE / LOAN / FREE).
class Stamp extends StatelessWidget {
  const Stamp({
    super.key,
    required this.label,
    this.color,
    this.angle = -0.12,
    this.fontSize = 12,
  });

  final String label;
  final Color? color;
  final double angle;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.accent;
    return ScaleIn(
      begin: 0.6,
      child: Transform.rotate(
        angle: angle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: tint, width: 1.8),
            color: tint.withValues(alpha: 0.10),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.displayFamily,
              fontSize: fontSize,
              letterSpacing: 1.4,
              color: tint,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }
}

/// Медаль лучшего игрока / награды.
class Medal extends StatelessWidget {
  const Medal({
    super.key,
    required this.label,
    this.icon = Icons.emoji_events_rounded,
    this.color,
    this.size = 44,
  });

  final String label;
  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.gold;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              tint.withValues(alpha: 0.38),
              Color.lerp(AppColors.surface, tint, 0.18)!,
            ],
          ),
          border: Border.all(color: tint.withValues(alpha: 0.75), width: 1.6),
          boxShadow: AppShadows.glow(tint, 0.25),
        ),
        child: Icon(icon, size: size * 0.5, color: tint),
      ),
    );
  }
}

/// Мини-табло (score bug) для трансляции матча.
class ScoreBug extends StatelessWidget {
  const ScoreBug({
    super.key,
    required this.homeName,
    required this.awayName,
    required this.homeScore,
    required this.awayScore,
    this.minute,
    this.homeColor,
    this.awayColor,
    this.compact = false,
  });

  final String homeName;
  final String awayName;
  final int homeScore;
  final int awayScore;
  final String? minute;
  final Color? homeColor;
  final Color? awayColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final hc = homeColor ?? AppColors.accent;
    final ac = awayColor ?? AppColors.info;
    final labelStyle = TextStyle(
      fontFamily: AppTypography.bodyFamily,
      fontWeight: FontWeight.w800,
      fontSize: compact ? 10 : 11.5,
      color: AppColors.text,
    );
    Widget side(String name, int score, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 4, height: 18, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compact ? 62 : 96),
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
        ),
        const SizedBox(width: 6),
        Text(
          '$score',
          style: AppTypography.scoreboard.copyWith(fontSize: compact ? 15 : 18, color: AppColors.text),
        ),
      ],
    );
    return Semantics(
      label: '$homeName $homeScore : $awayScore $awayName${minute == null ? '' : ' $minute'}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 4 : 6),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(compact ? 9 : 11),
          border: Border.all(color: AppColors.border),
          boxShadow: AppShadows.card,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            side(homeName, homeScore, hc),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                minute ?? '',
                style: TextStyle(
                  fontFamily: AppTypography.bodyFamily,
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 10 : 11,
                  color: AppColors.teal,
                ),
              ),
            ),
            side(awayName, awayScore, ac),
          ],
        ),
      ),
    );
  }
}

/// Тонкая полоса импульса матча с резким всплеском на опасном моменте.
class MomentumBar extends StatelessWidget {
  const MomentumBar({super.key, required this.value, this.height = 4});

  /// Значение от -1 (гости) до 1 (хозяева).
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(-1.0, 1.0);
    final homeShare = (v + 1) / 2;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              flex: math.max(1, (homeShare * 100).round()),
              child: ColoredBox(color: AppColors.accent),
            ),
            Expanded(
              flex: math.max(1, ((1 - homeShare) * 100).round()),
              child: ColoredBox(color: AppColors.info.withValues(alpha: 0.55)),
            ),
          ],
        ),
      ),
    );
  }
}
