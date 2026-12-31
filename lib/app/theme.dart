import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/arb_consts.dart';

/// Шкала отступов интерфейса.
class AppSpacing {
  const AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Радиусы скругления компонентов.
class AppRadii {
  const AppRadii._();

  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
  static const double pill = 999;
}

/// Фирменные градиенты «Premium Broadcast».
class AppGradients {
  const AppGradients._();

  static LinearGradient hero({Color? accent}) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(AppColors.surfaceHigh, accent ?? AppColors.accent, AppColors.isLight ? 0.14 : 0.10)!,
          Color.lerp(AppColors.surface, AppColors.bg, 0.35)!,
        ],
      );

  static LinearGradient card({Color? tint}) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(AppColors.surfaceHigh, tint ?? AppColors.accent, AppColors.isLight ? 0.04 : 0.03)!,
          AppColors.surface,
        ],
      );

  static LinearGradient accent({Color? color}) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(color ?? AppColors.accent, Colors.white, AppColors.isLight ? 0.12 : 0.18)!,
          color ?? AppColors.accent,
          Color.lerp(color ?? AppColors.accent, AppColors.accentDark, 0.75)!,
        ],
      );

  static RadialGradient glow({Color? color, double alpha = 0.22}) => RadialGradient(
        colors: [
          (color ?? AppColors.accent).withValues(alpha: alpha),
          (color ?? AppColors.accent).withValues(alpha: 0),
        ],
      );

  static LinearGradient club(Color primary, Color secondary) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(AppColors.surface, primary, AppColors.isLight ? 0.22 : 0.30)!,
          Color.lerp(AppColors.surface, secondary, AppColors.isLight ? 0.12 : 0.16)!,
          AppColors.surface,
        ],
      );
}

/// Тени и свечение: статичные, без живого размытия.
class AppShadows {
  const AppShadows._();

  static List<BoxShadow> get card => [
        BoxShadow(
          color: Colors.black.withValues(alpha: AppColors.isLight ? 0.08 : 0.28),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: AppColors.accent.withValues(alpha: AppColors.isLight ? 0.04 : 0.06),
          blurRadius: 26,
          offset: const Offset(0, -4),
        ),
      ];

  static List<BoxShadow> glow([Color? color, double alpha = 0.28]) => [
        BoxShadow(
          color: (color ?? AppColors.accent).withValues(alpha: alpha),
          blurRadius: 22,
          spreadRadius: 0,
        ),
      ];
}

/// Тайминги и кривые анимаций.
class AppMotion {
  const AppMotion._();

  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 420);
  static const Curve curve = Curves.easeOutCubic;
}

/// Фирменная типографика: Russo One для заголовков и счёта, Manrope для текста.
class AppTypography {
  const AppTypography._();

  static const String displayFamily = 'RussoOne';
  static const String bodyFamily = 'Manrope';

  static const TextStyle display = TextStyle(
    fontFamily: displayFamily,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.6,
    height: 1.08,
  );

  static const TextStyle scoreboard = TextStyle(
    fontFamily: displayFamily,
    fontWeight: FontWeight.w400,
    letterSpacing: 1.0,
    height: 1.0,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static TextStyle title({double size = 15, Color? color}) => TextStyle(
        fontFamily: displayFamily,
        fontWeight: FontWeight.w400,
        fontSize: size,
        letterSpacing: 0.5,
        height: 1.12,
        color: color,
      );

  static TextStyle body({double size = 12, Color? color, FontWeight weight = FontWeight.w500}) => TextStyle(
        fontFamily: bodyFamily,
        fontWeight: weight,
        fontSize: size,
        height: 1.32,
        color: color,
      );

  static TextStyle caption({double size = 10.5, Color? color, FontWeight weight = FontWeight.w600}) => TextStyle(
        fontFamily: bodyFamily,
        fontWeight: weight,
        fontSize: size,
        letterSpacing: 0.2,
        color: color,
      );
}

/// Настроение темы: тёмная, светлая или необычная (экспериментальная).
enum AppThemeMood {
  dark(ArbStrings.ui_1),
  light(ArbStrings.ui_2),
  unusual(ArbStrings.ui_3);

