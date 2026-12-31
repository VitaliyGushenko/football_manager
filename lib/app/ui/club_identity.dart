import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Варианты клубного паттерна формы (рисуется полупрозрачным painter'ом).
enum KitPattern { stripes, halves, sash, solid, hoops }

/// Клубная идентичность как объект: цвета, герб, паттерн формы, стадион.
///
/// Используется вокруг хаба, клуба, матча и отчёта для «захвата» интерфейса
/// цветами клуба без потери контраста текста.
class ClubIdentity {
  const ClubIdentity({
    required this.id,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.crestAsset,
    required this.name,
    required this.shortName,
    required this.pattern,
    required this.stadiumName,
  });

  final String id;
  final Color primary;
  final Color secondary;
  final Color accent;
  final String crestAsset;
  final String name;
  final String shortName;
  final KitPattern pattern;
  final String stadiumName;

  /// Строит идентичность из клубной модели. Паттерн формы детерминированно
  /// выводится из id клуба (в датасете нет поля формы).
  factory ClubIdentity.fromClub(Club club) {
    final primary = colorFromHex(club.colors.primary);
    final secondary = colorFromHex(club.colors.secondary);
    final hash = _stableHash(club.id);
    return ClubIdentity(
      id: club.id,
      primary: primary,
      secondary: secondary,
      accent: Color.lerp(primary, Colors.white, AppColors.isLight ? 0.32 : 0.42)!,
      crestAsset: club.badgeAsset,
      name: club.name,
      shortName: club.shortName,
      pattern: KitPattern.values[hash % (KitPattern.values.length - 1)],
      stadiumName: club.stadium ?? '',
    );
  }

  /// Безопасный цвет клуба для акцентов/иконок: осветляется в тёмной теме и
  /// затемняется в светлой, чтобы сохранять читаемость.
  Color get readableAccent {
    if (AppColors.isLight) {
      return Color.lerp(primary, Colors.black, 0.28)!;
    }
    return Color.lerp(primary, Colors.white, 0.38)!;
  }

  static int _stableHash(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }
}

/// Наследуемый scope с идентичностью активного клуба.
class ClubIdentityScope extends InheritedWidget {
  const ClubIdentityScope({super.key, required this.identity, required super.child});

  final ClubIdentity identity;

  static ClubIdentity? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ClubIdentityScope>()?.identity;

  static ClubIdentity? of(BuildContext context) => maybeOf(context);

  @override
  bool updateShouldNotify(ClubIdentityScope oldWidget) =>
      oldWidget.identity.id != identity.id || oldWidget.identity.primary != identity.primary;
}

/// Цвет фона с лёгким «захватом» цветом клуба (ограниченная доля, чтобы
/// контраст текста оставался ≥ 4.5:1 в светлой и тёмной темах).
Color clubTakeover(Color base, ClubIdentity identity, {double amount = 0.12}) {
  final alpha = AppColors.isLight ? amount * 0.55 : amount;
  return Color.lerp(base, identity.primary, alpha)!;
}

/// Полупрозрачный паттерн формы для hero-карточек (не поверх текста).
class KitPatternOverlay extends StatelessWidget {
  const KitPatternOverlay({
    super.key,
    required this.identity,
    this.opacity = 0.16,
    this.borderRadius = BorderRadius.zero,
  });

  final ClubIdentity identity;
  final double opacity;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: CustomPaint(
          painter: KitPatternPainter(
            pattern: identity.pattern,
            primary: identity.primary,
            secondary: identity.secondary,
            opacity: opacity,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Painter клубного паттерна: полосы, половины, sash, кольца.
class KitPatternPainter extends CustomPainter {
  const KitPatternPainter({
    required this.pattern,
    required this.primary,
    required this.secondary,
    this.opacity = 0.18,
  });

  final KitPattern pattern;
  final Color primary;
  final Color secondary;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = primary.withValues(alpha: opacity);
    final s = Paint()..color = secondary.withValues(alpha: opacity * 0.85);
    switch (pattern) {
      case KitPattern.stripes:
        final stripe = size.width / 9;
        for (var i = 0; i < 9; i += 2) {
          canvas.drawRect(Rect.fromLTWH(i * stripe, 0, stripe, size.height), p);
        }
      case KitPattern.halves:
        canvas.drawRect(Rect.fromLTWH(0, 0, size.width / 2, size.height), p);
        canvas.drawRect(Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height), s);
      case KitPattern.sash:
        final path = Path()
          ..moveTo(0, size.height)
          ..lineTo(size.width * 0.38, size.height)
          ..lineTo(size.width, 0)
          ..lineTo(size.width * 0.62, 0)
          ..close();
        canvas.drawPath(path, p);
      case KitPattern.hoops:
        final band = size.height / 7;
        for (var i = 0; i < 7; i += 2) {
          canvas.drawRect(Rect.fromLTWH(0, i * band, size.width, band), p);
        }
      case KitPattern.solid:
        canvas.drawRect(Offset.zero & size, p);
    }
  }

  @override
  bool shouldRepaint(covariant KitPatternPainter old) =>
      old.pattern != pattern ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.opacity != opacity;
}

/// Крупный герб-водяной знак позади контента (alpha 0.06–0.10).
class CrestWatermark extends StatelessWidget {
  const CrestWatermark({
    super.key,
    required this.asset,
    this.size = 120,
    this.opacity = 0.08,
    this.alignment = Alignment.centerRight,
  });

  final String asset;
  final double size;
  final double opacity;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (asset.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: Align(
        alignment: alignment,
        child: Opacity(
          opacity: opacity,
          child: Image.asset(
            asset,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
