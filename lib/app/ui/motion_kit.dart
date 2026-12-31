import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';

/// Токены движения Living Broadcast: тайминги, кривые и лимиты.
///
/// Базовый слой для всех сцен интерфейса. Все виджеты уважают
/// [MotionScope.reduceMotion] и не запускают бесконечных анимаций.
class MotionTokens {
  const MotionTokens._();

  static const Duration instant = Duration(milliseconds: 90);
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 420);
  static const Duration dramatic = Duration(milliseconds: 700);
  static const Duration scene = Duration(milliseconds: 1100);

  /// Вход элемента: быстро появляется, мягко тормозит.
  static const Curve enter = Curves.easeOutCubic;

  /// Выход элемента: ускоряется к концу.
  static const Curve exit = Curves.easeInCubic;

  /// Симметричная кривая для интерполяции состояний.
  static const Curve standard = Curves.easeInOutCubic;

  /// Пружинистый «перелёт» для карточек, наград и голов.
  static const Curve overshoot = Cubic(0.2, 1.4, 0.3, 1);

  /// Максимум одновременно движущихся слоёв на экран.
  static const int maxConcurrentAnimations = 12;
}

/// Хореография сцен: каскадные задержки и интервалы внутри одного таймлайна.
class Choreography {
  const Choreography._();

  /// Задержка для [index]-го элемента каскада.
  static Duration stagger(int index, {int stepMs = 45}) {
    if (index <= 0) return Duration.zero;
    return Duration(milliseconds: math.min(index, MotionTokens.maxConcurrentAnimations) * stepMs);
  }

  /// Доля времени [progress] (0..1) внутри интервала [begin]..[end].
  static double slice(double progress, double begin, double end, {Curve curve = MotionTokens.enter}) {
    if (end <= begin) return progress >= end ? 1.0 : 0.0;
    final local = ((progress - begin) / (end - begin)).clamp(0.0, 1.0);
    return curve.transform(local);
  }
}

/// Контроллер сцены: один [AnimationController] на экран/секцию раздаёт
/// интервалы дочерним виджетам через [SceneTimeline].
class SceneController extends ChangeNotifier {
  SceneController._(this._controller);

  final AnimationController _controller;

  double get progress => _controller.value;
  bool get isCompleted => _controller.isCompleted;
  bool get isAnimating => _controller.isAnimating;

  /// Значение кривой на интервале [begin]..[end] текущего прогресса.
  double interval(
    double begin,
    double end, {
    Curve curve = MotionTokens.enter,
  }) =>
      Choreography.slice(progress, begin, end, curve: curve);

  void forward({bool fromStart = false}) {
    if (fromStart) _controller.value = 0;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

/// Одна сцена с единым таймлайном. При `reduceMotion` сцена сразу
/// схлопывается в финальное состояние (`progress == 1`).
class SceneTimeline extends StatefulWidget {
  const SceneTimeline({
    super.key,
    required this.builder,
    this.duration = MotionTokens.scene,
    this.autoStart = true,
  });

  final Widget Function(BuildContext context, SceneController controller) builder;
  final Duration duration;
  final bool autoStart;

  @override
  State<SceneTimeline> createState() => _SceneTimelineState();
}

class _SceneTimelineState extends State<SceneTimeline> with SingleTickerProviderStateMixin {
  late final AnimationController _raw;
  late final SceneController _scene;
  bool? _reduce;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _raw = AnimationController(vsync: this, duration: widget.duration);
    _scene = SceneController._(_raw);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MotionScope.reduceMotionOf(context);
    if (_reduce == reduce) return;
    _reduce = reduce;
    if (reduce) {
      _raw.stop();
      _raw.value = 1;
    } else if (!_started && widget.autoStart) {
      _started = true;
      _raw.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant SceneTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    _raw.duration = widget.duration;
  }

  @override
  void dispose() {
    _scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _raw,
      builder: (context, _) => widget.builder(context, _scene),
    );
  }
}

/// Анимированное число: показывает переход от предыдущего значения к новому,
/// всегда рендерит [Text] (для тестов, семантики и `find.text`).
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    this.decimals = 0,
    this.duration = MotionTokens.dramatic,
    this.style,
    this.prefix = '',
    this.suffix = '',
    this.textAlign,
    this.maxLines = 1,
    this.formatter,
  });

  final num value;
  final int decimals;
  final Duration duration;
  final TextStyle? style;
  final String prefix;
  final String suffix;
  final TextAlign? textAlign;
  final int maxLines;
  final String Function(num value)? formatter;

  String _format(num v) {
    if (formatter != null) return formatter!(v);
    if (decimals <= 0) return v.round().toString();
    return v.toStringAsFixed(decimals);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MotionScope.reduceMotionOf(context);
    final finalText = '$prefix${_format(value)}$suffix';
    return Semantics(
      value: finalText,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: value.toDouble()),
        duration: reduce ? Duration.zero : duration,
        curve: MotionTokens.enter,
        builder: (context, animated, _) {
          final text = reduce ? finalText : '$prefix${_format(animated)}$suffix';
          return Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: style,
          );
        },
      ),
    );
  }
}

/// Появление с масштабом и прозрачностью (для карточек, наград, стампов).
/// Конечная анимация: не мешает `pumpAndSettle`.
class ScaleIn extends StatefulWidget {
  const ScaleIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.begin = 0.9,
    this.curve = MotionTokens.overshoot,
    this.duration = MotionTokens.slow,
  });

  final Widget child;
  final Duration delay;
  final double begin;
  final Curve curve;
  final Duration duration;

  @override
  State<ScaleIn> createState() => _ScaleInState();
}

class _ScaleInState extends State<ScaleIn> with SingleTickerProviderStateMixin {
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
    final total = widget.duration.inMilliseconds + widget.delay.inMilliseconds;
    final start = total <= 0 ? 0.0 : widget.delay.inMilliseconds / total;
    final animation = CurvedAnimation(
      parent: _controller!,
      curve: Interval(start, 1, curve: widget.curve),
    );
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.scale(
            scale: widget.begin + (1 - widget.begin) * t,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Пульс внимания: короткая конечная волна (не бесконечная), безопасная для
/// `pumpAndSettle` и отключаемая при `reduceMotion`.
class AttentionPulse extends StatefulWidget {
  const AttentionPulse({
    super.key,
    required this.child,
    this.color,
    this.radius = AppRadii.md,
    this.active = true,
  });

  final Widget child;
  final Color? color;
  final double radius;
  final bool active;

  @override
  State<AttentionPulse> createState() => _AttentionPulseState();
}

class _AttentionPulseState extends State<AttentionPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: MotionTokens.scene);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MotionScope.reduceMotionOf(context);
    if (reduce || !widget.active) {
      _controller.stop();
      _controller.value = 0;
      return;
    }
    if (!_started) {
      _started = true;
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant AttentionPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      _controller.reset();
      if (!widget.active) {
        _controller.stop();
      } else if (!MotionScope.reduceMotionOf(context)) {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || MotionScope.reduceMotionOf(context)) return widget.child;
    final tint = widget.color ?? AppColors.accent;
    final pulse = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeOut)), weight: 22),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.25).chain(CurveTween(curve: Curves.easeInOut)), weight: 28),
      TweenSequenceItem(tween: Tween(begin: 0.25, end: 1.0).chain(CurveTween(curve: Curves.easeOut)), weight: 22),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeIn)), weight: 28),
    ]);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = pulse.transform(_controller.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [
              BoxShadow(
                color: tint.withValues(alpha: 0.10 + 0.18 * t),
                blurRadius: 10 + 12 * t,
                spreadRadius: 0,
              ),
            ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