  const AppThemeMood(this.label);

  final String label;
}

/// Цветовая палитра темы оформления приложения.
class AppPalette {
  const AppPalette({
    required this.id,
    required this.name,
    required this.description,
    required this.mood,
    required this.isLight,
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceHigher,
    required this.border,
    required this.accent,
    required this.accentDark,
    required this.onAccent,
    required this.teal,
    required this.text,
    required this.textMuted,
    required this.textDim,
    required this.warning,
    required this.danger,
    required this.info,
    required this.gold,
  });

  final String id;
  final String name;
  final String description;
  final AppThemeMood mood;
  final bool isLight;
  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceHigher;
  final Color border;
  final Color accent;
  final Color accentDark;

  /// Контрастный текст/иконка поверх [accent].
  final Color onAccent;
  final Color teal;
  final Color text;
  final Color textMuted;
  final Color textDim;
  final Color warning;
  final Color danger;
  final Color info;
  final Color gold;
}

/// Каталог доступных тем оформления: тёмные, светлые и необычные.
class AppThemes {
  const AppThemes._();

  // --- Тёмные ---------------------------------------------------------------

  static const AppPalette emerald = AppPalette(
    id: 'emerald',
    name: ArbStrings.ui_4,
    description: ArbStrings.ui_5,
    mood: AppThemeMood.dark,
    isLight: false,
    bg: Color(0xFF0A100D),
    surface: Color(0xFF111B16),
    surfaceHigh: Color(0xFF17251E),
    surfaceHigher: Color(0xFF1E3027),
    border: Color(0xFF263C31),
    accent: Color(0xFFB6F36B),
    accentDark: Color(0xFF7FBF3A),
    onAccent: Color(0xFF0A100D),
    teal: Color(0xFF5FD3C4),
    text: Color(0xFFF1F7F2),
    textMuted: Color(0xFF93A99C),
    textDim: Color(0xFF7E9387),
    warning: Color(0xFFF5B74A),
    danger: Color(0xFFFF6B6B),
    info: Color(0xFF6DB3FF),
    gold: Color(0xFFFFD166),
  );

  static const AppPalette ocean = AppPalette(
    id: 'ocean',
    name: ArbStrings.ui_6,
    description: ArbStrings.ui_7,
    mood: AppThemeMood.dark,
    isLight: false,
    bg: Color(0xFF07101B),
    surface: Color(0xFF0D1927),
    surfaceHigh: Color(0xFF132437),
    surfaceHigher: Color(0xFF1A3049),
    border: Color(0xFF24415F),
    accent: Color(0xFF6FC3FF),
    accentDark: Color(0xFF3E8ED6),
    onAccent: Color(0xFF06101B),
    teal: Color(0xFF5FE0D0),
    text: Color(0xFFF0F6FC),
    textMuted: Color(0xFF93A9BF),
    textDim: Color(0xFF7D93A9),
    warning: Color(0xFFF5B74A),
    danger: Color(0xFFFF6B7A),
    info: Color(0xFF8AC8FF),
    gold: Color(0xFFFFD166),
  );

  static const AppPalette graphite = AppPalette(
    id: 'graphite',
    name: ArbStrings.ui_8,
    description: ArbStrings.ui_9,
    mood: AppThemeMood.dark,
    isLight: false,
    bg: Color(0xFF0E1013),
    surface: Color(0xFF171A1F),
    surfaceHigh: Color(0xFF21252C),
    surfaceHigher: Color(0xFF2C323B),
    border: Color(0xFF3B434F),
    accent: Color(0xFF9EC5E8),
    accentDark: Color(0xFF6F97BA),
    onAccent: Color(0xFF0E1013),
    teal: Color(0xFF6FD3C7),
    text: Color(0xFFF1F4F7),
    textMuted: Color(0xFFA2ACB8),
    textDim: Color(0xFF8792A0),
    warning: Color(0xFFF0B65A),
    danger: Color(0xFFFF7070),
    info: Color(0xFF7FB8FF),
    gold: Color(0xFFFFD166),
  );

