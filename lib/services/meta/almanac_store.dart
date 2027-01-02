import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

/// Запись об «эпохе» — завершённой или текущей карьере в альманахе.
class AlmanacEra {
  const AlmanacEra({
    required this.key,
    required this.coachName,
    required this.nationality,
    required this.clubName,
    required this.scenarioId,
    required this.season,
    required this.seasons,
    required this.trophies,
    required this.score,
    required this.seed,
    required this.savedAt,
    this.highlights = const [],
  });

  final String key;
  final String coachName;
  final String nationality;
  final String clubName;
  final String scenarioId;

  /// Последний сезон эпохи (для подписи).
  final String season;
  final int seasons;
  final int trophies;
  final int score;
  final int seed;
  final String savedAt;
  final List<String> highlights;

  String get gradeLabel {
    if (score >= 120) return 'S';
    if (score >= 70) return 'A';
    if (score >= 35) return 'B';
    if (score >= 15) return 'C';
    return 'D';
  }

  factory AlmanacEra.fromJson(Map<String, dynamic> json) => AlmanacEra(
        key: json['key'] as String? ?? '',
        coachName: json['coachName'] as String? ?? '',
        nationality: json['nationality'] as String? ?? '',
        clubName: json['clubName'] as String? ?? '',
        scenarioId: json['scenarioId'] as String? ?? 'classic',
        season: json['season'] as String? ?? '',
        seasons: (json['seasons'] as num?)?.toInt() ?? 0,
        trophies: (json['trophies'] as num?)?.toInt() ?? 0,
        score: (json['score'] as num?)?.toInt() ?? 0,
        seed: (json['seed'] as num?)?.toInt() ?? 0,
        savedAt: json['savedAt'] as String? ?? '',
        highlights: [
          for (final item in (json['highlights'] as List?) ?? const []) item.toString(),
        ],
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'coachName': coachName,
        'nationality': nationality,
        'clubName': clubName,
        'scenarioId': scenarioId,
        'season': season,
        'seasons': seasons,
        'trophies': trophies,
        'score': score,
        'seed': seed,
        'savedAt': savedAt,
        'highlights': highlights,
      };
}

/// «Альманах» и «Зал славы»: локальная память о карьерах, переживающая
/// удаление сохранений. Хранится в `almanac.json` рядом с остальными файлами
/// приложения (до 50 эпох).
class AlmanacStore extends ChangeNotifier {
  AlmanacStore._();

  static final AlmanacStore instance = AlmanacStore._();

  static const MethodChannel _channel = MethodChannel('coachcareer/storage');
  static const int maxEras = 50;

  List<AlmanacEra> _eras = <AlmanacEra>[];
  bool _loaded = false;

  List<AlmanacEra> get eras => List<AlmanacEra>.unmodifiable(_eras);

  bool get isNotEmpty => _eras.isNotEmpty;

  /// Эпохи, отсортированные по счёту (лучшие сверху).
  List<AlmanacEra> get ranked {
    final sorted = [..._eras]..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        return b.trophies.compareTo(a.trophies);
      });
    return sorted;
  }

  int get bestScore {
    var best = 0;
    for (final era in _eras) {
      if (era.score > best) best = era.score;
    }
    return best;
  }

  int get totalTrophies => _eras.fold<int>(0, (sum, era) => sum + era.trophies);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = File('${await _baseDirectory()}${Platform.pathSeparator}almanac.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final list = decoded['eras'];
      if (list is! List) return;
      _eras = [
        for (final raw in list)
          if (raw is Map) AlmanacEra.fromJson(raw.cast<String, dynamic>()),
      ];
      notifyListeners();
    } catch (_) {
      // Повреждённый файл альманаха — начинаем с чистого списка.
    }
  }

  /// Записывает (или обновляет) эпоху текущей карьеры.
  Future<AlmanacEra?> recordCareer(CareerState state, GameData data) async {
    if (state.clubId.isEmpty) return null;
    final club = data.clubById(state.clubId);
    final key = '${state.careerSeed}:${state.coachName}:${state.seasonHistory.isNotEmpty ? state.seasonHistory.first.season : state.season}';
    final eraKey = '${state.careerSeed}:${state.coachName}';
    final era = AlmanacEra(
      key: eraKey,
      coachName: state.coachName,
      nationality: state.coachNationality,
      clubName: club?.name ?? '',
      scenarioId: state.scenarioId,
      season: state.season,
      seasons: state.seasonHistory.length,
      trophies: ChronicleEngine.trophiesCount(state),
      score: ChronicleEngine.careerScore(state),
      seed: state.careerSeed,
      savedAt: DateTime.now().toIso8601String(),
      highlights: ChronicleEngine.careerHighlights(state),
    );
    final index = _eras.indexWhere((item) => item.key == era.key);
    if (index >= 0) {
      _eras[index] = era;
    } else {
      _eras.insert(0, era);
    }
    _eras.sort((a, b) => b.score.compareTo(a.score));
    if (_eras.length > maxEras) {
      _eras.removeRange(maxEras, _eras.length);
    }
    notifyListeners();
    await _persist();
    // key используется для отладки уникальности записи в пределах сезона.
    assert(key.isNotEmpty);
    return era;
  }

  Future<void> _persist() async {
    try {
      final directory = await _baseDirectory();
      final file = File('$directory${Platform.pathSeparator}almanac.json');
      await file.writeAsString(
        jsonEncode({'eras': _eras.map((era) => era.toJson()).toList(growable: false)}),
        flush: true,
      );
    } catch (_) {
      // Нет доступа к файлу — альманах продолжит жить в памяти до перезапуска.
    }
  }

  /// Сбрасывает кэш (используется в тестах).
  @visibleForTesting
  void resetForTests() {
    _eras = <AlmanacEra>[];
    _loaded = false;
  }

  Future<String> _baseDirectory() async {
    String? files;
    try {
      files = await _channel.invokeMethod<String>('getFilesDir');
    } on PlatformException {
      files = null;
    } on MissingPluginException {
      files = null;
    }
    if (files != null && files.isNotEmpty) return files;
    final directory = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}coach_career',
    );
    directory.createSync(recursive: true);
    return directory.path;
  }
}
