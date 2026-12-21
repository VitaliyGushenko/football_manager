import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/app/theme.dart';
import 'package:footballmanager/features/press/press_dialog.dart';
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

CareerState _career(GameData data) => CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 19,
    );

Future<void> _openDialog(
  WidgetTester tester,
  CareerState career,
  PressConference conference, {
  Size size = const Size(1280, 720),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    theme: buildAppTheme(),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            key: const ValueKey('open-press'),
            onPressed: () => showPressConferenceDialog(context, career: career, conference: conference),
            child: const Text('Открыть прессу'),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('open-press')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('диалог прессы на маленьком экране: вопросы, ответы, реакция, итог и запись', (tester) async {
    final data = _loadDatasetFromFiles().cloneForCareer();
    final state = _career(data);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    await _openDialog(tester, state, conference, size: const Size(720, 1280));

    expect(find.textContaining('Пресс-конференция'), findsOneWidget);
    expect(find.text('Вопрос 1 из 3'), findsOneWidget);
    expect(find.textContaining(conference.questions.first.journalistName), findsOneWidget);
    expect(find.byKey(const ValueKey('press-answer-0')), findsOneWidget);
    expect(tester.takeException(), isNull);

    var guard = 0;
    while (find.byKey(const ValueKey('press-close')).evaluate().isEmpty && guard < 30) {
      guard++;
      final answer = find.byKey(const ValueKey('press-answer-0'));
      if (answer.evaluate().isNotEmpty) {
        await tester.ensureVisible(answer);
        await tester.pumpAndSettle();
        await tester.tap(answer);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('press-next')), findsOneWidget);
        expect(find.textContaining('Тон:'), findsOneWidget);
      } else {
        final next = find.byKey(const ValueKey('press-next'));
        expect(next, findsOneWidget);
        await tester.ensureVisible(next);
        await tester.pumpAndSettle();
        await tester.tap(next);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }

    expect(find.byKey(const ValueKey('press-close')), findsOneWidget);
    expect(find.text('Пресс-конференция завершена'), findsOneWidget);
    expect(find.textContaining('Пресса отреагирует на это завтра'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();

    expect(state.pressHistory, hasLength(1));
    expect(state.pressHistory.first.skipped, isFalse);
    expect(state.pressHistory.first.responses.length, greaterThanOrEqualTo(3));
    expect(state.pressHistory.first.responses.first.reaction, isNotEmpty);
    expect(state.pressMemory.recentQuestionIds, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('уточняющий вопрос открывается после резкого ответа и сохраняется в истории', (tester) async {
    final data = _loadDatasetFromFiles().cloneForCareer();
    final state = _career(data);
    final question = PressQuestion(
      id: 'pre:test#0',
      topic: 'test',
      topicLabel: 'Проверка',
      text: 'Готовы ли вы к матчу?',
      journalistName: 'Андрей Соловьёв',
      outletId: 'football_herald',
      answers: const [
        PressAnswer(
          id: 'sharp',
          text: 'Мы сильнее всех.',
          reaction: 'Зал оживился.',
          tone: PressTones.aggressive,
          followUpTrigger: true,
        ),
        PressAnswer(
          id: 'calm',
          text: 'Готовимся спокойно.',
          reaction: 'Команда сосредоточена.',
          tone: PressTones.cautious,
        ),
      ],
      followUp: const PressQuestion(
        id: 'pre:test#0:followup',
        topic: 'test',
        topicLabel: 'Проверка',
        text: 'Уточните, что вы имеете в виду?',
        journalistName: 'Андрей Соловьёв',
        outletId: 'football_herald',
        answers: [
          PressAnswer(
            id: 'clarify',
            text: 'Команда готова бороться.',
            reaction: 'Пресса удовлетворена ответом.',
            tone: PressTones.confident,
          ),
        ],
      ),
    );
    const secondQuestion = PressQuestion(
      id: 'pre:test#1',
      topic: 'test2',
      topicLabel: 'Второй вопрос',
      text: 'Как оцените соперника?',
      journalistName: 'Мария Левина',
      outletId: 'football_herald',
      answers: [
        PressAnswer(
          id: 'respect',
          text: 'Соперник силён, но мы готовы.',
          reaction: 'Команда спокойна.',
          tone: PressTones.cautious,
        ),
      ],
    );
    final conference = PressConference(
      title: 'Пресс-конференция',
      preMatch: true,
      fixtureId: 'f:test',
      date: '2025-08-10',
      questions: [question, secondQuestion],
    );
    await _openDialog(tester, state, conference, size: const Size(720, 1280));

    await tester.tap(find.byKey(const ValueKey('press-answer-0')));
    await tester.pumpAndSettle();
    expect(find.text('Зал оживился.'), findsOneWidget);
    expect(find.text('Уточнить'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-next')));
    await tester.pumpAndSettle();
    expect(find.text('Уточняющий вопрос'), findsOneWidget);
    expect(find.textContaining('Уточните, что вы имеете в виду?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-answer-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('press-next')));
    await tester.pumpAndSettle();
    // После уточнения конференция продолжается со второго основного вопроса.
    expect(find.text('Вопрос 2 из 2'), findsOneWidget);
    expect(find.textContaining('Как оцените соперника?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-answer-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('press-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('press-close')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();

    expect(state.pressHistory.first.responses, hasLength(3));
    expect(state.pressHistory.first.responses.map((r) => r.followUp).toList(), [false, true, false]);
    expect(state.pressHistory.first.responses[1].answerText, 'Команда готова бороться.');
    expect(state.pressHistory.first.responses.last.questionId, 'pre:test#1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('пресса 2.0: причина, характер издания, последствия и итоговые заголовки', (tester) async {
    final data = _loadDatasetFromFiles().cloneForCareer();
    final state = _career(data);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    await _openDialog(tester, state, conference, size: const Size(720, 1280));

    final first = conference.questions.first;
    expect(find.textContaining(first.reason), findsWidgets);
    expect(find.textContaining(first.outletProfile), findsWidgets);
    expect(find.textContaining('Тон:'), findsWidgets);
    expect(find.byKey(const ValueKey('press-answer-0')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('press-answer-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Тон:'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('press-next')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('press-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();

    // Обещание в ответе отражается в последствиях и активных обещаниях.
    final promiseQuestion = PressQuestion(
      id: 'pre:promise#ui',
      topic: 'style_of_play',
      topicLabel: 'Стиль игры',
      text: 'Какой футбол увидим?',
      journalistName: 'Артём Ковалёв',
      outletId: 'tactical_board',
      outletProfile: 'Тактическая доска · аналитическое издание',
      reason: 'Тактический разбор',
      answers: const [
        PressAnswer(
          id: 'p',
          text: 'Будем играть в атакующий футбол.',
          reaction: 'Игроки воодушевлены.',
          tone: PressTones.confident,
          teamMoraleDelta: 2.0,
          promise: PressPromises.attackingFootball,
        ),
      ],
    );
    final promiseConference = PressConference(
      title: 'Пресс-конференция',
      preMatch: true,
      fixtureId: fixture.id,
      date: fixture.date,
      questions: [promiseQuestion],
    );
    await _openDialog(tester, state, promiseConference, size: const Size(720, 1280));
    expect(find.textContaining('Тактическая доска · аналитическое издание'), findsWidgets);
    expect(find.textContaining('Тактический разбор'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('press-answer-0')));
    await tester.pumpAndSettle();
    expect(find.text('ПОСЛЕДСТВИЯ'), findsOneWidget);
    expect(find.textContaining('Обещание: атакующий футбол'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('press-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('press-close')), findsOneWidget);
    expect(find.text('ВЕРОЯТНЫЕ ЗАГОЛОВКИ'), findsOneWidget);
    expect(find.text('АКТИВНЫЕ ОБЕЩАНИЯ'), findsOneWidget);
    expect(find.textContaining('атакующий футбол'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('пропуск конференции фиксируется в истории', (tester) async {
    final data = _loadDatasetFromFiles().cloneForCareer();
    final state = _career(data);
    final fixture = CareerEngine.nextUserFixture(data, state)!;
    final conference = PressConference.beforeMatch(data, state, fixture);
    await _openDialog(tester, state, conference, size: const Size(720, 1280));

    await tester.tap(find.byKey(const ValueKey('press-skip')));
    await tester.pumpAndSettle();
    expect(find.text('Пресс-конференция пропущена'), findsOneWidget);
    expect(find.textContaining('Пресса обязательно отметит'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('press-close')));
    await tester.pumpAndSettle();

    expect(state.pressHistory, hasLength(1));
    expect(state.pressHistory.first.skipped, isTrue);
    expect(state.pressHistory.first.responses, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