  // --- Светлые --------------------------------------------------------------

  static const AppPalette daylight = AppPalette(
    id: 'daylight',
    name: ArbStrings.ui_10,
    description: ArbStrings.ui_11,
    mood: AppThemeMood.light,
    isLight: true,
    bg: Color(0xFFF3F7F1),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFEAF1E8),
    surfaceHigher: Color(0xFFDDE9DA),
    border: Color(0xFFC3D3C1),
    accent: Color(0xFF1F7A4D),
    accentDark: Color(0xFF155C39),
    onAccent: Color(0xFFFFFFFF),
    teal: Color(0xFF0F766E),
    text: Color(0xFF13211A),
    textMuted: Color(0xFF526459),
    textDim: Color(0xFF5E7064),
    warning: Color(0xFFB45309),
    danger: Color(0xFFC62828),
    info: Color(0xFF1D4ED8),
    gold: Color(0xFF9A6700),
  );

  static const AppPalette paper = AppPalette(
    id: 'paper',
    name: ArbStrings.ui_12,
    description: ArbStrings.ui_13,
    mood: AppThemeMood.light,
    isLight: true,
    bg: Color(0xFFF5EFE2),
    surface: Color(0xFFFFFBF2),
    surfaceHigh: Color(0xFFEDE3CF),
    surfaceHigher: Color(0xFFE1D3B8),
    border: Color(0xFFCDBB9C),
    accent: Color(0xFF9C3D2E),
    accentDark: Color(0xFF7A2C20),
    onAccent: Color(0xFFFFFFFF),
    teal: Color(0xFF2A7F74),
    text: Color(0xFF2A2118),
    textMuted: Color(0xFF675747),
    textDim: Color(0xFF746250),
    warning: Color(0xFF9A5B00),
    danger: Color(0xFFB3261E),
    info: Color(0xFF1E5F8A),
    gold: Color(0xFF7A5A00),
  );

  static const AppPalette lavender = AppPalette(
    id: 'lavender',
    name: ArbStrings.ui_14,
    description: ArbStrings.ui_15,
    mood: AppThemeMood.light,
    isLight: true,
    bg: Color(0xFFF5F1FB),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFECE4F8),
    surfaceHigher: Color(0xFFDED2F1),
    border: Color(0xFFCDBFE6),
    accent: Color(0xFF6D28D9),
    accentDark: Color(0xFF521EB0),
    onAccent: Color(0xFFFFFFFF),
    teal: Color(0xFF0E7490),
    text: Color(0xFF211A35),
    textMuted: Color(0xFF5C5079),
    textDim: Color(0xFF6E608C),
    warning: Color(0xFFA85507),
    danger: Color(0xFFC0224A),
    info: Color(0xFF2563EB),
    gold: Color(0xFF8A6500),
  );

  // --- Необычные ------------------------------------------------------------

  static const AppPalette neon = AppPalette(
    id: 'neon',
    name: ArbStrings.ui_16,
    description: ArbStrings.ui_17,
    mood: AppThemeMood.unusual,
    isLight: false,
    bg: Color(0xFF070510),
    surface: Color(0xFF120C22),
    surfaceHigh: Color(0xFF1B1233),
    surfaceHigher: Color(0xFF261A46),
    border: Color(0xFF4A3384),
    accent: Color(0xFFFF3EA5),
    accentDark: Color(0xFFD41E82),
    onAccent: Color(0xFF0B0514),
    teal: Color(0xFF22F5E3),
    text: Color(0xFFF8F4FF),
    textMuted: Color(0xFFB9A8DE),
    textDim: Color(0xFF9987C4),
    warning: Color(0xFFFFD23F),
    danger: Color(0xFFFF4D6D),
    info: Color(0xFF38BDF8),
    gold: Color(0xFFFFE066),
  );

  static const AppPalette contrast = AppPalette(
    id: 'contrast',
    name: ArbStrings.ui_18,
    description: ArbStrings.ui_19,
    mood: AppThemeMood.unusual,
    isLight: true,
    bg: Color(0xFFF5F5F0),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFEDEDE6),
    surfaceHigher: Color(0xFFE0E0D6),
    border: Color(0xFF1A1A1A),
    accent: Color(0xFFC2410C),
    accentDark: Color(0xFF9A3409),
    onAccent: Color(0xFFFFFFFF),
    teal: Color(0xFF0F766E),
    text: Color(0xFF121212),
    textMuted: Color(0xFF4A4A4A),
    textDim: Color(0xFF676767),
    warning: Color(0xFF9A5B00),
    danger: Color(0xFFD90429),
    info: Color(0xFF0057D9),
    gold: Color(0xFF7A5A00),
  );

  static const List<AppPalette> all = [
    emerald,
    ocean,
    graphite,
    daylight,
    paper,
    lavender,
    neon,
    contrast,
  ];

  static const AppPalette defaultTheme = emerald;

  static List<AppPalette> byMood(AppThemeMood mood) =>
      all.where((palette) => palette.mood == mood).toList(growable: false);

  /// Старые id тем из предыдущих версий.
  static const Map<String, String> legacyIds = {
    'dark_green': 'emerald',
    'dark_blue': 'ocean',
    'dark_beige': 'paper',
    'dark_violet': 'lavender',
    'light_blue': 'daylight',
    'light_beige': 'paper',
    'light_green': 'daylight',
    'light_violet': 'lavender',
    'sunset': 'paper',
    'ruby': 'lavender',
    'violet': 'lavender',
  };

  static String normalizeId(String id) => legacyIds[id] ?? id;

  static AppPalette byId(String id) {
    final normalized = normalizeId(id);
    for (final palette in all) {
      if (palette.id == normalized) return palette;
    }
    return defaultTheme;
  }
}

