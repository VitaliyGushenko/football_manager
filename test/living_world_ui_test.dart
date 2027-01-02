import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/motion.dart';
import 'package:footballmanager/features/journal/career_film_screen.dart';
import 'package:footballmanager/features/story/cutscene_catalog.dart';
import 'package:footballmanager/services/meta/almanac_store.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('эпоха альманаха сериализуется и оценивается', () {
    const era = AlmanacEra(
      key: '123:Тренер',
      coachName: 'Тренер',
      nationality: 'Россия',
      clubName: 'Арсенал',
      scenarioId: 'classic',
      season: '2027/28',
      seasons: 3,
      trophies: 2,
      score: 80,
      seed: 123,
      savedAt: '2027-07-01T10:00:00.000',
      highlights: ['Премьер-лига: золото!. Arsenal выигрывает титул.'],
    );
    final restored = AlmanacEra.fromJson(era.toJson());
    expect(restored.key, era.key);
    expect(restored.coachName, 'Тренер');
    expect(restored.clubName, 'Арсенал');
    expect(restored.seasons, 3);
    expect(restored.trophies, 2);
    expect(restored.score, 80);
    expect(restored.highlights, hasLength(1));
    expect(restored.gradeLabel, 'A');
    const low = AlmanacEra(
      key: 'k',
      coachName: 'c',
      nationality: 'n',
      clubName: 'club',
      scenarioId: 'classic',
      season: '2025/26',
      seasons: 0,
      trophies: 0,
      score: 2,
      seed: 1,
      savedAt: '',
    );
    expect(low.gradeLabel, 'D');
  });

  test('фильм эпохи строится из ключевых моментов и содержит итоги', () {
    final script = buildAlmanacFilmScript(
      coachName: 'Иван Тренеров',
      clubName: 'Арсенал',
      highlights: const [
        'Премьер-лига: золото!. Arsenal выигрывает титул в сезоне 2025/26.',
        'Рекордный трансфер. Клуб подписал звезду.',
        'Кубок: золото!. Вторая победа за сезон.',
        'Четвёртый момент',
        'Пятый момент',
        'Шестой момент',
        'Седьмой момент не должен попасть в фильм',
      ],
      seasons: 3,
      trophies: 4,
    );
    expect(script.sceneId, 'career_film');
    // Интро + до 6 глав + финал.
    expect(script.shots.length, 8);
    expect(script.totalDuration.inSeconds, greaterThan(5));
    final captions = script.shots.map((shot) => shot.caption).toList();
    expect(captions, isNot(contains('Седьмой момент не должен попасть в фильм')));
  });

  testWidgets('экран фильма карьеры показывает афишу при reduceMotion и закрывается', (tester) async {
    final controller = MotionController.instance;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      home: MotionScope(
        controller: controller,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('open-film'),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MediaQuery(
                        data: const MediaQueryData(disableAnimations: true, size: Size(390, 844)),
                        child: const CareerFilmScreen(
                          coachName: 'Иван Тренеров',
                          clubName: 'Арсенал',
                          highlights: ['Премьер-лига: золото!. Arsenal выигрывает титул.'],
                          seasons: 2,
                          trophies: 1,
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('film'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('open-film')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('career-film-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('cutscene-continue')), findsOneWidget);
    expect(find.textContaining('Наследие: Иван Тренеров'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cutscene-continue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('career-film-screen')), findsNothing);
    expect(find.byKey(const ValueKey('open-film')), findsOneWidget);
  });
}
