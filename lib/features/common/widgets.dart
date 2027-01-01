import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';

export '../../app/ui/premium_ui.dart';
export '../../app/ui/illustrations.dart';

int stableHash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// Телефон в любой ориентации: короткая сторона экрана меньше 600 логических
/// пикселей. Ловит и портретные, и ландшафтные телефоны (например, 784×384),
/// не затрагивая 10-дюймовые планшеты.
bool usePhoneLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  if (size.shortestSide >= 600) return false;
  // Ландшафтные экраны уже 700 px (например, 640×360) считаем компактными
  // планшетами/окнами и оставляем им двухпанельную раскладку; реальные
  // телефоны в ландшафте (784×384 и шире) получают мобильный режим.
  if (size.width > size.height) return size.width >= 700;
  return true;
}

/// Телефон именно в портретной ориентации.
bool usePhonePortraitLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return usePhoneLayout(context) && size.height >= size.width;
}

/// Телефон в ландшафтной ориентации (низкий широкий экран).
bool usePhoneLandscapeLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return usePhoneLayout(context) && size.width > size.height;
}

/// Короткий экран по высоте: телефон в ландшафте или невысокое окно.
bool useShortLayout(BuildContext context, {double maxHeight = 520}) =>
    MediaQuery.sizeOf(context).height < maxHeight;

/// Узкий экран (телефон в портретной ориентации).
bool useNarrowLayout(BuildContext context, {double breakpoint = 600}) =>
    MediaQuery.sizeOf(context).width < breakpoint;

/// Адаптивная раскладка двух панелей: рядом на широком экране и столбцом на узком.
class AdaptiveSplit extends StatelessWidget {
  const AdaptiveSplit({
    super.key,
    required this.first,
    required this.second,
    this.firstFlex = 1,
    this.secondFlex = 1,
    this.breakpoint = 760,
    this.spacing = 10,
  });

  final Widget first;
  final Widget second;
  final int firstFlex;
  final int secondFlex;
  final double breakpoint;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint && constraints.maxHeight >= constraints.maxWidth * 0.85) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: firstFlex, child: first),
              SizedBox(height: spacing),
              Expanded(flex: secondFlex, child: second),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: firstFlex, child: first),
            SizedBox(width: spacing),
            Expanded(flex: secondFlex, child: second),
          ],
        );
      },
    );
  }
}

/// Адаптивная строка с панелями: на узком портретном экране разворачивается
/// в столбец (панели должны быть Expanded или иметь ограниченную высоту).
class AdaptiveRow extends StatelessWidget {
  const AdaptiveRow({
    super.key,
    required this.children,
    this.breakpoint = 760,
    this.spacing = 8,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  final List<Widget> children;
  final double breakpoint;
  final double spacing;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < breakpoint &&
            constraints.maxHeight >= constraints.maxWidth * 0.85;
        if (!stacked) {
          return Row(
            crossAxisAlignment: crossAxisAlignment,
            children: children,
          );
        }
        final effective = <Widget>[
          for (final child in children)
            if (!(child is SizedBox && child.child == null)) child,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < effective.length; i++) ...[
              if (i > 0) SizedBox(height: spacing),
              effective[i],
            ],
          ],
        );
      },
    );
  }
}

