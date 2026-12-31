import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';
import 'illustrations.dart';

export '../motion.dart';

/// Ширина контента на больших экранах.
const double kAppMaxContentWidth = 1200;
const double kTabletBreakpoint = 600;
const double kDesktopBreakpoint = 1024;

/// Центрирует содержимое и ограничивает максимальную ширину на планшетах и
/// больших экранах.
class AppContent extends StatelessWidget {
  const AppContent({super.key, required this.child, this.maxWidth = kAppMaxContentWidth});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Фон приложения: градиент, «прожекторы» и лёгкий паттерн поля.
/// Никакого BackdropFilter — только статичная отрисовка в RepaintBoundary.
class AppBackground extends StatelessWidget {
  const AppBackground({
    super.key,
    required this.child,
    this.accent,
    this.showPitch = true,
    this.intensity = 1.0,
  });

  final Widget child;
  final Color? accent;
  final bool showPitch;
  final double intensity;

  @override
  Widget build(BuildContext context) {
    final tint = accent ?? AppColors.accent;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: AppColors.bg),
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(AppColors.bg, tint, AppColors.isLight ? 0.08 : 0.10)!,
                  AppColors.bg,
                  Color.lerp(AppColors.bg, AppColors.surfaceHigh, AppColors.isLight ? 0.55 : 0.75)!,
                ],
                stops: const [0, 0.48, 1],
              ),
            ),
            child: CustomPaint(
              painter: _BackdropPainter(
                accent: tint,
                isLight: AppColors.isLight,
                showPitch: showPitch,
                intensity: intensity,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({
    required this.accent,
    required this.isLight,
    required this.showPitch,
    required this.intensity,
  });

  final Color accent;
  final bool isLight;
  final bool showPitch;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    // Верхний «прожектор».
    final topGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.55, -0.75),
        radius: 0.9,
        colors: [
          accent.withValues(alpha: (isLight ? 0.10 : 0.17) * intensity),
          accent.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, topGlow);

    // Нижнее свечение.
    final bottomGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.8, 0.95),
        radius: 0.85,
        colors: [
          AppColors.teal.withValues(alpha: (isLight ? 0.05 : 0.09) * intensity),
          AppColors.teal.withValues(alpha: 0),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bottomGlow);

    if (!showPitch) return;
    final line = Paint()
      ..color = accent.withValues(alpha: (isLight ? 0.035 : 0.055) * intensity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final w = size.width;
    final h = size.height;
    // Линии поля: центр, круг, штрафные.
    canvas.drawLine(Offset(0, h * 0.42), Offset(w, h * 0.42), line);
    canvas.drawCircle(Offset(w * 0.5, h * 0.42), math.min(w, h) * 0.16, line);
    final r1 = Rect.fromCenter(center: Offset(w * 0.08, h * 0.42), width: w * 0.22, height: h * 0.32);
    canvas.drawRect(r1, line);
    final r2 = Rect.fromCenter(center: Offset(w * 0.92, h * 0.42), width: w * 0.22, height: h * 0.32);
    canvas.drawRect(r2, line);

    // Диагональные световые лучи сверху.
    final ray = Paint()..color = accent.withValues(alpha: (isLight ? 0.025 : 0.045) * intensity);
    final rayPath = Path()
      ..moveTo(w * 0.62, 0)
      ..lineTo(w * 0.80, 0)
      ..lineTo(w * 0.42, h)
      ..lineTo(w * 0.22, h)
      ..close();
    canvas.drawPath(rayPath, ray);
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.isLight != isLight ||
      oldDelegate.showPitch != showPitch ||
      oldDelegate.intensity != intensity;
}

/// Анимированное появление: fade + поднятие вверх.
class Appear extends StatefulWidget {
  const Appear({
    super.key,
    required this.child,
    this.duration = AppMotion.normal,
    this.offset = 12,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration duration;
  final double offset;
  final Duration delay;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final reduce = MotionScope.reduceMotionOf(context);
    _controller = AnimationController(
      vsync: this,
      duration: reduce ? Duration.zero : widget.duration + widget.delay,
    );
    if (reduce) {
      _controller!.value = 1;
    } else {
      _controller!.forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    final total = widget.duration.inMilliseconds + widget.delay.inMilliseconds;
    final start = total <= 0 ? 0.0 : widget.delay.inMilliseconds / total;
    final anim = CurvedAnimation(
      parent: controller,
      curve: Interval(start, 1, curve: AppMotion.curve),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) {
        final t = anim.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, (1 - t) * widget.offset), child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// Поочередное появление дочерних виджетов с задержкой (один контроллер).
class StaggeredList extends StatefulWidget {
  const StaggeredList({
    super.key,
    required this.children,
    this.interval = const Duration(milliseconds: 55),
    this.duration = const Duration(milliseconds: 320),
    this.offset = 14,
    this.crossAxisAlignment = CrossAxisAlignment.start,
    this.mainAxisSize = MainAxisSize.max,
  });

  final List<Widget> children;
  final Duration interval;
  final Duration duration;
  final double offset;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisSize mainAxisSize;

  @override
  State<StaggeredList> createState() => _StaggeredListState();
}

class _StaggeredListState extends State<StaggeredList> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MotionScope.reduceMotionOf(context);
    final count = widget.children.length;
    final totalMs = widget.duration.inMilliseconds +
        math.max(0, count - 1) * widget.interval.inMilliseconds;
    _controller.duration = reduce ? Duration.zero : Duration(milliseconds: totalMs);
    if (reduce) {
      _controller.value = 1;
    } else if (_controller.status == AnimationStatus.dismissed && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.children.length;
    final totalMs = widget.duration.inMilliseconds +
        math.max(0, count - 1) * widget.interval.inMilliseconds;
    return Column(
      mainAxisSize: widget.mainAxisSize,
      crossAxisAlignment: widget.crossAxisAlignment,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              if (totalMs <= 0) return child!;
              final start = (i * widget.interval.inMilliseconds) / totalMs;
              final end = math.min(1.0, (start * totalMs + widget.duration.inMilliseconds) / totalMs);
              final t = ((_controller.value - start) / math.max(0.001, end - start)).clamp(0.0, 1.0);
              final eased = AppMotion.curve.transform(t);
              return Opacity(
                opacity: eased,
                child: Transform.translate(offset: Offset(0, (1 - eased) * widget.offset), child: child),
              );
            },
            child: widget.children[i],
          ),
      ],
    );
  }
}

