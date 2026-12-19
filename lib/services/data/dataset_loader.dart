import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:footballmanager_sim/coach_career_sim.dart';

import '../../l10n/arb_consts.dart';
class DatasetLoadException implements Exception {
  const DatasetLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Загружает локальный JSON-датасет из assets и собирает [GameData].
class DatasetLoader {
  const DatasetLoader._();

  static Future<GameData> load() async {
    try {
      final manifest = await _loadJson('assets/data/manifest.json');
      final leagues = await _loadJson('assets/data/leagues.json');
      final clubs = await _loadJson('assets/data/clubs.json');

      final files = (manifest['files'] as Map?)?.cast<String, dynamic>() ?? const {};
      final playersFiles = <String, Map<String, dynamic>>{};
      final fixturesFiles = <String, Map<String, dynamic>>{};

      final playersMap = (files['players'] as Map?)?.cast<String, dynamic>() ?? const {};
      for (final entry in playersMap.entries) {
        playersFiles[entry.key] = await _loadJson(entry.value as String);
      }

      final fixturesMap = (files['fixtures'] as Map?)?.cast<String, dynamic>() ?? const {};
      for (final entry in fixturesMap.entries) {
        fixturesFiles[entry.key] = await _loadJson(entry.value as String);
      }

      Map<String, dynamic>? freeAgents;
      final freeAgentsPath = files['freeAgents'] as String?;
      if (freeAgentsPath != null) {
        freeAgents = await _loadJson(freeAgentsPath);
      }

      Map<String, dynamic>? honours;
      final honoursPath = files['honours'] as String? ?? 'assets/data/honours.json';
      try {
        honours = await _loadJson(honoursPath);
      } catch (_) {
        honours = null;
      }

      return GameData.fromJson(
        manifest: manifest,
        leaguesJson: leagues,
        clubsJson: clubs,
        playersJsonByFile: playersFiles,
        fixturesJsonByFile: fixturesFiles,
        freeAgentsJson: freeAgents,
        honoursJson: honours,
      );
    } on DatasetLoadException {
      rethrow;
    } catch (error) {
      throw DatasetLoadException(ArbStrings.ui_1208((error)));
    }
  }

  static Future<Map<String, dynamic>> _loadJson(String path) async {
    final text = await rootBundle.loadString(path);
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw DatasetLoadException(ArbStrings.ui_1209((path)));
    }
    return decoded.cast<String, dynamic>();
  }
}