/// Активная цветовая схема. Значения читаются динамически, поэтому смена темы
/// сразу применяется ко всем экранам после перестройки.
class AppColors {
  const AppColors._();

  static AppPalette _current = AppThemes.emerald;

  static AppPalette get palette => _current;

  static void applyPalette(AppPalette palette) {
    _current = palette;
  }

  static bool get isLight => _current.isLight;
  static AppThemeMood get mood => _current.mood;
  static Brightness get brightness => _current.isLight ? Brightness.light : Brightness.dark;

  static Color get bg => _current.bg;
  static Color get surface => _current.surface;
  static Color get surfaceHigh => _current.surfaceHigh;
  static Color get surfaceHigher => _current.surfaceHigher;
  static Color get border => _current.border;
  static Color get accent => _current.accent;
  static Color get accentDark => _current.accentDark;
  static Color get onAccent => _current.onAccent;

  /// Акцент, читаемый поверх тёмно-зелёного поля (для светлых тем светлее).
  static Color get pitchAccent =>
      _current.isLight ? Color.lerp(_current.accent, Colors.white, 0.55)! : _current.accent;
  static Color get teal => _current.teal;
  static Color get text => _current.text;
  static Color get textMuted => _current.textMuted;
  static Color get textDim => _current.textDim;
  static Color get warning => _current.warning;
  static Color get danger => _current.danger;
  static Color get info => _current.info;
  static Color get gold => _current.gold;
}

/// Палитра активной темы как [ThemeExtension]: позволяет получать цвета через
/// `Theme.of(context).extension<AppPaletteTheme>()` и переопределять их в
/// поддеревьях, сохраняя обратную совместимость со статическим [AppColors].
class AppPaletteTheme extends ThemeExtension<AppPaletteTheme> {
  const AppPaletteTheme({
    required this.paletteId,
    required this.isLight,
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceHigher,
    required this.border,
    required this.accent,
    required this.accentDark,
    required this.onAccent,
    required this.teal,
    required this.text,
    required this.textMuted,
    required this.textDim,
    required this.warning,
    required this.danger,
    required this.info,
    required this.gold,
  });