/// Белая/акцентная вспышка нажатия и лёгкое сжатие (scale 0.97).
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.borderRadius = BorderRadius.zero,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final BorderRadius borderRadius;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    if (value && MotionScope.reduceMotionOf(context)) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: MotionScope.reduceMotionOf(context) ? Duration.zero : AppMotion.fast,
        curve: AppMotion.curve,
        child: Material(
          color: Colors.transparent,
          borderRadius: widget.borderRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: widget.borderRadius,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            splashColor: AppColors.accent.withValues(alpha: 0.16),
            highlightColor: AppColors.accent.withValues(alpha: 0.08),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Кнопка с фирменным градиентом и анимацией нажатия.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.expand = true,
    this.height = 44,
    this.color,
    this.foreground,
    this.subtitle,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;
  final double height;
  final Color? color;
  final Color? foreground;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final tint = color ?? AppColors.accent;
    final fg = foreground ?? AppColors.onAccent;
    final radius = BorderRadius.circular(AppRadii.md);
    final content = PressableScale(
      onTap: enabled ? onPressed : null,
      borderRadius: radius,
      child: Container(
        height: subtitle == null ? height : null,
        constraints: BoxConstraints(minHeight: height),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: subtitle == null ? 0 : 8),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: enabled ? AppGradients.accent(color: tint) : null,
          color: enabled ? null : AppColors.surfaceHigher,
          border: Border.all(
            color: enabled ? Color.lerp(tint, Colors.white, 0.35)! : AppColors.border,
          ),
          boxShadow: enabled ? AppShadows.glow(tint, AppColors.isLight ? 0.20 : 0.26) : null,
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: enabled ? fg : AppColors.textDim),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.bodyFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                      color: enabled ? fg : AppColors.textDim,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.bodyFamily,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: (enabled ? fg : AppColors.textDim).withValues(alpha: 0.8),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (expand) return SizedBox(width: double.infinity, child: content);
    return content;
  }
}

/// Стекломорфная плашка-капслула без дорогого размытия.
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    this.icon,
    this.color,
    this.onTap,
    this.dense = false,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.accent;
    final content = Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: AppColors.isLight ? 0.10 : 0.13),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 14, color: tint),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.bodyFamily,
                fontSize: dense ? 9.5 : 10.5,
                fontWeight: FontWeight.w700,
                color: tint,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return PressableScale(onTap: onTap, borderRadius: BorderRadius.circular(AppRadii.pill), child: content);
  }
}

/// Карточка метрики с иконкой-капсулой и градиентом.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color,
    this.compact = false,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? color;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.accent;
    final content = Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11, vertical: compact ? 6 : 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(AppColors.surfaceHigh, tint, AppColors.isLight ? 0.07 : 0.10)!,
            AppColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: tint.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Container(
              width: compact ? 24 : 30,
              height: compact ? 24 : 30,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Icon(icon, size: compact ? 14 : 17, color: tint),
            ),
            SizedBox(width: compact ? 6 : 8),
          ],
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title(size: compact ? 13 : 15, color: AppColors.text),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption(size: compact ? 9 : 10, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return PressableScale(onTap: onTap, borderRadius: BorderRadius.circular(AppRadii.md), child: content);
  }
}

/// Заглушка загрузки (скелетон).
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.surfaceHigh,
            AppColors.surfaceHigher,
            AppColors.surfaceHigh,
          ],
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Shimmer-обёртка для скелетонов. Уважает уменьшение анимаций.
class Shimmer extends StatefulWidget {
  const Shimmer({super.key, required this.child});

  final Widget child;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
    if (!MotionScope.reduceMotionOf(context)) _controller!.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MotionScope.reduceMotionOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller!,
      builder: (context, child) {
        final t = _controller!.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1 + t * 2 - 0.6, 0),
            end: Alignment(-1 + t * 2 + 0.6, 0),
            colors: [
              Colors.transparent,
              AppColors.text.withValues(alpha: 0.08),
              Colors.transparent,
            ],
          ).createShader(rect),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Пустое состояние с собственной векторной иллюстрацией.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon,
    this.action,
    this.compact = false,
  });

  final String title;
  final String? message;
  final IconData? icon;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 10 : 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: compact ? 76 : 108,
              height: compact ? 76 : 108,
              child: EmptyStateIllustration(icon: icon),
            ),
            SizedBox(height: compact ? 8 : 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.title(size: compact ? 15 : 18, color: AppColors.text),
            ),
            if (message != null) ...[
              const SizedBox(height: 5),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: AppTypography.body(size: compact ? 11 : 12.5, color: AppColors.textMuted),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 12),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
