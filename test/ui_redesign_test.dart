import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/common/widgets.dart';
import 'package:footballmanager/features/onboarding/onboarding_screen.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {Size size = const Size(390, 844), double textScale = 1.0}) {
  return MaterialApp(
    theme: buildAppTheme(),
    builder: (context, child) => MotionScope(
      controller: MotionController.instance,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: false,
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: child,
  );
}

void main() {
  test('премиальная типографика и шрифты подключены локально', () {
    expect(AppTypography.displayFamily, 'RussoOne');
    expect(AppTypography.bodyFamily, 'Manrope');
    final pubspec = File('${Directory.current.path}/pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('family: RussoOne'));
    expect(pubspec, contains('family: Manrope'));
    for (final asset in [
      'assets/fonts/RussoOne-Regular.ttf',
      'assets/fonts/Manrope-Variable.ttf',
      'assets/fonts/OFL-RussoOne.txt',
      'assets/fonts/OFL-Manrope.txt',
    ]) {
      final file = File('${Directory.current.path}/$asset');
      expect(file.existsSync(), isTrue, reason: asset);
      expect(file.lengthSync(), greaterThan(1000), reason: asset);
    }
  });

  test('токены дают читаемые градиенты во всех 8 темах', () {
    addTearDown(() => AppColors.applyPalette(AppThemes.emerald));
    expect(AppThemes.all, hasLength(8));
    for (final palette in AppThemes.all) {
      AppColors.applyPalette(palette);
      final gradient = AppGradients.hero();
      expect(gradient.colors, isNotEmpty);
      expect(AppGradients.card().colors, hasLength(2));
      expect(AppGradients.accent().colors.length, greaterThanOrEqualTo(2));
      expect(AppShadows.card, isNotEmpty);
      expect(AppTypography.scoreboard.fontFamily, 'RussoOne');
      final theme = buildAppTheme();
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Manrope');
      expect(theme.textTheme.displaySmall?.fontFamily, 'RussoOne');
      expect(theme.pageTransitionsTheme.builders[TargetPlatform.android], isA<AppPageTransitionsBuilder>());
    }
  });

  testWidgets('UI-кит: компоненты рендерятся на телефоне и планшете', (tester) async {
    for (final size in [const Size(360, 640), const Size(800, 1280), const Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_wrap(
        Scaffold(
          body: AppBackground(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  const Panel(child: Text('normal')),
                  const Panel(variant: PanelVariant.hero, child: Text('hero')),
                  const Panel(variant: PanelVariant.accent, child: Text('accent')),
                  const Panel(variant: PanelVariant.flat, child: Text('flat')),
                  const SectionTitle('Заголовок', icon: Icons.star_rounded),
                  const SizedBox(height: 8),
                  GradientButton(label: 'Играть', icon: Icons.play_arrow_rounded, onPressed: () {}),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: const [
                      StatTile(label: 'Матчи', value: '12', icon: Icons.sports_soccer_rounded),
                      GlassChip(label: 'Топ-форма', icon: Icons.trending_up_rounded),
                      MetricPill(label: 'Голы', value: '5'),
                      RatingBadge(value: 85),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const ClubBadge(
                    asset: '',
                    name: 'Arsenal',
                    primary: Color(0xFFEF0107),
                    secondary: Color(0xFFFFFFFF),
                    size: 48,
                    ring: true,
                    glow: true,
                  ),
                  const SizedBox(height: 8),
                  const StadiumIllustration(height: 120),
                  const SizedBox(height: 8),
                  const SizedBox(height: 90, child: OnboardingIllustration(index: 2)),
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      NewsCoverIllustration(category: 'transfer'),
                      SizedBox(width: 8),
                      NewsCoverIllustration(category: 'tactics'),
                      SizedBox(width: 8),
                      NewsCoverIllustration(category: 'finance'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const EmptyState(title: 'Пока пусто', message: 'Данные появятся позже'),
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      SkeletonBox(width: 80, height: 16),
                      SizedBox(width: 8),
                      Expanded(child: SkeletonBox(height: 16)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const StaggeredList(
                    children: [Text('Первый'), Text('Второй'), Text('Третий')],
                  ),
                  Appear(child: const Text('Появление')),
                ],
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('онбординг: 5 слайдов с иллюстрациями и прогрессом без переполнений', (tester) async {
    for (final size in [const Size(360, 640), const Size(784, 384), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_wrap(const OnboardingScreen(), size: size));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.byType(OnboardingIllustration), findsWidgets);
      for (var page = 0; page < 4; page++) {
        await tester.drag(find.byType(PageView), const Offset(-380, 0));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size page $page');
      }
      expect(find.byKey(const ValueKey('onboarding-start')), findsOneWidget);
    }
  });

  testWidgets('уменьшение анимаций доступно глобально через MotionScope', (tester) async {
    final dir = Directory.systemTemp.createTempSync('coach_career_motion_');
    addTearDown(() {
      try {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      } catch (_) {
        // Windows может ещё держать файл после записи.
      }
    });
    const channel = MethodChannel('coachcareer/storage');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getFilesDir') return dir.path;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    addTearDown(MotionController.instance.reset);
    MotionController.instance.reset();
    expect(MotionController.instance.reduceMotion, isFalse);
    await tester.runAsync(() => MotionController.instance.setReduceMotion(true));
    expect(MotionController.instance.reduceMotion, isTrue);
    await tester.runAsync(() async => MotionController.instance.reset());
    expect(MotionController.instance.reduceMotion, isFalse);
  });
}