enum PanelVariant { normal, hero, accent, flat }

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
    this.radius = 16,
    this.variant = PanelVariant.normal,
    this.tint,
    this.glow = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final PanelVariant variant;
  final Color? tint;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final accent = tint ?? AppColors.accent;
    final borderRadius = BorderRadius.circular(radius);
    Gradient? gradient;
    Color? flatColor;
    Color borderColor = AppColors.border;
    List<BoxShadow>? shadows;

    switch (variant) {
      case PanelVariant.hero:
        gradient = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(AppColors.surfaceHigh, accent, AppColors.isLight ? 0.16 : 0.18)!,
            Color.lerp(AppColors.surface, AppColors.bg, 0.25)!,
          ],
        );
        borderColor = Color.lerp(AppColors.border, accent, 0.45)!;
        shadows = AppShadows.card;
      case PanelVariant.accent:
        gradient = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: AppColors.isLight ? 0.14 : 0.18),
            AppColors.surface,
          ],
        );
        borderColor = accent.withValues(alpha: 0.45);
        shadows = AppShadows.card;
      case PanelVariant.flat:
        flatColor = color ?? Color.lerp(AppColors.surface, AppColors.surfaceHigh, 0.45);
        borderColor = AppColors.border.withValues(alpha: 0.65);
      case PanelVariant.normal:
        if (color != null) {
          flatColor = color;
          borderColor = AppColors.border;
          shadows = AppShadows.card;
        } else {
          gradient = AppGradients.card(tint: accent);
          borderColor = Color.lerp(AppColors.border, accent, AppColors.isLight ? 0.10 : 0.16)!;
          shadows = AppShadows.card;
        }
    }

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: flatColor,
        gradient: gradient,
        borderRadius: borderRadius,
        border: Border.all(color: borderColor),
        boxShadow: [
          ...?shadows,
          if (glow) ...AppShadows.glow(accent, AppColors.isLight ? 0.16 : 0.22),
        ],
      ),
      child: child,
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.icon});

  final String text;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Row(
        children: [
          Container(
            width: 4,
            height: 17,
            decoration: BoxDecoration(
              gradient: AppGradients.accent(),
              borderRadius: BorderRadius.circular(2),
              boxShadow: AppShadows.glow(null, 0.35),
            ),
          ),
          const SizedBox(width: 8),
          if (icon != null) ...[
            ExcludeSemantics(
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: AppColors.accent.withValues(alpha: 0.30)),
                ),
                child: Icon(icon, size: 14, color: AppColors.accent),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.bodyFamily,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: AppColors.textMuted,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class MetricPill extends StatelessWidget {
  const MetricPill({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.valueColor,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final compact = usePhoneLayout(context);
    return Semantics(
      container: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
        final bounded = constraints.hasBoundedWidth;
        Widget labelText = Text(
          '$label ',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: compact ? 10.5 : 11, color: AppColors.textMuted),
        );
        Widget valueText = Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compact ? 11.5 : 12,
            fontWeight: FontWeight.w800,
            color: valueColor ?? AppColors.text,
          ),
        );
        if (bounded) {
          labelText = Flexible(child: labelText);
          valueText = Flexible(child: valueText);
        }
        return Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: compact ? 4 : 6),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(compact ? 8 : 10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                ExcludeSemantics(child: Icon(icon, size: compact ? 12 : 14, color: AppColors.textMuted)),
                SizedBox(width: compact ? 3 : 5),
              ],
              labelText,
              valueText,
            ],
          ),
        );
      },
      ),
    );
  }
}

/// Компактный бейдж изменения показателя за текущий сезон (например, +2 или +12%).
class SeasonDeltaBadge extends StatelessWidget {
  const SeasonDeltaBadge({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final compact = usePhoneLayout(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 4 : 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(compact ? 8 : 10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 12 : 14, color: color),
            SizedBox(width: compact ? 3 : 5),
          ],
          Text(
            '$label ',
            style: TextStyle(fontSize: compact ? 10 : 10.5, color: AppColors.textMuted),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: compact ? 11 : 11.5,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class ClubBadge extends StatelessWidget {
  const ClubBadge({
    super.key,
    required this.asset,
    required this.name,
    required this.primary,
    required this.secondary,
    this.size = 40,
    this.ring = false,
    this.glow = false,
  });

  final String asset;
  final String name;
  final Color primary;
  final Color secondary;
  final double size;
  final bool ring;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final fallback = _Monogram(
      name: name,
      primary: primary,
      secondary: secondary,
      size: ring ? size * 0.84 : size,
    );
    final image = asset.isEmpty
        ? fallback
        : SizedBox(
            width: ring ? size * 0.84 : size,
            height: ring ? size * 0.84 : size,
            child: Image.asset(
              asset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
          );
    final Widget child;
    if (ring) {
      child = Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primary.withValues(alpha: 0.26),
              secondary.withValues(alpha: 0.16),
              AppColors.surfaceHigh.withValues(alpha: 0.85),
            ],
          ),
          border: Border.all(color: primary.withValues(alpha: 0.55), width: 1.4),
          boxShadow: glow ? AppShadows.glow(primary, 0.30) : null,
        ),
        child: image,
      );
    } else {
      child = image;
    }
    return Semantics(
      image: true,
      label: name,
      excludeSemantics: true,
      child: child,
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({
    required this.name,
    required this.primary,
    required this.secondary,
    required this.size,
  });

  final String name;
  final Color primary;
  final Color secondary;
  final double size;

  String get _initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first.substring(0, math.min(2, words.first.length)).toUpperCase();
    return '${words.first[0]}${words.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final textColor = primary.computeLuminance() > 0.55 ? Colors.black : Colors.white;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: primary,
        border: Border.all(color: secondary, width: math.max(2, size * 0.07)),
      ),
      child: Text(
        _initials,
        style: TextStyle(
          color: textColor,
          fontSize: size * 0.32,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class FlagIcon extends StatelessWidget {
  const FlagIcon({super.key, required this.iso3, this.size = 18});

  final String iso3;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (iso3.isEmpty) {
      return Icon(Icons.public, size: size, color: AppColors.textMuted);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: Image.asset(
        'assets/flags/$iso3.png',
        width: size,
        height: size * 0.72,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            Icon(Icons.public, size: size, color: AppColors.textMuted),
      ),
    );
  }
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.seed,
    required this.primary,
    required this.secondary,
    this.size = 96,
  });

  final String seed;
  final Color primary;
  final Color secondary;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: CustomPaint(
        size: Size.square(size),
        painter: _AvatarPainter(
          seed: stableHash(seed),
          primary: primary,
          secondary: secondary,
        ),
      ),
    );
  }
}

