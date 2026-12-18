import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'theme_controller.dart';

/// Диалог выбора темы оформления: тёмные, светлые и необычные схемы.
/// Выбор применяется сразу ко всему приложению и сохраняется для следующих запусков.
Future<void> showThemePickerDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const ThemePickerDialog(),
  );
}

class ThemePickerDialog extends StatefulWidget {
  const ThemePickerDialog({super.key});

  @override
  State<ThemePickerDialog> createState() => _ThemePickerDialogState();
}

class _ThemePickerDialogState extends State<ThemePickerDialog> {
  @override
  void initState() {
    super.initState();
    AppThemeController.instance.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    AppThemeController.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 520),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.palette_outlined, size: 18, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Тема оформления',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.text),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('theme-picker-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Закрыть',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Тёмные, светлые и необычные схемы — выбор применится сразу и сохранится.',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.25),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  key: const ValueKey('theme-picker-scroll'),
                  padding: EdgeInsets.zero,
                  child: ThemePickerGrid(compact: compact),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Сетка всех доступных тем, сгруппированных по настроению.
/// Используется в диалоге и на экране настроек.
class ThemePickerGrid extends StatelessWidget {
  const ThemePickerGrid({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final current = AppThemeController.instance.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var g = 0; g < AppThemeMood.values.length; g++) ...[
          if (g > 0) const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final mood = AppThemeMood.values[g];
              final themes = AppThemes.byMood(mood);
              if (themes.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    mood.label.toUpperCase(),
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.7,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: compact ? 1 : 2,
                      mainAxisExtent: 70,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: themes.length,
                    itemBuilder: (context, index) {
                      final palette = themes[index];
                      return ThemeOptionCard(
                        palette: palette,
                        selected: palette.id == current.id,
                        onTap: () => unawaited(AppThemeController.instance.select(palette.id)),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class ThemeOptionCard extends StatelessWidget {
  const ThemeOptionCard({
    super.key,
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.surfaceHigher : AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: ValueKey('theme-option-${palette.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              _ThemeSwatch(palette: palette),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      palette.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      palette.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                palette.isLight ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                size: 16,
                color: selected ? AppColors.accent : AppColors.textDim,
              ),
              const SizedBox(width: 4),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 18,
                color: selected ? AppColors.accent : AppColors.textDim,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: palette.accent,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.surfaceHigh,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.teal,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
