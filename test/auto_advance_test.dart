import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

_Harness _harness(String prefix, {bool markInboxRead = true, DateTime? startDate}) {
  final base = _loadDatasetFromFiles();
  final data = base.cloneForCareer();
  final state = CareerState.create(
    data: data,
    clubId: 'club:eng_arsenal',
    coachName: 'Тестовый тренер',
    coachNationality: 'Россия',
    coachAge: 40,
    careerSeed: 17,
    startDate: startDate,
  );
  if (markInboxRead) {
    for (final message in state.inbox) {
      message.isRead = true;
    }
  }
  final tempDir = Directory.systemTemp.createTempSync(prefix);
  final repository = SaveRepository(directoryOverride: tempDir, data: base);
  return _Harness(base, data, state, repository, tempDir);
}

Future<void> _pumpHub(WidgetTester tester, _Harness h, {Duration delay = const Duration(milliseconds: 2000)}) async {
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
      autoAdvanceDelay: delay,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void main() {
  testWidgets('автопрогон: день за днём с задержкой, ручная остановка', (tester) async {
    final h = _harness('coach_career_auto_manual_');
    await _pumpHub(tester, h);

    expect(find.text('Играть'), findsOneWidget);
    expect(find.text('01.07.2025'), findsOneWidget);

    // Первый день симулируется сразу, затем идёт пауза до следующего дня.
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(find.text('02.07.2025'), findsOneWidget);
    expect(find.text('Остановить'), findsOneWidget);
    expect(find.textContaining('Идёт симуляция дней'), findsOneWidget);

    // Во время задержки следующий день ещё не наступил — можно остановить.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-02');
    expect(find.text('02.07.2025'), findsOneWidget);

    await _tapVisible(tester, find.text('Остановить'));
    await tester.pumpAndSettle();
    expect(find.text('Играть'), findsOneWidget);
    expect(find.textContaining('Симуляция остановлена вручную'), findsOneWidget);
    expect(isoDate(h.state.date), '2025-07-02');

    // После ручной остановки время идёт, но день больше не меняется.
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-02');
    expect(find.text('02.07.2025'), findsOneWidget);

    // Повторный запуск продолжает со следующего дня.
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-03');
    // На 3 июля приходит письмо, требующее действия: автопрогон
    // останавливается, а письмо сразу открывается. Закрываем его и продолжаем.
    while (find.byKey(const ValueKey('inbox-message-dialog')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('inbox-message-close')));
      await tester.pumpAndSettle();
    }
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-04');
    await _tapVisible(tester, find.text('Остановить'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('автопрогон останавливается перед матчем и не симулирует его', (tester) async {
    final h = _harness('coach_career_auto_match_');
    final fixture = CareerEngine.nextUserFixture(h.data, h.state)!;
    final matchDate = parseIsoDate(fixture.date);
    h.state.date = matchDate.subtract(const Duration(days: 2));
    await _pumpHub(tester, h);
    expect(find.text('Играть'), findsOneWidget);

    // Один день прогона доводит до дня перед матчем и останавливается.
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), isoDate(matchDate.subtract(const Duration(days: 1))));
    expect(find.text('К матчу'), findsOneWidget);
    expect(find.textContaining('Завтра матч'), findsOneWidget);
    expect(find.textContaining('Симуляция остановлена перед матчем'), findsOneWidget);
    expect(h.state.results.containsKey(fixture.id), isFalse);
    // Перед самым матчем доступны иконки прессы и симуляции.
    expect(find.byKey(const ValueKey('hub-press-conference')), findsOneWidget);
    expect(find.byKey(const ValueKey('hub-simulate-match')), findsOneWidget);

    // Автопрогон остановлен — ожидание не двигает дату.
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), isoDate(matchDate.subtract(const Duration(days: 1))));

    // «К матчу» готовит день матча и открывает установку, но матч
    // пользователя не симулируется молча; пресса сама не открывается.
    await _tapVisible(tester, find.text('К матчу'));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), fixture.date);
    expect(find.textContaining('Пресс-конференция'), findsNothing);
    expect(find.text('Установка на матч'), findsOneWidget);
    expect(h.state.results.containsKey(fixture.id), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('непрочитанные входящие останавливают автопрогон и сразу открываются', (tester) async {
    final h = _harness('coach_career_auto_inbox_', markInboxRead: false);
    await _pumpHub(tester, h);

    // Стартовое письмо совета не прочитано — прогон не начинается,
    // а письмо сразу открывается модальным окном.
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-01');
    expect(find.byKey(const ValueKey('inbox-message-dialog')), findsOneWidget);
    expect(find.text('Совет директоров: цель на сезон'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('inbox-message-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inbox-message-dialog')), findsNothing);
    expect(find.text('Открыть входящие'), findsNothing);
    expect(find.text('Играть'), findsOneWidget);

    // Запускаем: первый день проходит, затем во время паузы приходит входящее —
    // следующий день не симулируется, прогон останавливается и письмо открывается само.
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-02');
    h.state.addInboxMessage(
      category: 'board',
      title: 'Срочное письмо',
      body: 'Требует внимания.',
      requiresAction: true,
    );
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-02');
    expect(find.byKey(const ValueKey('inbox-message-dialog')), findsOneWidget);
    expect(find.text('Срочное письмо'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('inbox-message-close')));
    await tester.pumpAndSettle();
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('несколько входящих открываются по очереди', (tester) async {
    final h = _harness('coach_career_auto_inbox_queue_', markInboxRead: false);
    h.state.addInboxMessage(
      category: 'board',
      title: 'Второе письмо',
      body: 'Ещё одно требующее действия.',
      requiresAction: true,
    );
    await _pumpHub(tester, h);
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inbox-message-dialog')), findsOneWidget);
    // Новые письма добавляются в начало списка — первым открывается «Второе письмо».
    expect(find.text('Второе письмо'), findsOneWidget);
    expect(find.textContaining('Сообщение 1 из 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('inbox-message-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inbox-message-dialog')), findsOneWidget);
    expect(find.text('Совет директоров: цель на сезон'), findsOneWidget);
    expect(find.textContaining('Сообщение 2 из 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('inbox-message-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inbox-message-dialog')), findsNothing);
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('открытие другого экрана ставит автопрогон на паузу', (tester) async {
    final h = _harness('coach_career_auto_nav_');
    await _pumpHub(tester, h);
    await _tapVisible(tester, find.text('Играть'));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-02');
    expect(find.text('Остановить'), findsOneWidget);

    await tester.tap(find.byTooltip('Клуб'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('club-screen-club:eng_arsenal')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(isoDate(h.state.date), '2025-07-02');

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('Играть'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