class _Lcg {
  _Lcg(int seed) : _state = (seed & 0x7fffffff) | 1;

  int _state;

  int nextInt(int max) {
    _state = (_state * 1103515245 + 12345) & 0x7fffffff;
    return _state % max;
  }

  bool nextBool() => nextInt(2) == 0;
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter({
    required this.seed,
    required this.primary,
    required this.secondary,
  });

  final int seed;
  final Color primary;
  final Color secondary;

  static const List<Color> _skinTones = [
    Color(0xFFF5D0B5),
    Color(0xFFF1C27D),
    Color(0xFFE0AC69),
    Color(0xFFC68642),
    Color(0xFF9A6238),
    Color(0xFF6B4428),
    Color(0xFF4A2E1D),
  ];

  static const List<Color> _hairColors = [
    Color(0xFF141414),
    Color(0xFF2C1F15),
    Color(0xFF4B3220),
    Color(0xFF6B4A2B),
    Color(0xFFB07A3C),
    Color(0xFFD9B380),
    Color(0xFF8A8A8A),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rng = _Lcg(seed);
    final skin = _skinTones[rng.nextInt(_skinTones.length)];
    final hair = _hairColors[rng.nextInt(_hairColors.length)];
    final hairStyle = rng.nextInt(5);
    final hasBeard = rng.nextInt(3) == 0;
    final smile = rng.nextBool();
    final eyeColor = rng.nextBool() ? const Color(0xFF3B2A1A) : const Color(0xFF2B4A63);

    // Фон и плечи
    canvas.drawCircle(Offset(s / 2, s / 2), s / 2, Paint()..color = const Color(0xFF16241D));
    canvas.drawCircle(Offset(s * 0.5, s * 0.36), s * 0.34, Paint()..color = primary.withValues(alpha: 0.10));

    // Шея
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.42, s * 0.60, s * 0.16, s * 0.18),
        Radius.circular(s * 0.055),
      ),
      Paint()..color = skin.withValues(alpha: 0.92),
    );

    // Футболка
    final shoulder = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.07, s * 0.74, s * 0.86, s * 0.42),
      Radius.circular(s * 0.20),
    );
    canvas.drawRRect(shoulder, Paint()..color = primary);
    final collar = Path()
      ..moveTo(s * 0.37, s * 0.74)
      ..lineTo(s * 0.5, s * 0.89)
      ..lineTo(s * 0.63, s * 0.74)
      ..close();
    canvas.drawPath(collar, Paint()..color = secondary);
    // Полоса на плече
    final stripe = Paint()
      ..color = secondary.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.025
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(s * 0.17, s * 0.86), Offset(s * 0.23, s * 0.96), stripe);
    canvas.drawLine(Offset(s * 0.83, s * 0.86), Offset(s * 0.77, s * 0.96), stripe);

    // Уши
    canvas.drawCircle(Offset(s * 0.305, s * 0.43), s * 0.045, Paint()..color = skin);
    canvas.drawCircle(Offset(s * 0.695, s * 0.43), s * 0.045, Paint()..color = skin);

    // Голова
    final head = Rect.fromCenter(
      center: Offset(s * 0.5, s * 0.42),
      width: s * 0.40,
      height: s * 0.47,
    );
    canvas.drawOval(head, Paint()..color = skin);

    _drawHair(canvas, s, hairStyle, hair);

    // Брови
    final brow = Paint()
      ..color = hair.withValues(alpha: 0.95)
      ..strokeWidth = s * 0.018
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(s * 0.405, s * 0.372), Offset(s * 0.462, s * 0.365), brow);
    canvas.drawLine(Offset(s * 0.538, s * 0.365), Offset(s * 0.595, s * 0.372), brow);

    // Глаза
    final eyeWhite = Paint()..color = const Color(0xFFF8F8F2);
    for (final dx in [-0.073, 0.073]) {
      final center = Offset(s * (0.5 + dx), s * 0.422);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: s * 0.074, height: s * 0.042),
        eyeWhite,
      );
      canvas.drawCircle(center, s * 0.019, Paint()..color = eyeColor);
      canvas.drawCircle(center, s * 0.008, Paint()..color = Colors.black);
    }

    // Нос
    final nose = Paint()
      ..color = skin.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.013
      ..strokeCap = StrokeCap.round;
    final nosePath = Path()
      ..moveTo(s * 0.5, s * 0.435)
      ..quadraticBezierTo(s * 0.522, s * 0.49, s * 0.498, s * 0.502);
    canvas.drawPath(nosePath, nose);

    // Рот
    final mouth = Paint()
      ..color = const Color(0xFF7A3B36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.016
      ..strokeCap = StrokeCap.round;
    final mouthPath = Path()
      ..moveTo(s * 0.435, s * 0.552)
      ..quadraticBezierTo(s * 0.5, s * (smile ? 0.592 : 0.572), s * 0.565, s * 0.552);
    canvas.drawPath(mouthPath, mouth);

    // Борода
    if (hasBeard) {
      final beard = Path()
        ..moveTo(s * 0.335, s * 0.495)
        ..quadraticBezierTo(s * 0.345, s * 0.685, s * 0.5, s * 0.692)
        ..quadraticBezierTo(s * 0.655, s * 0.685, s * 0.665, s * 0.495)
        ..quadraticBezierTo(s * 0.625, s * 0.575, s * 0.5, s * 0.585)
        ..quadraticBezierTo(s * 0.375, s * 0.575, s * 0.335, s * 0.495)
        ..close();
      canvas.drawPath(beard, Paint()..color = hair.withValues(alpha: 0.78));
    }
  }

  void _drawHair(Canvas canvas, double s, int style, Color hair) {
    final paint = Paint()..color = hair;
    switch (style) {
      case 0: // короткая стрижка
        final path = Path()
          ..moveTo(s * 0.30, s * 0.42)
          ..quadraticBezierTo(s * 0.295, s * 0.165, s * 0.5, s * 0.155)
          ..quadraticBezierTo(s * 0.705, s * 0.165, s * 0.70, s * 0.42)
          ..quadraticBezierTo(s * 0.655, s * 0.295, s * 0.5, s * 0.295)
          ..quadraticBezierTo(s * 0.345, s * 0.295, s * 0.30, s * 0.42)
          ..close();
        canvas.drawPath(path, paint);
      case 1: // ёжик
        canvas.drawArc(
          Rect.fromCenter(center: Offset(s * 0.5, s * 0.39), width: s * 0.42, height: s * 0.44),
          math.pi * 1.06,
          math.pi * 0.88,
          true,
          paint,
        );
      case 2: // кудри
        for (var i = 0; i < 11; i++) {
          final angle = math.pi * 1.06 + i * (math.pi * 0.88 / 10);
          final cx = s * 0.5 + s * 0.20 * math.cos(angle);
          final cy = s * 0.39 + s * 0.21 * math.sin(angle);
          canvas.drawCircle(Offset(cx, cy), s * 0.062, paint);
        }
      case 3: // длинные волосы
        final path = Path()
          ..moveTo(s * 0.27, s * 0.60)
          ..quadraticBezierTo(s * 0.235, s * 0.17, s * 0.5, s * 0.145)
          ..quadraticBezierTo(s * 0.765, s * 0.17, s * 0.73, s * 0.60)
          ..lineTo(s * 0.665, s * 0.60)
          ..quadraticBezierTo(s * 0.685, s * 0.30, s * 0.5, s * 0.285)
          ..quadraticBezierTo(s * 0.315, s * 0.30, s * 0.335, s * 0.60)
          ..close();
        canvas.drawPath(path, paint);
      default: // лысый с боковыми волосами
        final side = Paint()
          ..color = hair
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.045
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromCenter(center: Offset(s * 0.5, s * 0.44), width: s * 0.43, height: s * 0.45),
          math.pi * 0.68,
          math.pi * 0.22,
          false,
          side,
        );
        canvas.drawArc(
          Rect.fromCenter(center: Offset(s * 0.5, s * 0.44), width: s * 0.43, height: s * 0.45),
          math.pi * 2.10,
          math.pi * 0.22,
          false,
          side,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarPainter oldDelegate) {
    return oldDelegate.seed != seed ||
        oldDelegate.primary != primary ||
        oldDelegate.secondary != secondary;
  }
}

