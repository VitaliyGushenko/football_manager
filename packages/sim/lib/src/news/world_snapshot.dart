import '../engine/league_table.dart';
import '../models/career_state.dart';
import '../models/game_data.dart';

/// Снимок турнирного мира на конец игрового дня: таблицы всех лиг и позиции
/// клубов. Используется генератором новостей для контекста материалов.
class WorldSnapshot {
  WorldSnapshot._({
    required this.date,
    required this.tables,
    required Map<String, TableRow> rows,
    required Map<String, int> positions,
  })  : _rows = rows,
        _positions = positions;

  final DateTime date;
  final Map<String, List<TableRow>> tables;
  final Map<String, TableRow> _rows;
  final Map<String, int> _positions;

  TableRow? rowFor(String clubId) => _rows[clubId];

  int? positionFor(String clubId) => _positions[clubId];

  List<TableRow> tableFor(String leagueId) => tables[leagueId] ?? const [];

  static WorldSnapshot build(GameData data, CareerState state) {
    final tables = <String, List<TableRow>>{};
    final rows = <String, TableRow>{};
    final positions = <String, int>{};
    for (final league in data.leagues) {
      final table = LeagueTable.compute(data, state, league.id);
      tables[league.id] = table;
      for (var i = 0; i < table.length; i++) {
        rows[table[i].clubId] = table[i];
        positions[table[i].clubId] = i + 1;
      }
    }
    return WorldSnapshot._(
      date: state.date,
      tables: tables,
      rows: rows,
      positions: positions,
    );
  }
}