  factory AppPaletteTheme.fromPalette(AppPalette palette) => AppPaletteTheme(
        paletteId: palette.id,
        isLight: palette.isLight,
        bg: palette.bg,
        surface: palette.surface,
        surfaceHigh: palette.surfaceHigh,
        surfaceHigher: palette.surfaceHigher,
        border: palette.border,
        accent: palette.accent,
        accentDark: palette.accentDark,
        onAccent: palette.onAccent,
        teal: palette.teal,
        text: palette.text,
        textMuted: palette.textMuted,
        textDim: palette.textDim,
        warning: palette.warning,
        danger: palette.danger,
        info: palette.info,
        gold: palette.gold,
      );

  final String paletteId;
  final bool isLight;
  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceHigher;
  final Color border;
  final Color accent;
  final Color accentDark;
  final Color onAccent;
  final Color teal;
  final Color text;
  final Color textMuted;
  final Color textDim;
  final Color warning;
  final Color danger;
  final Color info;
  final Color gold;

  @override
  AppPaletteTheme copyWith({
    String? paletteId,
    bool? isLight,
    Color? bg,
    Color? surface,
    Color? surfaceHigh,
    Color? surfaceHigher,
    Color? border,
    Color? accent,
    Color? accentDark,
    Color? onAccent,
    Color? teal,
    Color? text,
    Color? textMuted,
    Color? textDim,
    Color? warning,
    Color? danger,
    Color? info,
    Color? gold,
  }) =>
      AppPaletteTheme(
        paletteId: paletteId ?? this.paletteId,
        isLight: isLight ?? this.isLight,
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surfaceHigh: surfaceHigh ?? this.surfaceHigh,
        surfaceHigher: surfaceHigher ?? this.surfaceHigher,
        border: border ?? this.border,
        accent: accent ?? this.accent,
        accentDark: accentDark ?? this.accentDark,
        onAccent: onAccent ?? this.onAccent,
        teal: teal ?? this.teal,
        text: text ?? this.text,
        textMuted: textMuted ?? this.textMuted,
        textDim: textDim ?? this.textDim,
        warning: warning ?? this.warning,
        danger: danger ?? this.danger,
        info: info ?? this.info,
        gold: gold ?? this.gold,
      );

  @override
  AppPaletteTheme lerp(ThemeExtension<AppPaletteTheme>? other, double t) {
    if (other is! AppPaletteTheme) return this;
    return AppPaletteTheme(
      paletteId: t < 0.5 ? paletteId : other.paletteId,
      isLight: t < 0.5 ? isLight : other.isLight,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      surfaceHigher: Color.lerp(surfaceHigher, other.surfaceHigher, t)!,
      border: Color.lerp(border, other.border, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentDark: Color.lerp(accentDark, other.accentDark, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      teal: Color.lerp(teal, other.teal, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textDim: Color.lerp(textDim, other.textDim, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      info: Color.lerp(info, other.info, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
    );
  }
}

Color colorFromHex(String hex, {Color? fallback}) {
  var value = hex.replaceAll('#', '').trim();
  if (value.length == 6) value = 'FF$value';
  final parsed = int.tryParse(value, radix: 16);
  return parsed == null ? (fallback ?? AppColors.accent) : Color(parsed);
}

/// Плавный переход экранов: fade + лёгкий shared-axis сдвиг.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) return child;
    final curved = CurvedAnimation(parent: animation, curve: AppMotion.curve);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final slide = Tween<Offset>(
      begin: Offset(isRtl ? -0.035 : 0.035, 0.02),
      end: Offset.zero,
    ).animate(curved);
    final fade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: animation, curve: const Interval(0, 0.72, curve: Curves.easeOut)),
    );
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(position: slide, child: child),
    );
  }
}