Color positionColor(String position) {
  switch (position) {
    case 'GK':
      return AppColors.gold;
    case 'CB':
    case 'LB':
    case 'RB':
      return AppColors.info;
    case 'DM':
    case 'CM':
    case 'AM':
      return AppColors.teal;
    default:
      return AppColors.danger;
  }
}

Color moraleColor(double morale) {
  if (morale >= 75) return AppColors.accent;
  if (morale >= 55) return AppColors.teal;
  if (morale >= 40) return AppColors.warning;
  return AppColors.danger;
}

Color fitnessColor(double fitness) {
  if (fitness >= 85) return AppColors.accent;
  if (fitness >= 70) return AppColors.teal;
  if (fitness >= 55) return AppColors.warning;
  return AppColors.danger;
}

Color formColor(double form) {
  if (form >= 0.15) return AppColors.accent;
  if (form > -0.15) return AppColors.teal;
  return AppColors.danger;
}

Color ratingColor(int value) {
  if (value >= 85) return AppColors.accent;
  if (value >= 75) return AppColors.teal;
  if (value >= 65) return AppColors.gold;
  if (value >= 50) return AppColors.warning;
  return AppColors.danger;
}

class AttributeBar extends StatelessWidget {
  const AttributeBar({
    super.key,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final int value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: highlight ? AppColors.text : AppColors.textMuted,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (value / 99).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: AppColors.surfaceHigher,
                color: ratingColor(value),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 24,
            child: Text(
              '$value',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: ratingColor(value),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class StatusBar extends StatelessWidget {
  const StatusBar({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.suffix,
  });

  final String label;
  final double value;
  final Color color;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(label, style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: AppColors.surfaceHigher,
              color: color,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 84,
          child: Text(
            suffix ?? '${value.round()}',
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
          ),
        ),
      ],
    );
  }
}

class RatingBadge extends StatelessWidget {
  const RatingBadge({super.key, required this.value, this.size = 40});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = ratingColor(value);
    return Semantics(
      label: ArbStrings.ui_944((value)),
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size * 0.92,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Text(
          '$value',
          style: TextStyle(
            fontSize: size * 0.44,
            fontWeight: FontWeight.w900,
            color: color,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Кликабельная плашка сущности (клуб, игрок, турнир) для новостей и списков.
class EntityChip extends StatelessWidget {
  const EntityChip({
    super.key,
    required this.label,
    required this.onTap,
    this.leading,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final Widget? leading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: 5),
                ] else if (icon != null) ...[
                  Icon(icon, size: 13, color: AppColors.accent),
                  const SizedBox(width: 4),
                ],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.accent),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 14, color: AppColors.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Карточка объяснения: вердикт/заголовок, доказательства (факты с числами),
/// вывод и доступные действия. Единый паттерн для помощников и подсказок.
class ExplainCard extends StatelessWidget {
  const ExplainCard({
    super.key,
    required this.title,
    required this.evidence,
    this.conclusion,
    this.icon = Icons.lightbulb_outline_rounded,
    this.color,
    this.actions = const <Widget>[],
  });

  final String title;
  final List<String> evidence;
  final String? conclusion;
  final IconData icon;
  final Color? color;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.accent;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tint.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: tint),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: tint, height: 1.2),
                ),
              ),
            ],
          ),
          for (final line in evidence) ...[
            const SizedBox(height: 3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(line, style: TextStyle(fontSize: 10.5, height: 1.28, color: AppColors.text)),
                ),
              ],
            ),
          ],
          if (conclusion != null && conclusion!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              conclusion!,
              style: TextStyle(fontSize: 10, height: 1.25, color: AppColors.textMuted),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: actions),
          ],
        ],
      ),
    );
  }
}
