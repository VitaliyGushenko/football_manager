import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/news_settings_controller.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/services/save/save_repository.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _readJson(String path) {
  final file = File('${Directory.current.path}/$path');
  return (jsonDecode(file.readAsStringSync()) as Map).cast<String, dynamic>();
}

GameData _loadDatasetFromFiles() {
  final manifest = _readJson('assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson('assets/data/leagues.json'),
    clubsJson: _readJson('assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(files['freeAgents'] as String),
  );
}

class _Harness {
  _Harness(this.base, this.data, this.state, this.repository, this.tempDir);

  final GameData base;
  final GameData data;
  final CareerState state;
  final SaveRepository repository;
  final Directory tempDir;

  void dispose() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  }
}

_Harness _harnessWithUserMatch() {
  final base = _loadDatasetFromFiles();
  final data = base.cloneForCareer();
  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 40,
    careerSeed: 7,
  );
  for (final message in state.inbox) {
    message.isRead = true;
  }
  CareerEngine.advanceToNextUserMatch(data, state);
  final tempDir = Directory.systemTemp.createTempSync('coach_career_news_');
  final repository = SaveRepository(directoryOverride: tempDir, data: base);
  return _Harness(base, data, state, repository, tempDir);
}

Future<void> _pumpHub(WidgetTester tester, _Harness h) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(h.dispose);
  await tester.pumpWidget(MaterialApp(
    theme: buildAppTheme(),
    home: HubScreen(
      data: h.data,
      baseData: h.base,
      initialCareer: h.state,
      repository: h.repository,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('главная новость в хабе открывает статью, другие взгляды и ленту с фильтрами', (tester) async {
    final h = _harnessWithUserMatch();
    final main = NewsEngine.frontPageArticle(h.state.newsFeed)!;
    final story = h.state.newsFeed.where((a) => a.storyId == main.storyId).toList();
    expect(story.length, greaterThanOrEqualTo(3));
    final other = story.firstWhere((a) => a.id != main.id);
    final mainOutlet = NewsOutlets.resolve(main.outletId).name;
    await _pumpHub(tester, h);

    expect(find.text('ГЛАВНАЯ НОВОСТЬ'), findsOneWidget);
    expect(find.text('Все новости'), findsOneWidget);
    expect(find.text(main.headline), findsOneWidget);
    expect(main.isRead, isFalse);

    // Карточка в главном меню карьеры открывает раздел сразу на этой статье.
    await _tapVisible(tester, find.text(main.headline));
    expect(find.text('НОВОСТИ'), findsOneWidget);
    expect(find.text(main.headline), findsOneWidget);
    expect(find.text(mainOutlet), findsOneWidget);
    expect(find.textContaining('ДРУГИЕ ВЗГЛЯДЫ НА СОБЫТИЕ'), findsOneWidget);
    expect(main.isRead, isTrue);
    expect(tester.takeException(), isNull);

    // Переход к другому взгляду на то же событие.
    await _tapVisible(tester, find.text(other.headline));
    expect(other.isRead, isTrue);
    expect(find.text(NewsOutlets.resolve(other.outletId).name), findsOneWidget);
    expect(find.text(other.headline), findsOneWidget);

    // Возврат к списку новостей и фильтры рубрик.
    await tester.tap(find.byTooltip('К списку новостей'));
    await tester.pumpAndSettle();
    expect(find.text('ГЛАВНОЕ'), findsOneWidget);
    expect(find.text('Матчи'), findsOneWidget);
    expect(find.text('Турниры'), findsOneWidget);
    expect(find.text('Обзоры'), findsOneWidget);
    expect(find.text('Трансферы'), findsOneWidget);
    await tester.tap(find.text('Матчи'));
    await tester.pumpAndSettle();
    expect(find.text(main.headline), findsWidgets);
    final forecast = h.state.newsFeed.where((a) => a.category == 'forecast' || a.category == 'title_race').toList();
    if (forecast.isNotEmpty) {
      await tester.tap(find.text('Турниры'));
      await tester.pumpAndSettle();
      expect(find.text(forecast.first.headline), findsWidgets);
    }
    final roundup = h.state.newsFeed.where((a) => a.category == 'roundup').toList();
    if (roundup.isNotEmpty) {
      await tester.tap(find.text('Обзоры'));
      await tester.pumpAndSettle();
      expect(find.text(roundup.first.headline), findsWidgets);
    }
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('ГЛАВНАЯ НОВОСТЬ'), findsOneWidget);
    expect(h.state.newsFeed.firstWhere((a) => a.id == main.id).isRead, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('кнопка «Все новости» открывает ленту с передовицей и датами', (tester) async {
    final h = _harnessWithUserMatch();
    await _pumpHub(tester, h);
    await _tapVisible(tester, find.text('Все новости'));
    expect(find.text('ГЛАВНОЕ'), findsOneWidget);
    expect(find.text('Все'), findsOneWidget);
    expect(find.textContaining('Ещё '), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('настройки контента скрывают слухи и мелкие трансферы, статья показывает мнения экспертов', (tester) async {
    NewsSettingsController.instance.reset();
    addTearDown(NewsSettingsController.instance.reset);
    final h = _harnessWithUserMatch();
    final strongClub = h.data.clubs.firstWhere((club) => club.reputation >= 90);
    final weakClub = h.data.clubs.firstWhere((club) => club.reputation < 55);
    h.state.addArticle(
      category: 'transfer',
      headline: 'Тестовый слух о переходе',
      body: 'Тело слуха',
      isRumor: true,
      transferFeeEur: 30000000,
      relatedClubIds: [h.state.clubId, strongClub.id],
      date: h.state.date,
    );
    h.state.addArticle(
      category: 'transfer',
      headline: 'Тестовый мелкий трансфер',
      body: 'Тело мелкого трансфера',
      transferFeeEur: 1000000,
      relatedClubIds: ['club:eng_chelsea', strongClub.id],
      date: h.state.date,
    );
    h.state.addArticle(
      category: 'transfer',
      headline: 'Тестовый крупный трансфер',
      lead: 'Лид крупного трансфера.',
      body: 'Основной текст новости о трансфере.',
      transferFeeEur: 30000000,
      relatedClubIds: ['club:eng_chelsea', strongClub.id],
      opinions: const [
        NewsOpinion(
          author: 'Иван Экспертов',
          role: 'скаут',
          verdict: 'strengthen',
          quote: 'Клуб точно усилится.',
        ),
      ],
      date: h.state.date,
    );
    h.state.addArticle(
      category: 'match',
      headline: 'Тестовый матч слабых клубов',
      body: 'Тело матча',
      relatedClubIds: [weakClub.id],
      date: h.state.date,
    );
    NewsSettingsController.instance.update(const NewsPreferences(
      showRumors: false,
      minTransferFeeEur: 10000000,
      strongClubsOnly: true,
    ));
    await _pumpHub(tester, h);
    await _tapVisible(tester, find.text('Все новости'));
    expect(find.text('Тестовый крупный трансфер'), findsWidgets);
    expect(find.text('Тестовый слух о переходе'), findsNothing);
    expect(find.text('Тестовый мелкий трансфер'), findsNothing);
    expect(find.text('Тестовый матч слабых клубов'), findsNothing);

    await _tapVisible(tester, find.text('Тестовый крупный трансфер').first);
    expect(find.text('Мнения экспертов'), findsOneWidget);
    expect(find.text('Иван Экспертов'), findsOneWidget);
    expect(find.text('Усилит'), findsOneWidget);
    expect(find.textContaining('Клуб точно усилится.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('news-settings-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-news-rumors-toggle')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('фильтр «Пресса» показывает материалы о пресс-конференции тренера', (tester) async {
    final h = _harnessWithUserMatch();
    final fixture = CareerEngine.nextUserFixture(h.data, h.state)!;
    final conference = PressConference.beforeMatch(h.data, h.state, fixture);
    final record = PressConference.complete(h.state, conference, [
      PressResponseRecord.fromAnswer(conference.questions.first, conference.questions.first.answers.first),
    ]);
    PressNewsEngine.processPending(h.data, h.state, date: parseIsoDate(fixture.date));
    final press = h.state.newsFeed.where((a) => a.storyId == 'story:${record.id}').toList();
    expect(press, isNotEmpty);

    await _pumpHub(tester, h);
    await _tapVisible(tester, find.text('Все новости'));
    await _tapVisible(tester, find.text('Пресса'));
    expect(find.text(press.first.headline), findsWidgets);
    expect(find.text('ПРЕССА'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('статья показывает продолжение сюжета, включая вытесненные из ленты материалы', (tester) async {
    final h = _harnessWithUserMatch();
    final first = h.state.addArticle(
      category: 'transfer',
      headline: 'Первая часть сюжета',
      body: 'Тело первой части.',
      outletId: 'football_herald',
      storyId: 'story:thread:1',
      threadId: 'thread:test',
      date: h.state.date,
    );
    final second = h.state.addArticle(
      category: 'transfer',
      headline: 'Вторая часть сюжета',
      body: 'Тело второй части.',
      outletId: 'match_center',
      storyId: 'story:thread:2',
      threadId: 'thread:test',
      date: h.state.date,
    );
    h.state.mediaMemory.rememberThreadArticle(
      threadId: 'thread:test',
      articleId: 'news:archived',
      headline: 'Архивный материал сюжета',
      date: '2025-07-01',
      outletId: 'football_herald',
      category: 'media',
    );
    await _pumpHub(tester, h);
    await _tapVisible(tester, find.text('Все новости'));
    await _tapVisible(tester, find.text(second.headline).first);
    expect(find.text('ПРОДОЛЖЕНИЕ СЮЖЕТА'), findsOneWidget);
    expect(find.byKey(ValueKey('news-thread-${first.id}')), findsOneWidget);
    expect(find.byKey(const ValueKey('news-thread-news:archived')), findsOneWidget);
    expect(find.text('Архивный материал сюжета'), findsOneWidget);

    await _tapVisible(tester, find.byKey(ValueKey('news-thread-${first.id}')));
    expect(find.text(first.headline), findsWidgets);
    expect(find.byKey(ValueKey('news-thread-${second.id}')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
