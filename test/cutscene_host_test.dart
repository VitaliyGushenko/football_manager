import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/ui/cutscene/cutscene_host.dart';
import 'package:footballmanager/app/ui/cutscene/cutscene_script.dart';
import 'package:footballmanager/app/ui/cutscene/cutscene_settings.dart';
import 'package:footballmanager/features/story/cutscene_catalog.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

CutsceneScript _testScript() => CutsceneScript(
      sceneId: 'test',
      title: 'Тестовая сцена',
      shots: [
        CutsceneShot(
          duration: const Duration(milliseconds: 300),
          builder: (context, frame) => ColoredBox(
            color: const Color(0xFF102030),
            child: Center(child: Text('Шот 1 · ${frame.local.toStringAsFixed(2)}')),
          ),
          caption: 'Шот 1',
        ),
        CutsceneShot(
          duration: const Duration(milliseconds: 300),
          builder: (context, frame) => const ColoredBox(
            color: Color(0xFF302010),
            child: Center(child: Text('Шот 2')),
          ),
          caption: 'Шот 2',
        ),
      ],
    );

CutsceneCue _cue({String sceneId = 'signing_presentation', Map<String, String> params = const {}}) => CutsceneCue(
      id: 'cue:test',
      sceneId: sceneId,
      params: params,
      priority: 2,
      source: 'test',
      createdAt: '2025-09-01',
    );

Widget _hostApp({
  required Future<void> Function(BuildContext context) onOpen,
}) {
  return MaterialApp(
    theme: buildTestTheme(),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            key: const ValueKey('open-cutscene'),
            onPressed: () => onOpen(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('кат-сцена проигрывает шоты по таймеру и закрывается сама', (tester) async {
    var completed = false;
    await tester.pumpWidget(_hostApp(onOpen: (context) async {
      await showCutscene(context, cue: _cue(), script: _testScript(), reduceMotion: false, playAudio: false);
      completed = true;
    }));
    await tester.tap(find.byKey(const ValueKey('open-cutscene')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('cutscene-shot-test-0')), findsOneWidget);
    expect(find.textContaining('Шот 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('cutscene-skip')), findsOneWidget);
    expect(completed, isFalse);

    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('cutscene-shot-test-1')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(find.byKey(const ValueKey('cutscene-shot-test-1')), findsNothing);
  });

  testWidgets('тап переключает шот, «Пропустить» сразу закрывает сцену', (tester) async {
    var completed = false;
    await tester.pumpWidget(_hostApp(onOpen: (context) async {
      await showCutscene(context, cue: _cue(), script: _testScript(), reduceMotion: false, playAudio: false);
      completed = true;
    }));
    await tester.tap(find.byKey(const ValueKey('open-cutscene')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    // Тап в любом месте — следующий шот.
    await tester.tap(find.byKey(const ValueKey('cutscene-tap-area')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byKey(const ValueKey('cutscene-shot-test-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cutscene-skip')));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(find.byKey(const ValueKey('cutscene-tap-area')), findsNothing);
  });

  testWidgets('reduceMotion показывает статичную афишу с кнопкой «Продолжить»', (tester) async {
    var completed = false;
    await tester.pumpWidget(_hostApp(onOpen: (context) async {
      await showCutscene(context, cue: _cue(), script: _testScript(), reduceMotion: true, playAudio: false);
      completed = true;
    }));
    await tester.tap(find.byKey(const ValueKey('open-cutscene')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('cutscene-shot-test-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('cutscene-skip')), findsNothing);
    expect(find.byKey(const ValueKey('cutscene-continue')), findsOneWidget);
    // Афиша статична: время идёт, сцена не закрывается сама.
    await tester.pump(const Duration(seconds: 2));
    expect(completed, isFalse);
    await tester.tap(find.byKey(const ValueKey('cutscene-continue')));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
  });

  testWidgets('неизвестный sceneId показывает универсальную афишу без падения', (tester) async {
    final cue = _cue(sceneId: 'unknown_scene', params: const {'title': 'Событие из будущего'});
    final script = buildCutsceneScript(cue);
    expect(script.shots, isNotEmpty);
    await tester.pumpWidget(MaterialApp(
      theme: buildTestTheme(),
      home: CutsceneHost(cue: cue, script: script, reduceMotion: true, playAudio: false),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('Событие из будущего'), findsWidgets);
  });

  testWidgets('все сцены каталога строятся и рисуются на телефоне и в ландшафте', (tester) async {
    const sceneIds = [
      'signing_presentation',
      'trophy_lift',
      'award_gala',
      'board_ultimatum',
      'season_kickoff',
      'matchday_tunnel',
      'injury_comeback',
      'veteran_farewell',
      'academy_debut',
      'deadline_finale',
      'player_debut',
      'career_film',
      'takeover_unveiled',
      'stadium_opening',
      'promotion_parade',
      'derby_tifo',
    ];
    final cue = _cue(sceneId: 'signing_presentation', params: const {
      'clubName': 'Арсенал',
      'playerName': 'Иван Петров',
      'opponentName': 'Тоттенхэм',
      'competitionName': 'Премьер-лига',
      'season': '2025/26',
      'fee': '€12.5M',
      'years': '4',
      'number': '9',
      'position': 'ST',
      'overall': '82',
    });
    for (final size in const [Size(360, 640), Size(784, 384), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      for (final sceneId in sceneIds) {
        final sceneCue = CutsceneCue(
          id: cue.id,
          sceneId: sceneId,
          params: cue.params,
          priority: 2,
          source: 'test',
          createdAt: cue.createdAt,
        );
        final script = buildCutsceneScript(sceneCue);
        expect(script.shots, isNotEmpty, reason: sceneId);
        // Проигрываем каждый шот в статичном режиме (local = 1) — проверка вёрстки.
        for (var i = 0; i < script.shots.length; i++) {
          final shot = script.shots[i];
          final frame = CutsceneFrame(cue: sceneCue, local: 1, shotIndex: i, shotCount: script.shots.length);
          await tester.pumpWidget(MaterialApp(
            theme: buildTestTheme(),
            home: Scaffold(
              backgroundColor: Colors.black,
              body: Builder(builder: (context) => shot.builder(context, frame)),
            ),
          ));
          await tester.pump(const Duration(milliseconds: 30));
          expect(tester.takeException(), isNull, reason: '$sceneId shot $i at $size');
        }
      }
    }
  });

  testWidgets('настройка кат-сцен: режимы Ключевые / Все / Выключить', (tester) async {
    // Проверяем чистую логику фильтра приоритетов без файловой системы.
    final controller = CutsceneSettingsController.instance;
    final previous = controller.mode;
    addTearDown(() => controller.reset());
    expect(previous, isNotNull);
    controller.reset();
    expect(controller.allowsPriority(1), isFalse);
    expect(controller.allowsPriority(2), isTrue);
    expect(controller.allowsPriority(3), isTrue);
    expect(CutsceneSettingsController.modeFromString('all').name, 'all');
    expect(CutsceneSettingsController.modeFromString('off').name, 'off');
    expect(CutsceneSettingsController.modeFromString('unknown').name, 'key');
  });
}

/// Минимальная тема для виджет-тестов (без загрузки шрифтов).
ThemeData buildTestTheme() => ThemeData.dark(useMaterial3: true);
