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
  (files['players'] as Map).forEach((key, value) => playersFiles[key.toString()] = _readJson(root, value.toString()));
  (files['fixtures'] as Map).forEach((key, value) => fixturesFiles[key.toString()] = _readJson(root, value.toString()));
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late GameData baseData;

  setUpAll(() {
    baseData = _loadData(_projectRoot());
  });

  test('живые новости: без xG, владения в процентах, оценок и рейтингов цифрами', () {
    final data = baseData.cloneForCareer();
    final state = CareerState.create(
      data: data,
      clubId: 'club:eng_arsenal',
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 40,
      careerSeed: 7,
    );
    CareerEngine.advanceToNextUserMatch(data, state);

    final banned = RegExp(
      r'xG|владение[^.]*\d+\s*%|\d+\s*%\s*на\s*\d+\s*%|Оценки (за матч|игроков)|Рейтинг состава|репутация\s+\d|бюджет\s+€',
      caseSensitive: false,
    );
    for (final article in state.newsFeed) {
      final text = '${article.headline}\n${article.lead}\n${article.body}';
      expect(banned.hasMatch(text), isFalse, reason: '${article.headline}\n$text');
    }
    final story = state.newsFeed.where((a) => a.storyId.startsWith('story:match:')).toList();
    expect(story, isNotEmpty);
    final joined = story.map((a) => '${a.headline} ${a.lead} ${a.body}').join(' ').toLowerCase();
    expect(
      ['эксперт', 'студи', 'трибун', 'болельщик', 'фанат'].any(joined.contains),
      isTrue,
      reason: 'в новостях должны звучать голоса экспертов и болельщиков',
    );
    expect(story.any((a) => a.outletId == 'tactical_board'), isTrue);
  });
}
