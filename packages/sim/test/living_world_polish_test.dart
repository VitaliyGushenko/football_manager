import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Не найден корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) =>
    (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();

GameData _loadData(Directory root) {
  final manifest = _readJson(root, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(root, value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(root, value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

CareerState _newCareer(GameData data, {int seed = 71}) => CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: seed,
    );

Fixture _fixtureOn(Fixture source, DateTime date) => Fixture(
      id: source.id,
      leagueId: source.leagueId,
      season: source.season,
      round: source.round,
      roundLabel: source.roundLabel,
      date: isoDate(date),
      time: source.time,
      homeClubId: source.homeClubId,
      awayClubId: source.awayClubId,
      status: source.status,
      homeScore: source.homeScore,
      awayScore: source.awayScore,
      stage: source.stage,
      leg: source.leg,
    );

PressResponseRecord _response(
  PressQuestion question, {
  required String answer,
  required String tone,
  String? promise,
}) =>
    PressResponseRecord(
      questionId: question.id,
      topic: question.topic,
      topicLabel: question.topicLabel,
      questionText: question.text,
      journalistName: question.journalistName,
      outletId: question.outletId,
      answerId: 'polish:$tone',
      answerText: answer,
      tone: tone,
      reaction: 'Реакция зала.',
      promise: promise,
    );

final RegExp _placeholder = RegExp(r'\{([a-zA-Z]+)\}');

void _expectCleanGeneratedText(NewsArticle article) {
  for (final text in [article.headline, article.lead, article.body]) {
    expect(_placeholder.hasMatch(text), isFalse, reason: text);
    expect(RegExp(r'[ \t]{2,}').hasMatch(text), isFalse, reason: 'двойные пробелы: $text');
    expect(text.contains(',,'), isFalse, reason: text);
    expect(text.contains('..'), isFalse, reason: text);
    expect(text.contains('«»'), isFalse, reason: text);
    expect(text.contains('  '), isFalse, reason: text);
    expect(text.contains('был(а)'), isFalse, reason: text);
    expect(text.trim(), text, reason: 'пробелы по краям: $text');
  }
  expect(article.body.contains('\n\n\n'), isFalse, reason: article.body);
  for (final paragraph in article.body.split('\n\n')) {
    expect(paragraph.trim(), isNotEmpty, reason: article.body);
  }
}

const List<List<String>> _pressNewsBanks = [
  PressNewsTextBankExpanded.criticalHeadlines,
  PressNewsTextBankExpanded.criticalLeads,
  PressNewsTextBankExpanded.criticalOpeners,
  PressNewsTextBankExpanded.criticalVerdicts,
  PressNewsTextBankExpanded.promiseCriticalLines,
  PressNewsTextBankExpanded.skepticalHeadlines,
  PressNewsTextBankExpanded.skepticalLeads,
  PressNewsTextBankExpanded.skepticalOpeners,
  PressNewsTextBankExpanded.skepticalVerdicts,
  PressNewsTextBankExpanded.neutralHeadlines,
  PressNewsTextBankExpanded.neutralLeads,
  PressNewsTextBankExpanded.neutralOpeners,
  PressNewsTextBankExpanded.neutralVerdicts,
  PressNewsTextBankExpanded.positiveHeadlines,
  PressNewsTextBankExpanded.positiveLeads,
  PressNewsTextBankExpanded.positiveOpeners,
  PressNewsTextBankExpanded.positiveVerdicts,
  PressNewsTextBankExpanded.supportiveHeadlines,
  PressNewsTextBankExpanded.supportiveLeads,
  PressNewsTextBankExpanded.supportiveOpeners,
  PressNewsTextBankExpanded.supportiveVerdicts,
  PressNewsTextBankExpanded.skippedHeadlines,
  PressNewsTextBankExpanded.skippedLeads,
  PressNewsTextBankExpanded.skippedOpeners,
  PressNewsTextBankExpanded.skippedVerdicts,
  PressNewsTextBankExpanded.scandalHeadlines,
  PressNewsTextBankExpanded.scandalLeads,
  PressNewsTextBankExpanded.scandalOpeners,
  PressNewsTextBankExpanded.scandalVerdicts,
  PressNewsTextBankExpanded.defenseHeadlines,
  PressNewsTextBankExpanded.defenseLeads,
  PressNewsTextBankExpanded.defenseOpeners,
  PressNewsTextBankExpanded.defenseVerdicts,
  PressNewsTextBankExpanded.counterHeadlines,
  PressNewsTextBankExpanded.counterLeads,
  PressNewsTextBankExpanded.counterOpeners,
  PressNewsTextBankExpanded.counterVerdicts,
  PressNewsTextBankExpanded.promisePositiveLines,
  PressNewsTextBankExpanded.quoteWrappers,
  PressNewsTextBankExpanded.skippedPoorPressureLines,
];

void main() {
  late Directory root;
  late GameData baseData;

  setUpAll(() {
    root = _projectRoot();
    baseData = _loadData(root);
  });

  test('банки текстов расширены: слоты валидны, дублей и пустых шаблонов нет', () {
    final preVariants = PressQuestionBank.preMatch.fold<int>(0, (sum, topic) => sum + topic.variants.length);
    final postVariants = PressQuestionBank.postMatch.fold<int>(0, (sum, topic) => sum + topic.variants.length);
    final preAnswers = PressQuestionBank.preMatch.fold<int>(0, (sum, topic) => sum + topic.answers.length);
    final postAnswers = PressQuestionBank.postMatch.fold<int>(0, (sum, topic) => sum + topic.answers.length);
    expect(preVariants + postVariants, greaterThanOrEqualTo(340));
    expect(preAnswers + postAnswers, greaterThanOrEqualTo(160));

    const allowed = {
      'coach',
      'club',
      'opponent',
      'conference',
      'tableStatus',
      'objective',
      'promise',
      'quote',
    };
    var totalTemplates = 0;
    for (final bank in _pressNewsBanks) {
      expect(bank.length, greaterThanOrEqualTo(4), reason: 'мало шаблонов в списке');
      expect(bank.toSet().length, bank.length, reason: 'дубли в списке: ${bank.first}');
      for (final template in bank) {
        totalTemplates++;
        expect(template.trim(), template);
        expect(template.contains('  '), isFalse, reason: template);
        expect(template.contains('..'), isFalse, reason: template);
        expect(template.contains(',,'), isFalse, reason: template);
        for (final match in _placeholder.allMatches(template)) {
          expect(allowed, contains(match.group(1)), reason: template);
        }
      }
    }
    expect(totalTemplates, greaterThanOrEqualTo(230));
    for (final wrapper in PressNewsTextBankExpanded.quoteWrappers) {
      expect(wrapper, contains('{quote}'));
    }
  });

  test('длинная дистанция: материалы прессы разнообразны по тону, изданиям и заголовкам', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 77);
    final baseFixture = CareerEngine.nextUserFixture(data, state)!;
    final start = parseIsoDate(baseFixture.date);
    final generated = <NewsArticle>[];

    for (var i = 0; i < 18; i++) {
      final mode = i % 5;
      final fixture = _fixtureOn(baseFixture, start.add(Duration(days: i)));
      final conference = PressConference.beforeMatch(data, state, fixture);
      final question = conference.questions.first;
      final tag = '$i';
      List<PressResponseRecord> responses;
      if (mode == 0) {
        // Негатив на фоне давления и обещаний.
        state.boardConfidence = 20;
        state.coachReputation = 85;
        state.mediaMemory.pressure = 75;
        responses = [
          _response(question, answer: 'Мы играем в атакующий футбол $tag.', tone: PressTones.aggressive, promise: PressPromises.attackingFootball),
          _response(question, answer: 'Игроки не выполнили установку $tag.', tone: PressTones.blamePlayers),
          _response(question, answer: 'Я уверен в команде $tag.', tone: PressTones.confident),
        ];
      } else if (mode == 1) {
        // Скромный тренер на фоне хорошей атмосферы.
        state.boardConfidence = 90;
        state.coachReputation = 40;
        state.mediaMemory.pressure = 10;
        responses = [
          _response(question, answer: 'Мы просто делаем свою работу $tag.', tone: PressTones.humble, promise: PressPromises.attackingFootball),
          _response(question, answer: 'Победа — заслуга игроков $tag.', tone: PressTones.accountable),
          _response(question, answer: 'Парни были молодцами $tag.', tone: PressTones.praisePlayer),
        ];
      } else if (mode == 2) {
        // Спокойный нейтральный тон.
        state.boardConfidence = 65;
        state.coachReputation = 50;
        state.mediaMemory.pressure = 20;
        responses = [
          _response(question, answer: 'Готовимся к игре спокойно $tag.', tone: PressTones.cautious),
          _response(question, answer: 'Все решит поле $tag.', tone: PressTones.neutral),
          _response(question, answer: 'Уважаем соперника $tag.', tone: PressTones.humble),
        ];
      } else if (mode == 3) {
        // Скепсис и уклончивые ответы.
        state.boardConfidence = 50;
        state.coachReputation = 50;
        state.mediaMemory.pressure = 45;
        responses = [
          _response(question, answer: 'Не хочу обсуждать детали $tag.', tone: PressTones.evasive),
          _response(question, answer: 'Посмотрим по игре $tag.', tone: PressTones.cautious),
          _response(question, answer: 'Команда работает $tag.', tone: PressTones.neutral),
        ];
      } else {
        // Пропуск конференции.
        state.boardConfidence = 20;
        state.coachReputation = 80;
        state.mediaMemory.pressure = 60;
        responses = const [];
      }
      final record = PressConference.complete(
        state,
        conference,
        responses,
        skipped: mode == 4,
      );
      final produced = PressNewsEngine.processPending(
        data,
        state,
        date: parseIsoDate(fixture.date),
      );
      expect(produced, isNotEmpty, reason: 'конференция ${record.id}');
      generated.addAll(produced);
      for (final article in produced) {
        _expectCleanGeneratedText(article);
        expect(article.storyId, 'story:${record.id}');
      }
    }

    expect(generated.length, greaterThanOrEqualTo(36));
    final headlines = generated.map((a) => a.headline).toSet();
    final outlets = generated.map((a) => a.outletId).toSet();
    final tones = generated.map((a) => a.tone).toSet();
    expect(headlines.length, greaterThanOrEqualTo(12), reason: 'мало разнообразия заголовков');
    expect(outlets.length, greaterThanOrEqualTo(6), reason: 'мало разных изданий');
    expect(tones.length, greaterThanOrEqualTo(4), reason: 'мало разных тональностей: $tones');
    expect(state.mediaMemory.recentTemplateIds.length, greaterThanOrEqualTo(40));
    expect(generated.where((a) => a.body.contains('«')).length, greaterThanOrEqualTo(12));
  });

  test('генерация материалов прессы детерминирована при одинаковых данных', () {
    final dataA = baseData.cloneForCareer();
    final dataB = baseData.cloneForCareer();
    final stateA = _newCareer(dataA, seed: 91);
    final stateB = _newCareer(dataB, seed: 91);
    final fixtureA = CareerEngine.nextUserFixture(dataA, stateA)!;
    final fixtureB = CareerEngine.nextUserFixture(dataB, stateB)!;
    final confA = PressConference.beforeMatch(dataA, stateA, fixtureA);
    final confB = PressConference.beforeMatch(dataB, stateB, fixtureB);
    final qA = confA.questions.first;
    final qB = confB.questions.first;
    PressConference.complete(stateA, confA, [
      _response(qA, answer: 'Мы готовы бороться.', tone: PressTones.confident, promise: PressPromises.neverGiveUp),
    ]);
    PressConference.complete(stateB, confB, [
      _response(qB, answer: 'Мы готовы бороться.', tone: PressTones.confident, promise: PressPromises.neverGiveUp),
    ]);
    final date = parseIsoDate(fixtureA.date);
    final a = PressNewsEngine.processPending(dataA, stateA, date: date);
    final b = PressNewsEngine.processPending(dataB, stateB, date: date);
    expect(a.map((x) => '${x.headline}|${x.lead}|${x.body}|${x.outletId}|${x.tone}').toList(),
        b.map((x) => '${x.headline}|${x.lead}|${x.body}|${x.outletId}|${x.tone}').toList());
  });

  test('производительность: генерация прессы не тормозит день карьеры', () {
    final data = baseData.cloneForCareer();
    final state = _newCareer(data, seed: 101);
    final baseFixture = CareerEngine.nextUserFixture(data, state)!;
    final start = parseIsoDate(baseFixture.date);
    final sw = Stopwatch()..start();
    var articles = 0;
    for (var i = 0; i < 30; i++) {
      final fixture = _fixtureOn(baseFixture, start.add(Duration(days: i)));
      final conference = PressConference.beforeMatch(data, state, fixture);
      final question = conference.questions.first;
      final answer = question.answers[i % question.answers.length];
      PressConference.complete(state, conference, [PressResponseRecord.fromAnswer(question, answer)]);
      articles += PressNewsEngine.processPending(data, state, date: parseIsoDate(fixture.date)).length;
    }
    sw.stop();
    expect(articles, greaterThanOrEqualTo(45));
    expect(sw.elapsed, lessThan(const Duration(seconds: 5)), reason: 'слишком медленно: ${sw.elapsed}');
  });
}