ThemeData buildAppTheme() {
  final brightness = AppColors.brightness;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.teal,
    onSecondary: AppColors.onAccent,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.danger,
    onError: Colors.white,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: AppTypography.bodyFamily,
  );
  final overlayStyle = brightness == Brightness.light ? Brightness.dark : Brightness.light;
  final textTheme = base.textTheme
      .apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
        fontFamily: AppTypography.bodyFamily,
      )
      .copyWith(
        displayLarge: AppTypography.display.copyWith(fontSize: 44, color: AppColors.text),
        displayMedium: AppTypography.display.copyWith(fontSize: 34, color: AppColors.text),
        displaySmall: AppTypography.display.copyWith(fontSize: 26, color: AppColors.text),
        headlineLarge: AppTypography.display.copyWith(fontSize: 22, color: AppColors.text),
        headlineMedium: AppTypography.display.copyWith(fontSize: 18, color: AppColors.text),
        headlineSmall: AppTypography.display.copyWith(fontSize: 16, color: AppColors.text),
        titleLarge: AppTypography.title(size: 17, color: AppColors.text),
        titleMedium: AppTypography.title(size: 14, color: AppColors.text),
        titleSmall: TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: AppColors.text,
        ),
        bodyLarge: AppTypography.body(size: 14, color: AppColors.text),
        bodyMedium: AppTypography.body(size: 12.5, color: AppColors.text),
        bodySmall: AppTypography.body(size: 11.5, color: AppColors.textMuted),
        labelLarge: TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: AppColors.text,
        ),
        labelMedium: AppTypography.caption(size: 11, color: AppColors.textMuted),
        labelSmall: AppTypography.caption(size: 10, color: AppColors.textMuted),
      );
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.md));
  return base.copyWith(
    extensions: [AppPaletteTheme.fromPalette(AppColors.palette)],
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.surface,
    dividerColor: AppColors.border,
    splashColor: AppColors.accent.withValues(alpha: 0.10),
    highlightColor: AppColors.accent.withValues(alpha: 0.06),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: AppPageTransitionsBuilder(),
        TargetPlatform.iOS: AppPageTransitionsBuilder(),
        TargetPlatform.windows: AppPageTransitionsBuilder(),
        TargetPlatform.macOS: AppPageTransitionsBuilder(),
        TargetPlatform.linux: AppPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: AppTypography.title(size: 17, color: AppColors.text),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: overlayStyle,
        statusBarBrightness: brightness,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: overlayStyle,
      ),
    ),
    textTheme: textTheme,
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: BorderSide(color: AppColors.border),
      ),
      titleTextStyle: AppTypography.title(size: 17, color: AppColors.text),
      contentTextStyle: AppTypography.body(size: 12.5, color: AppColors.textMuted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigher,
      contentTextStyle: AppTypography.body(size: 12, color: AppColors.text, weight: FontWeight.w600),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: TextStyle(color: AppColors.textDim, fontFamily: AppTypography.bodyFamily),
      labelStyle: TextStyle(color: AppColors.textMuted, fontFamily: AppTypography.bodyFamily),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        borderSide: BorderSide(color: AppColors.accent, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        disabledBackgroundColor: AppColors.surfaceHigher,
        disabledForegroundColor: AppColors.textDim,
        elevation: 0,
        textStyle: const TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontWeight: FontWeight.w800,
          fontSize: 13.5,
          letterSpacing: 0.2,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: BorderSide(color: AppColors.border),
        backgroundColor: AppColors.surfaceHigh.withValues(alpha: 0.6),
        textStyle: const TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        textStyle: const TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.text,
        highlightColor: AppColors.accent.withValues(alpha: 0.14),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: AppColors.accent,
      linearTrackColor: AppColors.surfaceHigher,
      circularTrackColor: AppColors.surfaceHigher,
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: AppColors.border),
      labelStyle: TextStyle(
        color: AppColors.text,
        fontSize: 12,
        fontFamily: AppTypography.bodyFamily,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.sm)),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.all(AppColors.border),
    ),
  );
}

SystemUiOverlayStyle buildSystemUiOverlayStyle() {
  final iconBrightness = AppColors.isLight ? Brightness.dark : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: AppColors.bg,
    statusBarIconBrightness: iconBrightness,
    systemNavigationBarIconBrightness: iconBrightness,
  );
}
