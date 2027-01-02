import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/app.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/hub/hub_screen.dart';
import 'package:footballmanager/services/data/dataset_loader.dart';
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

Future<void> _openClub(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Клуб'));
  await tester.pumpAndSettle();
}

Future<void> _openClubTab(WidgetTester tester, int index) async {
  await _openClub(tester);
  final tab = find.byKey(ValueKey('club-tab-$index'));
  await tester.ensureVisible(tab);
  await tester.pumpAndSettle();
  await tester.tap(tab);
  await tester.pumpAndSettle();
}

Future<void> _closeClub(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Назад'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('DatasetLoader читает реальные ассеты приложения', (tester) async {
    final data = await tester.runAsync(() => DatasetLoader.load());
    expect(data, isNotNull);
    expect(data!.leagues.length, 13);
    expect(data.clubs.length, 236);
    expect(data.playersOfClub('club:eng_arsenal').length, inInclusiveRange(25, 30));
  });

  testWidgets('новая карьера: выбор клуба → хаб → матч → состав', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_test_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    await tester.pumpWidget(CoachCareerApp(loader: () async => data, repository: repository));
    await tester.pumpAndSettle();

    // Главное меню загрузилось.
    expect(find.byKey(const ValueKey('main-menu-screen')), findsOneWidget);
    expect(find.text('COACH CAREER'), findsWidgets);
    expect(find.byKey(const ValueKey('main-menu-new-game')), findsOneWidget);
    expect(find.byKey(const ValueKey('main-menu-load')), findsOneWidget);
    expect(find.byKey(const ValueKey('main-menu-settings')), findsOneWidget);

    // Новая игра: выбор режима → тренер → глобус → Англия → АПЛ → клуб.
    await tester.tap(find.byKey(const ValueKey('main-menu-new-game')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('new-game-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('new-game-mode-coach')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('new-game-mode-coach')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('globe-country-ENG')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('globe-country-ENG')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('new-game-selected-country')), findsOneWidget);
    expect(find.byKey(const ValueKey('globe-league-league:eng_premier')), findsOneWidget);
    expect(find.byKey(const ValueKey('globe-league-league:eng_championship')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('globe-league-league:eng_premier')));
    await tester.pumpAndSettle();

    // Экран выбора клуба загрузился с реальными данными.
    expect(find.text('COACH CAREER'), findsWidgets);
    expect(find.text('Начать карьеру'), findsNothing);

    // Выбираем первый клуб АПЛ в списке (сортировка по репутации).
    final clubRow = find.text('Manchester City');
    expect(clubRow, findsWidgets);
    await tester.tap(clubRow.first);
    await tester.pumpAndSettle();

    expect(find.text('Начать карьеру'), findsOneWidget);
    expect(find.textContaining('ЛУЧШИЕ ИГРОКИ'), findsOneWidget);

    // Создаём карьеру и попадаем в хаб.
    await tester.tap(find.text('Начать карьеру'));
    await tester.pumpAndSettle();

    expect(find.text('Manchester City'), findsWidgets);
    expect(find.textContaining('ТУРНИРНАЯ ТАБЛИЦА'), findsOneWidget);
    expect(find.text('Играть'), findsOneWidget);
    expect(find.textContaining('сыграно 0 из 380'), findsOneWidget);
    expect(find.text('01.07.2025'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Входящие и новости разделены: письмо совета — во входящих, приветствие — в новостях.
    await tester.tap(find.byTooltip('Входящие'));
    await tester.pumpAndSettle();
    expect(find.text('Совет директоров: цель на сезон'), findsOneWidget);
    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pumpAndSettle();
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Шапка хаба упрощена: вместо десятка кнопок — «Клуб», «Турниры»,
    // «Сохранения» и «Входящие».
    expect(find.byTooltip('Клуб'), findsOneWidget);
    expect(find.byTooltip('Турниры'), findsOneWidget);
    expect(find.byTooltip('Состав'), findsNothing);
    expect(find.byTooltip('Тактика'), findsNothing);

    // Тактика: состав, установки, сохранение внутри центра клуба.
    await _openClubTab(tester, 1);
    expect(find.textContaining('СТАРТОВЫЙ СОСТАВ'), findsOneWidget);
    expect(find.textContaining('СКАМЕЙКА'), findsOneWidget);
    await tester.tap(find.text('Установки'));
    await tester.pumpAndSettle();
    expect(find.text('МЕНТАЛЬНОСТЬ'), findsOneWidget);
    expect(find.text('ПРЕССИНГ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Тактика сохранена.'), findsOneWidget);
    await _closeClub(tester);
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Переходим в состав через вкладку клуба.
    await _openClub(tester);
    expect(find.text('Manchester City'), findsWidgets);
    expect(find.text('Rodri'), findsWidgets);
    expect(find.text('E. Haaland'), findsWidgets);
    // В карточке игрока есть игровое время и средний оценочный рейтинг.
    expect(find.textContaining('Минуты'), findsWidgets);
    expect(find.textContaining('Ср. рейтинг'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Разговор с игроком и продление контракта.
    await tester.ensureVisible(find.text('Действия'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Действия'));
    await tester.pumpAndSettle();
    expect(find.text('РАЗГОВОР'), findsOneWidget);
    expect(find.text('КОНТРАКТ'), findsOneWidget);
    await tester.ensureVisible(find.text('Поддержать'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Поддержать'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Обсудить продление'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Обсудить продление'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Продление контракта'), findsOneWidget);
    await tester.ensureVisible(find.text('Предложить контракт'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Предложить контракт'));
    await tester.pumpAndSettle();
    expect(find.textContaining('согласен'), findsWidgets);
    await tester.ensureVisible(find.text('Готово'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.text('РАЗГОВОР'), findsOneWidget);
    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Фильтр вратарей показывает вратарские атрибуты в карточке.
    await tester.tap(find.text('Вратари'));
    await tester.pumpAndSettle();
    expect(find.text('Реакция'), findsOneWidget);
    expect(find.text('ВРАТАРСКИЕ НАВЫКИ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Назад в хаб.
    await _closeClub(tester);
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Трансферы: рынок, подписание свободного агента, listing игрока и история.
    await _openClubTab(tester, 5);
    expect(find.text('Трансферы'), findsWidgets);
    expect(find.text('Рынок'), findsOneWidget);
    expect(find.text('Мои игроки'), findsOneWidget);
    expect(find.text('Предложения'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'История'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Свободные'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Свободные'));
    await tester.pumpAndSettle();
    // Часть свободных агентов могла быть подписана ИИ за прошедшие дни,
    // поэтому выбираем первого реально доступного свободного агента в списке.
    expect(find.text('Свободный'), findsWidgets);
    await tester.ensureVisible(find.text('Свободный').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Свободный').first);
    await tester.pumpAndSettle();
    expect(find.text('Подписать'), findsOneWidget);
    await tester.ensureVisible(find.text('Подписать'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подписать'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Свободный агент ·'), findsOneWidget);
    await tester.ensureVisible(find.text('Подписать контракт'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Подписать контракт'));
    await tester.pumpAndSettle();
    if (find.textContaining('игрок Manchester City').evaluate().isEmpty) {
      // Игрок мог запросить повышенную зарплату из-за конкуренции — принимаем контрпредложение.
      await tester.ensureVisible(find.text('Подписать контракт'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Подписать контракт'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('игрок Manchester City'), findsWidgets);
    await tester.ensureVisible(find.text('Готово'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(ChoiceChip, 'История'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Свободный агент'), findsWidgets);
    expect(find.text('Арсенал'), findsNothing);
    expect(tester.takeException(), isNull);

    // Даём снекбару о подписании закрыться, чтобы он не перекрывал список.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Мои игроки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rodri').first);
    await tester.pumpAndSettle();
    expect(find.text('Выставить на трансфер'), findsOneWidget);
    await tester.ensureVisible(find.text('Выставить на трансфер'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выставить на трансфер'));
    await tester.pumpAndSettle();
    expect(find.text('Снять с трансфера'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _closeClub(tester);
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Финансы: бюджеты и леджер операций.
    await _openClubTab(tester, 7);
    expect(find.text('Финансы'), findsWidgets);
    expect(find.text('БЮДЖЕТЫ'), findsOneWidget);
    expect(find.textContaining('ЛЕДЖЕР ОПЕРАЦИЙ'), findsOneWidget);
    expect(find.textContaining('БАЛАНС КЛУБА'), findsOneWidget);
    expect(find.textContaining('ТРАНСФЕРНЫЙ БЮДЖЕТ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _closeClub(tester);
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Совет директоров: цель сезона, доверие и финансы.
    await _openClubTab(tester, 8);
    expect(find.text('ЦЕЛЬ СЕЗОНА'), findsOneWidget);
    expect(find.textContaining('ДОВЕРИЕ СОВЕТА'), findsOneWidget);
    expect(find.textContaining('ФИНАНСЫ И ДОВЕРИЕ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _closeClub(tester);
    expect(find.text('Играть'), findsOneWidget);

    // Кубок и еврокубки доступны из «Турниров»: сетка турнира.
    await tester.tap(find.byTooltip('Турниры'));
    await tester.pumpAndSettle();
    final cupTile = find.byKey(const ValueKey('world-competition-cup:eng_fa'));
    expect(cupTile, findsOneWidget);
    await tester.ensureVisible(cupTile);
    await tester.pumpAndSettle();
    await tester.tap(cupTile);
    await tester.pumpAndSettle();
    expect(find.textContaining('СЕТКА КУБКА'), findsOneWidget);
    expect(find.byKey(const ValueKey('tournament-bracket')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('Играть'), findsOneWidget);

    // Тренировки: выбор фокуса, индивидуальные программы, академия и скауты.
    await _openClubTab(tester, 2);
    expect(find.text('ФОКУС ТРЕНИРОВОК'), findsOneWidget);
    expect(find.text('ИНТЕНСИВНОСТЬ'), findsOneWidget);
    expect(find.textContaining('ПРОГРЕСС ИГРОКОВ'), findsOneWidget);
    await tester.ensureVisible(find.text('Атака'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Атака'));
    await tester.pumpAndSettle();

    // Академия: индивидуальная программа для молодого игрока.
    await tester.tap(find.text('Академия'));
    await tester.pumpAndSettle();
    expect(find.text('АКАДЕМИЯ И МОЛОДЁЖЬ'), findsOneWidget);
    expect(find.textContaining('МОЛОДЁЖЬ ·'), findsOneWidget);
    final academyPlayer = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('training-player-'),
    );
    expect(academyPlayer, findsWidgets);
    await tester.tap(academyPlayer.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Индивидуальная программа ·'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('program-attack')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Индивидуально: Атака'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Скауты: отчёт с целями под потребности клуба.
    await tester.tap(find.text('Скауты'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ОТЧЁТ СКАУТОВ'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Тренировки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Тренировки сохранены'), findsOneWidget);
    await _closeClub(tester);
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('обновления доступны только из настроек', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_about_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    await tester.pumpWidget(CoachCareerApp(loader: () async => data, repository: repository));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Обучение, справка и «Об игре» доступны из главного меню,
    // а обновления по-прежнему только в настройках.
    expect(find.byKey(const ValueKey('main-menu-onboarding')), findsOneWidget);
    expect(find.byKey(const ValueKey('main-menu-help')), findsOneWidget);
    expect(find.byKey(const ValueKey('main-menu-about')), findsOneWidget);
    expect(find.text('Об игре и обновления'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('main-menu-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-screen')), findsOneWidget);
    final checkUpdates = find.byKey(const ValueKey('settings-check-updates'));
    expect(checkUpdates, findsOneWidget);
    await tester.ensureVisible(checkUpdates);
    await tester.pumpAndSettle();
    expect(find.text('Проверить обновления'), findsOneWidget);
    expect(find.text('GitHub Releases'), findsOneWidget);
    expect(find.textContaining('версия'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('settings-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('main-menu-screen')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('предложения клубов в хабе: отклонение и переход в новый клуб', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 11,
    );
    state.jobOffers.addAll(JobOfferEngine.generateOffers(data, state, afterDismissal: false));
    expect(state.jobOffers.length, greaterThanOrEqualTo(2));
    final tempDir = Directory.systemTemp.createTempSync('coach_career_offers_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(data: data, baseData: base, initialCareer: state, repository: repository),
    ));
    await tester.pumpAndSettle();
    expect(find.text('ПРЕДЛОЖЕНИЯ КЛУБОВ'), findsOneWidget);
    expect(find.byTooltip('Отклонить'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Отклоняем первое предложение — остаётся на месте.
    final offersBefore = state.jobOffers.length;
    await tester.tap(find.byTooltip('Отклонить').first);
    await tester.pumpAndSettle();
    expect(state.jobOffers.length, offersBefore - 1);
    expect(state.clubId, 'club:eng_arsenal');
    expect(tester.takeException(), isNull);

    // Принимаем оставшееся предложение (через подтверждение) — переходим в новый клуб.
    final offer = state.jobOffers.first;
    final newClub = data.clubById(offer.clubId)!;
    final acceptButton = find.byWidgetPredicate(
      (w) => w is Tooltip && (w.message ?? '').startsWith('Возглавить '),
    );
    expect(acceptButton, findsWidgets);
    await tester.tap(acceptButton.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Возглавить ${newClub.name}?'), findsOneWidget);
    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();
    expect(state.clubId, newClub.id);
    expect(state.jobOffers, isEmpty);
    expect(state.boardConfidence, 60);
    expect(find.text('Играть'), findsOneWidget);
    expect(find.text(newClub.name), findsWidgets);
    expect(find.textContaining('ТУРНИРНАЯ ТАБЛИЦА'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('после увольнения: выбор нового клуба или завершение карьеры', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 12,
    );
    state.clubId = '';
    state.careerOverReason = 'Цель сезона не выполнена: итоговое 12-е место.';
    state.boardConfidence = 0;
    state.objectiveText = '';
    state.ledger.clear();
    state.jobOffers.addAll(JobOfferEngine.generateOffers(data, state, afterDismissal: true, fromClubId: 'club:eng_arsenal'));
    expect(state.jobOffers, isNotEmpty);
    final offer = state.jobOffers.first;
    final newClub = data.clubById(offer.clubId)!;
    final tempDir = Directory.systemTemp.createTempSync('coach_career_unemployed_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(data: data, baseData: base, initialCareer: state, repository: repository),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Вы уволены'), findsOneWidget);
    expect(find.textContaining('ПРЕДЛОЖЕНИЯ КЛУБОВ'), findsOneWidget);
    expect(find.text('Завершить карьеру'), findsOneWidget);
    expect(find.text('Возглавить'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Возглавить').first);
    await tester.pumpAndSettle();
    expect(state.clubId, newClub.id);
    expect(find.text('Вы уволены'), findsNothing);
    expect(find.text('Играть'), findsOneWidget);
    expect(find.text(newClub.name), findsWidgets);
    expect(tester.takeException(), isNull);

    // Отдельная карьера: увольнение и отказ от всех предложений завершают карьеру.
    final data2 = base.cloneForCareer();
    final state2 = CareerState.create(
      data: data2,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 13,
    );
    state2.clubId = '';
    state2.careerOverReason = 'Совет директоров расторг контракт.';
    state2.jobOffers.addAll(JobOfferEngine.generateOffers(data2, state2, afterDismissal: true, fromClubId: 'club:eng_arsenal'));
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(
        key: const ValueKey('unemployed2'),
        data: data2,
        baseData: base,
        initialCareer: state2,
        repository: repository,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завершить карьеру'));
    await tester.pumpAndSettle();
    expect(find.text('Завершить карьеру?'), findsOneWidget);
    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();
    expect(state2.careerOver, isTrue);
    expect(find.text('Карьера завершена'), findsOneWidget);
    expect(find.text('В главное меню'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('матчевый день: пресса, установка, живой матч, отчёт и возврат в хаб', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 31,
    );
    CareerEngine.advanceToKickoff(data, state);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final tempDir = Directory.systemTemp.createTempSync('coach_career_matchflow_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(data: data, baseData: base, initialCareer: state, repository: repository),
    ));
    await tester.pumpAndSettle();
    expect(find.text('К матчу'), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-press-conference')), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-simulate-match')), findsOneWidget);

    // Пресс-конференция перед матчем — только по кнопке.
    await tester.tap(find.byKey(const ValueKey('hub-press-conference')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Пресс-конференция перед матчем'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-skip')));
    await tester.pumpAndSettle();
    expect(find.text('Пресс-конференция пропущена'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();
    expect(state.pressHistory.any((record) => record.preMatch), isTrue);

    await tester.tap(find.text('К матчу'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Пресс-конференция перед матчем'), findsNothing);
    expect(find.text('Установка на матч'), findsOneWidget);
    final preTalkOption = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('team-talk-'),
    );
    expect(preTalkOption, findsWidgets);
    await tester.tap(preTalkOption.first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('team-talk-reaction-0')), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('team-talk-continue')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Подготовка к матчу'), findsOneWidget);
    expect(find.text('ПРОГНОЗ НА МАТЧ'), findsOneWidget);
    expect(find.text('Начать матч'), findsOneWidget);
    final applyRec = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('apply-'),
    );
    if (applyRec.evaluate().isNotEmpty) {
      await tester.ensureVisible(applyRec.first);
      await tester.pumpAndSettle();
      await tester.tap(applyRec.first);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(const ValueKey('start-match')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('match-fullscreen')), findsOneWidget);
    expect(find.text('Пропустить тайм'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('open-feed-button')));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('КОММЕНТАРИЙ'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('match-panel-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Пропустить тайм'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-halftime-dialog')), findsOneWidget);
    expect(find.text('ПЕРЕРЫВ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('start-second-half')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Пропустить тайм'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-score')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('live-continue')));
    await tester.pumpAndSettle();

    expect(find.text('Разговор после матча'), findsOneWidget);
    final postTalkOption = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('team-talk-'),
    );
    expect(postTalkOption, findsWidgets);
    await tester.tap(postTalkOption.first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('team-talk-continue')));
    await tester.pumpAndSettle();

    // После матча пресс-конференция не открывается сама — только по кнопке.
    expect(find.textContaining('Послематчевая пресс-конференция'), findsNothing);
    expect(state.results.containsKey(fixture.id), isTrue);
    expect(isoDate(state.date), fixture.date);
    expect(find.text('Играть'), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-press-conference')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hub-press-conference')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Послематчевая пресс-конференция'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();
    expect(state.pressHistory.any((record) => !record.preMatch), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('матчевый день: подготовка идемпотентна, возврат в хаб не запускает матч', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 21,
    );
    state.mentality = 'defensive';
    state.pressing = 0;
    state.tempo = 0;
    state.width = 0;
    state.passingStyle = 0;
    state.defensiveLine = 0;
    state.attackFocus = 'right';
    CareerEngine.advanceToKickoff(data, state);
    final tempDir = Directory.systemTemp.createTempSync('coach_career_matchday_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: HubScreen(data: data, baseData: base, initialCareer: state, repository: repository),
    ));
    await tester.pumpAndSettle();

    // День матча → установка → подготовка (пресса только по отдельной кнопке).
    await tester.tap(find.text('К матчу'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Пресс-конференция перед матчем'), findsNothing);
    expect(find.text('Установка на матч'), findsOneWidget);
    final preTalkOption = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('team-talk-'),
    );
    await tester.tap(preTalkOption.first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('team-talk-continue')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Подготовка к матчу'), findsOneWidget);

    // Применяем рекомендацию и возвращаемся в хаб: матч не стартует.
    final applyRec = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('apply-'),
    );
    expect(applyRec, findsWidgets);
    await tester.ensureVisible(applyRec.first);
    await tester.pumpAndSettle();
    await tester.tap(applyRec.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('План на матч изменён'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('prematch-back')));
    await tester.pumpAndSettle();
    expect(find.text('Выйти в хаб?'), findsOneWidget);
    await tester.tap(find.text('Выйти в хаб'));
    await tester.pumpAndSettle();
    expect(find.text('К матчу'), findsOneWidget);
    expect(find.textContaining('План на ближайший матч сохранён в подготовке'), findsOneWidget);
    expect(find.textContaining('КОММЕНТАРИЙ'), findsNothing);

    // Повторный вход возобновляет поток с подготовки: пресса и установка не повторяются.
    await tester.tap(find.text('К матчу'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Подготовка к матчу'), findsOneWidget);
    expect(find.text('Установка на матч'), findsNothing);
    expect(find.textContaining('Пресс-конференция перед матчем'), findsNothing);
    expect(find.byKey(const ValueKey('start-match')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('SaveRepository: слоты, загрузка и удаление', () async {
    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_saves_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Арсен Венгер',
      coachNationality: 'Франция',
      coachAge: 45,
      careerSeed: 1,
    );

    await repository.autosave(state);
    expect(await repository.hasAutosave(), isTrue);
    await repository.save(1, state);
    await repository.save(2, state);

    final slots = await repository.listSlots();
    expect(slots, hasLength(4));
    expect(slots[0]?.isAutosave, isTrue);
    expect(slots[0]?.clubName, 'Arsenal');
    expect(slots[0]?.coachName, 'Арсен Венгер');
    expect(slots[1]?.slot, 1);
    expect(slots[2]?.slot, 2);
    expect(slots[3], isNull);

    final loaded = await repository.load(1);
    expect(loaded, isNotNull);
    expect(loaded!.clubId, 'club:eng_arsenal');
    expect(loaded.coachName, 'Арсен Венгер');
    expect(loaded.players.length, state.players.length);

    await repository.delete(1);
    expect(await repository.load(1), isNull);
    expect((await repository.listSlots())[1], isNull);
  });

  test('SaveRepository: повреждённый основной сейв восстанавливается из .bak и не портит резерв', () async {
    final data = _loadDatasetFromFiles();
    final tempDir = Directory.systemTemp.createTempSync('coach_career_backup_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: data);
    CareerState makeState(String coachName) => CareerState.create(
          data: data,
          clubId: 'club:eng_arsenal',
          coachName: coachName,
          coachNationality: 'Франция',
          coachAge: 45,
          careerSeed: 1,
        );

    await repository.save(1, makeState('Первый'));
    await repository.save(1, makeState('Второй'));
    final mainFile = File('${tempDir.path}${Platform.pathSeparator}slot_1.json.gz');
    final backupFile = File('${mainFile.path}.bak');
    expect(mainFile.existsSync(), isTrue);
    expect(backupFile.existsSync(), isTrue);

    // Имитируем повреждение основного файла.
    mainFile.writeAsBytesSync(utf8.encode('повреждённый файл'));
    final restored = await repository.load(1);
    expect(restored, isNotNull);
    expect(restored!.coachName, 'Первый');
    expect(repository.lastError, contains('резервная копия'));

    // После загрузки main должен быть восстановлен, чтобы следующее сохранение
    // не перезаписало хороший .bak битым содержимым.
    await repository.save(1, makeState('Третий'));
    mainFile.writeAsBytesSync(utf8.encode('снова повреждён'));
    final restoredAgain = await repository.load(1);
    expect(restoredAgain, isNotNull);
    expect(restoredAgain!.coachName, 'Первый');
  });

  testWidgets('кнопка назад из хаба возвращает в меню после подтверждения', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final base = _loadDatasetFromFiles();
    final data = base.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 13,
    );
    final tempDir = Directory.systemTemp.createTempSync('coach_career_exit_hub_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final repository = SaveRepository(directoryOverride: tempDir, data: base);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              key: const ValueKey('open-career-hub'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => HubScreen(
                    data: data,
                    baseData: base,
                    initialCareer: state,
                    repository: repository,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-career-hub')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hub-exit-back')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('hub-exit-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hub-exit-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hub-exit-confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('open-career-hub')), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-exit-dialog')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
