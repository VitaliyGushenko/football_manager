import 'package:material_ui/material_ui.dart';

/// Цветовая палитра темы оформления приложения.
class AppPalette {
  const AppPalette({
    required this.id,
    required this.name,
    required this.description,
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceHigher,
    required this.border,
    required this.accent,
    required this.accentDark,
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
  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceHigher;
  final Color border;
  final Color accent;
  final Color accentDark;
  final Color teal;
  final Color text;
  final Color textMuted;
  final Color textDim;
  final Color warning;
  final Color danger;
  final Color info;
  final Color gold;
}

/// Каталог доступных тем оформления.
class AppThemes {
  const AppThemes._();

  static const AppPalette emerald = AppPalette(
    id: 'emerald',
    name: 'Изумруд',
    description: 'Фирменная зелень Coach Career',
    bg: Color(0xFF0A100D),
    surface: Color(0xFF111B16),
    surfaceHigh: Color(0xFF17251E),
    surfaceHigher: Color(0xFF1E3027),
    border: Color(0xFF263C31),
    accent: Color(0xFFB6F36B),
    accentDark: Color(0xFF7FBF3A),
    teal: Color(0xFF5FD3C4),
    text: Color(0xFFF1F7F2),
    textMuted: Color(0xFF93A99C),
    textDim: Color(0xFF667B6F),
    warning: Color(0xFFF5B74A),
    danger: Color(0xFFFF6B6B),
    info: Color(0xFF6DB3FF),
    gold: Color(0xFFFFD166),
  );

  static const AppPalette ocean = AppPalette(
    id: 'ocean',
    name: 'Океан',
    description: 'Глубокий синий и прохладный бирюзовый',
    bg: Color(0xFF07101B),
    surface: Color(0xFF0D1927),
    surfaceHigh: Color(0xFF132437),
    surfaceHigher: Color(0xFF1A3049),
    border: Color(0xFF24415F),
    accent: Color(0xFF6FC3FF),
    accentDark: Color(0xFF3E8ED6),
    teal: Color(0xFF5FE0D0),
    text: Color(0xFFF0F6FC),
    textMuted: Color(0xFF93A9BF),
    textDim: Color(0xFF64798F),
    warning: Color(0xFFF5B74A),
    danger: Color(0xFFFF6B7A),
    info: Color(0xFF8AC8FF),
    gold: Color(0xFFFFD166),
  );

  static const AppPalette sunset = AppPalette(
    id: 'sunset',
    name: 'Закат',
    description: 'Тёплый янтарь и мягкий графит',
    bg: Color(0xFF140E0C),
    surface: Color(0xFF1D1411),
    surfaceHigh: Color(0xFF2A1C17),
    surfaceHigher: Color(0xFF38261F),
    border: Color(0xFF4A3329),
    accent: Color(0xFFFFA45C),
    accentDark: Color(0xFFD97F3A),
    teal: Color(0xFF66D3C0),
    text: Color(0xFFFDF4EE),
    textMuted: Color(0xFFC2A79B),
    textDim: Color(0xFF8A7268),
    warning: Color(0xFFFFC857),
    danger: Color(0xFFFF6B6B),
    info: Color(0xFF7FB8FF),
    gold: Color(0xFFFFD166),
  );

  static const AppPalette ruby = AppPalette(
    id: 'ruby',
    name: 'Рубин',
    description: 'Тёмное вино и розовый акцент',
    bg: Color(0xFF130A0E),
    surface: Color(0xFF1E1016),
    surfaceHigh: Color(0xFF2B1720),
    surfaceHigher: Color(0xFF3B1F2B),
    border: Color(0xFF552D3B),
    accent: Color(0xFFFF6F8F),
    accentDark: Color(0xFFD94A6B),
    teal: Color(0xFF6FE0C8),
    text: Color(0xFFFDF3F5),
    textMuted: Color(0xFFC4A4AE),
    textDim: Color(0xFF8B6E78),
    warning: Color(0xFFF5B74A),
    danger: Color(0xFFFF5E5E),
    info: Color(0xFF7FB8FF),
    gold: Color(0xFFFFD166),
  );

  static const AppPalette violet = AppPalette(
    id: 'violet',
    name: 'Фиолет',
    description: 'Индиго и лавандовый акцент',
    bg: Color(0xFF0D0B1A),
    surface: Color(0xFF16122B),
    surfaceHigh: Color(0xFF201A3C),
    surfaceHigher: Color(0xFF2C2452),
    border: Color(0xFF3E3570),
    accent: Color(0xFFC49BFF),
    accentDark: Color(0xFF9970E0),
    teal: Color(0xFF6FE0D0),
    text: Color(0xFFF5F2FF),
    textMuted: Color(0xFFABA2CC),
    textDim: Color(0xFF77709B),
    warning: Color(0xFFF5B74A),
    danger: Color(0xFFFF7096),
    info: Color(0xFF7FB8FF),
    gold: Color(0xFFFFD166),
  );

  static const AppPalette graphite = AppPalette(
    id: 'graphite',
    name: 'Графит',
    description: 'Сдержанный стальной и ледяной',
    bg: Color(0xFF0E1013),
    surface: Color(0xFF171A1F),
    surfaceHigh: Color(0xFF21252C),
    surfaceHigher: Color(0xFF2C323B),
    border: Color(0xFF3B434F),
    accent: Color(0xFF9EC5E8),
    accentDark: Color(0xFF6F97BA),
    teal: Color(0xFF6FD3C7),
    text: Color(0xFFF1F4F7),
    textMuted: Color(0xFFA2ACB8),
    textDim: Color(0xFF6E7885),
    warning: Color(0xFFF0B65A),
    danger: Color(0xFFFF7070),
    info: Color(0xFF7FB8FF),
    gold: Color(0xFFFFD166),
  );

  static const List<AppPalette> all = [
    emerald,
    ocean,
    sunset,
    ruby,
    violet,
    graphite,
  ];

  static AppPalette byId(String id) {
    for (final palette in all) {
      if (palette.id == id) return palette;
    }
    return emerald;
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

  static Color get bg => _current.bg;
  static Color get surface => _current.surface;
  static Color get surfaceHigh => _current.surfaceHigh;
  static Color get surfaceHigher => _current.surfaceHigher;
  static Color get border => _current.border;
  static Color get accent => _current.accent;
  static Color get accentDark => _current.accentDark;
  static Color get teal => _current.teal;
  static Color get text => _current.text;
  static Color get textMuted => _current.textMuted;
  static Color get textDim => _current.textDim;
  static Color get warning => _current.warning;
  static Color get danger => _current.danger;
  static Color get info => _current.info;
  static Color get gold => _current.gold;
}

Color colorFromHex(String hex, {Color? fallback}) {
  var value = hex.replaceAll('#', '').trim();
  if (value.length == 6) value = 'FF$value';
  final parsed = int.tryParse(value, radix: 16);
  return parsed == null ? (fallback ?? AppColors.accent) : Color(parsed);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.dark(
    primary: AppColors.accent,
    onPrimary: AppColors.bg,
    secondary: AppColors.teal,
    onSecondary: AppColors.bg,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    error: AppColors.danger,
    onError: Colors.white,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
  );
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.surface,
    dividerColor: AppColors.border,
    splashColor: AppColors.accent.withValues(alpha: 0.10),
    highlightColor: AppColors.accent.withValues(alpha: 0.06),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: TextStyle(color: AppColors.textDim),
      labelStyle: TextStyle(color: AppColors.textMuted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.accent, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.bg,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        side: BorderSide(color: AppColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: AppColors.border),
      labelStyle: TextStyle(color: AppColors.text, fontSize: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.all(AppColors.border),
    ),
  );
}
